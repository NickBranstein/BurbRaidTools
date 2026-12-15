-- Healthstones (only players with Burb Raid Tools can report)
local _, ns = ...
local BRT = ns.BRT
local UnitFullName, NormName = ns.UnitFullName, ns.NormName
local GroupChannel, SendComm, CommMsg = ns.GroupChannel, ns.SendComm, ns.CommMsg
local G, GStatus, IsMe = ns.G, ns.GStatus, ns.IsMe
local DB
ns.OnLoad(function(db) DB = db end)
local function Render() ns.Render() end


local HS_ITEMS = { 5512, 5511, 5509, 5510, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013 }
local HS = { results = {}, lastQuery = {} }
local HS_ICON = "Interface\\Icons\\INV_Stone_04"

local function HSIcon()
    if C_Item and C_Item.GetItemIconByID then
        local t = C_Item.GetItemIconByID(5509)
        if t then return t end
    end
    return HS_ICON
end

local function CountHealthstones()
    local n = 0
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        for _, id in ipairs(HS_ITEMS) do n = n + (getCount(id) or 0) end
    end
    if n == 0 and C_Container and C_Container.GetContainerNumSlots then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.hyperlink and info.hyperlink:find("Healthstone", 1, true) then
                    n = n + (info.stackCount or 1)
                end
            end
        end
    end
    return n
end

-- One message out per check; each addon user answers once, by whisper, to the asker only.
function BRT:ProbeHealthstones(force, manual)
    local now = GetTime()
    if not force and HS.lastProbe and now - HS.lastProbe < (manual and 5 or 15) then
        GStatus(("Healthstones were checked %ds ago."):format(now - HS.lastProbe))
        return
    end
    HS.lastProbe = now
    HS.nonce = tostring(math.random(100000, 999999))
    HS.results = {}
    HS.pending = true

    if G.preview then
        for i, p in ipairs(G.previewRoster or {}) do
            if i % 7 ~= 0 then HS.results[p.name] = { count = (i % 4 == 0) and 0 or 1 } end
        end
        C_Timer.After(1, function() HS.pending = false Render() end)
        GStatus("Checking healthstones (preview)...")
        Render()
        return
    end

    local chan = GroupChannel()
    if not chan then
        HS.pending = false
        GStatus("Healthstones checked (just you - not in a group).")
        Render()
        return
    end
    if not SendComm(CommMsg("HQ", HS.nonce), chan) then
        GStatus("Couldn't send the healthstone check (addon messages may be blocked during encounters).")
    else
        GStatus("Checking healthstones...")
    end
    C_Timer.After(3, function() HS.pending = false Render() end)
    Render()
end

function BRT:OnHealthstoneQuery(nonce, sender)
    local now = GetTime()
    if HS.replied == nonce or (HS.lastQuery[sender] and now - HS.lastQuery[sender] < 5) then return end
    HS.replied = nonce
    HS.lastQuery[sender] = now
    SendComm(CommMsg("HR", nonce, CountHealthstones()), "WHISPER", sender)
end

function BRT:OnHealthstoneReply(nonce, count, sender)
    if nonce ~= HS.nonce then return end
    HS.results[sender] = { count = tonumber(count) or 0 }
    Render()
end


function BRT:OnReadyCheck(initiator)
    if not DB.hsOnReadyCheck or not initiator then return end
    if issecretvalue and issecretvalue(initiator) then return end
    local mine = BRT.myReadyCheckAt and GetTime() - BRT.myReadyCheckAt < 5
    if mine or NormName(initiator) == NormName(UnitFullName("player")) then
        self:ProbeHealthstones(true)
    end
end

function BRT:OpenHealthstones()
    DB.hsShow = true
    local gwin = ns.gwin
    if gwin and not gwin:IsShown() then gwin:Show() end
    self:ProbeHealthstones()
    Render()
end

local function HSState(m)
    if not HS.nonce then return nil end
    if IsMe(m) then
        local ok, n = pcall(CountHealthstones)
        n = ok and n or 0
        return n > 0 and "have" or "none", { count = n }
    end
    local r = HS.results[G.preview and m.name or NormName(m.name)] or HS.results[m.name]
    if r then return r.count > 0 and "have" or "none", r end
    if not m.online then return "offline" end
    if HS.pending then return "pending" end
    return "noaddon"
end

local function HSSummary()
    if not HS.nonce then return "Healthstones: not checked yet" end
    local have, none, noaddon = 0, 0, 0
    for _, m in ipairs(G.members) do
        local st = HSState(m)
        if st == "have" then have = have + 1
        elseif st == "none" then none = none + 1
        elseif st == "noaddon" or st == "offline" then noaddon = noaddon + 1 end
    end
    if HS.pending then return "Checking healthstones..." end
    return ("Healthstones: |cff66dd66%d have|r  |cffdd6666%d missing|r  |cff999999%d no addon|r"):format(have, none, noaddon)
end

ns.HS = HS
ns.HSIcon = HSIcon
ns.HSState = HSState
ns.HSSummary = HSSummary

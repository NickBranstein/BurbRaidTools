-- Chat output (Send) and addon-to-addon messages (SendComm).
local _, ns = ...
local BRT = ns.BRT
local Print, InLeadRole = ns.Print, ns.InLeadRole
local UnitFullName, NormName = ns.UnitFullName, ns.NormName

------------------------------------------------------------------------
-- Chat
------------------------------------------------------------------------

local RawSendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

-- True while the client blocks addon chat (boss encounters and similar).
local function ChatLocked()
    local check = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not check then return false end
    local ok, locked = pcall(check)
    return ok and locked == true
end

-- Sends one chat line; returns true, or false and the reason. Never throws.
-- Check the lockdown first: a blocked call raises ADDON_ACTION_BLOCKED, which pcall can't catch.
local function SendChat(...)
    if ChatLocked() then return false, "chat is locked right now" end
    return pcall(RawSendChat, ...)
end

local CHANNELS = { "AUTO", "RAID", "RAID_WARNING", "PARTY", "GUILD", "SAY" }
local CHANNEL_LABEL = {
    AUTO = "Auto (Raid/Party)", RAID = "Raid", RAID_WARNING = "Raid Warning",
    PARTY = "Party", GUILD = "Guild", SAY = "Say",
}

local function ResolveChannel(pref)
    pref = pref or "AUTO"
    if pref == "GUILD" then return IsInGuild() and "GUILD" or nil end
    if pref == "SAY" then return "SAY" end

    local instanceOnly = LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
        and not IsInGroup(LE_PARTY_CATEGORY_HOME)
    if instanceOnly then return "INSTANCE_CHAT" end

    if IsInRaid() then
        if pref == "RAID_WARNING" and InLeadRole() then return "RAID_WARNING" end
        if pref == "PARTY" then return "PARTY" end
        return "RAID"
    elseif IsInGroup() then
        return "PARTY"
    end
    return nil
end

local function Chunk(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        while #line > 255 do
            local cut = 255
            local space = line:sub(1, 255):match(".*() ")
            if space and space > 50 then cut = space - 1 end
            table.insert(out, line:sub(1, cut))
            line = line:sub(cut + 1):gsub("^%s+", "")
        end
        if line ~= "" then table.insert(out, line) end
    end
    return out
end

local function Send(text, pref)
    if not text or text == "" then return end
    local chan = ResolveChannel(pref)
    -- The game blocks automated guild (and outdoor say) messages: they must be sent during the click
    -- or slash command itself, so those lines can't be spaced out with a timer.
    local needsClick = chan == "GUILD" or chan == "SAY"
    for i, line in ipairs(Chunk(text)) do
        local function SendLine()
            if not chan then
                Print("|cffaaaaaa(preview - not in a group)|r " .. line)
                return
            end
            local ok, err = SendChat(line, chan)
            if not ok then
                Print("|cffff5555Couldn't send message|r (chat may be blocked during boss encounters): " .. tostring(err))
            end
        end
        if needsClick or i == 1 then SendLine() else C_Timer.After((i - 1) * 0.3, SendLine) end
    end
end
BRT.Send = Send

------------------------------------------------------------------------
-- Addon messages (only players with Burb Raid Tools answer)
------------------------------------------------------------------------

-- Protocol (prefix "BurbRT"). Every message is  KIND|nonce|version|payload...
--   HQ|nonce|version          healthstone query, sent to the group
--   HR|nonce|version|count    healthstone reply, whispered to the asker
--   TQ|nonce|version          talent query, sent to the group
--   TR|nonce|version|flags    talent reply, whispered to the asker (flags: comma-separated talent keys,
--                             plus role_tank/healer/melee/ranged since 1.1.0)
--   VQ|-|version              version announce, to guild/group at login and on joining a group
--   VR|-|version              version reply, whispered only by players with a newer version
-- The nonce is a random id per probe: replies must echo it, so stale replies are dropped ("-" when unused).
-- Every message's version feeds the outdated-version check (Modules/Version.lua).
-- Compatibility rules (other players may run an older or newer build):
--   - Add payload fields only at the end; never reorder, remove or repurpose one.
--   - Handle a missing field (an older sender) with a default.
--   - For a breaking change, add a new kind and keep answering the old one for a release or two.
--   - Unknown kinds are ignored, so new kinds are safe to add.
local COMM_PREFIX = "BurbRT"

local function GroupChannel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return "INSTANCE_CHAT"
    end
    return IsInRaid() and "RAID" or (IsInGroup() and "PARTY") or nil
end

-- Builds a message with the standard header: CommMsg("HR", nonce, count) -> "HR|nonce|version|count".
local function CommMsg(kind, nonce, ...)
    local parts = { kind, nonce, ns.VERSION }
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    return table.concat(parts, "|")
end

local function SendComm(msg, chan, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, COMM_PREFIX, msg, chan, target)
    return ok and res ~= false
end

function BRT:OnAddonMessage(prefix, msg, _chan, sender)
    if prefix ~= COMM_PREFIX or type(msg) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    local kind, nonce, version, a = strsplit("|", msg)
    if not (kind and nonce and version) then return end
    sender = NormName(sender)
    if sender == NormName(UnitFullName("player")) then return end -- our own group messages echo back
    self:NoteVersion(version) -- VR needs nothing more than this
    if kind == "HQ" then
        self:OnHealthstoneQuery(nonce, sender)
    elseif kind == "HR" then
        self:OnHealthstoneReply(nonce, a, sender)
    elseif kind == "TQ" then
        self:OnTalentQuery(nonce, sender)
    elseif kind == "TR" then
        self:OnTalentReply(nonce, a, sender)
    elseif kind == "VQ" then
        self:OnVersionQuery(version, sender)
    end
end

ns.SendChat = SendChat
ns.CHANNELS = CHANNELS
ns.CHANNEL_LABEL = CHANNEL_LABEL
ns.ResolveChannel = ResolveChannel
ns.Chunk = Chunk
ns.Send = Send
ns.COMM_PREFIX = COMM_PREFIX
ns.GroupChannel = GroupChannel
ns.CommMsg = CommMsg
ns.SendComm = SendComm

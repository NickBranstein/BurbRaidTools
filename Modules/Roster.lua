-- Raid Groups state: who is in the raid, plan mode, moving players and master looter.
local _, ns = ...
local BRT = ns.BRT
local Print, UnitFullName, InLeadRole, ShortName = ns.Print, ns.UnitFullName, ns.InLeadRole, ns.ShortName
local function Render() ns.Render() end


local G = { preview = false, plan = nil, members = {} }

local function IsMe(m)
    if G.preview or not m then return false end
    if m.unit and UnitIsUnit and UnitIsUnit(m.unit, "player") then return true end
    local me = UnitFullName("player")
    return me ~= nil and ShortName(m.name) == ShortName(me)
end

local function EG(m) -- effective group: planned group if planning, else real group
    return (G.plan and G.plan[m.name]) or m.group
end

local function GStatus(text)
    local gwin = ns.gwin
    if gwin then gwin.status:SetText(text or "") end
end

local function CollectMembers()
    local list = {}
    if G.preview then
        for _, p in ipairs(G.previewRoster) do
            table.insert(list, { name = p.name, class = p.class, group = p.group, rank = p.rank or 0, online = true, preview = p, previewRole = p.role,
                isML = (p.name == G.previewML) })
        end
    elseif IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank, subgroup, _, _, class, _, online, _, raidRole, isML = GetRaidRosterInfo(i)
            if name and not (issecretvalue and issecretvalue(name)) then
                table.insert(list, { name = name, class = class, group = subgroup, rank = rank or 0, online = online, index = i, isML = isML, unit = "raid" .. i,
                    mainTank = raidRole == "MAINTANK" })
            end
        end
    else
        local units = { "player" }
        if IsInGroup() then for i = 1, 4 do table.insert(units, "party" .. i) end end
        for _, u in ipairs(units) do
            if UnitExists(u) then
                local _, class = UnitClass(u)
                table.insert(list, { name = UnitFullName(u) or "?", class = class, group = 1,
                    rank = UnitIsGroupLeader(u) and 2 or 0, online = UnitIsConnected(u), unit = u })
            end
        end
    end
    return list
end

local function GroupCount(k)
    local n = 0
    for _, m in ipairs(G.members) do if EG(m) == k then n = n + 1 end end
    return n
end

local function PendingMoves()
    local n = 0
    if G.plan then
        for _, m in ipairs(G.members) do
            if G.plan[m.name] and G.plan[m.name] ~= m.group then n = n + 1 end
        end
    end
    return n
end

local function CanEditLive()
    if G.preview then return true end
    if not IsInRaid() then return false, "You need to be in a raid to move players (try Preview)." end
    if not InLeadRole() then return false, "You need raid lead or assist to move players." end
    if InCombatLockdown() then return false, "Can't move players in combat." end
    return true
end

-- Master looter -------------------------------------------------------
local LOOT_NAMES = {
    [0] = "Free for All", [1] = "Round Robin", [2] = "Master Looter", [3] = "Group Loot",
    [4] = "Need Before Greed", [5] = "Personal Loot",
    freeforall = "Free for All", roundrobin = "Round Robin", master = "Master Looter", group = "Group Loot",
    needbeforegreed = "Need Before Greed", personalloot = "Personal Loot",
}

local function GetLootInfo()
    if G.preview then return "Master Looter", true end
    local method
    if C_PartyInfo and C_PartyInfo.GetLootMethod then method = C_PartyInfo.GetLootMethod()
    elseif GetLootMethod then method = GetLootMethod() end
    local isMaster = (method == "master") or (method == 2)
        or (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter ~= nil and method == Enum.LootMethod.Masterlooter)
    return LOOT_NAMES[method] or tostring(method or "Unknown"), isMaster
end

local function SetMasterLooter(m)
    if not m then return end
    local who = ShortName(m.name)
    if G.preview then
        G.previewML = m.name
        GStatus(who .. " is now master looter (preview).")
        Render()
        return
    end
    if not IsInGroup() then GStatus("You need to be in a group.") return end
    if not UnitIsGroupLeader("player") then GStatus("Only the raid leader can change the master looter.") return end
    local ok, res
    if C_PartyInfo and C_PartyInfo.SetLootMethod and Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter then
        ok, res = pcall(C_PartyInfo.SetLootMethod, Enum.LootMethod.Masterlooter, m.name)
    elseif SetLootMethod then
        ok, res = pcall(SetLootMethod, "master", m.name)
    else
        GStatus("This client can't change the loot method from an addon.")
        return
    end
    if ok and res ~= false then
        GStatus("Master looter set to " .. who .. ".")
    else
        GStatus("Couldn't change the master looter" .. (ok and "." or (": " .. tostring(res))))
    end
end
BRT.SetMasterLooterByName = function(name)
    name = (name or ""):lower()
    if name == "" then Print("Usage: /brt ml <name>") return end
    G.members = CollectMembers()
    for _, m in ipairs(G.members) do
        if m.name:lower() == name or ShortName(m.name):lower() == name then
            SetMasterLooter(m)
            local gwin = ns.gwin
            if gwin and not gwin:IsShown() then Print(gwin.status:GetText()) end
            return
        end
    end
    Print("No one named \"" .. name .. "\" in your group.")
end

-- Moving players ------------------------------------------------------
local function MovePlayer(m, k)
    if not m or EG(m) == k then return end
    if not G.plan then
        local ok, err = CanEditLive()
        if not ok then GStatus(err) return end
    end
    if GroupCount(k) >= 5 then GStatus("Group " .. k .. " is full - drop on a player to swap.") return end
    local who = ShortName(m.name)
    if G.plan then
        G.plan[m.name] = k
        GStatus(who .. " planned for group " .. k)
    elseif G.preview then
        m.preview.group = k
        GStatus(who .. " moved to group " .. k .. " (preview)")
    else
        SetRaidSubgroup(m.index, k)
        GStatus(who .. " moved to group " .. k)
    end
    Render()
end

local function SwapPlayers(a, b)
    if not a or not b or a == b then return end
    local ga, gb = EG(a), EG(b)
    if ga == gb then return end
    local msg = ShortName(a.name) .. " and " .. ShortName(b.name)
    if G.plan then
        G.plan[a.name], G.plan[b.name] = gb, ga
        GStatus("Planned swap: " .. msg)
    else
        local ok, err = CanEditLive()
        if not ok then GStatus(err) return end
        if G.preview then
            a.preview.group, b.preview.group = gb, ga
            GStatus("Swapped " .. msg .. " (preview)")
        elseif SwapRaidSubgroup then
            SwapRaidSubgroup(a.index, b.index)
            GStatus("Swapped " .. msg)
        else
            GStatus("Swapping isn't available - use Plan mode instead.")
            return
        end
    end
    Render()
end

-- Apply a plan one move at a time, waiting for the server between moves.
local function ApplyStep()
    if not G.applying then return end
    if not G.plan then G.applying = false return end
    G.applySteps = G.applySteps + 1
    if G.applySteps > 80 or InCombatLockdown() then
        G.applying = false
        GStatus("Stopped applying moves (combat or too many steps).")
        return
    end
    local members = CollectMembers()
    G.members = members
    local counts = {}
    for k = 1, 8 do counts[k] = 0 end
    for _, m in ipairs(members) do counts[m.group] = (counts[m.group] or 0) + 1 end

    for _, m in ipairs(members) do
        local t = G.plan and G.plan[m.name]
        if t and t ~= m.group then
            if counts[t] < 5 then
                SetRaidSubgroup(m.index, t)
            else
                local partner
                for _, o in ipairs(members) do
                    if o.group == t and (G.plan[o.name] or o.group) ~= t then partner = o break end
                end
                if not partner then
                    G.plan[m.name] = nil -- impossible move; drop it
                elseif SwapRaidSubgroup then
                    SwapRaidSubgroup(m.index, partner.index)
                else
                    for k = 1, 8 do
                        if counts[k] < 5 then SetRaidSubgroup(partner.index, k) break end
                    end
                end
            end
            C_Timer.After(0.35, ApplyStep)
            return
        end
    end
    G.applying = false
    G.plan = {}
    GStatus("All planned moves applied.")
    Render()
end

local function ApplyPlan()
    if not G.plan then return end
    local n = PendingMoves()
    if n == 0 then GStatus("No planned moves to apply.") return end
    if G.preview then
        for _, m in ipairs(G.members) do
            if G.plan[m.name] then m.preview.group = G.plan[m.name] end
        end
        G.plan = {}
        GStatus(("Applied %d move%s (preview)"):format(n, n == 1 and "" or "s"))
        Render()
        return
    end
    local ok, err = CanEditLive()
    if not ok then GStatus(err) return end
    G.applying = true
    G.applySteps = 0
    GStatus("Applying moves...")
    ApplyStep()
end

ns.G = G
ns.IsMe = IsMe
ns.EG = EG
ns.GStatus = GStatus
ns.CollectMembers = CollectMembers
ns.GroupCount = GroupCount
ns.PendingMoves = PendingMoves
ns.CanEditLive = CanEditLive
ns.GetLootInfo = GetLootInfo
ns.SetMasterLooter = SetMasterLooter
ns.MovePlayer = MovePlayer
ns.SwapPlayers = SwapPlayers
ns.ApplyPlan = ApplyPlan

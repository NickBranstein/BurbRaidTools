local _, ns = ...
local BRT = ns.BRT
local Print, ShortName = ns.Print, ns.ShortName
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Auto-invite (whisper a keyword) and auto-promote (names list)
------------------------------------------------------------------------
local function Keywords()
    local set = {}
    for word in (DB.autoInvite.keywords or ""):gmatch("[^,]+") do
        word = word:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if word ~= "" then set[word] = true end
    end
    return set
end

local function IsGuildmate(name)
    if not IsInGuild() then return false end
    if C_GuildInfo and C_GuildInfo.MemberExistsByName then
        if C_GuildInfo.MemberExistsByName(name) then return true end
        local short = Ambiguate and Ambiguate(name, "short")
        if short and short ~= name and C_GuildInfo.MemberExistsByName(short) then return true end
        return false
    end
    if IsGuildMember then return IsGuildMember(name) and true or false end
    return false
end

local invitedAt = {}
function BRT:OnWhisper(msg, sender)
    local ai = DB.autoInvite
    if not ai.enabled or type(msg) ~= "string" or type(sender) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    local text = msg:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if not Keywords()[text] then return end
    if ai.guildOnly and not IsGuildmate(sender) then return end
    if UnitInRaid(sender) or UnitInParty(sender) then return end
    if invitedAt[sender] and GetTime() - invitedAt[sender] < 10 then return end -- ignore repeat whispers
    if IsInGroup() and not (UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))) then
        Print(ShortName(sender) .. " asked for an invite, but you're not leader or assist.")
        return
    end
    local count = GetNumGroupMembers()
    if IsInRaid() and count >= 40 then
        Print("Raid is full - couldn't invite " .. ShortName(sender) .. ".")
        return
    end
    if not IsInRaid() and count >= 5 then
        if ai.convertToRaid and UnitIsGroupLeader("player") then
            if C_PartyInfo and C_PartyInfo.ConvertToRaid then C_PartyInfo.ConvertToRaid() elseif ConvertToRaid then ConvertToRaid() end
        else
            Print("Party is full - couldn't invite " .. ShortName(sender) .. ".")
            return
        end
    end
    invitedAt[sender] = GetTime()
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if invite then
        pcall(invite, sender)
        Print("Auto-invited " .. ShortName(sender) .. ".")
    end
end

local function PromoteList()
    local set = {}
    for line in ((DB.autoPromote.names or "") .. "\n"):gmatch("([^\n,]*)[\n,]") do
        line = line:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if line ~= "" then set[line] = true end
    end
    return set
end

local promotePending
function BRT:AutoPromote()
    if promotePending then return end
    promotePending = true
    C_Timer.After(1, function() -- let roster changes settle first
        promotePending = false
        if not DB.autoPromote.enabled or not IsInRaid() or not UnitIsGroupLeader("player") then return end
        local list = PromoteList()
        if not next(list) then return end
        -- Forever names are "First Last". Match the full name; a bare first name in the list
        -- also matches, but only if exactly one raider has that first name.
        local roster, firstCount = {}, {}
        for i = 1, GetNumGroupMembers() do
            local name, rank = GetRaidRosterInfo(i)
            if name and not (issecretvalue and issecretvalue(name)) then
                local full = ShortName(name):lower()
                local first = full:match("^(%S+)%s") or full
                firstCount[first] = (firstCount[first] or 0) + 1
                table.insert(roster, { i = i, rank = rank, full = full, raw = name:lower(), first = first })
            end
        end
        for _, r in ipairs(roster) do
            if r.rank == 0 then
                local hit = list[r.full] or list[r.raw] or (list[r.first] and firstCount[r.first] == 1)
                if hit and PromoteToAssistant then pcall(PromoteToAssistant, "raid" .. r.i) end
            end
        end
    end)
end

ns.IsGuildmate = IsGuildmate
ns.Keywords = Keywords
ns.PromoteList = PromoteList

-- Totem assignments: auto-suggest, warnings, posting and whispering.
local _, ns = ...
local Print, Send, SendChat, ShortName = ns.Print, ns.Send, ns.SendChat, ns.ShortName
local G, GStatus = ns.G, ns.GStatus
local Shamans, HasTalent, TotemStore = ns.Shamans, ns.HasTalent, ns.TotemStore
local ELEMENTS, TOTEMS, TOTEM_BY_KEY, NONE_TOTEM = ns.ELEMENTS, ns.TOTEMS, ns.TOTEM_BY_KEY, ns.NONE_TOTEM
local function Render() ns.Render() end


-- Talent-aware plan: raid-wide totems go to shamans without healing/guardian talents first.
local function AutoSuggestTotems()
    local sh = Shamans()
    if #sh == 0 then GStatus("No shamans in the raid.") return end
    local plan = {}
    for _, m in ipairs(sh) do plan[m.name] = { Earth = "none", Fire = "none", Water = "none", Air = "none" } end

    local function score(m) -- lower = better pick for raid-wide duty
        local sc = 0
        if HasTalent(m, "resto") then sc = sc + 2 end
        if HasTalent(m, "guard") then sc = sc + 1 end
        if HasTalent(m, "tide") then sc = sc + 1 end
        return sc
    end
    local load = {}
    local function pick(el)
        local best
        for _, m in ipairs(sh) do
            if plan[m.name][el] == "none" then
                local sc = score(m) * 10 + (load[m.name] or 0)
                if not best or sc < best.sc then best = { m = m, sc = sc } end
            end
        end
        return best and best.m
    end
    -- Windfury and Flametongue don't stack in Forever, so only Windfury is handed out.
    for _, key in ipairs({ "windfury", "soe", "goa" }) do
        local t = TOTEM_BY_KEY[key]
        local m = pick(t.element)
        if m then
            plan[m.name][t.element] = key
            load[m.name] = (load[m.name] or 0) + 1
        end
    end
    for _, m in ipairs(sh) do
        local a = plan[m.name]
        if a.Water == "none" then a.Water = HasTalent(m, "resto") and "healingstream" or "manaspring" end
        if a.Earth == "none" then a.Earth = "stoneskin" end
        if a.Fire == "none" then a.Fire = "searing" end
        if a.Air == "none" then a.Air = HasTalent(m, "guard") and "windwall" or "grounding" end
    end
    -- If the raid is short on Mana Spring (resto shamans took Healing Stream), give one back.
    local springs = 0
    for _, m in ipairs(sh) do if plan[m.name].Water == "manaspring" then springs = springs + 1 end end
    if springs == 0 then plan[sh[1].name].Water = "manaspring" end

    local store = TotemStore()
    for name, a in pairs(plan) do store[name] = a end
    GStatus("Auto-suggest filled in totems for " .. #sh .. " shaman" .. (#sh == 1 and "" or "s") .. ".")
    Render()
end

local function TotemWarnings(sh)
    local store = TotemStore()
    local used, w = {}, {}
    for _, m in ipairs(sh) do
        local a = store[m.name]
        if a then
            for _, el in ipairs(ELEMENTS) do
                local t = TOTEM_BY_KEY[a[el] or "none"]
                if t and t.raid then used[t.key] = used[t.key] or {} table.insert(used[t.key], ShortName(m.name)) end
            end
        end
    end
    for _, el in ipairs(ELEMENTS) do
        for _, t in ipairs(TOTEMS[el]) do
            local who = used[t.key]
            if who and #who > 1 then
                table.insert(w, ("|cffffb347! %s is on %s - it's raid-wide, one is enough.|r"):format(t.short, table.concat(who, " and ")))
            end
        end
    end
    if used.windfury and used.flametongue then
        table.insert(w, "|cffffb347! Windfury and Flametongue don't stack - pick one of them.|r")
    end
    local missing = {}
    if not used.windfury and not used.flametongue then table.insert(missing, "Windfury or Flametongue") end
    for _, key in ipairs({ "goa", "soe" }) do
        if not used[key] then table.insert(missing, TOTEM_BY_KEY[key].short) end
    end
    if #missing > 0 and #sh > 0 then table.insert(w, "|cffffb347! Not assigned: " .. table.concat(missing, ", ") .. "|r") end
    for _, m in ipairs(sh) do
        local a = store[m.name]
        if a and a.Water == "manatide" then
            table.insert(w, ("|cffaaaaaa- %s's Water slot is Mana Tide, a short cooldown - their group has no steady water totem.|r"):format(ShortName(m.name)))
        end
        if a and a.Water == "manatide" and not HasTalent(m, "tide") then
            table.insert(w, ("|cffffb347! %s isn't marked as having Mana Tide.|r"):format(ShortName(m.name)))
        end
    end
    if #w == 0 and #sh > 0 then return "|cff7fd88aAll key raid-wide totems covered, no duplicates.|r" end
    return table.concat(w, "\n")
end

local function TotemLine(m)
    local a = TotemStore()[m.name]
    if not a then return nil end
    local parts = {}
    for _, el in ipairs(ELEMENTS) do table.insert(parts, (TOTEM_BY_KEY[a[el] or "none"] or NONE_TOTEM).short) end
    return ("%s (G%d): %s"):format(ShortName(m.name), m.group, table.concat(parts, " / "))
end

local function PostTotems()
    local sh = Shamans()
    local lines = {}
    for _, m in ipairs(sh) do local l = TotemLine(m) if l then table.insert(lines, l) end end
    if #lines == 0 then GStatus("No totem assignments to post - try Auto-suggest.") return end
    if G.preview then GStatus(("Would post %d lines to raid chat (preview)."):format(#lines + 1)) return end
    Send("TOTEMS (Earth / Fire / Water / Air)\n" .. table.concat(lines, "\n"), "RAID")
    GStatus("Posted totem assignments to raid chat.")
end

local function WhisperTotems()
    local sh = Shamans()
    local n = 0
    for _, m in ipairs(sh) do
        local l = TotemLine(m)
        if l then
            n = n + 1
            if not G.preview then
                local target, msg = m.name, "Your totems (Earth / Fire / Water / Air): " .. l:gsub("^.-: ", "")
                C_Timer.After((n - 1) * 0.5, function()
                    local ok = pcall(SendChat, msg, "WHISPER", nil, target)
                    if not ok then Print("Couldn't whisper " .. ShortName(target) .. ".") end
                end)
            end
        end
    end
    GStatus(n == 0 and "No totem assignments to whisper." or
        ("Whispered %d shaman%s their own totems%s."):format(n, n == 1 and "" or "s", G.preview and " (preview)" or ""))
end

local function SetTotem(m, el, key)
    local store = TotemStore()
    store[m.name] = store[m.name] or { Earth = "none", Fire = "none", Water = "none", Air = "none" }
    store[m.name][el] = key
    Render()
end

ns.AutoSuggestTotems = AutoSuggestTotems
ns.TotemWarnings = TotemWarnings
ns.PostTotems = PostTotems
ns.WhisperTotems = WhisperTotems
ns.SetTotem = SetTotem

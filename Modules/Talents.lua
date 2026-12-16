-- Talent detection: your own talents, reports from other addon users, and inspecting the rest.
local _, ns = ...
local BRT = ns.BRT
local Print, UnitFullName, NormName = ns.Print, ns.UnitFullName, ns.NormName
local GroupChannel, SendComm, CommMsg = ns.GroupChannel, ns.SendComm, ns.CommMsg
local G, GStatus, IsMe = ns.G, ns.GStatus, ns.IsMe
local ELEMENTS, TOTEM_TALENTS, BUFF_TALENTS = ns.ELEMENTS, ns.TOTEM_TALENTS, ns.BUFF_TALENTS
local DB
ns.OnLoad(function(db) DB = db end)
local function Render() ns.Render() end


local function TotemStore()
    if G.preview then G.pvTotems = G.pvTotems or {} return G.pvTotems end
    return DB.totems
end

-- Preview: entries = "reported by addon"; missing names = no addon (unknown).
local function TalentStore()
    if G.preview then
        G.pvTalents = G.pvTalents or {
            Rainsong = { resto = true, tide = true }, Stormhorn = { guard = true }, Tidecaller = {},
            Mossbeard = { lotp = true }, Briarleaf = { moonkin = true }, Fernwhisper = {},
            Arrowind = { trueshot = true }, Talonfire = {},
            Lightbeard = { kings = true, conc = true }, Sunmantle = {},
            Umbra = { ve = true }, Halcyon = {}, Solace = {},
        }
        return G.pvTalents
    end
    return DB.shamanTalents -- manual marks for players without the addon
end

-- true if this shaman's plan includes the totem (or they have no plan yet)
local function ShamanCovers(m, totemKey)
    local a = TotemStore()[m.name]
    if not a then return true end
    for _, el in ipairs(ELEMENTS) do if a[el] == totemKey then return true end end
    return false
end

local HasTalent -- forward

local function ProviderState(m, buff)
    if m.class ~= buff.class then return nil end
    if buff.totem and not ShamanCovers(m, buff.totem) then return nil end
    if not buff.talent then return "yes" end
    local has, known = HasTalent(m, buff.talent)
    if has then return "yes" end
    if known then return nil end
    return "maybe"
end

-- "yes", "maybe" (talent unknown) or nil
local function BuffCovered(buff, list)
    local best
    for _, m in ipairs(list) do
        local st = ProviderState(m, buff)
        if st == "yes" then return "yes" end
        if st == "maybe" then best = "maybe" end
    end
    return best
end

local function Shamans()
    local out = {}
    for _, m in ipairs(G.members) do if m.class == "SHAMAN" then table.insert(out, m) end end
    table.sort(out, function(a, b) if a.group ~= b.group then return a.group < b.group end return a.name < b.name end)
    return out
end

local myTalentCache, myTalentTime
local MatchTalents
local function Knows(spell)
    if not spell then return false end
    return (IsPlayerSpell and IsPlayerSpell(spell)) or (IsSpellKnown and IsSpellKnown(spell)) or false
end

local function KnowsAny(tl)
    if Knows(tl.spell) then return true end
    for _, id in ipairs(tl.spells or {}) do if Knows(id) then return true end end
    return false
end

-- Every talent the client lists: { name, rank, maxRank }
-- Forever keeps talents in the trait system (same as Blizzard's talent window):
--   yourself  -> your active talent config
--   inspected -> Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID (-1), valid after INSPECT_READY
local INSPECT_CONFIG_ID = (Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID) or -1

local function MyConfigID()
    local id = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    if not id and C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local group = (C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup())
            or (GetActiveSpecGroup and GetActiveSpecGroup()) or 1
        id = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)
    end
    return id
end

local function SpellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- Returns { name, rank, max, spellID } for every talent node in a trait config.
local function TraitScan(configID)
    local out = {}
    if not (configID and C_Traits and C_Traits.GetConfigInfo) then return out end
    local okC, info = pcall(C_Traits.GetConfigInfo, configID)
    if not okC or not info or not info.treeIDs then return out end
    for _, treeID in ipairs(info.treeIDs) do
        local okT, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(okT and nodes or {}) do
            local okN, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
            if okN and node and node.ID and node.ID ~= 0 then
                local rank = node.activeRank or node.currentRank or node.ranksPurchased or 0
                local entryID = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
                local okE, entry = pcall(C_Traits.GetEntryInfo, configID, entryID or 0)
                local def = okE and entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
                local spellID = def and (def.spellID or def.overriddenSpellID)
                local name = (def and def.overrideName ~= "" and def.overrideName) or SpellName(spellID)
                if name then
                    table.insert(out, { name = name, rank = tonumber(rank) or 0, max = tonumber(node.maxRanks) or 0, spellID = spellID })
                end
            end
        end
    end
    return out
end

-- Older talent API, used only if the trait system gives nothing (non-Forever clients).
local function ClassicScan(isInspect)
    local out = {}
    if not (GetNumTalentTabs and GetTalentInfo and GetNumTalents) then return out end
    local okTabs, tabs = pcall(GetNumTalentTabs, isInspect)
    for tab = 1, (okTabs and tabs or 0) do
        local okN, n = pcall(GetNumTalents, tab, isInspect)
        for i = 1, (okN and n or 0) do
            local ok, name, _, _, _, rank, maxRank = pcall(GetTalentInfo, tab, i, isInspect)
            if ok and type(name) == "string" then table.insert(out, { name = name, rank = tonumber(rank) or 0, max = tonumber(maxRank) or 0 }) end
        end
    end
    return out
end

-- isInspect = read the current inspect target instead of yourself (after INSPECT_READY).
local function ScanTalents(isInspect)
    local list = TraitScan(isInspect and INSPECT_CONFIG_ID or MyConfigID())
    if #list == 0 then list = ClassicScan(isInspect) end
    return list
end

-- Turns a talent list into our flag table (resto, guard, moonkin, ...). With a class, also flags the role.
MatchTalents = function(list, t, class)
    t = t or {}
    local role = class and ns.RoleFromTalents(list, class)
    if role then t[ns.RoleFlag(role)] = true end
    for _, tal in ipairs(list) do
        if tal.rank > 0 then
            local lname = tal.name:lower()
            for _, tl in ipairs(TOTEM_TALENTS) do
                if lname:find(tl.match, 1, true) then t[tl.key] = true end
            end
            for _, tl in ipairs(BUFF_TALENTS) do
                if lname == tl.name:lower() then t[tl.key] = true end
            end
        end
    end
    return t
end

local function MyTalents()
    if myTalentCache and GetTime() - myTalentTime < 5 then return myTalentCache end
    local t = {}
    for _, tl in ipairs(BUFF_TALENTS) do if KnowsAny(tl) then t[tl.key] = true end end
    for _, tl in ipairs(TOTEM_TALENTS) do if KnowsAny(tl) then t[tl.key] = true end end
    local _, class = UnitClass("player")
    MatchTalents(ScanTalents(), t, class)
    myTalentCache, myTalentTime = t, GetTime()
    return t
end

local function EncodeTalents(t)
    local parts = {}
    for key in pairs(t) do table.insert(parts, key) end
    table.sort(parts)
    return table.concat(parts, ",")
end

local TAL = {}
-- One quiet message; every Burb Raid Tools user whispers back their talent flags once.
function BRT:ProbeTalents(force)
    local now = GetTime()
    local wait = force and 5 or 60
    if TAL.last and now - TAL.last < wait then return end
    TAL.last = now
    if G.preview then return end
    local chan = GroupChannel()
    if not chan then return end
    TAL.nonce = tostring(math.random(100000, 999999))
    SendComm(CommMsg("TQ", TAL.nonce), chan)
end

BRT.ProbeTotemTalents = BRT.ProbeTalents

-- /brt talents: show what the addon detects on your own character.
function BRT:PrintMyTalents()
    myTalentCache = nil
    local t = MyTalents()
    local names = {}
    for _, tl in ipairs(TOTEM_TALENTS) do if t[tl.key] then table.insert(names, tl.name) end end
    for _, tl in ipairs(BUFF_TALENTS) do if t[tl.key] then table.insert(names, tl.name) end end
    Print(#names > 0 and ("Detected talents: " .. table.concat(names, ", ")) or "No tracked totem or buff talents detected.")
    local role = ns.RoleFromFlags(t)
    if role then Print("Role from talents: " .. ns.ROLE_BY_KEY[role].name) end
    local scan, shown = ScanTalents(), {}
    for _, tal in ipairs(scan) do
        local l = tal.name:lower()
        if l:find("totem", 1, true) or l:find("flame", 1, true) then
            table.insert(shown, ("%s %d/%d"):format(tal.name, tal.rank, tal.max))
        end
    end
    if #scan == 0 then
        Print("The game didn't return a talent list to the addon.")
    elseif #shown > 0 then
        Print("Totem talents the game reports: " .. table.concat(shown, ", "))
    end
end

function BRT:OnTalentQuery(nonce, sender)
    local now = GetTime()
    if TAL.replied == nonce or (TAL.lastAsk and TAL.lastAsk[sender] and now - TAL.lastAsk[sender] < 10) then return end
    TAL.replied = nonce
    TAL.lastAsk = TAL.lastAsk or {}
    TAL.lastAsk[sender] = now
    SendComm(CommMsg("TR", nonce, EncodeTalents(MyTalents())), "WHISPER", sender)
end

function BRT:OnTalentReply(nonce, flags, sender)
    if nonce ~= TAL.nonce then return end
    local t = {}
    for key in (flags or ""):gmatch("[^,]+") do t[key] = true end
    DB.reportedTalents[sender] = t
    Render()
end

-- Returns has, known. known = we have real data (you, an addon report, or preview).
local INSPECT_MAX_AGE = 6 * 3600 -- seconds an inspect result stays trusted

local function InspectedFor(m)
    local e = DB.inspectedTalents[NormName(m.name)]
    if e and time() - (e.at or 0) < INSPECT_MAX_AGE then return e end
end

-- Second return: where it came from ("you", "addon", "inspect", "preview")
local function TalentReport(m)
    if IsMe(m) then return MyTalents(), "you" end
    if G.preview then return TalentStore()[m.name], "preview" end
    local r = DB.reportedTalents[NormName(m.name)]
    if r then return r, "addon" end
    local e = InspectedFor(m)
    if e then return e, "inspect" end
end

-- The role a player's talents point to, or nil if unknown. Reports from before 1.1.0 carry no role,
-- so fall through to an inspect result.
local function TalentRole(m)
    if G.preview then return m.previewRole end
    if IsMe(m) then return ns.RoleFromFlags(MyTalents()) end
    return ns.RoleFromFlags(DB.reportedTalents[NormName(m.name)]) or ns.RoleFromFlags(InspectedFor(m))
end

HasTalent = function(m, key)
    local t = TalentReport(m)
    if t then return t[key] and true or false, true end
    local manual = TalentStore()[m.name]
    if manual and manual[key] then return true, false end
    return false, false
end

-- Inspect fallback -------------------------------------------------------
-- For players without Burb Raid Tools: inspect them (one at a time, nearby, out of combat)
-- and read their talents. Only classes whose talents change a buff, totem or role are inspected.
local INSPECT_CLASSES = { DRUID = true, HUNTER = true, PALADIN = true, PRIEST = true, SHAMAN = true, WARRIOR = true }
-- The server throttles inspect requests, so this is a paced queue:
--  * one request at a time, then wait for INSPECT_READY (or a timeout)
--  * start ~2s apart; every unanswered request slows the queue down, answers speed it back up
--  * unanswered players go to the back of the queue and are retried (up to 3 tries)
local INSPECT_BASE_DELAY, INSPECT_MAX_DELAY, INSPECT_TIMEOUT, INSPECT_TRIES = 2.0, 8.0, 5.0, 3
local INS = { queue = {}, done = 0, far = 0, failed = 0, total = 0, delay = INSPECT_BASE_DELAY }

local InspectStep
local function ScheduleInspect(delay)
    if INS.scheduled then return end
    INS.scheduled = true
    C_Timer.After(delay or INS.delay, function()
        INS.scheduled = false
        InspectStep()
    end)
end

local function InspectProgress()
    local handled = INS.done + INS.far + INS.failed
    GStatus(("Inspecting players without the addon... %d/%d"):format(handled, INS.total))
end

local function FinishInspects()
    INS.running = false
    if INS.total == 0 then return end
    local parts = { ("Inspected %d of %d player%s without the addon"):format(INS.done, INS.total, INS.total == 1 and "" or "s") }
    if INS.far > 0 then table.insert(parts, INS.far .. " couldn't be inspected") end
    if INS.failed > 0 then table.insert(parts, INS.failed .. " didn't answer") end
    GStatus(table.concat(parts, " - ") .. ((INS.far + INS.failed > 0) and ". Refresh again later to retry." or "."))
end

InspectStep = function()
    if not INS.running then return end
    local now = GetTime()
    -- waiting on an answer
    if INS.busy then
        if now - INS.busy.at < INSPECT_TIMEOUT then ScheduleInspect(0.5) return end
        -- no answer: most likely throttled. Slow down and retry this player later.
        local job = INS.busy.job
        INS.busy = nil
        if ClearInspectPlayer then ClearInspectPlayer() end
        INS.delay = math.min(INSPECT_MAX_DELAY, INS.delay + 1.5)
        job.tries = (job.tries or 0) + 1
        if job.tries < INSPECT_TRIES then table.insert(INS.queue, job) else INS.failed = INS.failed + 1 end
        InspectProgress()
        INS.nextAt = now + INS.delay
        ScheduleInspect(INS.delay)
        return
    end
    -- keep the gap between requests
    if INS.nextAt and now < INS.nextAt then ScheduleInspect(INS.nextAt - now) return end
    -- pause (keep the queue) while fighting, while the inspect window is open, or with our window closed
    if InCombatLockdown() or (InspectFrame and InspectFrame:IsShown()) or not (ns.gwin and ns.gwin:IsShown()) then
        ScheduleInspect(2)
        return
    end
    local job = table.remove(INS.queue, 1)
    if not job then FinishInspects() return end
    local u = job.unit
    if not (u and UnitExists(u) and UnitFullName(u) == job.name and UnitIsConnected(u)) then
        INS.failed = INS.failed + 1
        ScheduleInspect(0.1)
        return
    end
    if CanInspect and not CanInspect(u) then
        INS.far = INS.far + 1
        InspectProgress()
        ScheduleInspect(0.1) -- no request was sent, so no need to wait
        return
    end
    INS.busy = { job = job, guid = UnitGUID(u), at = now }
    INS.nextAt = now + INS.delay
    NotifyInspect(u)
    InspectProgress()
    ScheduleInspect(0.5)
end

-- No addon report, or one from before 1.1.0 that doesn't say the role.
local function NeedsInspect(m)
    local r = DB.reportedTalents[NormName(m.name)]
    return not r or (not ns.FIXED_ROLE[m.class] and not ns.RoleFromFlags(r))
end

function BRT:QueueInspects()
    if G.preview or not IsInGroup() or not NotifyInspect then return end
    if INS.running then return end -- already working through the raid
    wipe(INS.queue)
    INS.done, INS.far, INS.failed = 0, 0, 0
    for _, m in ipairs(G.members) do
        if INSPECT_CLASSES[m.class] and m.unit and m.online and not IsMe(m)
            and not InspectedFor(m) and NeedsInspect(m) then
            table.insert(INS.queue, { name = m.name, unit = m.unit, class = m.class })
        end
    end
    INS.total = #INS.queue
    if INS.total > 0 then
        INS.running = true
        INS.nextAt = nil
        InspectProgress()
        ScheduleInspect(0.1)
    end
end

function BRT:OnInspectReady(guid)
    local b = INS.busy
    if not b or guid ~= b.guid then return end -- someone else's inspect (another addon or the default UI)
    INS.busy = nil
    -- trait data can land a moment after the event; read it on the next tick
    C_Timer.After(0.1, function() BRT:ReadInspected(b) end)
end

function BRT:ReadInspected(b)
    local list = ScanTalents(true)
    local spent = 0
    for _, tal in ipairs(list) do spent = spent + tal.rank end
    if ClearInspectPlayer then ClearInspectPlayer() end
    INS.delay = math.max(INSPECT_BASE_DELAY, INS.delay - 0.5) -- answered: speed back up
    if spent == 0 then
        INS.failed = INS.failed + 1 -- no usable data; don't record a false "doesn't have it"
    else
        local t = MatchTalents(list, nil, b.job.class)
        t.at = time()
        DB.inspectedTalents[NormName(b.job.name)] = t
        INS.done = INS.done + 1
        Render()
    end
    InspectProgress()
    -- the next request waits for INS.nextAt; the check already scheduled while busy picks it up
    INS.nextAt = math.max(INS.nextAt or 0, GetTime() + INS.delay)
    ScheduleInspect(0.5)
end

ns.TotemStore = TotemStore
ns.TalentStore = TalentStore
ns.HasTalent = HasTalent
ns.TalentReport = TalentReport
ns.TalentRole = TalentRole
ns.BuffCovered = BuffCovered
ns.Shamans = Shamans
ns.MatchTalents = MatchTalents
function ns.InvalidateMyTalents() myTalentCache = nil end

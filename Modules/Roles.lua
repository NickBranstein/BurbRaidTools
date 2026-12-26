-- Raid roles: works out who is a tank, healer, melee or ranged, and counts them.
local _, ns = ...
local NormName = ns.NormName
local G = ns.G
local ROLES, FIXED_ROLE, GUESS_DPS, ROLE_TALENTS = ns.ROLES, ns.FIXED_ROLE, ns.GUESS_DPS, ns.ROLE_TALENTS
local DB
ns.OnLoad(function(db) DB = db end)

local ROLE_BY_KEY = {}
for _, r in ipairs(ROLES) do ROLE_BY_KEY[r.key] = r end

-- class -> lower-case talent name -> role
local talentRole = {}
for class, roles in pairs(ROLE_TALENTS) do
    talentRole[class] = {}
    for role, names in pairs(roles) do
        for _, name in ipairs(names) do talentRole[class][name:lower()] = role end
    end
end

-- The role most of these talent points went into, or nil if none of them are known.
local function RoleFromTalents(list, class)
    local known = talentRole[class]
    if not known then return nil end
    local points = {}
    for _, tal in ipairs(list) do
        local role = known[tal.name:lower()]
        if role then points[role] = (points[role] or 0) + tal.rank end
    end
    local best, most = nil, 0
    for _, r in ipairs(ROLES) do
        if (points[r.key] or 0) > most then best, most = r.key, points[r.key] end
    end
    return best
end

-- Roles travel with the talent flags ("role_tank", ...), so talent reports carry them
-- and older versions just see a flag they don't use.
local function RoleFlag(role) return "role_" .. role end
local function RoleFromFlags(flags)
    if not flags then return nil end
    for _, r in ipairs(ROLES) do if flags[RoleFlag(r.key)] then return r.key end end
end

local function Overrides()
    if G.preview then G.pvRoles = G.pvRoles or {} return G.pvRoles end
    return DB.roleOverrides
end

-- Your own pick for this player, or nil (automatic).
local function RoleOverride(m) return Overrides()[NormName(m.name)] end

local function SetRoleOverride(m, role)
    Overrides()[NormName(m.name)] = role
    ns.Render()
end

-- "TANK", "HEALER", "DAMAGER" or nil
local function GameRole(m)
    if m.mainTank then return "TANK" end
    if not (m.unit and UnitGroupRolesAssigned) then return nil end
    local role = UnitGroupRolesAssigned(m.unit)
    if issecretvalue and issecretvalue(role) then return nil end
    if role == "TANK" or role == "HEALER" or role == "DAMAGER" then return role end
end

-- Returns role, source. source: "manual", "game", "talents", "class", or "guess" (talents unknown).
-- nil only if the class is unknown too.
local function RoleOf(m)
    local manual = RoleOverride(m)
    if manual then return manual, "manual" end
    local game = GameRole(m)
    if game == "TANK" then return "tank", "game" end
    if game == "HEALER" then return "healer", "game" end
    if FIXED_ROLE[m.class] then return FIXED_ROLE[m.class], "class" end
    local role = ns.TalentRole(m)
    if game == "DAMAGER" and role ~= "melee" and role ~= "ranged" then return GUESS_DPS[m.class], "guess" end
    if role then return role, "talents" end
    return GUESS_DPS[m.class], "guess"
end

-- { total = 38, tank = 3, healer = 6, melee = 13, ranged = 16 }
local function CountRoles(list)
    local out = { total = #list }
    for _, r in ipairs(ROLES) do out[r.key] = 0 end
    for _, m in ipairs(list) do
        local role = RoleOf(m)
        if role then out[role] = out[role] + 1 end
    end
    return out
end

-- { { class = "WARRIOR", count = 5 }, ... }: every class in CLASSES order (0 if missing),
-- then any other class in the raid.
local function CountClasses(list)
    local counts, out = {}, {}
    for _, m in ipairs(list) do
        if m.class then counts[m.class] = (counts[m.class] or 0) + 1 end
    end
    for _, class in ipairs(ns.CLASSES) do
        table.insert(out, { class = class, count = counts[class] or 0 })
        counts[class] = nil
    end
    local extra = {}
    for class in pairs(counts) do table.insert(extra, class) end
    table.sort(extra)
    for _, class in ipairs(extra) do table.insert(out, { class = class, count = counts[class] }) end
    return out
end

ns.CountClasses = CountClasses
ns.ROLE_BY_KEY = ROLE_BY_KEY
ns.RoleFromTalents = RoleFromTalents
ns.RoleFlag = RoleFlag
ns.RoleFromFlags = RoleFromFlags
ns.RoleOverride = RoleOverride
ns.SetRoleOverride = SetRoleOverride
ns.RoleOf = RoleOf
ns.CountRoles = CountRoles

-- Burb Raid Tools for WoW: Forever
-- Core: addon namespace, saved-variable defaults and shared helpers.
-- Every file gets the same private table `ns` (the second value of `...`) and shares code through it.

local ADDON, ns = ...

local BRT = CreateFrame("Frame")
_G.BurbRaidTools = BRT
ns.BRT = BRT
ns.ADDON = ADDON
ns.Pages = {} -- main window tab builders, filled in by UI/Pages/*.lua

local function GetMeta(field)
    if C_AddOns and C_AddOns.GetAddOnMetadata then return C_AddOns.GetAddOnMetadata(ADDON, field) end
    if GetAddOnMetadata then return GetAddOnMetadata(ADDON, field) end
end
-- The version is the git tag: the TOC's "## Version" holds the packager's version token, which the
-- BigWigs packager replaces in release builds. Running straight from the repo it is still the raw
-- token, so show "dev". Never write the token itself in a .lua file: the packager would replace it
-- there too, and a comparison against it would match the real version.
local version = GetMeta("Version")
if not version or version == "" or version:find("^@") then version = "dev" end
ns.VERSION = version
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

------------------------------------------------------------------------
-- Defaults
------------------------------------------------------------------------
local DEFAULT_MESSAGES = {
    { name = "Loot Rules", channel = "AUTO", onBar = true,
      text = "LOOT RULES: /roll (1-100) for MAIN SPEC, /roll 99 for OFF SPEC.\nMain spec beats off spec. First roll counts - no rerolls." },
    { name = "Discord", channel = "AUTO", onBar = true,
      text = "Join our Discord: discord.gg/your-invite-here\nVoice is required for raids - listen-only is fine." },
}

local DEFAULTS = {
    pullSec = 10,
    breakMin = 10,
    rollSec = 20,
    bossModBreak = true,
    lastSelected = 1,
    theme = "modern",
    accent = "class",
    minimap = { hide = false, angle = 215 },
    groupsDisplay = "icons",
    hsShow = true,
    totemsShow = false,
    totems = {},
    shamanTalents = {},
    reportedTalents = {},
    inspectedTalents = {},
    roleOverrides = {}, -- player name -> role picked by hand in Raid Groups
    raidNotes = {}, -- instance ID (or "general") -> text
    selectedNote = "general",
    notesShown = false,
    masterLootButtons = false, -- Roll / Give in the loot window as master looter (hides Blizzard's master loot menu)
    hsOnReadyCheck = true,
    honk = false,
    bar = {
        shown = true, markersSeparate = false, leadOnly = true, raidOnly = false, hideCombat = false, locked = false, vertical = false, scale = 1,
        point = "CENTER", x = 0, y = -200,
        show = { readycheck = true, pull = true, breaktimer = true, roll = true, groups = true, stones = false, markers = true },
    },
    breakBar = { point = "TOP", x = 0, y = -160 },
    markerBar = { point = "CENTER", x = 0, y = -150, cols = 9 }, -- cols: 9 = one row, 1 = one column
    windows = {},
    autoInvite = { enabled = false, keywords = "inv, invite", guildOnly = true, convertToRaid = true },
    autoPromote = { enabled = false, names = "" },
}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = DeepCopy(v) end
    return r
end

------------------------------------------------------------------------
-- Saved variables
------------------------------------------------------------------------
-- Files keep their own `local DB` and receive the table here once ADDON_LOADED fires.
local loadCallbacks = {}

function ns.OnLoad(fn)
    table.insert(loadCallbacks, fn)
end

-- Settings layout version, saved as db.schema. New settings only need a DEFAULTS entry
-- (CopyDefaults fills them in). When a setting is renamed, moved or changes meaning, bump
-- SCHEMA and add MIGRATIONS[SCHEMA] to convert the old data; migrations run in order, once.
local SCHEMA = 2
local MIGRATIONS = {
    -- 2: the marker bar's "vertical" checkbox became a column count (it's resizable now).
    [2] = function(db)
        if type(db.bar) ~= "table" or db.bar.markersVertical == nil then return end
        db.markerBar = type(db.markerBar) == "table" and db.markerBar or {}
        db.markerBar.cols = db.bar.markersVertical and 1 or 9
        db.bar.markersVertical = nil
    end,
}

local function MigrateDB(db, schema, migrations)
    schema, migrations = schema or SCHEMA, migrations or MIGRATIONS
    -- A brand-new install starts at the current layout; data from before versioning is layout 1.
    local from = db.schema or (next(db) == nil and schema or 1)
    for v = from + 1, schema do
        if migrations[v] then migrations[v](db) end
    end
    -- Never lower it: after a downgrade and re-upgrade, migrations mustn't run twice.
    db.schema = math.max(from, schema)
end

function ns.InitDB()
    BurbRaidToolsDB = BurbRaidToolsDB or {}
    local db = BurbRaidToolsDB
    MigrateDB(db)
    if db.messages == nil then db.messages = DeepCopy(DEFAULT_MESSAGES) end
    CopyDefaults(DEFAULTS, db)
    ns.DB = db
    for _, fn in ipairs(loadCallbacks) do fn(db) end
end

-- Asks first, then clears every saved setting (messages and totem plans included) and reloads,
-- so every window is rebuilt from the defaults.
local function ResetAllSettings()
    StaticPopupDialogs.BURBRAIDTOOLS_RESET = StaticPopupDialogs.BURBRAIDTOOLS_RESET or {
        text = "Reset all Burb Raid Tools settings?\n\nThis also deletes your saved messages, raid notes and "
            .. "totem assignments, then reloads the UI.",
        button1 = YES or "Yes", button2 = NO or "No",
        OnAccept = function()
            wipe(BurbRaidToolsDB)
            ReloadUI()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
    }
    StaticPopup_Show("BURBRAIDTOOLS_RESET")
end

------------------------------------------------------------------------
-- Utilities
------------------------------------------------------------------------
local function Print(...)
    print("|cff33ccffBurb Raid Tools|r:", ...)
end

-- Full character name. Forever names are "First Last" (no realms); UnitName() returns
-- the first name and surname separately there, so build it the way Blizzard's NameUtil does.
local function UnitFullName(unit)
    if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
        local ok, n = pcall(NameUtil.GetUnmodifiedUnitFullName, unit)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    if GetUnitName then return GetUnitName(unit, true) end
    return (UnitName(unit))
end

local function InLeadRole()
    return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

local function ClassColor(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.8, 0.8, 0.8
end

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

local function ShortName(name)
    if Ambiguate then return Ambiguate(name, "none") end
    return name
end

local function NormName(n)
    if not n or n == "" then return n end
    if not n:find("-", 1, true) then
        local realm = GetNormalizedRealmName and GetNormalizedRealmName()
        if realm and realm ~= "" then n = n .. "-" .. realm end
    end
    return n
end

local function SpellIcon(id, fallback)
    local tex
    if C_Spell and C_Spell.GetSpellTexture then tex = C_Spell.GetSpellTexture(id)
    elseif GetSpellTexture then tex = GetSpellTexture(id) end
    return tex or ("Interface\\Icons\\" .. fallback)
end

ns.DEFAULTS = DEFAULTS
ns.CopyDefaults = CopyDefaults
ns.DeepCopy = DeepCopy
ns.Print = Print
ns.SCHEMA = SCHEMA
ns.ResetAllSettings = ResetAllSettings
ns.MigrateDB = MigrateDB
ns.UnitFullName = UnitFullName
ns.InLeadRole = InLeadRole
ns.ClassColor = ClassColor
ns.ClassName = ClassName
ns.ShortName = ShortName
ns.NormName = NormName
ns.SpellIcon = SpellIcon

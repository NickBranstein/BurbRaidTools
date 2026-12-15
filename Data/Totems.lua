-- Shaman totems by element, and the talents that change them.
local _, ns = ...


local ELEMENTS = { "Earth", "Fire", "Water", "Air" }
local ELEMENT_COLOR = { Earth = { 0.78, 0.64, 0.42 }, Fire = { 1, 0.48, 0.29 }, Water = { 0.35, 0.66, 1 }, Air = { 0.81, 0.89, 1 } }
local TOTEMS = {
    Earth = {
        { key = "soe",       name = "Strength of Earth Totem", short = "SoE",        id = 8075,  icon = "Spell_Nature_EarthBindTotem", raid = true },
        { key = "stoneskin", name = "Stoneskin Totem",         short = "Stoneskin",  id = 8071,  icon = "Spell_Nature_StoneSkinTotem" },
        { key = "tremor",    name = "Tremor Totem",            short = "Tremor",     id = 8143,  icon = "Spell_Nature_TremorTotem" },
        { key = "stoneclaw", name = "Stoneclaw Totem",         short = "Stoneclaw",  id = 5730,  icon = "Spell_Nature_StoneClawTotem" },
        { key = "earthbind", name = "Earthbind Totem",         short = "Earthbind",  id = 2484,  icon = "Spell_Nature_StrengthOfEarthTotem02" },
    },
    Fire = {
        { key = "flametongue", name = "Flametongue Totem",     short = "Flametongue", id = 8227, icon = "Spell_Nature_GuardianWard", raid = true },
        { key = "frostres",  name = "Frost Resistance Totem",  short = "Frost Res",  id = 8181,  icon = "Spell_FrostResistanceTotem_01", raid = true },
        { key = "searing",   name = "Searing Totem",           short = "Searing",    id = 3599,  icon = "Spell_Fire_SearingTotem" },
        { key = "magma",     name = "Magma Totem",             short = "Magma",      id = 8190,  icon = "Spell_Fire_SelfDestruct" },
        { key = "firenova",  name = "Fire Nova Totem",         short = "Fire Nova",  id = 1535,  icon = "Spell_Fire_SealOfFire" },
    },
    Water = {
        { key = "manaspring", name = "Mana Spring Totem",      short = "Mana Spring", id = 5675, icon = "Spell_Nature_ManaRegenTotem" },
        { key = "healingstream", name = "Healing Stream Totem", short = "Heal Stream", id = 5394, icon = "INV_Spear_04" },
        { key = "fireres",   name = "Fire Resistance Totem",   short = "Fire Res",   id = 8184,  icon = "Spell_FireResistanceTotem_01", raid = true },
        { key = "poison",    name = "Poison Cleansing Totem",  short = "Poison",     id = 8166,  icon = "Spell_Nature_PoisonCleansingTotem" },
        { key = "disease",   name = "Disease Cleansing Totem", short = "Disease",    id = 8170,  icon = "Spell_Nature_DiseaseCleansingTotem" },
        { key = "manatide",  name = "Mana Tide Totem",         short = "Mana Tide",  id = 16190, icon = "Spell_Frost_SummonWaterElemental", talent = "tide" },
    },
    Air = {
        { key = "windfury",  name = "Windfury Totem",          short = "Windfury",   id = 8512,  icon = "Spell_Nature_Windfury", raid = true },
        { key = "goa",       name = "Grace of Air Totem",      short = "GoA",        id = 8835,  icon = "Spell_Nature_InvisibilityTotem", raid = true },
        { key = "natureres", name = "Nature Resistance Totem", short = "Nature Res", id = 10595, icon = "Spell_Nature_NatureResistanceTotem", raid = true },
        { key = "grounding", name = "Grounding Totem",         short = "Grounding",  id = 8177,  icon = "Spell_Nature_GroundingTotem" },
        { key = "windwall",  name = "Windwall Totem",          short = "Windwall",   id = 15107, icon = "Spell_Nature_EarthBind" },
    },
}
local NONE_TOTEM = { key = "none", name = "No totem", short = "-", icon = "INV_Misc_QuestionMark" }
local TOTEM_BY_KEY = { none = NONE_TOTEM }
for el, list in pairs(TOTEMS) do for _, t in ipairs(list) do t.element = el TOTEM_BY_KEY[t.key] = t end end

local TOTEM_TALENTS = {
    -- match = lower-case text looked for in talent names; spells = classic rank spell IDs (checked too)
    { key = "resto", name = "Restorative Totems", short = "Resto", tip = "Stronger Mana Spring and Healing Stream",
      match = "restorative totem", spells = { 16187, 16205, 16206, 16207, 16208 } },
    { key = "tide",  name = "Mana Tide Totem",    short = "Tide",  tip = "Has Mana Tide Totem (cooldown)",
      match = "mana tide", spell = 16190 },
    { key = "guard", name = "Guardian Totems",    short = "Guard", tip = "Stronger Stoneskin and Windwall",
      match = "guardian totem", spells = { 16258, 16293 } },
    { key = "flame", name = "Call of Flame",      short = "Flame", tip = "Stronger fire totems",
      match = "call of flame", spells = { 16038, 16160, 16161 } },
}

ns.ELEMENTS = ELEMENTS
ns.ELEMENT_COLOR = ELEMENT_COLOR
ns.TOTEMS = TOTEMS
ns.NONE_TOTEM = NONE_TOTEM
ns.TOTEM_BY_KEY = TOTEM_BY_KEY
ns.TOTEM_TALENTS = TOTEM_TALENTS

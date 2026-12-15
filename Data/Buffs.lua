-- Buffs tracked by the Raid Groups panel, and the talents that unlock some of them.
local _, ns = ...


-- talent = needs a talent/spec, so class alone can't confirm it.
local RAID_BUFFS = {
    { name = "Battle Shout",       short = "Shout",       id = 6673,  icon = "Ability_Warrior_BattleShout",      class = "WARRIOR" },
    { name = "Trueshot Aura",      short = "Trueshot",    id = 19506, icon = "Ability_TrueShot",                 class = "HUNTER", talent = "trueshot" },
    { name = "Leader of the Pack", short = "LotP",        id = 17007, icon = "Spell_Nature_UnyeildingStamina",   class = "DRUID", talent = "lotp" },
    { name = "Moonkin Aura",       short = "Moonkin",     id = 24907, icon = "Spell_Nature_MoonGlow",            class = "DRUID", talent = "moonkin" },
    { totem = "windfury", note = "Doesn't stack with Flametongue Totem.", name = "Windfury Totem",     short = "Windfury",    id = 8512,  icon = "Spell_Nature_Windfury",            class = "SHAMAN" },
    { totem = "soe", name = "Strength of Earth Totem", short = "SoE",    id = 8075,  icon = "Spell_Nature_EarthBindTotem",      class = "SHAMAN" },
    { totem = "goa", name = "Grace of Air Totem", short = "GoA",         id = 8835,  icon = "Spell_Nature_InvisibilityTotem",   class = "SHAMAN" },
    { totem = "flametongue", note = "Doesn't stack with Windfury Totem.", name = "Flametongue Totem",  short = "Flametongue", id = 8227,  icon = "Spell_Nature_GuardianWard",        class = "SHAMAN" },
    { totem = "fireres", name = "Fire Resistance Totem",   short = "Fire Res",   id = 8184,  icon = "Spell_FireResistanceTotem_01",  class = "SHAMAN" },
    { totem = "frostres", name = "Frost Resistance Totem",  short = "Frost Res",  id = 8181,  icon = "Spell_FrostResistanceTotem_01", class = "SHAMAN" },
    { totem = "natureres", name = "Nature Resistance Totem", short = "Nature Res", id = 10595, icon = "Spell_Nature_NatureResistanceTotem", class = "SHAMAN" },
    { name = "Power Word: Fortitude", short = "Fort",     id = 1243,  icon = "Spell_Holy_WordFortitude",         class = "PRIEST" },
    { name = "Mark of the Wild",   short = "MotW",        id = 1126,  icon = "Spell_Nature_Regeneration",        class = "DRUID" },
    { name = "Arcane Intellect",   short = "AI",          id = 1459,  icon = "Spell_Holy_MagicalSentry",         class = "MAGE" },
    { name = "Blessing of Kings",  short = "Kings",       id = 20217, icon = "Spell_Magic_MageArmor",            class = "PALADIN", talent = "kings" },
    { name = "Blessing of Might",  short = "Might",       id = 19740, icon = "Spell_Holy_FistOfJustice",         class = "PALADIN" },
    { name = "Blessing of Wisdom", short = "Wisdom",      id = 19742, icon = "Spell_Holy_SealOfWisdom",          class = "PALADIN" },
}

local GROUP_BUFFS = {
    { name = "Devotion Aura",       short = "Devo",        id = 465,   icon = "Spell_Holy_DevotionAura",          class = "PALADIN" },
    { name = "Retribution Aura",    short = "Ret",         id = 7294,  icon = "Spell_Holy_AuraOfLight",           class = "PALADIN" },
    { name = "Concentration Aura",  short = "Conc",        id = 19746, icon = "Spell_Holy_MindSooth",             class = "PALADIN", talent = "conc" },
    { totem = "manaspring", name = "Mana Spring Totem",   short = "Mana Spring", id = 5675,  icon = "Spell_Nature_ManaRegenTotem",      class = "SHAMAN" },
    { totem = "healingstream", name = "Healing Stream Totem", short = "Heal Stream", id = 5394, icon = "INV_Spear_04",                     class = "SHAMAN" },
    { totem = "stoneskin", name = "Stoneskin Totem",     short = "Stoneskin",   id = 8071,  icon = "Spell_Nature_StoneSkinTotem",      class = "SHAMAN" },
    { totem = "tremor", name = "Tremor Totem",        short = "Tremor",      id = 8143,  icon = "Spell_Nature_TremorTotem",         class = "SHAMAN" },
    { totem = "manatide", name = "Mana Tide Totem",     short = "Mana Tide",   id = 16190, icon = "Spell_Frost_SummonWaterElemental", class = "SHAMAN", talent = "tide" },
    { totem = "grounding", name = "Grounding Totem",     short = "Grounding",   id = 8177,  icon = "Spell_Nature_GroundingTotem",      class = "SHAMAN" },
    { totem = "windwall", name = "Windwall Totem",      short = "Windwall",    id = 15107, icon = "Spell_Nature_EarthBind",           class = "SHAMAN" },
    { totem = "poison", name = "Poison Cleansing Totem",  short = "Poison Cleanse",  id = 8166, icon = "Spell_Nature_PoisonCleansingTotem",  class = "SHAMAN" },
    { totem = "disease", name = "Disease Cleansing Totem", short = "Disease Cleanse", id = 8170, icon = "Spell_Nature_DiseaseCleansingTotem", class = "SHAMAN" },
    { name = "Blood Pact",          short = "Blood Pact",  id = 6307,  icon = "Spell_Shadow_BloodBoil",           class = "WARLOCK" },
    { name = "Aspect of the Pack",  short = "Pack",        id = 13159, icon = "Ability_Mount_WhiteTiger",         class = "HUNTER" },
    { name = "Vampiric Embrace",    short = "VE",          id = 15286, icon = "Spell_Shadow_UnsummonBuilding",    class = "PRIEST", talent = "ve" },
}

-- Talents that change what a player provides. Checked by talent name and spell.
local BUFF_TALENTS = {
    { key = "lotp",     name = "Leader of the Pack", spell = 17007 },
    { key = "moonkin",  name = "Moonkin Form",       spell = 24858 },
    { key = "trueshot", name = "Trueshot Aura",      spell = 19506 },
    { key = "kings",    name = "Blessing of Kings",  spell = 20217 },
    { key = "conc",     name = "Concentration Aura", spell = 19746 },
    { key = "ve",       name = "Vampiric Embrace",   spell = 15286 },
}

ns.RAID_BUFFS = RAID_BUFFS
ns.GROUP_BUFFS = GROUP_BUFFS
ns.BUFF_TALENTS = BUFF_TALENTS

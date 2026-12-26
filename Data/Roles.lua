-- Raid roles, and the talents that tell them apart for classes that can fill more than one.
local _, ns = ...


local ROLES = {
    { key = "tank",   name = "Tank",   plural = "Tanks",   color = { 0.45, 0.68, 1 } },
    { key = "healer", name = "Healer", plural = "Healers", color = { 0.45, 0.9, 0.5 } },
    { key = "melee",  name = "Melee",  plural = "Melee",   color = { 1, 0.55, 0.4 } },
    { key = "ranged", name = "Ranged", plural = "Ranged",  color = { 0.8, 0.62, 1 } },
}

-- Class order for the class counts in Raid Groups.
local CLASSES = { "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "PRIEST", "ROGUE", "HUNTER", "MAGE", "WARLOCK" }

-- Classes with only one role: no talents needed.
local FIXED_ROLE = { ROGUE = "melee", HUNTER = "ranged", MAGE = "ranged", WARLOCK = "ranged" }
-- Unknown players count as damage: the kind each class is assumed to be until talents say otherwise.
local GUESS_DPS = { WARRIOR = "melee", PALADIN = "melee", PRIEST = "ranged", DRUID = "melee", SHAMAN = "melee" }

-- Talent names per role; the role with the most points wins. Feral druids count as melee (their
-- talents don't say whether they tank). Names the client doesn't have are simply never matched.
local ROLE_TALENTS = {
    WARRIOR = {
        tank = { "Shield Specialization", "Anticipation", "Improved Bloodrage", "Toughness", "Iron Will", "Last Stand",
            "Improved Shield Block", "Improved Revenge", "Defiance", "Improved Sunder Armor", "Improved Disarm",
            "Improved Taunt", "Improved Shield Wall", "Concussion Blow", "Improved Shield Bash",
            "One-Handed Weapon Specialization", "Shield Slam" },
        melee = { "Improved Heroic Strike", "Deflection", "Improved Rend", "Improved Charge", "Tactical Mastery",
            "Improved Thunder Clap", "Improved Overpower", "Anger Management", "Deep Wounds",
            "Two-Handed Weapon Specialization", "Impale", "Axe Specialization", "Sweeping Strikes", "Mace Specialization",
            "Sword Specialization", "Polearm Specialization", "Improved Hamstring", "Mortal Strike", "Booming Voice",
            "Cruelty", "Improved Demoralizing Shout", "Unbridled Wrath", "Improved Cleave", "Piercing Howl", "Blood Craze",
            "Improved Battle Shout", "Dual Wield Specialization", "Improved Execute", "Enrage", "Improved Slam",
            "Death Wish", "Improved Intercept", "Improved Berserker Rage", "Flurry", "Bloodthirst" },
    },
    PALADIN = {
        healer = { "Divine Strength", "Divine Intellect", "Spiritual Focus", "Improved Seal of Righteousness", "Healing Light",
            "Consecration", "Improved Lay on Hands", "Unyielding Faith", "Illumination", "Improved Blessing of Wisdom",
            "Divine Favor", "Lasting Judgement", "Holy Power", "Holy Shock" },
        tank = { "Improved Devotion Aura", "Redoubt", "Precision", "Guardian's Favor", "Toughness", "Blessing of Kings",
            "Improved Righteous Fury", "Shield Specialization", "Anticipation", "Improved Hammer of Justice",
            "Improved Concentration Aura", "Blessing of Sanctuary", "Reckoning", "One-Handed Weapon Specialization",
            "Holy Shield" },
        melee = { "Improved Blessing of Might", "Benediction", "Improved Judgement", "Improved Seal of the Crusader",
            "Deflection", "Vindication", "Conviction", "Seal of Command", "Pursuit of Justice", "Eye for an Eye",
            "Improved Retribution Aura", "Two-Handed Weapon Specialization", "Sanctity Aura", "Vengeance", "Repentance" },
    },
    PRIEST = {
        healer = { "Unbreakable Will", "Wand Specialization", "Silent Resolve", "Improved Power Word: Fortitude",
            "Improved Power Word: Shield", "Martyrdom", "Inner Focus", "Meditation", "Improved Inner Fire", "Mental Agility",
            "Improved Mana Burn", "Mental Strength", "Divine Spirit", "Force of Will", "Power Infusion", "Healing Focus",
            "Improved Renew", "Holy Specialization", "Spell Warding", "Divine Fury", "Holy Nova", "Blessed Recovery",
            "Inspiration", "Holy Reach", "Improved Healing", "Searing Light", "Improved Prayer of Healing",
            "Spirit of Redemption", "Spiritual Guidance", "Spiritual Healing", "Lightwell" },
        ranged = { "Spirit Tap", "Blackout", "Shadow Affinity", "Improved Shadow Word: Pain", "Shadow Focus",
            "Improved Psychic Scream", "Improved Mind Blast", "Mind Flay", "Improved Fade", "Shadow Reach", "Shadow Weaving",
            "Silence", "Vampiric Embrace", "Improved Vampiric Embrace", "Darkness", "Shadowform" },
    },
    DRUID = {
        ranged = { "Improved Wrath", "Nature's Grasp", "Improved Nature's Grasp", "Improved Entangling Roots",
            "Improved Moonfire", "Natural Weapons", "Natural Shapeshifter", "Improved Thorns", "Omen of Clarity",
            "Nature's Reach", "Vengeance", "Improved Starfire", "Nature's Grace", "Moonglow", "Moonfury", "Moonkin Form" },
        melee = { "Ferocity", "Feral Aggression", "Feral Instinct", "Brutal Impact", "Thick Hide", "Feline Swiftness",
            "Feral Charge", "Sharpened Claws", "Improved Shred", "Predatory Strikes", "Blood Frenzy", "Primal Fury",
            "Savage Fury", "Faerie Fire (Feral)", "Heart of the Wild", "Leader of the Pack" },
        healer = { "Improved Mark of the Wild", "Furor", "Improved Healing Touch", "Nature's Focus", "Improved Enrage",
            "Reflection", "Insect Swarm", "Subtlety", "Tranquil Spirit", "Improved Rejuvenation", "Nature's Swiftness",
            "Gift of Nature", "Improved Tranquility", "Improved Regrowth", "Swiftmend" },
    },
    SHAMAN = {
        ranged = { "Convection", "Concussion", "Earth's Grasp", "Elemental Warding", "Call of Flame", "Elemental Focus",
            "Reverberation", "Call of Thunder", "Improved Fire Totems", "Eye of the Storm", "Elemental Devastation",
            "Storm Reach", "Elemental Fury", "Lightning Mastery", "Elemental Mastery" },
        melee = { "Ancestral Knowledge", "Shield Specialization", "Guardian Totems", "Thundering Strikes",
            "Improved Ghost Wolf", "Improved Lightning Shield", "Enhancing Totems", "Two-Handed Axes and Maces",
            "Anticipation", "Flurry", "Toughness", "Improved Weapon Totems", "Elemental Weapons", "Parry", "Weapon Mastery",
            "Stormstrike" },
        healer = { "Improved Healing Wave", "Tidal Focus", "Improved Reincarnation", "Ancestral Healing", "Totemic Focus",
            "Nature's Guidance", "Healing Focus", "Totemic Mastery", "Healing Grace", "Restorative Totems", "Tidal Mastery",
            "Healing Way", "Nature's Swiftness", "Purification", "Mana Tide Totem" },
    },
}

ns.CLASSES = CLASSES
ns.ROLES = ROLES
ns.FIXED_ROLE = FIXED_ROLE
ns.GUESS_DPS = GUESS_DPS
ns.ROLE_TALENTS = ROLE_TALENTS

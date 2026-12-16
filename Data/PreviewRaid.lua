-- Sample raid for Raid Groups preview mode (/brt groups preview): { name, class, group, rank, role }.
-- No role = talents unknown, so Raid Groups guesses from the class.
local _, ns = ...


local PREVIEW_ROSTER = {
    { "Thorgrim", "WARRIOR", 1, 2, "tank" }, { "Lightbeard", "PALADIN", 1, 0, "healer" }, { "Tidecaller", "SHAMAN", 1, 0, "melee" }, { "Mossbeard", "DRUID", 1, 1, "tank" }, { "Halcyon", "PRIEST", 1, 0, "healer" },
    { "Shadowstep", "ROGUE", 2 }, { "Gruk", "WARRIOR", 2, 0, "melee" }, { "Arrowind", "HUNTER", 2 }, { "Vexx", "ROGUE", 2 }, { "Brakka", "WARRIOR", 2, 0, "melee" },
    { "Felthar", "WARLOCK", 3 }, { "Frostine", "MAGE", 3 }, { "Morwen", "WARLOCK", 3 }, { "Pyria", "MAGE", 3 }, { "Umbra", "PRIEST", 3, 0, "ranged" },
    { "Sunmantle", "PALADIN", 4, 0, "melee" }, { "Stormhorn", "SHAMAN", 4, 0, "melee" }, { "Briarleaf", "DRUID", 4, 0, "ranged" }, { "Solace", "PRIEST", 4, 0, "healer" },
    { "Kragg", "WARRIOR", 5, 0, "tank" }, { "Ironjaw", "WARRIOR", 5, 0, "melee" }, { "Dusk", "ROGUE", 5 }, { "Talonfire", "HUNTER", 5 }, { "Ashfang", "HUNTER", 5 },
    { "Embera", "MAGE", 6 }, { "Glacia", "MAGE", 6 }, { "Hexley", "WARLOCK", 6 }, { "Nyx", "WARLOCK", 6 }, { "Seraph", "PRIEST", 6 },
    { "Dawnhammer", "PALADIN", 7 }, { "Rainsong", "SHAMAN", 7, 0, "healer" }, { "Fernwhisper", "DRUID", 7, 0, "healer" }, { "Vigil", "PRIEST", 7, 0, "healer" }, { "Oakroot", "DRUID", 7 },
    { "Bladefall", "ROGUE", 8 }, { "Sting", "ROGUE", 8 }, { "Marrow", "WARLOCK", 8 }, { "Quill", "HUNTER", 8 },
}

ns.PREVIEW_ROSTER = PREVIEW_ROSTER

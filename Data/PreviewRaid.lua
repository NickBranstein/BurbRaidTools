-- Sample raid for Raid Groups preview mode (/brt groups preview): { name, class, group, rank }.
local _, ns = ...


local PREVIEW_ROSTER = {
    { "Thorgrim", "WARRIOR", 1, 2 }, { "Lightbeard", "PALADIN", 1 }, { "Tidecaller", "SHAMAN", 1 }, { "Mossbeard", "DRUID", 1, 1 }, { "Halcyon", "PRIEST", 1 },
    { "Shadowstep", "ROGUE", 2 }, { "Gruk", "WARRIOR", 2 }, { "Arrowind", "HUNTER", 2 }, { "Vexx", "ROGUE", 2 }, { "Brakka", "WARRIOR", 2 },
    { "Felthar", "WARLOCK", 3 }, { "Frostine", "MAGE", 3 }, { "Morwen", "WARLOCK", 3 }, { "Pyria", "MAGE", 3 }, { "Umbra", "PRIEST", 3 },
    { "Sunmantle", "PALADIN", 4 }, { "Stormhorn", "SHAMAN", 4 }, { "Briarleaf", "DRUID", 4 }, { "Solace", "PRIEST", 4 },
    { "Kragg", "WARRIOR", 5 }, { "Ironjaw", "WARRIOR", 5 }, { "Dusk", "ROGUE", 5 }, { "Talonfire", "HUNTER", 5 }, { "Ashfang", "HUNTER", 5 },
    { "Embera", "MAGE", 6 }, { "Glacia", "MAGE", 6 }, { "Hexley", "WARLOCK", 6 }, { "Nyx", "WARLOCK", 6 }, { "Seraph", "PRIEST", 6 },
    { "Dawnhammer", "PALADIN", 7 }, { "Rainsong", "SHAMAN", 7 }, { "Fernwhisper", "DRUID", 7 }, { "Vigil", "PRIEST", 7 }, { "Oakroot", "DRUID", 7 },
    { "Bladefall", "ROGUE", 8 }, { "Sting", "ROGUE", 8 }, { "Marrow", "WARLOCK", 8 }, { "Quill", "HUNTER", 8 },
}

ns.PREVIEW_ROSTER = PREVIEW_ROSTER

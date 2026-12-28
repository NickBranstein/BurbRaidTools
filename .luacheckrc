-- luacheck config: `make lint`
std = "lua51"
max_line_length = false
exclude_files = { ".release/", "tests/" }
ignore = {
    "212/self", -- unused self in methods
    "212/_.*",  -- unused args named with a leading underscore
}

-- Globals this addon defines.
globals = {
    "BurbRaidTools",
    "BurbRaidToolsDB",
    "BurbRaidTools_OnAddonCompartmentClick",
    "SLASH_BURBRAIDTOOLS1",
    "SLASH_BURBRAIDTOOLS2",
    "SlashCmdList",
    "StaticPopupDialogs",
}

-- WoW API used by the addon. Add new ones here when luacheck reports them.
read_globals = {
    -- Lua extensions
    "date", "time", "wipe", "tinsert", "strsplit", "hooksecurefunc",
    -- Namespaced APIs
    "C_AddOns", "C_ChatInfo", "C_ClassTalents", "C_Container", "C_GuildInfo", "C_Item",
    "C_PartyInfo", "C_SpecializationInfo", "C_Spell", "C_Timer", "C_Traits",
    "ChatFrameUtil", "Constants", "Enum", "MenuUtil", "NameUtil",
    -- Frames and fonts
    "ChatFontNormal", "GameFontDisableSmall", "GameFontHighlight", "GameFontNormal",
    "GameTooltip", "GameTooltip_Hide", "InspectFrame", "InterfaceOptionsFrame", "SettingsPanel", "Minimap", "UIParent", "UISpecialFrames",
    "CreateFont", "CreateFrame", "HideUIPanel", "InterfaceOptions_AddCategory",
    "InterfaceOptionsFrame_OpenToCategory", "ReloadUI", "Settings", "RegisterStateDriver", "StaticPopup_Show",
    -- Functions
    "Ambiguate", "CanInspect", "ChatEdit_InsertLink", "ClearInspectPlayer", "ConvertToRaid",
    "DoReadyCheck", "GetActiveSpecGroup", "GetAddOnMetadata", "GetCurrentKeyBoardFocus",
    "GetCursorPosition", "GetGameTime", "GetInstanceInfo", "GetItemCount", "GetLootMethod", "GetLootSlotInfo", "GetLootSlotLink", "GetLootSlotType",
    "GetMasterLootCandidate", "GetNumLootItems", "GiveMasterLoot", "LootFrame", "MasterLooterFrame", "Menu", "ScrollUtil", "GetMinimapShape",
    "GetNormalizedRealmName", "GetNumGroupMembers", "GetNumTalentTabs", "GetNumTalents",
    "GetRaidRosterInfo", "GetSpellInfo", "GetSpellTexture", "GetTalentInfo", "GetTime",
    "GetUnitName", "InCombatLockdown", "InviteUnit", "IsGuildMember", "IsInGroup", "IsInGuild",
    "IsInRaid", "IsPlayerSpell", "IsSpellKnown", "NotifyInspect", "PromoteToAssistant",
    "SendChatMessage", "SetLootMethod", "SetRaidSubgroup", "SwapRaidSubgroup",
    "UnitClass", "UnitExists", "UnitGUID", "UnitGroupRolesAssigned", "UnitInParty", "UnitInRaid", "UnitIsConnected",
    "UnitIsGroupAssistant", "UnitIsGroupLeader", "UnitIsUnit", "UnitName", "issecretvalue",
    -- Constants
    "CANCEL", "LE_PARTY_CATEGORY_HOME", "LE_PARTY_CATEGORY_INSTANCE", "LOCALIZED_CLASS_NAMES_MALE",
    "ERR_FRIEND_ONLINE_SS", "NO", "NUM_BAG_SLOTS", "RAID_CLASS_COLORS", "RANDOM_ROLL_RESULT", "YES",
}

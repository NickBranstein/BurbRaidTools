-- Event wiring. Loaded last, once every module has defined its handlers.
local ADDON, ns = ...
local BRT, G = ns.BRT, ns.G

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
BRT:RegisterEvent("ADDON_LOADED")
BRT:RegisterEvent("PLAYER_LOGIN")
BRT:RegisterEvent("PLAYER_REGEN_ENABLED")
BRT:RegisterEvent("CHAT_MSG_SYSTEM")
BRT:RegisterEvent("GROUP_ROSTER_UPDATE")
BRT:RegisterEvent("PARTY_LOOT_METHOD_CHANGED")
BRT:RegisterEvent("PLAYER_ENTERING_WORLD")
BRT:RegisterEvent("PARTY_LEADER_CHANGED")
BRT:RegisterEvent("CHAT_MSG_ADDON")
BRT:RegisterEvent("READY_CHECK")
BRT:RegisterEvent("INSPECT_READY")
BRT:RegisterEvent("CHAT_MSG_WHISPER")
BRT:RegisterEvent("LOOT_OPENED")
BRT:RegisterEvent("LOOT_SLOT_CLEARED")
BRT:RegisterEvent("LOOT_CLOSED")
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(ns.COMM_PREFIX) end
BRT:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        ns.InitDB()
    elseif event == "PLAYER_LOGIN" then
        ns.CreateMain()
        ns.CreateBar()
        ns.CreateMinimapButton()
        ns.CreateGroupsWindow()
        ns.CreateMasterLootWindow()
        ns.HookBlizzardMasterLoot()
        ns.CreateOptionsPanel()
        self:ApplyTheme()
        self:UpdateMinimapButton()
        self:OnLoginVersion()
    elseif event == "CHAT_MSG_ADDON" then
        self:OnAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "READY_CHECK" then
        self:OnReadyCheck(arg1)
    elseif event == "INSPECT_READY" then
        self:OnInspectReady(arg1)
    elseif event == "LOOT_OPENED" or event == "LOOT_SLOT_CLEARED" or event == "LOOT_CLOSED" then
        self:OnLootEvent(event)
    elseif event == "CHAT_MSG_WHISPER" then
        self:OnWhisper(arg1, arg2)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PARTY_LEADER_CHANGED" then
        self:LayoutBar()
        if event == "PLAYER_ENTERING_WORLD" then ns.SelectCurrentRaidNote() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if self.layoutPending then self.layoutPending = nil self:LayoutBar() end
    elseif event == "CHAT_MSG_SYSTEM" then
        self:OnSystemMessage(arg1)
        self:OnHonkSystemMessage(arg1)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LOOT_METHOD_CHANGED" then
        if event == "GROUP_ROSTER_UPDATE" then
            self:LayoutBar()
            self:AutoPromote()
            self:OnGroupVersion()
        end
        if not G.preview and not G.applying then self.RenderGroups() end
    end
end)

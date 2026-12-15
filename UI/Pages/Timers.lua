-- Main window: Timers & Markers tab.
local _, ns = ...
local BRT = ns.BRT
local Button, Edit, Label, Check, MarkerButton = ns.Button, ns.Edit, ns.Label, ns.Check, ns.MarkerButton
local MARKERS, F_SMALL = ns.MARKERS, ns.F_SMALL
local DB
ns.OnLoad(function(db) DB = db end)


local function NumberSetting(page, label, key, x, y)
    Label(page, label):SetPoint("TOPLEFT", x, y)
    local e = Edit(page, 50, true)
    e:SetPoint("TOPLEFT", x, y - 18)
    e:SetScript("OnShow", function(self) self:SetText(DB[key]) end)
    e:SetScript("OnTextChanged", function(self)
        local v = tonumber(self:GetText()); if v and v > 0 then DB[key] = v end
    end)
    return e
end

local function BuildTimersPage(page)
    Label(page, "Ready Check"):SetPoint("TOPLEFT", 10, -6)
    local rcBtn = Button(page, "Ready Check", 120, 24, function() BRT:ReadyCheck() end)
    rcBtn:SetPoint("TOPLEFT", 10, -24)
    Check(page, "Check healthstones when I start a ready check",
        function() return DB.hsOnReadyCheck end, function(v) DB.hsOnReadyCheck = v end):SetPoint("LEFT", rcBtn, "RIGHT", 14, 0)

    local pullEdit = NumberSetting(page, "Pull Timer (seconds)", "pullSec", 10, -62)
    local pull = Button(page, "Start Pull", 100, 24, function() BRT:Pull() end)
    pull:SetPoint("LEFT", pullEdit, "RIGHT", 10, 0)
    Button(page, "Cancel Pull", 100, 24, function() BRT:CancelPull() end):SetPoint("LEFT", pull, "RIGHT", 6, 0)

    local brEdit = NumberSetting(page, "Break Timer (minutes)", "breakMin", 10, -118)
    local br = Button(page, "Start Break", 100, 24, function() BRT:StartBreak() end)
    br:SetPoint("LEFT", brEdit, "RIGHT", 10, 0)
    Button(page, "Cancel Break", 100, 24, function() BRT:CancelBreak() end):SetPoint("LEFT", br, "RIGHT", 6, 0)
    Check(page, "Also show the break on raiders' DBM / BigWigs timers",
        function() return DB.bossModBreak end, function(v) DB.bossModBreak = v end):SetPoint("TOPLEFT", 12, -170)

    Label(page, "World Markers  (left-click place at cursor, right-click clear)"):SetPoint("TOPLEFT", 10, -210)
    -- The marker buttons are secure (protected). If they lived inside the main window, the whole window
    -- would become protected and couldn't be opened in combat. So they sit in their own frame parented
    -- to UIParent, kept lined up over this spot, and hidden while in combat.
    local spot = CreateFrame("Frame", nil, page)
    spot:SetPoint("TOPLEFT", 10, -230)
    spot:SetSize(9 * 36 + 8, 30)
    local holder = CreateFrame("Frame", "BurbRaidToolsTimerMarkers", UIParent)
    holder:SetSize(spot:GetWidth(), 30)
    holder:Hide()
    local prev
    for _, m in ipairs(MARKERS) do
        local b = MarkerButton(holder, m.wm, m.icon, m.name, 30)
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("LEFT", holder, "LEFT", 0, 0) end
        prev = b
    end
    MarkerButton(holder, nil, nil, nil, 30):SetPoint("LEFT", prev, "RIGHT", 14, 0)

    local function Place()
        if InCombatLockdown() then return end
        local l, t = spot:GetLeft(), spot:GetTop()
        if not l or not t then return end
        local k = spot:GetEffectiveScale() / UIParent:GetEffectiveScale()
        holder:SetScale(spot:GetEffectiveScale() / UIParent:GetEffectiveScale())
        holder:ClearAllPoints()
        holder:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * k / holder:GetScale(), t * k / holder:GetScale())
        holder:SetFrameStrata(ns.main:GetFrameStrata())
        holder:SetFrameLevel(ns.main:GetFrameLevel() + 20)
    end
    local lastL, lastT
    spot:SetScript("OnShow", function() if not InCombatLockdown() then Place() holder:Show() end end)
    spot:SetScript("OnHide", function() if not InCombatLockdown() then holder:Hide() end end)
    -- follow the window while it is dragged or resized (cheap: only moves when the spot moved)
    spot:SetScript("OnUpdate", function()
        if InCombatLockdown() then return end
        local l, t = spot:GetLeft(), spot:GetTop()
        if l ~= lastL or t ~= lastT then lastL, lastT = l, t Place() end
        if not holder:IsShown() then holder:Show() end
    end)
    -- PLAYER_REGEN_DISABLED still allows hiding protected frames; hide before combat locks things down
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then holder:Hide()
        elseif spot:IsVisible() then Place() holder:Show() end
    end)

    Label(page, "Pull timer, ready check and markers need raid lead or assist.", F_SMALL):SetPoint("BOTTOMLEFT", 10, 8)
end

ns.Pages.timers = BuildTimersPage

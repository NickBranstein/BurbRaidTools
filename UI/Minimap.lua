local _, ns = ...
local BRT = ns.BRT
local Print, InLeadRole, Tooltip = ns.Print, ns.InLeadRole, ns.Tooltip
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Minimap button (no libraries needed)
------------------------------------------------------------------------
local mmButton
local ICON_PATH = ns.MEDIA .. "icon"

local function PositionMinimapButton()
    local a = math.rad(DB.minimap.angle or 215)
    local x, y = math.cos(a), math.sin(a)
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape ~= "ROUND" then
        x = math.max(-1, math.min(1, x * 1.4142))
        y = math.max(-1, math.min(1, y * 1.4142))
    end
    local rx, ry = Minimap:GetWidth() / 2 + 5, Minimap:GetHeight() / 2 + 5
    mmButton:ClearAllPoints()
    mmButton:SetPoint("CENTER", Minimap, "CENTER", x * rx, y * ry)
end

local function CreateMinimapButton()
    local b = CreateFrame("Button", "BurbRaidToolsMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON_PATH)
    b.icon = icon
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 6, -5)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then
            DB.bar.shown = not DB.bar.shown
            BRT:LayoutBar()
            if DB.bar.shown and DB.bar.leadOnly and not (IsInGroup() and InLeadRole()) then
                Print("Quick bar is on, but only shows when you're raid lead or assist (change this in Settings).")
            end
        else
            BRT:ToggleMain()
        end
    end)
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            local dx, dy = px / s - mx, py / s - my
            local ang = math.atan2 and math.atan2(dy, dx) or math.atan(dy, dx)
            DB.minimap.angle = math.deg(ang)
            PositionMinimapButton()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    Tooltip(b, "Burb Raid Tools", "Left-click: open window", "Right-click: show/hide quick bar", "Drag: move this icon")
    mmButton = b
end

function BRT:UpdateMinimapButton()
    if not mmButton then return end
    if DB.minimap.hide then
        mmButton:Hide()
    else
        PositionMinimapButton()
        mmButton:Show()
    end
end

function BurbRaidTools_OnAddonCompartmentClick()
    BRT:ToggleMain()
end

ns.CreateMinimapButton = CreateMinimapButton

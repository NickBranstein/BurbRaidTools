-- Entry in the game's Options > AddOns list. Settings live in the main window's Settings tab;
-- this page only points there. It uses Blizzard's own fonts and button template (not ns.Button)
-- so it matches the panel around it in either theme.
local _, ns = ...
local BRT = ns.BRT

local category

-- Closes the game's options window so ours isn't hidden behind it.
local function CloseGameOptions()
    for _, f in ipairs({ SettingsPanel, InterfaceOptionsFrame }) do
        if f and f:IsShown() then
            if HideUIPanel then HideUIPanel(f) else f:Hide() end
        end
    end
end

local function CreateOptionsPanel()
    local panel = CreateFrame("Frame")
    panel.name = "Burb Raid Tools"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Burb Raid Tools")

    local version = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("LEFT", title, "RIGHT", 8, -1)
    version:SetText(ns.VERSION == "dev" and "dev build" or "v" .. ns.VERSION)

    local info = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    info:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    info:SetPoint("RIGHT", -16, 0)
    info:SetJustifyH("LEFT")
    info:SetText("All settings are in the Burb Raid Tools window. You can also open it with /brt, "
        .. "the minimap button or the AddOns menu on the minimap.")

    local y = -84
    local function Open(text, fn)
        local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        b:SetSize(180, 24)
        b:SetPoint("TOPLEFT", 16, y)
        b:SetText(text)
        b:SetScript("OnClick", function() CloseGameOptions() fn() end)
        y = y - 30
    end
    Open("Open Settings", function() BRT:OpenMain("settings") end)
    Open("Open Burb Raid Tools", function() BRT:OpenMain() end)
    Open("Open Raid Groups", function() BRT:ToggleGroups(ns.G.preview and "preview" or "live") end)

    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
        category = panel
    end
end

-- Opens the game's options window at this addon's page (/brt options).
function BRT:OpenGameOptions()
    if not category then return false end
    if Settings and Settings.OpenToCategory and category.GetID then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(category)
    else
        return false
    end
    return true
end

ns.CreateOptionsPanel = CreateOptionsPanel

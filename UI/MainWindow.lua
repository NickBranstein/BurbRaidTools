-- Main window: tab row and page switching. Pages live in UI/Pages/.
local _, ns = ...
local BRT = ns.BRT
local Print, Button, Tooltip = ns.Print, ns.Button, ns.Tooltip
local CreateWindow, MakeResizable = ns.CreateWindow, ns.MakeResizable


local main, pages, tabs = nil, {}, {}

function BRT:ShowTab(name)
    for n, p in pairs(pages) do p:SetShown(n == name) end
    for n, t in pairs(tabs) do t:SetSelected(n == name) end
    self.currentTab = name
end

-- Shows the window (on `tab`, or the last tab used); never hides it.
function BRT:OpenMain(tab)
    if not main then return end
    if InCombatLockdown() and main:IsProtected() then
        Print("Can't open the window during combat.")
        return
    end
    main:Show()
    self:ShowTab(tab or self.currentTab or "messages")
end

function BRT:ToggleMain(tab)
    if not main then return end
    if main:IsShown() and (not tab or tab == self.currentTab) then
        main:Hide()
    else
        self:OpenMain(tab)
    end
end

local TAB_W = { messages = 96, rolls = 92, timers = 126, settings = 86, features = 86, changelog = 92 }

local function CreateMain()
    main = CreateWindow("BurbRaidToolsFrame", "Burb Raid Tools  |cffffb347" .. (ns.VERSION == "dev" and "dev" or "v" .. ns.VERSION) .. "|r", 760, 520)
    ns.main = main
    MakeResizable(main, "main", "BOTTOMRIGHT", 760, 520, 1400, 1000)

    -- Tab row order. "groups" is a button that opens the separate Raid Groups window.
    local defs = {
        { "messages", "Messages", ns.Pages.messages },
        { "rolls", "Loot Rolls", ns.Pages.rolls },
        { "timers", "Timers & Markers", ns.Pages.timers },
        { "groups", "Raid Groups" },
        { "settings", "Settings", ns.Pages.settings },
        { "features", "Features", ns.Pages.features },
        { "changelog", "Changelog", ns.Pages.changelog },
    }
    local prev
    for _, d in ipairs(defs) do
        local key = d[1]
        local t
        if key == "groups" then
            t = Button(main, d[2], 100, 24, function() BRT:ToggleGroups() end)
            Tooltip(t, "Raid Groups", "Open the raid groups window: buff coverage, moving players,",
                "master looter, healthstones and totem assignments.")
        else
            t = Button(main, d[2], TAB_W[key] or 96, 24, function() BRT:ShowTab(key) end)
            tabs[key] = t
            local p = CreateFrame("Frame", nil, main)
            p:SetPoint("TOPLEFT", 10, -66)
            p:SetPoint("BOTTOMRIGHT", -10, 12)
            p:Hide()
            pages[key] = p
            d[3](p)
        end
        if prev then t:SetPoint("LEFT", prev, "RIGHT", 4, 0) else t:SetPoint("TOPLEFT", 14, -34) end
        prev = t
    end
end

ns.CreateMain = CreateMain

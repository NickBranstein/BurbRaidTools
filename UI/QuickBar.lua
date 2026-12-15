local _, ns = ...
local BRT = ns.BRT
local InLeadRole, Send, CHANNEL_LABEL = ns.InLeadRole, ns.Send, ns.CHANNEL_LABEL
local Button, Tooltip, MarkerButton, Reg, IsModern = ns.Button, ns.Tooltip, ns.MarkerButton, ns.Reg, ns.IsModern
local MARKERS = ns.MARKERS
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Quick bar
------------------------------------------------------------------------
local bar
local barButtons = {}
local msgButtons = {}
local markerButtons = {}
local markerBar
local markerBar2Buttons = {}

------------------------------------------------------------------------
-- World marker bar: a grid whose column count follows its width. When unlocked, drag the
-- corner: narrower gives more rows, down to a single column.
------------------------------------------------------------------------
local MB_PAD, MB_GAP, MB_GRIP = 4, 3, 8
local function MarkerSize() return IsModern() and 18 or 20 end

-- Places the buttons in `cols` columns (default: the saved count) and returns the size that fits.
local function LayoutMarkerBar(cols)
    local count, MS = #markerBar2Buttons, MarkerSize()
    cols = math.max(1, math.min(count, cols or DB.markerBar.cols or count))
    local rows = math.ceil(count / cols)
    local unlocked = not DB.bar.locked
    -- The move grip: a strip on the left, or on top for a single column.
    local leadX = (unlocked and cols > 1) and (MB_GRIP + MB_GAP) or 0
    local leadY = (unlocked and cols == 1) and (MB_GRIP + MB_GAP) or 0
    for i, m in ipairs(markerBar2Buttons) do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        m:SetSize(MS, MS)
        m:ClearAllPoints()
        m:SetPoint("TOPLEFT", markerBar, "TOPLEFT",
            MB_PAD + leadX + col * (MS + MB_GAP), -(MB_PAD + leadY + row * (MS + MB_GAP)))
    end
    local gridW, gridH = cols * (MS + MB_GAP) - MB_GAP, rows * (MS + MB_GAP) - MB_GAP
    local grip = markerBar.grip
    grip:SetShown(unlocked)
    grip:ClearAllPoints()
    grip:SetPoint("TOPLEFT", markerBar, "TOPLEFT", MB_PAD, -MB_PAD)
    if cols == 1 then grip:SetSize(MS, MB_GRIP) else grip:SetSize(MB_GRIP, gridH) end
    markerBar.resizer:SetShown(unlocked)
    return MB_PAD * 2 + leadX + gridW, MB_PAD * 2 + leadY + gridH
end

-- How many columns fit in a width (while the corner is being dragged).
local function MarkerColsForWidth(w)
    local count, MS = #markerBar2Buttons, MarkerSize()
    local cols = math.floor((w - MB_PAD * 2 - (MB_GRIP + MB_GAP) + MB_GAP) / (MS + MB_GAP))
    return math.max(1, math.min(count, cols))
end

-- Saves the position as a TOPLEFT offset, so re-snapping the size keeps the top-left corner still.
local function SaveMarkerBarPosition()
    local left, top, uiTop = markerBar:GetLeft(), markerBar:GetTop(), UIParent:GetTop()
    if not (left and top and uiTop) then return end
    local s = UIParent:GetEffectiveScale() / markerBar:GetEffectiveScale()
    DB.markerBar.point, DB.markerBar.x, DB.markerBar.y = "TOPLEFT", left, top - uiTop * s
end

local function BarButton(text, tipTitle, ...)
    local b = Button(bar, text, 50, 22)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    if tipTitle then Tooltip(b, tipTitle, ...) end
    return b
end

local function CreateBar()
    bar = CreateFrame("Frame", "BurbRaidToolsBar", UIParent, "BackdropTemplate")
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    Reg(bar, "panel")

    local grip = CreateFrame("Frame", nil, bar)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    grip.tex = grip:CreateTexture(nil, "ARTWORK")
    grip.tex:SetAllPoints()
    grip.tex:SetColorTexture(0.6, 0.6, 0.7, 0.35)
    grip:SetScript("OnDragStart", function() if not DB.bar.locked then bar:StartMoving() end end)
    grip:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        local p, _, _, x, y = bar:GetPoint()
        DB.bar.point, DB.bar.x, DB.bar.y = p, x, y
    end)
    Tooltip(grip, "Burb Raid Tools", "Drag to move (when unlocked).")
    bar.grip = grip

    barButtons.menu = BarButton("|TInterface\\Buttons\\UI-OptionsButton:14|t", "Burb Raid Tools", "Open the main window.")
    barButtons.menu:SetScript("OnClick", function() BRT:ToggleMain() end)

    barButtons.readycheck = BarButton("Ready", "Ready Check")
    barButtons.readycheck:SetScript("OnClick", function() BRT:ReadyCheck() end)

    barButtons.pull = BarButton("Pull", "Pull Timer", "Left-click: start", "Right-click: cancel")
    barButtons.pull:SetScript("OnClick", function(_, btn) if btn == "RightButton" then BRT:CancelPull() else BRT:Pull() end end)
    barButtons.pull:HookScript("OnEnter", function() GameTooltip:AddLine(DB.pullSec .. " seconds", 0.7, 0.7, 0.7) GameTooltip:Show() end)

    barButtons.breaktimer = BarButton("Break", "Break Timer", "Left-click: start", "Right-click: cancel")
    barButtons.breaktimer:SetScript("OnClick", function(_, btn) if btn == "RightButton" then BRT:CancelBreak() else BRT:StartBreak() end end)
    barButtons.breaktimer:HookScript("OnEnter", function() GameTooltip:AddLine(DB.breakMin .. " minutes", 0.7, 0.7, 0.7) GameTooltip:Show() end)

    barButtons.roll = BarButton("Roll", "Loot Roll",
        "Left-click: start a roll for the item in the Rolls tab (or end a running roll)",
        "Right-click: open the Rolls tab")
    barButtons.roll:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then BRT:ToggleMain("rolls")
        elseif BRT.roll then BRT:FinishRoll()
        else BRT:StartRoll(ns.GetRollItemText(), DB.rollSec) end
    end)

    barButtons.stones = BarButton("Stones", "Healthstones", "Open Raid Groups and check who has a healthstone.")
    barButtons.stones:SetScript("OnClick", function() BRT:OpenHealthstones() end)

    barButtons.groups = BarButton("Groups", "Raid Groups", "Open the raid groups and buff coverage panel.")
    barButtons.groups:SetScript("OnClick", function() BRT:ToggleGroups() end)

    for i, m in ipairs(MARKERS) do markerButtons[i] = MarkerButton(bar, m.wm, m.icon, m.name, 20) end
    markerButtons[#MARKERS + 1] = MarkerButton(bar, nil, nil, nil, 20)

    -- Separate movable minibar for world markers (its own secure buttons, created out of combat).
    markerBar = CreateFrame("Frame", "BurbRaidToolsMarkerBar", UIParent, "BackdropTemplate")
    markerBar:SetMovable(true)
    markerBar:SetClampedToScreen(true)
    Reg(markerBar, "panel")
    local mgrip = CreateFrame("Frame", nil, markerBar)
    mgrip:EnableMouse(true)
    mgrip:RegisterForDrag("LeftButton")
    mgrip.tex = mgrip:CreateTexture(nil, "ARTWORK")
    mgrip.tex:SetAllPoints()
    mgrip.tex:SetColorTexture(0.6, 0.6, 0.7, 0.35)
    mgrip:SetScript("OnDragStart", function() if not DB.bar.locked then markerBar:StartMoving() end end)
    mgrip:SetScript("OnDragStop", function()
        markerBar:StopMovingOrSizing()
        SaveMarkerBarPosition()
    end)
    Tooltip(mgrip, "World markers", "Drag to move (when unlocked).", "Drag the bottom-right corner to change rows and columns.")
    markerBar.grip = mgrip

    -- Corner handle: the width picks the column count live; on release the bar snaps to fit.
    markerBar:SetResizable(true)
    local rs = CreateFrame("Button", nil, markerBar)
    rs:SetSize(12, 12)
    rs:SetPoint("BOTTOMRIGHT", 3, -3)
    rs:SetFrameLevel(markerBar:GetFrameLevel() + 20)
    rs:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    rs:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    rs:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    rs:SetScript("OnMouseDown", function(_, btn)
        if btn ~= "LeftButton" or DB.bar.locked or InCombatLockdown() then return end
        local MS, count = MarkerSize(), #markerBar2Buttons
        local oneCol = MB_PAD * 2 + MS
        local oneRow = MB_PAD * 2 + MB_GRIP + MB_GAP + count * (MS + MB_GAP) - MB_GAP
        if markerBar.SetResizeBounds then markerBar:SetResizeBounds(oneCol, MS, oneRow, 1000)
        else
            if markerBar.SetMinResize then markerBar:SetMinResize(oneCol, MS) end
            if markerBar.SetMaxResize then markerBar:SetMaxResize(oneRow, 1000) end
        end
        markerBar.userSizing = true
        markerBar:StartSizing("BOTTOMRIGHT")
    end)
    rs:SetScript("OnMouseUp", function()
        if not markerBar.userSizing then return end
        markerBar:StopMovingOrSizing()
        markerBar.userSizing = false
        DB.markerBar.cols = MarkerColsForWidth(markerBar:GetWidth())
        SaveMarkerBarPosition()
        BRT:LayoutBar()
    end)
    Tooltip(rs, "Drag to resize", "Narrower gives more rows, down to a single column.")
    markerBar.resizer = rs
    markerBar:SetScript("OnSizeChanged", function(self, w)
        if self.userSizing and not InCombatLockdown() then
            LayoutMarkerBar(MarkerColsForWidth(w)) -- live preview while dragging
        end
    end)
    for i, m in ipairs(MARKERS) do markerBar2Buttons[i] = MarkerButton(markerBar, m.wm, m.icon, m.name, 20) end
    markerBar2Buttons[#MARKERS + 1] = MarkerButton(markerBar, nil, nil, nil, 20)
end

local function MessageButton(i)
    local b = msgButtons[i]
    if not b then
        b = BarButton("")
        b:SetScript("OnClick", function(self)
            local m = DB.messages[self.msgIndex]
            if m then Send(m.text, m.channel) end
        end)
        b:HookScript("OnEnter", function(self)
            local m = DB.messages[self.msgIndex]
            if not m then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(m.name, 1, 1, 1)
            GameTooltip:AddLine("Sends to: " .. CHANNEL_LABEL[m.channel or "AUTO"], 0.7, 0.7, 0.7)
            GameTooltip:AddLine(m.text, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", GameTooltip_Hide)
        msgButtons[i] = b
    end
    return b
end

function BRT:LayoutBar()
    if self.RefreshLook then self.RefreshLook() end
    if not bar then return end
    if InCombatLockdown() then self.layoutPending = true return end
    local bs = DB.bar
    bar:SetScale(bs.scale)
    bar:ClearAllPoints()
    bar:SetPoint(bs.point, UIParent, bs.point, bs.x, bs.y)

    local pad, gap, BH = 4, 3, 22
    local MS = IsModern() and 18 or 20

    -- Collect visible buttons in order.
    local list = { barButtons.menu }
    for _, key in ipairs({ "readycheck", "pull", "breaktimer", "roll", "groups", "stones" }) do
        if bs.show[key] then table.insert(list, barButtons[key]) else barButtons[key]:Hide() end
    end
    local n = 0
    for i, m in ipairs(DB.messages) do
        if m.onBar then
            n = n + 1
            local b = MessageButton(n)
            b.msgIndex = i
            b:SetText(m.name)
            table.insert(list, b)
        end
    end
    for i = n + 1, #msgButtons do msgButtons[i]:Hide() end

    for _, b in ipairs(list) do
        if b == barButtons.menu then b:SetWidth(26)
        else b:SetWidth(math.max(40, (b:GetFontString():GetStringWidth() or 30) + 18)) end
        b:SetHeight(BH)
    end

    local showM = bs.show.markers and not bs.markersSeparate
    for _, m in ipairs(markerButtons) do
        m:SetShown(showM)
        m:SetSize(MS, MS)
        m:ClearAllPoints()
    end

    local grip = bar.grip
    grip:SetShown(not bs.locked)
    grip:ClearAllPoints()

    if not bs.vertical then
        -- Markers stacked as a row above the buttons.
        local x0 = pad + (bs.locked and 0 or (8 + gap))
        local y = pad
        local mw = 0
        if showM then
            for i, m in ipairs(markerButtons) do
                m:SetPoint("TOPLEFT", bar, "TOPLEFT", x0 + (i - 1) * (MS + gap), -y)
            end
            mw = #markerButtons * (MS + gap) - gap
            y = y + MS + gap
        end
        local x = x0
        for _, b in ipairs(list) do
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", bar, "TOPLEFT", x, -y)
            b:Show()
            x = x + b:GetWidth() + gap
        end
        local bw = x - gap - x0
        local h = y + BH + pad
        bar:SetSize(x0 + math.max(mw, bw) + pad, h)
        grip:SetPoint("TOPLEFT", bar, "TOPLEFT", pad, -pad)
        grip:SetSize(8, h - pad * 2)
    else
        -- Markers as a 3x3 grid on top, buttons stacked below at equal width.
        local y = pad + (bs.locked and 0 or (8 + gap))
        local colW = 0
        for _, b in ipairs(list) do colW = math.max(colW, b:GetWidth()) end
        local gridW = 3 * MS + 2 * gap
        if showM then colW = math.max(colW, gridW) end
        if showM then
            local left = pad + (colW - gridW) / 2
            for i, m in ipairs(markerButtons) do
                local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
                m:SetPoint("TOPLEFT", bar, "TOPLEFT", left + col * (MS + gap), -(y + row * (MS + gap)))
            end
            y = y + math.ceil(#markerButtons / 3) * (MS + gap)
        end
        for _, b in ipairs(list) do
            b:SetWidth(colW)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", bar, "TOPLEFT", pad, -y)
            b:Show()
            y = y + BH + gap
        end
        bar:SetSize(colW + pad * 2, y - gap + pad)
        grip:SetPoint("TOPLEFT", bar, "TOPLEFT", pad, -pad)
        grip:SetSize(colW, 8)
    end
    -- Separate world marker bar.
    local sepShown = bs.show.markers and bs.markersSeparate
    markerBar:SetScale(bs.scale)
    markerBar:ClearAllPoints()
    markerBar:SetPoint(DB.markerBar.point, UIParent, DB.markerBar.point, DB.markerBar.x, DB.markerBar.y)
    markerBar:SetSize(LayoutMarkerBar())

    -- Visibility via a secure state driver so it can change in combat (the bars hold secure marker buttons).
    local leadOk = not bs.leadOnly or (IsInGroup() and InLeadRole())
    local function Rule(on)
        if not (on and leadOk) then return "hide" end
        return (bs.hideCombat and "[combat] hide; " or "") .. (bs.raidOnly and "[nogroup:raid] hide; " or "") .. "show"
    end
    if RegisterStateDriver then
        RegisterStateDriver(bar, "visibility", Rule(bs.shown))
        RegisterStateDriver(markerBar, "visibility", Rule(bs.shown and sepShown))
    else
        local base = leadOk and (not bs.raidOnly or IsInRaid()) and not (bs.hideCombat and InCombatLockdown())
        bar:SetShown(bs.shown and base)
        markerBar:SetShown(bs.shown and sepShown and base)
    end
end

ns.CreateBar = CreateBar

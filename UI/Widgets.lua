-- Themed widget constructors shared by every window.
local _, ns = ...
local FLAT, M, Skin, Reg = ns.FLAT, ns.M, ns.Skin, ns.Reg
local IsModern, Accent, SetClassicButtonState = ns.IsModern, ns.Accent, ns.SetClassicButtonState
local F_TEXT, F_HEAD, F_BTN, F_BTNHL, F_EDIT, F_TITLE = ns.F_TEXT, ns.F_HEAD, ns.F_BTN, ns.F_BTNHL, ns.F_EDIT, ns.F_TITLE
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Widgets
------------------------------------------------------------------------
local linkTargets = {}

local function Button(parent, text, w, h, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 100, h or 22)
    b.L = b:CreateTexture(nil, "BACKGROUND")
    b.L:SetPoint("TOPLEFT") b.L:SetPoint("BOTTOMLEFT") b.L:SetWidth(12)
    b.R = b:CreateTexture(nil, "BACKGROUND")
    b.R:SetPoint("TOPRIGHT") b.R:SetPoint("BOTTOMRIGHT") b.R:SetWidth(12)
    b.M = b:CreateTexture(nil, "BACKGROUND")
    b.M:SetPoint("TOPLEFT", b.L, "TOPRIGHT") b.M:SetPoint("BOTTOMRIGHT", b.R, "BOTTOMLEFT")
    b.HL = b:CreateTexture(nil, "HIGHLIGHT")
    b.HL:SetAllPoints()
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetNormalFontObject(F_BTN)
    b:SetHighlightFontObject(F_BTNHL)
    b:SetText(text)
    b:SetScript("OnMouseDown", function(self) if not IsModern() then SetClassicButtonState(self, true) end end)
    b:SetScript("OnMouseUp", function(self) if not IsModern() then SetClassicButtonState(self, false) end end)
    b:HookScript("OnEnter", function(self) if IsModern() then self:SetBackdropBorderColor(Accent()) end end)
    b:HookScript("OnLeave", function(self)
        if not IsModern() then return end
        if self.talent and self.selected then self:SetBackdropBorderColor(0.30, 0.75, 0.35, 1)
        elseif self.selected then self:SetBackdropBorderColor(Accent())
        else self:SetBackdropBorderColor(unpack(M.edge)) end
    end)
    function b:SetSelected(v) self.selected = v and true or false Skin.button(self) end
    if onClick then b:SetScript("OnClick", onClick) end
    return Reg(b, "button")
end

local function Edit(parent, w, numeric)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(w or 100, 22)
    e:SetAutoFocus(false)
    e:SetFontObject(F_EDIT)
    e:SetTextInsets(6, 6, 0, 0)
    if numeric then e:SetNumeric(true) e:SetMaxLetters(4) end
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    return Reg(e, "input")
end

local function Label(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(font or F_HEAD)
    fs:SetText(text)
    fs:SetJustifyH("LEFT")
    return fs
end

local function Check(parent, text, get, set)
    local c = CreateFrame("Button", nil, parent, "BackdropTemplate")
    c.box = c:CreateTexture(nil, "ARTWORK")
    c.box:SetAllPoints()
    c.mark = c:CreateTexture(nil, "OVERLAY")
    c.hl = c:CreateTexture(nil, "HIGHLIGHT")
    c.hl:SetAllPoints()
    c.label = Label(c, text, F_TEXT)
    c.label:SetPoint("LEFT", c, "RIGHT", 5, 0)
    c.get, c.set = get, set
    function c:Refresh()
        self.checked = (self.get and self.get()) and true or false
        self.mark:SetShown(self.checked)
    end
    c:SetScript("OnShow", c.Refresh)
    c:SetScript("OnClick", function(self)
        self.checked = not self.checked
        self.mark:SetShown(self.checked)
        if self.set then self.set(self.checked) end
    end)
    return Reg(c, "check")
end

local function Tooltip(frame, title, ...)
    local lines = { ... }
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(title, 1, 1, 1)
        for _, l in ipairs(lines) do GameTooltip:AddLine(l, nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", GameTooltip_Hide)
end

-- Shift-click item links into our edit boxes.
local lastLink, lastLinkTime
local function InsertLinkHook(link)
    if not link then return end
    if link == lastLink and GetTime() == lastLinkTime then return end
    for _, eb in ipairs(linkTargets) do
        if eb:IsVisible() and eb:HasFocus() then
            lastLink, lastLinkTime = link, GetTime()
            eb:Insert(link)
            return
        end
    end
end
if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLinkHook) end
if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLinkHook) end


-- Secure buttons: created at login, out of combat.
local function MarkerButton(parent, wm, icon, name, size)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate, BackdropTemplate")
    b:SetSize(size, size)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "worldmarker")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    if wm then
        b:SetAttribute("marker", wm)
        b:SetAttribute("action1", "set")
        b:SetAttribute("action2", "clear")
        b.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. icon)
        Tooltip(b, name .. " world marker", "Left-click: place at cursor", "Right-click: clear")
    else
        b:SetAttribute("action", "clear") -- no marker index = clear all
        b.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
        Tooltip(b, "Clear all world markers")
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture(FLAT)
    hl:SetVertexColor(1, 1, 1, 0.15)
    return Reg(b, "marker")
end

-- Themed, movable window with title bar and close button.
local function CreateWindow(globalName, titleText, w, h)
    local f = CreateFrame("Frame", globalName, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, globalName)

    f.titleBg = f:CreateTexture(nil, "BORDER")
    f.titleBg:SetPoint("TOPLEFT", 1, -1)
    f.titleBg:SetPoint("TOPRIGHT", -1, -1)
    f.titleBg:SetHeight(24)
    f.titleBg:SetColorTexture(unpack(M.title))
    f.titleLine = f:CreateTexture(nil, "ARTWORK")
    f.titleLine:SetPoint("TOPLEFT", f.titleBg, "BOTTOMLEFT")
    f.titleLine:SetPoint("TOPRIGHT", f.titleBg, "BOTTOMRIGHT")
    f.titleLine:SetHeight(1)
    f.header = f:CreateTexture(nil, "ARTWORK")
    f.header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    f.header:SetSize(300, 64)
    f.header:SetPoint("TOP", 0, 12)
    f.title = Label(f, titleText, F_TITLE)

    local close = CreateFrame("Button", nil, f)
    close.tex = close:CreateTexture(nil, "ARTWORK")
    close.tex:SetAllPoints()
    close.x = Label(close, "X", F_BTN)
    close.x:SetPoint("CENTER")
    close.HL = close:CreateTexture(nil, "HIGHLIGHT")
    close.HL:SetAllPoints()
    close:SetScript("OnClick", function() f:Hide() end)
    Reg(close, "close")
    f.close = close
    Reg(f, "window")
    return f
end

local function AccentHex()
    if not IsModern() then return "ffd100" end
    local r, g, b = Accent()
    return ("%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

-- Scrollable block of text that fills a page.
local function ScrollText(page, build)
    local sf = CreateFrame("ScrollFrame", nil, page)
    sf:SetPoint("TOPLEFT", 6, -4)
    sf:SetPoint("BOTTOMRIGHT", -6, 4)
    local child = CreateFrame("Frame", nil, sf)
    child:SetSize(10, 10)
    sf:SetScrollChild(child)
    local fs = Label(child, "", F_TEXT)
    fs:SetPoint("TOPLEFT", 4, -2)
    fs:SetJustifyV("TOP")
    fs:SetSpacing(3)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 30)))
    end)
    local function layout()
        local w = sf:GetWidth() - 12
        child:SetWidth(w)
        fs:SetWidth(w - 8)
        fs:SetText(build())
        child:SetHeight(fs:GetStringHeight() + 10)
    end
    page:SetScript("OnShow", function() layout() sf:SetVerticalScroll(0) end)
    sf:SetScript("OnSizeChanged", function() if page:IsShown() then layout() end end)
end

-- Adds a corner grip. mode "BOTTOMRIGHT" = both directions, "RIGHT" = width only.
local function MakeResizable(f, key, mode, minW, minH, maxW, maxH, onChanged)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(minW, minH, maxW, maxH)
    else
        if f.SetMinResize then f:SetMinResize(minW, minH) end
        if f.SetMaxResize then f:SetMaxResize(maxW, maxH) end
    end
    local saved = DB.windows[key]
    if saved then
        local w = math.max(minW, math.min(maxW, saved.w or minW))
        local h = math.max(minH, math.min(maxH, saved.h or minH))
        if mode == "RIGHT" then f:SetWidth(w) else f:SetSize(w, h) end
    end
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(_, btn) if btn == "LeftButton" then f:StartSizing(mode) end end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        DB.windows[key] = { w = f:GetWidth(), h = f:GetHeight() }
        if onChanged then onChanged(true) end
    end)
    Tooltip(grip, "Drag to resize")
    if onChanged then
        local pending
        f:HookScript("OnSizeChanged", function()
            if pending then return end
            pending = true
            C_Timer.After(0.05, function() pending = false onChanged(false) end)
        end)
    end
    f.resizeGrip = grip
    return grip
end

ns.linkTargets = linkTargets
ns.Button = Button
ns.Edit = Edit
ns.Label = Label
ns.Check = Check
ns.Tooltip = Tooltip
ns.MarkerButton = MarkerButton
ns.CreateWindow = CreateWindow
ns.AccentHex = AccentHex
ns.ScrollText = ScrollText
ns.MakeResizable = MakeResizable

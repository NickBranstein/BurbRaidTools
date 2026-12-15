-- Themes (Modern Dark / Forever Classic), shared fonts and the skinning registry.
local _, ns = ...
local BRT = ns.BRT
local DB
ns.OnLoad(function(db) DB = db end)


------------------------------------------------------------------------
-- Themes
------------------------------------------------------------------------
local FLAT = "Interface\\Buttons\\WHITE8X8"
local MODERN_FONT = "Fonts\\ARIALN.TTF"

local ACCENTS = {
    { key = "class",  name = "Class Color" },
    { key = "blue",   name = "Blue",   c = { 0.25, 0.6, 1 } },
    { key = "teal",   name = "Teal",   c = { 0.2, 0.85, 0.75 } },
    { key = "purple", name = "Purple", c = { 0.65, 0.45, 1 } },
    { key = "orange", name = "Orange", c = { 1, 0.55, 0.15 } },
    { key = "red",    name = "Red",    c = { 0.95, 0.3, 0.3 } },
}

local THEME_NAMES = { modern = "Modern Dark", forever = "Forever Classic" }

local M = { -- modern palette
    bg     = { 0.06, 0.06, 0.07, 0.95 },
    edge   = { 0, 0, 0, 1 },
    title  = { 0.10, 0.10, 0.12, 1 },
    btn    = { 0.13, 0.13, 0.15, 1 },
    btnSel = { 0.19, 0.19, 0.22, 1 },
    input  = { 0.03, 0.03, 0.04, 1 },
    inEdge = { 0.22, 0.22, 0.25, 1 },
}

local function IsModern() return DB.theme ~= "forever" end

local function Accent()
    for _, a in ipairs(ACCENTS) do
        if a.key == DB.accent then
            if a.key == "class" then
                local _, class = UnitClass("player")
                local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
                if cc then return cc.r, cc.g, cc.b end
                return 0.25, 0.6, 1
            end
            return unpack(a.c)
        end
    end
    return 0.25, 0.6, 1
end

-- Shared font objects; changing them restyles every string that uses them.
local F_TEXT  = CreateFont("BurbRaidToolsFontText")
local F_HEAD  = CreateFont("BurbRaidToolsFontHead")
local F_SMALL = CreateFont("BurbRaidToolsFontSmall")
local F_BTN   = CreateFont("BurbRaidToolsFontButton")
local F_BTNHL = CreateFont("BurbRaidToolsFontButtonHL")
local F_EDIT  = CreateFont("BurbRaidToolsFontEdit")
local F_TITLE = CreateFont("BurbRaidToolsFontTitle")

local function ApplyFonts()
    if IsModern() then
        local r, g, b = Accent()
        F_TEXT:SetFont(MODERN_FONT, 13, "")   F_TEXT:SetTextColor(0.9, 0.9, 0.9)
        F_HEAD:SetFont(MODERN_FONT, 13, "")   F_HEAD:SetTextColor(r, g, b)
        F_SMALL:SetFont(MODERN_FONT, 11, "")  F_SMALL:SetTextColor(0.55, 0.55, 0.58)
        F_BTN:SetFont(MODERN_FONT, 12, "")    F_BTN:SetTextColor(0.92, 0.92, 0.92)
        F_BTNHL:SetFont(MODERN_FONT, 12, "")  F_BTNHL:SetTextColor(1, 1, 1)
        F_EDIT:SetFont(MODERN_FONT, 13, "")   F_EDIT:SetTextColor(1, 1, 1)
        F_TITLE:SetFont(MODERN_FONT, 14, "")  F_TITLE:SetTextColor(1, 1, 1)
    else
        F_TEXT:CopyFontObject(GameFontHighlight)
        F_HEAD:CopyFontObject(GameFontNormal)
        F_SMALL:CopyFontObject(GameFontDisableSmall)
        F_BTN:CopyFontObject(GameFontNormal)
        F_BTNHL:CopyFontObject(GameFontHighlight)
        F_EDIT:CopyFontObject(ChatFontNormal)
        F_TITLE:CopyFontObject(GameFontNormal)
    end
    F_TEXT:SetJustifyH("LEFT")
    F_HEAD:SetJustifyH("LEFT")
    F_SMALL:SetJustifyH("LEFT")
end

local function Flat(f, bg, edge)
    f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    f:SetBackdropColor(unpack(bg))
    f:SetBackdropBorderColor(unpack(edge))
end

local function ClassicPanel(f)
    f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", tile = true, tileSize = 32,
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    f:SetBackdropColor(1, 1, 1, 1)
    f:SetBackdropBorderColor(1, 1, 1, 1)
end

local function ClassicInput(f)
    f:SetBackdrop({ bgFile = FLAT, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0, 0, 0, 0.75)
    f:SetBackdropBorderColor(0.6, 0.6, 0.6, 1)
end

local skinned = {}
local Skin = {}

local function Reg(obj, kind)
    obj.brtKind = kind
    table.insert(skinned, obj)
    if DB then Skin[kind](obj) end
    return obj
end

local BTN_TC = { L = { 0, 0.09375, 0, 0.6875 }, M = { 0.09375, 0.53125, 0, 0.6875 }, R = { 0.53125, 0.625, 0, 0.6875 } }

local function SetClassicButtonState(b, down)
    local tex = down and "Interface\\Buttons\\UI-Panel-Button-Down" or "Interface\\Buttons\\UI-Panel-Button-Up"
    for k, tc in pairs(BTN_TC) do
        b[k]:SetTexture(tex)
        b[k]:SetTexCoord(unpack(tc))
    end
end

function Skin.button(b)
    if IsModern() then
        for k in pairs(BTN_TC) do b[k]:Hide() end
        Flat(b, b.selected and M.btnSel or M.btn, M.edge)
        if b.selected then b:SetBackdropBorderColor(Accent()) end
        b.HL:SetTexture(FLAT)
        b.HL:SetVertexColor(1, 1, 1, 0.06)
        b.HL:SetBlendMode("BLEND")
        b.HL:SetTexCoord(0, 1, 0, 1)
    else
        b:SetBackdrop(nil)
        for k in pairs(BTN_TC) do b[k]:Show() end
        SetClassicButtonState(b, false)
        b.HL:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
        b.HL:SetTexCoord(0, 0.625, 0, 0.6875)
        b.HL:SetVertexColor(1, 1, 1, 1)
        b.HL:SetBlendMode("ADD")
    end
    if b.selected then b:LockHighlight() else b:UnlockHighlight() end
end

function Skin.panel(f)
    if IsModern() then Flat(f, M.bg, M.edge) else ClassicPanel(f) end
end

function Skin.window(f)
    if IsModern() then
        Flat(f, M.bg, M.edge)
        f.titleBg:Show()
        f.titleLine:Show()
        f.titleLine:SetColorTexture(Accent())
        f.header:Hide()
        f.title:ClearAllPoints()
        f.title:SetPoint("LEFT", f.titleBg, "LEFT", 10, 0)
    else
        f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", tile = true, tileSize = 32,
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 } })
        f:SetBackdropColor(1, 1, 1, 1)
        f:SetBackdropBorderColor(1, 1, 1, 1)
        f.titleBg:Hide()
        f.titleLine:Hide()
        f.header:Show()
        f.title:ClearAllPoints()
        f.title:SetPoint("TOP", f.header, "TOP", 0, -14)
    end
end

function Skin.close(c)
    if IsModern() then
        c:SetSize(20, 20)
        c.tex:Hide()
        c.x:Show()
        c.HL:SetTexture(FLAT)
        c.HL:SetVertexColor(1, 1, 1, 0.1)
        c.HL:SetBlendMode("BLEND")
        c:ClearAllPoints()
        c:SetPoint("TOPRIGHT", -2, -2)
    else
        c:SetSize(32, 32)
        c.x:Hide()
        c.tex:Show()
        c.tex:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
        c.HL:SetTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight")
        c.HL:SetVertexColor(1, 1, 1, 1)
        c.HL:SetBlendMode("ADD")
        c:ClearAllPoints()
        c:SetPoint("TOPRIGHT", -6, -6)
    end
end

function Skin.input(f)
    if IsModern() then Flat(f, M.input, M.inEdge) else ClassicInput(f) end
end

function Skin.check(c)
    c.mark:ClearAllPoints()
    if IsModern() then
        c:SetSize(14, 14)
        Flat(c, M.input, M.inEdge)
        c.box:Hide()
        c.mark:SetTexture(FLAT)
        c.mark:SetVertexColor(Accent())
        c.mark:SetPoint("TOPLEFT", 3, -3)
        c.mark:SetPoint("BOTTOMRIGHT", -3, 3)
        c.hl:SetTexture(FLAT)
        c.hl:SetVertexColor(1, 1, 1, 0.08)
        c.hl:SetBlendMode("BLEND")
    else
        c:SetSize(24, 24)
        c:SetBackdrop(nil)
        c.box:Show()
        c.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
        c.mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
        c.mark:SetVertexColor(1, 1, 1, 1)
        c.mark:SetAllPoints()
        c.hl:SetTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
        c.hl:SetVertexColor(1, 1, 1, 1)
        c.hl:SetBlendMode("ADD")
    end
    c:SetHitRectInsets(0, -((c.label:GetStringWidth() or 0) + 6), 0, 0)
end

function Skin.marker(b)
    b.icon:ClearAllPoints()
    if IsModern() then
        Flat(b, M.btn, M.edge)
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    else
        b:SetBackdrop(nil)
        b.icon:SetAllPoints()
    end
end

function Skin.statusbar(f)
    if IsModern() then
        Flat(f, M.bg, M.edge)
        f.sb:SetStatusBarTexture(FLAT)
        f.sb:SetStatusBarColor(Accent())
        f.sb:ClearAllPoints()
        f.sb:SetPoint("TOPLEFT", 1, -1)
        f.sb:SetPoint("BOTTOMRIGHT", -1, 1)
    else
        ClassicPanel(f)
        f.sb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
        f.sb:SetStatusBarColor(0.2, 0.6, 1)
        f.sb:ClearAllPoints()
        f.sb:SetPoint("TOPLEFT", 5, -5)
        f.sb:SetPoint("BOTTOMRIGHT", -5, 5)
    end
end

function BRT:ApplyTheme()
    ApplyFonts()
    for _, obj in ipairs(skinned) do Skin[obj.brtKind](obj) end
    self:LayoutBar()
    if self.RenderGroups then self.RenderGroups() end
end

ns.OnLoad(ApplyFonts)

ns.FLAT = FLAT
ns.M = M
ns.ACCENTS = ACCENTS
ns.THEME_NAMES = THEME_NAMES
ns.IsModern = IsModern
ns.Accent = Accent
ns.F_TEXT, ns.F_HEAD, ns.F_SMALL = F_TEXT, F_HEAD, F_SMALL
ns.F_BTN, ns.F_BTNHL, ns.F_EDIT, ns.F_TITLE = F_BTN, F_BTNHL, F_EDIT, F_TITLE
ns.Flat = Flat
ns.Skin = Skin
ns.Reg = Reg
ns.SetClassicButtonState = SetClassicButtonState

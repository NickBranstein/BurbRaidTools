-- Burb Raid Tools for WoW: Forever
-- Quick bar + main window for raid leading.
-- /brt -> open window      /brt help -> all commands

local ADDON = ...
local BRT = CreateFrame("Frame")
_G.BurbRaidTools = BRT
local DB

------------------------------------------------------------------------
-- Defaults
------------------------------------------------------------------------
local DEFAULT_MESSAGES = {
    { name = "Loot Rules", channel = "AUTO", onBar = true,
      text = "LOOT RULES: /roll (1-100) for MAIN SPEC, /roll 99 for OFF SPEC.\nMain spec beats off spec. First roll counts - no rerolls." },
    { name = "Discord", channel = "AUTO", onBar = true,
      text = "Join our Discord: discord.gg/your-invite-here\nVoice is required for raids - listen-only is fine." },
}

local DEFAULTS = {
    pullSec = 10,
    breakMin = 10,
    rollSec = 20,
    bossModBreak = true,
    lastSelected = 1,
    theme = "modern",
    accent = "class",
    minimap = { hide = false, angle = 215 },
    groupsDisplay = "icons",
    hsShow = true,
    totemsShow = false,
    totems = {},
    shamanTalents = {},
    reportedTalents = {},
    inspectedTalents = {},
    hsOnReadyCheck = true,
    bar = {
        shown = true, markersSeparate = false, markersVertical = false, leadOnly = true, raidOnly = false, hideCombat = false, locked = false, vertical = false, scale = 1,
        point = "CENTER", x = 0, y = -200,
        show = { readycheck = true, pull = true, breaktimer = true, roll = true, groups = true, stones = false, markers = true },
    },
    breakBar = { point = "TOP", x = 0, y = -160 },
    markerBar = { point = "CENTER", x = 0, y = -150 },
    windows = {},
    autoInvite = { enabled = false, keywords = "inv, invite", guildOnly = true, convertToRaid = true },
    autoPromote = { enabled = false, names = "" },
}

local function CopyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            CopyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local r = {}
    for k, v in pairs(t) do r[k] = DeepCopy(v) end
    return r
end

------------------------------------------------------------------------
-- Utilities
------------------------------------------------------------------------
local function Print(...)
    print("|cff33ccffBurb Raid Tools|r:", ...)
end

-- Full character name. Forever names are "First Last" (no realms); UnitName() returns
-- the first name and surname separately there, so build it the way Blizzard's NameUtil does.
local function UnitFullName(unit)
    if NameUtil and NameUtil.GetUnmodifiedUnitFullName then
        local ok, n = pcall(NameUtil.GetUnmodifiedUnitFullName, unit)
        if ok and type(n) == "string" and n ~= "" then return n end
    end
    if GetUnitName then return GetUnitName(unit, true) end
    return (UnitName(unit))
end

local function InLeadRole()
    return UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
end

local function IsAddOnLoadedSafe(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
    if IsAddOnLoaded then return IsAddOnLoaded(name) end
end

local SendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage

local CHANNELS = { "AUTO", "RAID", "RAID_WARNING", "PARTY", "GUILD", "SAY" }
local CHANNEL_LABEL = {
    AUTO = "Auto (Raid/Party)", RAID = "Raid", RAID_WARNING = "Raid Warning",
    PARTY = "Party", GUILD = "Guild", SAY = "Say",
}

local function ResolveChannel(pref)
    pref = pref or "AUTO"
    if pref == "GUILD" then return IsInGuild() and "GUILD" or nil end
    if pref == "SAY" then return "SAY" end

    local instanceOnly = LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)
        and not IsInGroup(LE_PARTY_CATEGORY_HOME)
    if instanceOnly then return "INSTANCE_CHAT" end

    if IsInRaid() then
        if pref == "RAID_WARNING" and InLeadRole() then return "RAID_WARNING" end
        if pref == "PARTY" then return "PARTY" end
        return "RAID"
    elseif IsInGroup() then
        return "PARTY"
    end
    return nil
end

local function Chunk(text)
    local out = {}
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        while #line > 255 do
            local cut = 255
            local space = line:sub(1, 255):match(".*() ")
            if space and space > 50 then cut = space - 1 end
            table.insert(out, line:sub(1, cut))
            line = line:sub(cut + 1):gsub("^%s+", "")
        end
        if line ~= "" then table.insert(out, line) end
    end
    return out
end

local function Send(text, pref)
    if not text or text == "" then return end
    local chan = ResolveChannel(pref)
    for i, line in ipairs(Chunk(text)) do
        C_Timer.After((i - 1) * 0.3, function()
            if not chan then
                Print("|cffaaaaaa(preview - not in a group)|r " .. line)
                return
            end
            local ok, err = pcall(SendChat, line, chan)
            if not ok then
                Print("|cffff5555Couldn't send message|r (chat may be blocked during boss encounters): " .. tostring(err))
            end
        end)
    end
end
BRT.Send = Send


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

-- World markers, in raid icon order. wm = world marker index, icon = raid icon texture.
local MARKERS = {
    { wm = 5, icon = 1, name = "Star" },     { wm = 6, icon = 2, name = "Circle" },
    { wm = 3, icon = 3, name = "Diamond" },  { wm = 2, icon = 4, name = "Triangle" },
    { wm = 7, icon = 5, name = "Moon" },     { wm = 1, icon = 6, name = "Square" },
    { wm = 4, icon = 7, name = "Cross" },    { wm = 8, icon = 8, name = "Skull" },
}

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

------------------------------------------------------------------------
-- Ready check / pull timer
------------------------------------------------------------------------
function BRT:ReadyCheck()
    if not IsInGroup() then Print("You need to be in a group.") return end
    if IsInRaid() and not InLeadRole() then Print("You need lead or assist to start a ready check.") return end
    BRT.myReadyCheckAt = GetTime()
    DoReadyCheck()
end

function BRT:Pull(sec)
    sec = tonumber(sec) or DB.pullSec
    if not IsInGroup() then Print("You need to be in a group.") return end
    if IsInRaid() and not InLeadRole() then Print("You need lead or assist to start a pull timer.") return end
    if C_PartyInfo and C_PartyInfo.DoCountdown then
        C_PartyInfo.DoCountdown(sec)
    else
        Send(("Pull in %d"):format(sec), "RAID_WARNING")
        self.pullTimers = self.pullTimers or {}
        for _, t in ipairs(self.pullTimers) do t:Cancel() end
        wipe(self.pullTimers)
        for _, n in ipairs({ 5, 3, 2, 1 }) do
            if n < sec then
                table.insert(self.pullTimers, C_Timer.NewTimer(sec - n, function() Send(tostring(n), "RAID_WARNING") end))
            end
        end
        table.insert(self.pullTimers, C_Timer.NewTimer(sec, function() Send(">> PULL <<", "RAID_WARNING") end))
    end
end

function BRT:CancelPull()
    if C_PartyInfo and C_PartyInfo.DoCountdown then C_PartyInfo.DoCountdown(0) end
    if self.pullTimers and #self.pullTimers > 0 then
        for _, t in ipairs(self.pullTimers) do t:Cancel() end
        wipe(self.pullTimers)
        Send("Pull cancelled!", "RAID_WARNING")
    end
end

------------------------------------------------------------------------
-- Break timer
------------------------------------------------------------------------
local breakBar

local function FormatTime(s)
    s = math.max(0, math.floor(s + 0.5))
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

local function CreateBreakBar()
    local f = CreateFrame("Frame", "BurbRaidToolsBreakBar", UIParent, "BackdropTemplate")
    f:SetSize(220, 26)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, _, x, y = self:GetPoint()
        DB.breakBar.point, DB.breakBar.x, DB.breakBar.y = p, x, y
    end)
    f:SetPoint(DB.breakBar.point, UIParent, DB.breakBar.point, DB.breakBar.x, DB.breakBar.y)
    f.sb = CreateFrame("StatusBar", nil, f)
    f.text = Label(f.sb, "", F_TEXT)
    f.text:SetPoint("CENTER")
    f:SetScript("OnMouseUp", function(_, btn) if btn == "RightButton" then BRT:CancelBreak() end end)
    f:Hide()
    return Reg(f, "statusbar")
end

-- Starts (or with 0, cancels) the break bar for every raider running DBM or BigWigs.
-- Both listen for DBM's break-timer addon message: prefix "D5", text "<tab>1<tab>BT<tab><seconds>".
-- This is the same message BigWigs' own /break sends, so it doesn't matter which boss mod you run yourself.
local function BossModBreak(min)
    if not DB.bossModBreak or not IsInGroup() then return end
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local seconds = math.max(0, math.floor(min * 60 + 0.5))
    if seconds > 3600 then
        Print("Boss mods only accept breaks up to 60 minutes, so DBM/BigWigs won't show this one.")
        return
    end
    local chan = (LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME))
        and "INSTANCE_CHAT" or (IsInRaid() and "RAID" or "PARTY")
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, "D5", ("\t1\tBT\t%d"):format(seconds), chan)
    if not ok or res == false or (type(res) == "number" and res ~= 0) then
        Print("Couldn't send the break timer to DBM/BigWigs users (addon messages are blocked during boss encounters).")
    end
end

function BRT:StartBreak(min)
    min = tonumber(min) or DB.breakMin
    if min <= 0 then return self:CancelBreak() end
    if self.breakTicker then self.breakTicker:Cancel() end

    local total = min * 60
    self.breakEnd = GetTime() + total
    self.breakWarned = (min <= 1)

    local h, m = GetGameTime()
    local back = h * 60 + m + min
    Send(("BREAK: %d min - back at %02d:%02d server time."):format(min, math.floor(back / 60) % 24, back % 60), "RAID_WARNING")
    BossModBreak(min)

    breakBar = breakBar or CreateBreakBar()
    breakBar.sb:SetMinMaxValues(0, total)
    breakBar:Show()

    local function tick()
        local left = self.breakEnd - GetTime()
        if left <= 0 then
            self.breakTicker:Cancel()
            self.breakTicker = nil
            breakBar:Hide()
            Send("Break's over - get back to your keyboard!", "RAID_WARNING")
            return
        end
        if not self.breakWarned and left <= 60 then
            self.breakWarned = true
            Send("1 minute left on break!", "RAID")
        end
        breakBar.sb:SetValue(left)
        breakBar.text:SetText("Break  " .. FormatTime(left))
    end
    self.breakTicker = C_Timer.NewTicker(0.2, tick)
    tick()
end

function BRT:CancelBreak()
    if not self.breakTicker then return end
    self.breakTicker:Cancel()
    self.breakTicker = nil
    if breakBar then breakBar:Hide() end
    Send("Break cancelled - we're starting!", "RAID_WARNING")
    BossModBreak(0)
end

------------------------------------------------------------------------
-- Loot rolls: 1-100 = main spec, 1-99 = off spec
------------------------------------------------------------------------
local function BuildRollPattern()
    local p = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    p = p:gsub("%%%d?%$?s", "\001")
    p = p:gsub("%%%d?%$?d", "\002")
    p = p:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
    p = p:gsub("\001", "(.+)")
    p = p:gsub("\002", "(%%d+)")
    return "^" .. p .. "$"
end
local ROLL_PATTERN

local function SortRolls(t)
    table.sort(t, function(a, b) return a.roll > b.roll end)
end

function BRT:StartRoll(item, sec)
    if self.roll then Print("A roll is already running. Click Roll again (or /brt endroll) to finish it.") return end
    item = item and item:gsub("^%s+", ""):gsub("%s+$", "") or ""
    sec = tonumber(sec) or DB.rollSec
    local label = item ~= "" and item or "the item"
    self.roll = { item = label, MS = {}, OS = {}, seen = {}, ends = GetTime() + sec }
    self.lastRoll = nil

    Send(("ROLL for %s: /roll = MAIN SPEC, /roll 99 = OFF SPEC. %d seconds!"):format(label, sec), "RAID_WARNING")

    local warned = sec < 10
    self.rollTicker = C_Timer.NewTicker(0.2, function()
        local left = self.roll and (self.roll.ends - GetTime()) or 0
        if not warned and left <= 5 then
            warned = true
            Send(("5 seconds left to roll on %s"):format(label), "RAID")
        end
        if left <= 0 then self:FinishRoll() end
        self:UpdateRollUI()
    end)
    self:UpdateRollUI()
end

function BRT:CancelRoll()
    if not self.roll then return end
    if self.rollTicker then self.rollTicker:Cancel() self.rollTicker = nil end
    Send(("Roll for %s cancelled."):format(self.roll.item), "RAID")
    self.roll = nil
    self:UpdateRollUI()
end

function BRT:FinishRoll()
    local r = self.roll
    if not r then return end
    if self.rollTicker then self.rollTicker:Cancel() self.rollTicker = nil end
    self.roll = nil
    SortRolls(r.MS)
    SortRolls(r.OS)

    local pool, kind = r.MS, "Main Spec"
    if #pool == 0 then pool, kind = r.OS, "Off Spec" end

    if #pool == 0 then
        Send(("No rolls for %s."):format(r.item), "RAID")
    else
        local top = pool[1].roll
        local tied = {}
        for _, e in ipairs(pool) do if e.roll == top then table.insert(tied, e.name) end end
        if #tied > 1 then
            Send(("TIE on %s (%s %d): %s - reroll!"):format(r.item, kind, top, table.concat(tied, ", ")), "RAID_WARNING")
        else
            Send(("%s wins %s with a %s roll of %d"):format(tied[1], r.item, kind, top), "RAID_WARNING")
        end
    end
    self.lastRoll = r
    self:UpdateRollUI()
end

function BRT:OnSystemMessage(msg)
    local r = self.roll
    if not r or type(msg) ~= "string" then return end
    if issecretvalue and issecretvalue(msg) then return end
    ROLL_PATTERN = ROLL_PATTERN or BuildRollPattern()
    local name, roll, lo, hi = msg:match(ROLL_PATTERN)
    if not name then return end
    roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
    if lo ~= 1 then return end
    local kind = (hi == 100 and "MS") or (hi == 99 and "OS")
    if not kind then return end
    if r.seen[name] then return end
    r.seen[name] = true
    table.insert(r[kind], { name = name, roll = roll })
    self:UpdateRollUI()
end

------------------------------------------------------------------------
-- Main window
------------------------------------------------------------------------
local main, pages, tabs = nil, {}, {}

function BRT:ShowTab(name)
    for n, p in pairs(pages) do p:SetShown(n == name) end
    for n, t in pairs(tabs) do t:SetSelected(n == name) end
    self.currentTab = name
end

function BRT:ToggleMain(tab)
    if not main then return end
    if InCombatLockdown() and main:IsProtected() then
        Print("Can't open the window during combat.")
        return
    end
    if main:IsShown() and (not tab or tab == self.currentTab) then
        main:Hide()
    else
        main:Show()
        self:ShowTab(tab or self.currentTab or "messages")
    end
end

local function BuildMessagesPage(page)
    local listBtns = {}
    local sel = DB.lastSelected or 1
    local nameEdit, chanBtn, barCheck, textEdit

    local function Current() return DB.messages[sel] end

    local function LoadSelected()
        local m = Current()
        for i, b in ipairs(listBtns) do
            local mm = DB.messages[i]
            b:SetShown(mm ~= nil)
            if mm then
                b:SetText(mm.name)
                b:SetSelected(i == sel)
            end
        end
        nameEdit:SetText(m and m.name or "")
        textEdit:SetText(m and m.text or "")
        chanBtn:SetText("Channel: " .. CHANNEL_LABEL[m and m.channel or "AUTO"])
        barCheck:Refresh()
        DB.lastSelected = sel
    end

    local function Save(silent)
        local m = Current()
        if not m then return end
        local n = nameEdit:GetText():gsub("^%s+", ""):gsub("%s+$", "")
        m.name = n ~= "" and n or "Message"
        m.text = textEdit:GetText()
        LoadSelected()
        BRT:LayoutBar()
        if not silent then Print("Saved \"" .. m.name .. "\".") end
    end

    Label(page, "Messages"):SetPoint("TOPLEFT", 10, -6)
    for i = 1, 12 do
        local b = Button(page, "", 140, 22, function()
            Save(true)
            sel = i
            LoadSelected()
        end)
        b:SetPoint("TOPLEFT", 10, -24 - (i - 1) * 25)
        listBtns[i] = b
    end
    local newBtn = Button(page, "+ New Message", 140, 22, function()
        if #DB.messages >= 12 then Print("Max 12 messages.") return end
        Save(true)
        table.insert(DB.messages, { name = "New Message", text = "", channel = "AUTO", onBar = true })
        sel = #DB.messages
        LoadSelected()
        BRT:LayoutBar()
        nameEdit:SetFocus()
        nameEdit:HighlightText()
    end)
    newBtn:SetPoint("TOPLEFT", 10, -24 - 12 * 25 - 6)

    local x = 170
    Label(page, "Button name"):SetPoint("TOPLEFT", x, -6)
    nameEdit = Edit(page, 190)
    nameEdit:SetPoint("TOPLEFT", x, -24)
    nameEdit:SetMaxLetters(24)

    chanBtn = Button(page, "Channel", 190, 22, function(self)
        local m = Current()
        if not m then return end
        local idx = 1
        for i, c in ipairs(CHANNELS) do if c == m.channel then idx = i end end
        m.channel = CHANNELS[idx % #CHANNELS + 1]
        self:SetText("Channel: " .. CHANNEL_LABEL[m.channel])
    end)
    chanBtn:SetPoint("TOPLEFT", x, -54)
    Tooltip(chanBtn, "Click to cycle the channel",
        "Auto picks Raid or Party. Raid Warning needs lead/assist (falls back to Raid).")

    barCheck = Check(page, "Show on quick bar",
        function() local m = Current() return m and m.onBar end,
        function(v) local m = Current() if m then m.onBar = v BRT:LayoutBar() end end)
    barCheck:SetPoint("LEFT", chanBtn, "RIGHT", 12, 0)

    Label(page, "Text (each line is sent as its own chat message)"):SetPoint("TOPLEFT", x, -88)
    local box = CreateFrame("Frame", nil, page, "BackdropTemplate")
    box:SetPoint("TOPLEFT", x, -106)
    box:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -10, 64)
    Reg(box, "input")
    local sf = CreateFrame("ScrollFrame", nil, box)
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -8, 8)
    textEdit = CreateFrame("EditBox", nil, sf)
    textEdit:SetMultiLine(true)
    textEdit:SetAutoFocus(false)
    textEdit:SetFontObject(F_EDIT)
    textEdit:SetWidth(370)
    box:SetScript("OnSizeChanged", function(self, w) textEdit:SetWidth(math.max(100, w - 30)) end)
    textEdit:SetMaxLetters(2000)
    textEdit:SetHeight(190)
    textEdit:SetScript("OnEscapePressed", textEdit.ClearFocus)
    textEdit:SetScript("OnCursorChanged", function(self, _, y, _, h)
        local top = sf:GetVerticalScroll()
        local view = sf:GetHeight()
        y = -y
        if y < top then sf:SetVerticalScroll(y)
        elseif y + h > top + view then sf:SetVerticalScroll(y + h - view) end
    end)
    sf:SetScrollChild(textEdit)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 20)))
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() textEdit:SetFocus() end)
    table.insert(linkTargets, textEdit)

    local saveBtn = Button(page, "Save", 80, 22, function() Save() end)
    saveBtn:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -8)
    local sendBtn = Button(page, "Send Now", 90, 22, function()
        Save(true)
        local m = Current()
        if m then Send(m.text, m.channel) end
    end)
    sendBtn:SetPoint("LEFT", saveBtn, "RIGHT", 6, 0)
    local delBtn = Button(page, "Delete", 80, 22, function()
        if not Current() then return end
        table.remove(DB.messages, sel)
        sel = math.max(1, math.min(sel, #DB.messages))
        LoadSelected()
        BRT:LayoutBar()
    end)
    delBtn:SetPoint("LEFT", sendBtn, "RIGHT", 6, 0)
    local up = Button(page, "Move Up", 80, 22, function()
        if sel > 1 then
            Save(true)
            DB.messages[sel], DB.messages[sel - 1] = DB.messages[sel - 1], DB.messages[sel]
            sel = sel - 1
            LoadSelected()
            BRT:LayoutBar()
        end
    end)
    up:SetPoint("LEFT", delBtn, "RIGHT", 6, 0)

    Label(page, "Tip: shift-click items into the text box to link them.", F_SMALL)
        :SetPoint("TOPLEFT", saveBtn, "BOTTOMLEFT", 0, -10)

    page:SetScript("OnShow", LoadSelected)
    page:SetScript("OnHide", function() Save(true) end)
end

local rollItemEdit, rollStatus, rollResults

function BRT:UpdateRollUI()
    if not rollStatus then return end
    local r = self.roll or self.lastRoll
    if self.roll then
        rollStatus:SetText(("Rolling for %s  -  %ds left"):format(self.roll.item, math.max(0, math.ceil(self.roll.ends - GetTime()))))
    elseif self.lastRoll then
        rollStatus:SetText("Last roll: " .. self.lastRoll.item)
    else
        rollStatus:SetText("No roll running.")
    end
    if not r then rollResults:SetText("") return end
    local ms, os = DeepCopy(r.MS), DeepCopy(r.OS)
    SortRolls(ms)
    SortRolls(os)
    local lines = { "|cff40d84aMain Spec (1-100)|r" }
    for i, e in ipairs(ms) do if i <= 12 then table.insert(lines, ("   %d   %s"):format(e.roll, e.name)) end end
    if #ms == 0 then table.insert(lines, "   -") end
    table.insert(lines, "|cff66ccffOff Spec (1-99)|r")
    for i, e in ipairs(os) do if i <= 12 then table.insert(lines, ("   %d   %s"):format(e.roll, e.name)) end end
    if #os == 0 then table.insert(lines, "   -") end
    rollResults:SetText(table.concat(lines, "\n"))
end

local function BuildRollsPage(page)
    Label(page, "Item (shift-click an item into this box, or leave blank)"):SetPoint("TOPLEFT", 10, -6)
    rollItemEdit = Edit(page, 360)
    rollItemEdit:SetPoint("TOPLEFT", 10, -24)
    rollItemEdit:SetMaxLetters(255)
    table.insert(linkTargets, rollItemEdit)

    Label(page, "Seconds"):SetPoint("TOPLEFT", 384, -6)
    local secEdit = Edit(page, 50, true)
    secEdit:SetPoint("TOPLEFT", 384, -24)
    secEdit:SetScript("OnShow", function(self) self:SetText(DB.rollSec) end)
    secEdit:SetScript("OnTextChanged", function(self)
        local v = tonumber(self:GetText())
        if v and v > 0 then DB.rollSec = v end
    end)

    local start = Button(page, "Start Roll", 110, 24, function() BRT:StartRoll(rollItemEdit:GetText(), DB.rollSec) end)
    start:SetPoint("TOPLEFT", 10, -56)
    local finish = Button(page, "End Now", 90, 24, function() BRT:FinishRoll() end)
    finish:SetPoint("LEFT", start, "RIGHT", 6, 0)
    local cancel = Button(page, "Cancel", 80, 24, function() BRT:CancelRoll() end)
    cancel:SetPoint("LEFT", finish, "RIGHT", 6, 0)
    local clear = Button(page, "Clear Item", 90, 24, function() rollItemEdit:SetText("") end)
    clear:SetPoint("LEFT", cancel, "RIGHT", 6, 0)

    rollStatus = Label(page, "", F_TEXT)
    rollStatus:SetPoint("TOPLEFT", 10, -94)
    rollResults = Label(page, "", F_TEXT)
    rollResults:SetPoint("TOPLEFT", 10, -116)
    rollResults:SetJustifyV("TOP")

    local rules = Label(page,
        "/roll (1-100) = main spec, /roll 99 = off spec. Highest main spec wins; off spec only wins if nobody rolled main spec.\nOnly each player's first roll counts. Ties are announced for a reroll.",
        F_SMALL)
    rules:SetPoint("BOTTOMLEFT", 10, 8)
    rules:SetWidth(540)

    page:SetScript("OnShow", function() BRT:UpdateRollUI() end)
end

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
        holder:SetFrameStrata(main:GetFrameStrata())
        holder:SetFrameLevel(main:GetFrameLevel() + 20)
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

local function BuildSettingsPage(page)
    local bs = DB.bar

    -- Left column: quick bar
    Label(page, "Quick Bar"):SetPoint("TOPLEFT", 10, -6)
    local y = -28
    local function Row(text, get, set, indent)
        local c = Check(page, text, get, set)
        c:SetPoint("TOPLEFT", 12 + (indent or 0), y)
        y = y - 26
        return c
    end
    local subs = {}
    local function UpdSubs()
        for _, c in ipairs(subs) do c:SetAlpha(bs.shown and 1 or 0.45) end
    end
    Row("Show quick bar", function() return bs.shown end, function(v) bs.shown = v BRT:LayoutBar() UpdSubs() end)
    subs[#subs + 1] = Row("Only show as raid lead or assist", function() return bs.leadOnly end, function(v) bs.leadOnly = v BRT:LayoutBar() end, 20)
    subs[#subs + 1] = Row("Only show in a raid", function() return bs.raidOnly end, function(v) bs.raidOnly = v BRT:LayoutBar() end, 20)
    subs[#subs + 1] = Row("Hide in combat", function() return bs.hideCombat end, function(v) bs.hideCombat = v BRT:LayoutBar() end, 20)
    page:HookScript("OnShow", UpdSubs)
    Row("Lock position", function() return bs.locked end, function(v) bs.locked = v BRT:LayoutBar() end)
    Row("Vertical layout", function() return bs.vertical end, function(v) bs.vertical = v BRT:LayoutBar() end)
    y = y - 8
    Label(page, "Buttons to show"):SetPoint("TOPLEFT", 10, y)
    y = y - 22
    for _, it in ipairs({ { "readycheck", "Ready Check" }, { "pull", "Pull Timer" }, { "breaktimer", "Break Timer" },
        { "roll", "Start Roll" }, { "groups", "Raid Groups" }, { "stones", "Healthstones" }, { "markers", "World Markers" } }) do
        local key = it[1]
        Row(it[2], function() return bs.show[key] end, function(v) bs.show[key] = v BRT:LayoutBar() end)
    end
    local sepRow = Row("Markers on their own movable bar", function() return bs.markersSeparate end,
        function(v) bs.markersSeparate = v BRT:LayoutBar() end, 20)
    local mvRow = Row("Vertical marker bar", function() return bs.markersVertical end,
        function(v) bs.markersVertical = v BRT:LayoutBar() end, 40)
    -- only meaningful when the markers have their own bar
    local function UpdMarkerSub() mvRow:SetAlpha(bs.markersSeparate and 1 or 0.45) end
    sepRow:HookScript("OnClick", UpdMarkerSub)
    page:HookScript("OnShow", UpdMarkerSub)
    Label(page, "Message buttons: tick \"Show on quick bar\"\non the Messages tab.", F_SMALL):SetPoint("TOPLEFT", 12, y - 4)

    -- Right column: look
    local x = 300
    Label(page, "Appearance"):SetPoint("TOPLEFT", x, -6)
    local themeBtn = Button(page, "", 200, 22, function(self)
        DB.theme = IsModern() and "forever" or "modern"
        BRT:ApplyTheme()
    end)
    themeBtn:SetPoint("TOPLEFT", x, -28)
    local accentBtn = Button(page, "", 200, 22, function()
        local idx = 1
        for i, a in ipairs(ACCENTS) do if a.key == DB.accent then idx = i end end
        DB.accent = ACCENTS[idx % #ACCENTS + 1].key
        BRT:ApplyTheme()
    end)
    accentBtn:SetPoint("TOPLEFT", x, -56)
    local dispBtn
    local function RefreshLook()
        themeBtn:SetText("Theme: " .. THEME_NAMES[IsModern() and "modern" or "forever"])
        local name = "Class Color"
        for _, a in ipairs(ACCENTS) do if a.key == DB.accent then name = a.name end end
        accentBtn:SetText("Accent: " .. name)
        accentBtn:SetShown(IsModern())
        dispBtn:SetText("Group buffs: " .. (DB.groupsDisplay == "words" and "Words" or "Icons"))
    end
    BRT.RefreshLook = RefreshLook

    local mm = Check(page, "Show minimap icon",
        function() return not DB.minimap.hide end,
        function(v) DB.minimap.hide = not v BRT:UpdateMinimapButton() end)
    mm:SetPoint("TOPLEFT", x + 2, -90)
    dispBtn = Button(page, "", 200, 22, function(self)
        DB.groupsDisplay = DB.groupsDisplay == "words" and "icons" or "words"
        BRT:ApplyTheme()
    end)
    dispBtn:SetPoint("TOPLEFT", x, -118)

    Label(page, "Quick bar scale"):SetPoint("TOPLEFT", x, -150)
    local scaleText = Label(page, "", F_TEXT)
    scaleText:SetPoint("TOPLEFT", x + 74, -174)
    local function UpdScale() scaleText:SetText(("%.0f%%"):format(bs.scale * 100)) end
    local minus = Button(page, "-", 30, 22, function()
        bs.scale = math.max(0.5, bs.scale - 0.1) UpdScale() BRT:LayoutBar()
    end)
    minus:SetPoint("TOPLEFT", x, -170)
    Button(page, "+", 30, 22, function()
        bs.scale = math.min(2, bs.scale + 0.1) UpdScale() BRT:LayoutBar()
    end):SetPoint("LEFT", minus, "RIGHT", 4, 0)
    Button(page, "Reset Bar Position", 150, 22, function()
        bs.point, bs.x, bs.y = "CENTER", 0, -200
        BRT:LayoutBar()
    end):SetPoint("TOPLEFT", x, -202)

    local help = Label(page,
        "Drag the quick bar by its grip when unlocked.\n\nQuick bar clicks:\n  Pull / Break: left = start, right = cancel\n  Roll: left = start or end, right = Rolls tab\n  Gear: open this window\n\nMinimap icon: left-click window,\nright-click quick bar, drag to move.",
        F_SMALL)
    help:SetPoint("TOPLEFT", x, -236)
    help:SetWidth(210)

    -- Third column: auto-invite and auto-promote
    local ai, ap = DB.autoInvite, DB.autoPromote
    local x3 = 520
    Label(page, "Auto-invite"):SetPoint("TOPLEFT", x3, -6)
    Check(page, "Invite people who whisper a keyword", function() return ai.enabled end,
        function(v) ai.enabled = v end):SetPoint("TOPLEFT", x3 + 2, -28)
    Label(page, "Keywords (comma-separated, whole message)", F_SMALL):SetPoint("TOPLEFT", x3, -56)
    local kw = Edit(page, 200)
    kw:SetPoint("TOPLEFT", x3, -72)
    kw:SetMaxLetters(100)
    kw:SetScript("OnShow", function(self) self:SetText(ai.keywords or "") end)
    kw:SetScript("OnTextChanged", function(self) ai.keywords = self:GetText() end)
    Check(page, "Guild members only", function() return ai.guildOnly end,
        function(v) ai.guildOnly = v end):SetPoint("TOPLEFT", x3 + 2, -102)
    Check(page, "Turn the party into a raid when full", function() return ai.convertToRaid end,
        function(v) ai.convertToRaid = v end):SetPoint("TOPLEFT", x3 + 2, -128)

    Label(page, "Auto-promote to assist"):SetPoint("TOPLEFT", x3, -166)
    Check(page, "Promote these players when they join", function() return ap.enabled end,
        function(v) ap.enabled = v if v then BRT:AutoPromote() end end):SetPoint("TOPLEFT", x3 + 2, -188)
    Label(page, "Names (one per line)", F_SMALL):SetPoint("TOPLEFT", x3, -216)
    local box = CreateFrame("Frame", nil, page, "BackdropTemplate")
    box:SetPoint("TOPLEFT", x3, -232)
    box:SetSize(200, 120)
    Reg(box, "input")
    local sf = CreateFrame("ScrollFrame", nil, box)
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -6, 6)
    local names = CreateFrame("EditBox", nil, sf)
    names:SetMultiLine(true)
    names:SetAutoFocus(false)
    names:SetFontObject(F_EDIT)
    names:SetWidth(186)
    names:SetHeight(108)
    names:SetMaxLetters(1000)
    names:SetScript("OnEscapePressed", names.ClearFocus)
    names:SetScript("OnShow", function(self) self:SetText(ap.names or "") end)
    names:SetScript("OnTextChanged", function(self, user) if user then ap.names = self:GetText() end end)
    names:SetScript("OnEditFocusLost", function() BRT:AutoPromote() end)
    sf:SetScrollChild(names)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 20)))
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() names:SetFocus() end)
    Label(page, "Needs raid leader. Full name (First Last),\nor just a first name if it's unique in the raid.", F_SMALL):SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -4)

    page:HookScript("OnShow", function() UpdScale() RefreshLook() end)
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
    Reg(f, "window")
    return f
end

------------------------------------------------------------------------
-- Features and Changelog tabs
------------------------------------------------------------------------
-- Add newest entries at the top.
local CHANGELOG = {
    { version = "1.0 (beta)", notes = {
        "First beta release.",
    } },
}

local FEATURES = {
    { "Quick bar", {
        "Small movable bar: ready check, pull, break, roll, Raid Groups, healthstones, message buttons and world markers.",
        "Pick which buttons show, horizontal or vertical layout, scale, lock, and an option to only show it in a raid.",
    } },
    { "Messages", {
        "Up to 12 saved messages (loot rules, Discord, etc.) sent with one click.",
        "Each message picks its channel: Auto, Raid, Raid Warning, Party, Guild or Say.",
    } },
    { "Loot rolls", {
        "Start a timed roll for an item: /roll = main spec, /roll 99 = off spec.",
        "Announces the winner (main spec beats off spec), calls ties, first roll counts.",
    } },
    { "Timers and markers", {
        "Ready check, pull timer and break timer with a countdown bar and raid announcements.",
        "Optional DBM / BigWigs break bar. World marker buttons (left-click place, right-click clear).",
    } },
    { "Raid Groups", {
        "All 8 groups with class colors, raid lead / assist / master looter icons.",
        "Raid-wide and per-group buff coverage using real spell icons (or short words).",
        "Talent-dependent buffs are confirmed through Burb Raid Tools reports, or by inspecting players who don't have the addon (like View Talents).",
        "Move and swap players live, or plan moves first and apply them all at once.",
        "Preview mode with a sample raid: /brt groups preview",
    } },
    { "Invites and assists", {
        "Auto-invite anyone who whispers a keyword (default: inv, invite), optionally guild members only.",
        "Turns a full party into a raid automatically. Auto-promote a list of names to assist when they join.",
    } },
    { "Master looter", {
        "Right-click a player in Raid Groups to make them master looter (raid leader only).",
    } },
    { "Healthstones", {
        "Quiet check of who has a healthstone - runs on your ready check or when you click the button.",
        "Players need Burb Raid Tools to report; others show a grey question mark.",
    } },
    { "Totem assignments", {
        "Plan each shaman's Earth, Fire, Water and Air totem with talent-aware auto-suggest.",
        "Warnings for duplicate or missing raid-wide totems. Post to raid or whisper each shaman.",
    } },
    { "Look and feel", {
        "Modern Dark or Forever Classic theme, accent colors, minimap button.",
    } },
    { "Slash commands", {
        "/brt help lists everything. Common ones: /brt, /brt groups, /brt totems, /brt hs, /brt pull, /brt break, /brt roll.",
    } },
}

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

local function BuildFeaturesPage(page)
    ScrollText(page, function()
        local hex, out = AccentHex(), {}
        for _, sec in ipairs(FEATURES) do
            table.insert(out, "|cff" .. hex .. sec[1] .. "|r")
            for _, line in ipairs(sec[2]) do table.insert(out, "  -  " .. line) end
            table.insert(out, " ")
        end
        return table.concat(out, "\n")
    end)
end

local function BuildChangelogPage(page)
    ScrollText(page, function()
        local hex, out = AccentHex(), {}
        for _, e in ipairs(CHANGELOG) do
            table.insert(out, "|cff" .. hex .. "v" .. e.version .. "|r")
            for _, line in ipairs(e.notes) do table.insert(out, "  -  " .. line) end
            table.insert(out, " ")
        end
        return table.concat(out, "\n")
    end)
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

local TAB_W = { messages = 96, rolls = 92, timers = 126, settings = 86, features = 86, changelog = 92 }

local function CreateMain()
    main = CreateWindow("BurbRaidToolsFrame", "Burb Raid Tools  |cffffb347v1 beta|r", 760, 520)
    MakeResizable(main, "main", "BOTTOMRIGHT", 760, 520, 1400, 1000)

    -- Tab row order. "groups" is a button that opens the separate Raid Groups window.
    local defs = {
        { "messages", "Messages", BuildMessagesPage },
        { "rolls", "Loot Rolls", BuildRollsPage },
        { "timers", "Timers & Markers", BuildTimersPage },
        { "groups", "Raid Groups" },
        { "settings", "Settings", BuildSettingsPage },
        { "features", "Features", BuildFeaturesPage },
        { "changelog", "Changelog", BuildChangelogPage },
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

------------------------------------------------------------------------
-- Quick bar
------------------------------------------------------------------------
local bar
local barButtons = {}
local msgButtons = {}
local markerButtons = {}
local markerBar
local markerBar2Buttons = {}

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
        else BRT:StartRoll(rollItemEdit and rollItemEdit:GetText() or "", DB.rollSec) end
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
        local p, _, _, x, y = markerBar:GetPoint()
        DB.markerBar.point, DB.markerBar.x, DB.markerBar.y = p, x, y
    end)
    Tooltip(mgrip, "World markers", "Drag to move (when unlocked).")
    markerBar.grip = mgrip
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
    -- Separate world marker minibar: a row, or a column if "Vertical marker bar" is on.
    local sepShown = bs.show.markers and bs.markersSeparate
    do
        local mgrip = markerBar.grip
        markerBar:SetScale(bs.scale)
        markerBar:ClearAllPoints()
        markerBar:SetPoint(DB.markerBar.point, UIParent, DB.markerBar.point, DB.markerBar.x, DB.markerBar.y)
        mgrip:SetShown(not bs.locked)
        mgrip:ClearAllPoints()
        local n = #markerBar2Buttons
        local lead = bs.locked and 0 or (8 + gap)
        for i, m in ipairs(markerBar2Buttons) do
            m:SetSize(MS, MS)
            m:ClearAllPoints()
            if bs.markersVertical then
                m:SetPoint("TOPLEFT", markerBar, "TOPLEFT", pad, -(pad + lead + (i - 1) * (MS + gap)))
            else
                m:SetPoint("TOPLEFT", markerBar, "TOPLEFT", pad + lead + (i - 1) * (MS + gap), -pad)
            end
        end
        local len = n * (MS + gap) - gap
        if bs.markersVertical then
            markerBar:SetSize(MS + pad * 2, pad * 2 + lead + len)
            mgrip:SetPoint("TOPLEFT", markerBar, "TOPLEFT", pad, -pad)
            mgrip:SetSize(MS, 8)
        else
            markerBar:SetSize(pad * 2 + lead + len, MS + pad * 2)
            mgrip:SetPoint("TOPLEFT", markerBar, "TOPLEFT", pad, -pad)
            mgrip:SetSize(8, MS)
        end
    end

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

------------------------------------------------------------------------
-- Minimap button (no libraries needed)
------------------------------------------------------------------------
local mmButton
local ICON_PATH = "Interface\\AddOns\\BurbRaidTools\\Media\\icon"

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

------------------------------------------------------------------------
-- Raid Groups panel: who is in which group and which buffs they cover
------------------------------------------------------------------------
local function SpellIcon(id, fallback)
    local tex
    if C_Spell and C_Spell.GetSpellTexture then tex = C_Spell.GetSpellTexture(id)
    elseif GetSpellTexture then tex = GetSpellTexture(id) end
    return tex or ("Interface\\Icons\\" .. fallback)
end

-- talent = needs a talent/spec, so class alone can't confirm it.
local RAID_BUFFS = {
    { name = "Battle Shout",       short = "Shout",       id = 6673,  icon = "Ability_Warrior_BattleShout",      class = "WARRIOR" },
    { name = "Trueshot Aura",      short = "Trueshot",    id = 19506, icon = "Ability_TrueShot",                 class = "HUNTER", talent = "trueshot" },
    { name = "Leader of the Pack", short = "LotP",        id = 17007, icon = "Spell_Nature_UnyeildingStamina",   class = "DRUID", talent = "lotp" },
    { name = "Moonkin Aura",       short = "Moonkin",     id = 24907, icon = "Spell_Nature_MoonGlow",            class = "DRUID", talent = "moonkin" },
    { totem = "windfury", note = "Doesn't stack with Flametongue Totem.", name = "Windfury Totem",     short = "Windfury",    id = 8512,  icon = "Spell_Nature_Windfury",            class = "SHAMAN" },
    { totem = "soe", name = "Strength of Earth Totem", short = "SoE",    id = 8075,  icon = "Spell_Nature_EarthBindTotem",      class = "SHAMAN" },
    { totem = "goa", name = "Grace of Air Totem", short = "GoA",         id = 8835,  icon = "Spell_Nature_InvisibilityTotem",   class = "SHAMAN" },
    { totem = "flametongue", note = "Doesn't stack with Windfury Totem.", name = "Flametongue Totem",  short = "Flametongue", id = 8227,  icon = "Spell_Nature_GuardianWard",        class = "SHAMAN" },
    { totem = "fireres", name = "Fire Resistance Totem",   short = "Fire Res",   id = 8184,  icon = "Spell_FireResistanceTotem_01",  class = "SHAMAN" },
    { totem = "frostres", name = "Frost Resistance Totem",  short = "Frost Res",  id = 8181,  icon = "Spell_FrostResistanceTotem_01", class = "SHAMAN" },
    { totem = "natureres", name = "Nature Resistance Totem", short = "Nature Res", id = 10595, icon = "Spell_Nature_NatureResistanceTotem", class = "SHAMAN" },
    { name = "Power Word: Fortitude", short = "Fort",     id = 1243,  icon = "Spell_Holy_WordFortitude",         class = "PRIEST" },
    { name = "Mark of the Wild",   short = "MotW",        id = 1126,  icon = "Spell_Nature_Regeneration",        class = "DRUID" },
    { name = "Arcane Intellect",   short = "AI",          id = 1459,  icon = "Spell_Holy_MagicalSentry",         class = "MAGE" },
    { name = "Blessing of Kings",  short = "Kings",       id = 20217, icon = "Spell_Magic_MageArmor",            class = "PALADIN", talent = "kings" },
    { name = "Blessing of Might",  short = "Might",       id = 19740, icon = "Spell_Holy_FistOfJustice",         class = "PALADIN" },
    { name = "Blessing of Wisdom", short = "Wisdom",      id = 19742, icon = "Spell_Holy_SealOfWisdom",          class = "PALADIN" },
}

local GROUP_BUFFS = {
    { name = "Devotion Aura",       short = "Devo",        id = 465,   icon = "Spell_Holy_DevotionAura",          class = "PALADIN" },
    { name = "Retribution Aura",    short = "Ret",         id = 7294,  icon = "Spell_Holy_AuraOfLight",           class = "PALADIN" },
    { name = "Concentration Aura",  short = "Conc",        id = 19746, icon = "Spell_Holy_MindSooth",             class = "PALADIN", talent = "conc" },
    { totem = "manaspring", name = "Mana Spring Totem",   short = "Mana Spring", id = 5675,  icon = "Spell_Nature_ManaRegenTotem",      class = "SHAMAN" },
    { totem = "healingstream", name = "Healing Stream Totem", short = "Heal Stream", id = 5394, icon = "INV_Spear_04",                     class = "SHAMAN" },
    { totem = "stoneskin", name = "Stoneskin Totem",     short = "Stoneskin",   id = 8071,  icon = "Spell_Nature_StoneSkinTotem",      class = "SHAMAN" },
    { totem = "tremor", name = "Tremor Totem",        short = "Tremor",      id = 8143,  icon = "Spell_Nature_TremorTotem",         class = "SHAMAN" },
    { totem = "manatide", name = "Mana Tide Totem",     short = "Mana Tide",   id = 16190, icon = "Spell_Frost_SummonWaterElemental", class = "SHAMAN", talent = "tide" },
    { totem = "grounding", name = "Grounding Totem",     short = "Grounding",   id = 8177,  icon = "Spell_Nature_GroundingTotem",      class = "SHAMAN" },
    { totem = "windwall", name = "Windwall Totem",      short = "Windwall",    id = 15107, icon = "Spell_Nature_EarthBind",           class = "SHAMAN" },
    { totem = "poison", name = "Poison Cleansing Totem",  short = "Poison Cleanse",  id = 8166, icon = "Spell_Nature_PoisonCleansingTotem",  class = "SHAMAN" },
    { totem = "disease", name = "Disease Cleansing Totem", short = "Disease Cleanse", id = 8170, icon = "Spell_Nature_DiseaseCleansingTotem", class = "SHAMAN" },
    { name = "Blood Pact",          short = "Blood Pact",  id = 6307,  icon = "Spell_Shadow_BloodBoil",           class = "WARLOCK" },
    { name = "Aspect of the Pack",  short = "Pack",        id = 13159, icon = "Ability_Mount_WhiteTiger",         class = "HUNTER" },
    { name = "Vampiric Embrace",    short = "VE",          id = 15286, icon = "Spell_Shadow_UnsummonBuilding",    class = "PRIEST", talent = "ve" },
}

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

local G = { preview = false, plan = nil, members = {} }
local gwin, ghost
local groupFrames = {}
local badges, nBadges = {}, 0

local function ClassColor(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.8, 0.8, 0.8
end

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

local function ShortName(name)
    if Ambiguate then return Ambiguate(name, "none") end
    return name
end

local function IsMe(m)
    if G.preview or not m then return false end
    if m.unit and UnitIsUnit and UnitIsUnit(m.unit, "player") then return true end
    local me = UnitFullName("player")
    return me ~= nil and ShortName(m.name) == ShortName(me)
end

local function EG(m) -- effective group: planned group if planning, else real group
    return (G.plan and G.plan[m.name]) or m.group
end

local function GStatus(text)
    if gwin then gwin.status:SetText(text or "") end
end

local function CollectMembers()
    local list = {}
    if G.preview then
        for _, p in ipairs(G.previewRoster) do
            table.insert(list, { name = p.name, class = p.class, group = p.group, rank = p.rank or 0, online = true, preview = p,
                isML = (p.name == G.previewML) })
        end
    elseif IsInRaid() then
        for i = 1, GetNumGroupMembers() do
            local name, rank, subgroup, _, _, class, _, online, _, _, isML = GetRaidRosterInfo(i)
            if name and not (issecretvalue and issecretvalue(name)) then
                table.insert(list, { name = name, class = class, group = subgroup, rank = rank or 0, online = online, index = i, isML = isML, unit = "raid" .. i })
            end
        end
    else
        local units = { "player" }
        if IsInGroup() then for i = 1, 4 do table.insert(units, "party" .. i) end end
        for _, u in ipairs(units) do
            if UnitExists(u) then
                local _, class = UnitClass(u)
                table.insert(list, { name = UnitFullName(u) or "?", class = class, group = 1,
                    rank = UnitIsGroupLeader(u) and 2 or 0, online = UnitIsConnected(u), unit = u })
            end
        end
    end
    return list
end

local function GroupCount(k)
    local n = 0
    for _, m in ipairs(G.members) do if EG(m) == k then n = n + 1 end end
    return n
end

local function PendingMoves()
    local n = 0
    if G.plan then
        for _, m in ipairs(G.members) do
            if G.plan[m.name] and G.plan[m.name] ~= m.group then n = n + 1 end
        end
    end
    return n
end

local function CanEditLive()
    if G.preview then return true end
    if not IsInRaid() then return false, "You need to be in a raid to move players (try Preview)." end
    if not InLeadRole() then return false, "You need raid lead or assist to move players." end
    if InCombatLockdown() then return false, "Can't move players in combat." end
    return true
end

-- Badges (icon or word chips), pooled and reused every render.
local function Badge(parent)
    nBadges = nBadges + 1
    local b = badges[nBadges]
    if not b then
        b = CreateFrame("Frame", nil, parent, "BackdropTemplate")
        b:EnableMouse(true)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.text = b:CreateFontString(nil, "OVERLAY")
        b.text:SetFontObject(F_SMALL)
        b.text:SetPoint("LEFT", 4, 0)
        b.star = b:CreateFontString(nil, "OVERLAY")
        b.star:SetFontObject(F_SMALL)
        b.star:SetText("*")
        b.star:SetTextColor(1, 0.82, 0)
        b:SetScript("OnEnter", function(self)
            local buff = self.buff
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(buff.name, 1, 1, 1)
            GameTooltip:AddLine((self.scope == "raid" and "Raid-wide" or "Group only") .. " - from " .. ClassName(buff.class), 0.7, 0.7, 0.7)
            if buff.note then GameTooltip:AddLine(buff.note, 1, 0.7, 0.3, true) end
            local where = self.scope == "raid" and "in the raid" or "in this group"
            if self.state == "yes" then
                GameTooltip:AddLine("Covered", 0.4, 0.9, 0.4)
            elseif self.state == "maybe" then
                GameTooltip:AddLine("* Possible: there's a " .. ClassName(buff.class) .. " " .. where .. ", but their talents are unknown.", 1, 0.8, 0.35, true)
                GameTooltip:AddLine("They need Burb Raid Tools to report talents.", 0.6, 0.6, 0.6, true)
            elseif buff.talent then
                GameTooltip:AddLine("Not covered - no " .. ClassName(buff.class) .. " with this talent " .. where .. ".", 0.9, 0.4, 0.4, true)
            else
                GameTooltip:AddLine("No " .. ClassName(buff.class) .. " " .. where, 0.9, 0.4, 0.4)
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        badges[nBadges] = b
    end
    b:SetParent(parent)
    b:SetFrameLevel(parent:GetFrameLevel() + 2)
    b:ClearAllPoints()
    b:Show()
    return b
end

local function ResetBadges()
    for i = 1, #badges do badges[i]:Hide() end
    nBadges = 0
end

-- state: "yes" = covered, "maybe" = class present but talents unknown, nil = not covered
local function StyleBadge(b, buff, state, scope)
    local on, maybe = state == "yes", state == "maybe"
    b.buff, b.state, b.scope = buff, state, scope
    b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    b.star:ClearAllPoints()
    b.star:SetShown(maybe)
    if DB.groupsDisplay == "words" then
        b.icon:Hide()
        b.text:Show()
        b.text:SetText(buff.short)
        if on then b.text:SetTextColor(0.6, 0.9, 0.62)
        elseif maybe then b.text:SetTextColor(1, 0.8, 0.35)
        else b.text:SetTextColor(0.38, 0.38, 0.4) end
        local w = b.text:GetStringWidth() + 8
        if maybe then
            b.star:SetPoint("LEFT", b.text, "RIGHT", 1, 0)
            w = w + 6
        end
        b:SetSize(w, 16)
    else
        local size = scope == "raid" and 24 or 20
        b.text:Hide()
        b.icon:Show()
        b.icon:SetTexture(SpellIcon(buff.id, buff.icon))
        b.icon:SetDesaturated(not (on or maybe))
        b.icon:SetAlpha(on and 1 or (maybe and 0.75 or 0.35))
        b.star:SetPoint("TOPRIGHT", 1, 3)
        b:SetSize(size, size)
    end
    if on then
        b:SetBackdropColor(0.12, 0.23, 0.14, 1)
        b:SetBackdropBorderColor(0.25, 0.55, 0.3, 1)
    elseif maybe then
        b:SetBackdropColor(0.22, 0.18, 0.07, 1)
        b:SetBackdropBorderColor(0.6, 0.47, 0.15, 1)
    else
        b:SetBackdropColor(0.07, 0.07, 0.08, 1)
        b:SetBackdropBorderColor(0, 0, 0, 1)
    end
end

-- Lay badges left to right, wrapping at width. Returns height used.
local function Flow(list, parent, x, y, width, gap)
    local cx, cy, rowH = 0, 0, 0
    for _, b in ipairs(list) do
        local w, h = b:GetWidth(), b:GetHeight()
        if cx > 0 and cx + w > width then
            cx, cy, rowH = 0, cy + rowH + gap, 0
        end
        b:SetPoint("TOPLEFT", parent, "TOPLEFT", x + cx, -(y + cy))
        cx = cx + w + gap
        rowH = math.max(rowH, h)
    end
    return #list > 0 and (cy + rowH) or 0
end

-- Master looter -------------------------------------------------------
local LOOT_NAMES = {
    [0] = "Free for All", [1] = "Round Robin", [2] = "Master Looter", [3] = "Group Loot",
    [4] = "Need Before Greed", [5] = "Personal Loot",
    freeforall = "Free for All", roundrobin = "Round Robin", master = "Master Looter", group = "Group Loot",
    needbeforegreed = "Need Before Greed", personalloot = "Personal Loot",
}

local function GetLootInfo()
    if G.preview then return "Master Looter", true end
    local method
    if C_PartyInfo and C_PartyInfo.GetLootMethod then method = C_PartyInfo.GetLootMethod()
    elseif GetLootMethod then method = GetLootMethod() end
    local isMaster = (method == "master") or (method == 2)
        or (Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter ~= nil and method == Enum.LootMethod.Masterlooter)
    return LOOT_NAMES[method] or tostring(method or "Unknown"), isMaster
end

local Render -- forward

local function SetMasterLooter(m)
    if not m then return end
    local who = ShortName(m.name)
    if G.preview then
        G.previewML = m.name
        GStatus(who .. " is now master looter (preview).")
        Render()
        return
    end
    if not IsInGroup() then GStatus("You need to be in a group.") return end
    if not UnitIsGroupLeader("player") then GStatus("Only the raid leader can change the master looter.") return end
    local ok, res
    if C_PartyInfo and C_PartyInfo.SetLootMethod and Enum and Enum.LootMethod and Enum.LootMethod.Masterlooter then
        ok, res = pcall(C_PartyInfo.SetLootMethod, Enum.LootMethod.Masterlooter, m.name)
    elseif SetLootMethod then
        ok, res = pcall(SetLootMethod, "master", m.name)
    else
        GStatus("This client can't change the loot method from an addon.")
        return
    end
    if ok and res ~= false then
        GStatus("Master looter set to " .. who .. ".")
    else
        GStatus("Couldn't change the master looter" .. (ok and "." or (": " .. tostring(res))))
    end
end

local function ShowSlotMenu(slot)
    local m = slot.member
    if not m then return end
    local _, isMaster = GetLootInfo()
    local label = isMaster and "Make master looter" or "Switch to master loot with this looter"
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(slot, function(_, root)
            root:CreateTitle(ShortName(m.name))
            if m.isML then
                root:CreateTitle("Already master looter")
            else
                root:CreateButton(label, function() SetMasterLooter(m) end)
            end
            root:CreateButton(CANCEL or "Cancel", function() end)
        end)
    else
        if m.isML then GStatus(ShortName(m.name) .. " is already master looter.") return end
        StaticPopupDialogs.BURBRAIDTOOLS_SET_ML = StaticPopupDialogs.BURBRAIDTOOLS_SET_ML or {
            text = "%s", button1 = YES or "Yes", button2 = NO or "No",
            OnAccept = function(self, data) SetMasterLooter(data or self.data) end,
            timeout = 0, whileDead = true, hideOnEscape = true,
        }
        local dlg = StaticPopup_Show("BURBRAIDTOOLS_SET_ML", "Make " .. ShortName(m.name) .. " the master looter?", nil, m)
        if dlg then dlg.data = m end
    end
end
BRT.SetMasterLooterByName = function(name)
    name = (name or ""):lower()
    if name == "" then Print("Usage: /brt ml <name>") return end
    G.members = CollectMembers()
    for _, m in ipairs(G.members) do
        if m.name:lower() == name or ShortName(m.name):lower() == name then
            SetMasterLooter(m)
            if not (gwin and gwin:IsShown()) then Print(gwin.status:GetText()) end
            return
        end
    end
    Print("No one named \"" .. name .. "\" in your group.")
end

-- Moving players ------------------------------------------------------
local function MovePlayer(m, k)
    if not m or EG(m) == k then return end
    if not G.plan then
        local ok, err = CanEditLive()
        if not ok then GStatus(err) return end
    end
    if GroupCount(k) >= 5 then GStatus("Group " .. k .. " is full - drop on a player to swap.") return end
    local who = ShortName(m.name)
    if G.plan then
        G.plan[m.name] = k
        GStatus(who .. " planned for group " .. k)
    elseif G.preview then
        m.preview.group = k
        GStatus(who .. " moved to group " .. k .. " (preview)")
    else
        SetRaidSubgroup(m.index, k)
        GStatus(who .. " moved to group " .. k)
    end
    Render()
end

local function SwapPlayers(a, b)
    if not a or not b or a == b then return end
    local ga, gb = EG(a), EG(b)
    if ga == gb then return end
    local msg = ShortName(a.name) .. " and " .. ShortName(b.name)
    if G.plan then
        G.plan[a.name], G.plan[b.name] = gb, ga
        GStatus("Planned swap: " .. msg)
    else
        local ok, err = CanEditLive()
        if not ok then GStatus(err) return end
        if G.preview then
            a.preview.group, b.preview.group = gb, ga
            GStatus("Swapped " .. msg .. " (preview)")
        elseif SwapRaidSubgroup then
            SwapRaidSubgroup(a.index, b.index)
            GStatus("Swapped " .. msg)
        else
            GStatus("Swapping isn't available - use Plan mode instead.")
            return
        end
    end
    Render()
end

-- Apply a plan one move at a time, waiting for the server between moves.
local function ApplyStep()
    if not G.applying then return end
    if not G.plan then G.applying = false return end
    G.applySteps = G.applySteps + 1
    if G.applySteps > 80 or InCombatLockdown() then
        G.applying = false
        GStatus("Stopped applying moves (combat or too many steps).")
        return
    end
    local members = CollectMembers()
    G.members = members
    local counts = {}
    for k = 1, 8 do counts[k] = 0 end
    for _, m in ipairs(members) do counts[m.group] = (counts[m.group] or 0) + 1 end

    for _, m in ipairs(members) do
        local t = G.plan and G.plan[m.name]
        if t and t ~= m.group then
            if counts[t] < 5 then
                SetRaidSubgroup(m.index, t)
            else
                local partner
                for _, o in ipairs(members) do
                    if o.group == t and (G.plan[o.name] or o.group) ~= t then partner = o break end
                end
                if not partner then
                    G.plan[m.name] = nil -- impossible move; drop it
                elseif SwapRaidSubgroup then
                    SwapRaidSubgroup(m.index, partner.index)
                else
                    for k = 1, 8 do
                        if counts[k] < 5 then SetRaidSubgroup(partner.index, k) break end
                    end
                end
            end
            C_Timer.After(0.35, ApplyStep)
            return
        end
    end
    G.applying = false
    G.plan = {}
    GStatus("All planned moves applied.")
    Render()
end

local function ApplyPlan()
    if not G.plan then return end
    local n = PendingMoves()
    if n == 0 then GStatus("No planned moves to apply.") return end
    if G.preview then
        for _, m in ipairs(G.members) do
            if G.plan[m.name] then m.preview.group = G.plan[m.name] end
        end
        G.plan = {}
        GStatus(("Applied %d move%s (preview)"):format(n, n == 1 and "" or "s"))
        Render()
        return
    end
    local ok, err = CanEditLive()
    if not ok then GStatus(err) return end
    G.applying = true
    G.applySteps = 0
    GStatus("Applying moves...")
    ApplyStep()
end

-- Click-to-move and drag-and-drop
local function SelectMember(m)
    G.selected = m and m.name or nil
    if m then GStatus("Selected " .. ShortName(m.name) .. " - click a player to swap or an empty slot to move.") end
    Render()
end

local function SlotClick(slot, button)
    if button == "RightButton" then G.selected = nil ShowSlotMenu(slot) return end
    local m = slot.member
    local sel
    if G.selected then
        for _, o in ipairs(G.members) do if o.name == G.selected then sel = o end end
    end
    if not sel then
        if m then SelectMember(m) end
        return
    end
    G.selected = nil
    if m == sel then GStatus("") Render() return end
    if m then SwapPlayers(sel, m) else MovePlayer(sel, slot.group) end
    Render()
end

local function StartDrag(slot)
    local m = slot.member
    if not m then return end
    G.dragging = m
    ghost.text:SetText(ShortName(m.name))
    ghost.text:SetTextColor(ClassColor(m.class))
    ghost:SetWidth(ghost.text:GetStringWidth() + 16)
    ghost:Show()
end

local function StopDrag()
    local m = G.dragging
    G.dragging = nil
    ghost:Hide()
    if not m then return end
    for k, gf in ipairs(groupFrames) do
        for _, slot in ipairs(gf.slots) do
            if slot:IsVisible() and slot:IsMouseOver() then
                if slot.member then SwapPlayers(m, slot.member) else MovePlayer(m, k) end
                return
            end
        end
        if gf:IsMouseOver() then MovePlayer(m, k) return end
    end
end

-- Healthstones (only players with Burb Raid Tools can report) --------------
local COMM_PREFIX = "BurbRT"
local VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
    or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version")) or "?"
local HS_ITEMS = { 5512, 5511, 5509, 5510, 9421, 19004, 19005, 19006, 19007, 19008, 19009, 19010, 19011, 19012, 19013 }
local HS = { results = {}, replied = {}, lastQuery = {} }
local HS_ICON = "Interface\\Icons\\INV_Stone_04"

local function HSIcon()
    if C_Item and C_Item.GetItemIconByID then
        local t = C_Item.GetItemIconByID(5509)
        if t then return t end
    end
    return HS_ICON
end

local function NormName(n)
    if not n or n == "" then return n end
    if not n:find("-", 1, true) then
        local realm = GetNormalizedRealmName and GetNormalizedRealmName()
        if realm and realm ~= "" then n = n .. "-" .. realm end
    end
    return n
end

local function CountHealthstones()
    local n = 0
    local getCount = (C_Item and C_Item.GetItemCount) or GetItemCount
    if getCount then
        for _, id in ipairs(HS_ITEMS) do n = n + (getCount(id) or 0) end
    end
    if n == 0 and C_Container and C_Container.GetContainerNumSlots then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and info.hyperlink and info.hyperlink:find("Healthstone", 1, true) then
                    n = n + (info.stackCount or 1)
                end
            end
        end
    end
    return n
end

local function GroupChannel()
    if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then
        return "INSTANCE_CHAT"
    end
    return IsInRaid() and "RAID" or (IsInGroup() and "PARTY") or nil
end

local function SendComm(msg, chan, target)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, COMM_PREFIX, msg, chan, target)
    return ok and res ~= false
end

-- One message out per check; each addon user answers once, by whisper, to the asker only.
function BRT:ProbeHealthstones(force, manual)
    local now = GetTime()
    if not force and HS.lastProbe and now - HS.lastProbe < (manual and 5 or 15) then
        GStatus(("Healthstones were checked %ds ago."):format(now - HS.lastProbe))
        return
    end
    HS.lastProbe = now
    HS.nonce = tostring(math.random(100000, 999999))
    HS.results = {}
    HS.pending = true

    if G.preview then
        for i, p in ipairs(G.previewRoster or {}) do
            if i % 7 ~= 0 then HS.results[p.name] = { count = (i % 4 == 0) and 0 or 1, version = VERSION } end
        end
        C_Timer.After(1, function() HS.pending = false Render() end)
        GStatus("Checking healthstones (preview)...")
        Render()
        return
    end

    local chan = GroupChannel()
    if not chan then
        HS.pending = false
        GStatus("Healthstones checked (just you - not in a group).")
        Render()
        return
    end
    if not SendComm("Q1|" .. HS.nonce, chan) then
        GStatus("Couldn't send the healthstone check (addon messages may be blocked during encounters).")
    else
        GStatus("Checking healthstones...")
    end
    C_Timer.After(3, function() HS.pending = false Render() end)
    Render()
end

function BRT:OnAddonMessage(prefix, msg, chan, sender)
    if prefix ~= COMM_PREFIX or type(msg) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    sender = NormName(sender)
    local me = NormName(UnitFullName("player"))
    local kind, nonce, a, b = strsplit("|", msg)
    if kind == "Q1" and sender ~= me then
        local now = GetTime()
        if HS.replied[nonce] or (HS.lastQuery[sender] and now - HS.lastQuery[sender] < 5) then return end
        HS.replied[nonce] = true
        HS.lastQuery[sender] = now
        SendComm(("R1|%s|%d|%s"):format(nonce, CountHealthstones(), VERSION), "WHISPER", sender)
    elseif kind == "T1" and sender ~= me then
        BRT:OnTalentQuery(nonce, sender)
    elseif kind == "T2" then
        BRT:OnTalentReply(nonce, a, sender)
    elseif kind == "R1" and nonce == HS.nonce then
        HS.results[sender] = { count = tonumber(a) or 0, version = b }
        Render()
    end
end

function BRT:OnReadyCheck(initiator)
    if not DB.hsOnReadyCheck or not initiator then return end
    if issecretvalue and issecretvalue(initiator) then return end
    local mine = BRT.myReadyCheckAt and GetTime() - BRT.myReadyCheckAt < 5
    if mine or NormName(initiator) == NormName(UnitFullName("player")) then
        self:ProbeHealthstones(true)
    end
end

function BRT:OpenHealthstones()
    DB.hsShow = true
    if gwin and not gwin:IsShown() then gwin:Show() end
    self:ProbeHealthstones()
    Render()
end

local function HSState(m)
    if not HS.nonce then return nil end
    if IsMe(m) then
        local ok, n = pcall(CountHealthstones)
        n = ok and n or 0
        return n > 0 and "have" or "none", { count = n }
    end
    local r = HS.results[G.preview and m.name or NormName(m.name)] or HS.results[m.name]
    if r then return r.count > 0 and "have" or "none", r end
    if not m.online then return "offline" end
    if HS.pending then return "pending" end
    return "noaddon"
end

local function HSSummary()
    if not HS.nonce then return "Healthstones: not checked yet" end
    local have, none, noaddon = 0, 0, 0
    for _, m in ipairs(G.members) do
        local st = HSState(m)
        if st == "have" then have = have + 1
        elseif st == "none" then none = none + 1
        elseif st == "noaddon" or st == "offline" then noaddon = noaddon + 1 end
    end
    if HS.pending then return "Checking healthstones..." end
    return ("Healthstones: |cff66dd66%d have|r  |cffdd6666%d missing|r  |cff999999%d no addon|r"):format(have, none, noaddon)
end

-- Totem assignments -----------------------------------------------------
local ELEMENTS = { "Earth", "Fire", "Water", "Air" }
local ELEMENT_COLOR = { Earth = { 0.78, 0.64, 0.42 }, Fire = { 1, 0.48, 0.29 }, Water = { 0.35, 0.66, 1 }, Air = { 0.81, 0.89, 1 } }
local TOTEMS = {
    Earth = {
        { key = "soe",       name = "Strength of Earth Totem", short = "SoE",        id = 8075,  icon = "Spell_Nature_EarthBindTotem", raid = true },
        { key = "stoneskin", name = "Stoneskin Totem",         short = "Stoneskin",  id = 8071,  icon = "Spell_Nature_StoneSkinTotem" },
        { key = "tremor",    name = "Tremor Totem",            short = "Tremor",     id = 8143,  icon = "Spell_Nature_TremorTotem" },
        { key = "stoneclaw", name = "Stoneclaw Totem",         short = "Stoneclaw",  id = 5730,  icon = "Spell_Nature_StoneClawTotem" },
        { key = "earthbind", name = "Earthbind Totem",         short = "Earthbind",  id = 2484,  icon = "Spell_Nature_StrengthOfEarthTotem02" },
    },
    Fire = {
        { key = "flametongue", name = "Flametongue Totem",     short = "Flametongue", id = 8227, icon = "Spell_Nature_GuardianWard", raid = true },
        { key = "frostres",  name = "Frost Resistance Totem",  short = "Frost Res",  id = 8181,  icon = "Spell_FrostResistanceTotem_01", raid = true },
        { key = "searing",   name = "Searing Totem",           short = "Searing",    id = 3599,  icon = "Spell_Fire_SearingTotem" },
        { key = "magma",     name = "Magma Totem",             short = "Magma",      id = 8190,  icon = "Spell_Fire_SelfDestruct" },
        { key = "firenova",  name = "Fire Nova Totem",         short = "Fire Nova",  id = 1535,  icon = "Spell_Fire_SealOfFire" },
    },
    Water = {
        { key = "manaspring", name = "Mana Spring Totem",      short = "Mana Spring", id = 5675, icon = "Spell_Nature_ManaRegenTotem" },
        { key = "healingstream", name = "Healing Stream Totem", short = "Heal Stream", id = 5394, icon = "INV_Spear_04" },
        { key = "fireres",   name = "Fire Resistance Totem",   short = "Fire Res",   id = 8184,  icon = "Spell_FireResistanceTotem_01", raid = true },
        { key = "poison",    name = "Poison Cleansing Totem",  short = "Poison",     id = 8166,  icon = "Spell_Nature_PoisonCleansingTotem" },
        { key = "disease",   name = "Disease Cleansing Totem", short = "Disease",    id = 8170,  icon = "Spell_Nature_DiseaseCleansingTotem" },
        { key = "manatide",  name = "Mana Tide Totem",         short = "Mana Tide",  id = 16190, icon = "Spell_Frost_SummonWaterElemental", talent = "tide" },
    },
    Air = {
        { key = "windfury",  name = "Windfury Totem",          short = "Windfury",   id = 8512,  icon = "Spell_Nature_Windfury", raid = true },
        { key = "goa",       name = "Grace of Air Totem",      short = "GoA",        id = 8835,  icon = "Spell_Nature_InvisibilityTotem", raid = true },
        { key = "natureres", name = "Nature Resistance Totem", short = "Nature Res", id = 10595, icon = "Spell_Nature_NatureResistanceTotem", raid = true },
        { key = "grounding", name = "Grounding Totem",         short = "Grounding",  id = 8177,  icon = "Spell_Nature_GroundingTotem" },
        { key = "windwall",  name = "Windwall Totem",          short = "Windwall",   id = 15107, icon = "Spell_Nature_EarthBind" },
    },
}
local NONE_TOTEM = { key = "none", name = "No totem", short = "-", icon = "INV_Misc_QuestionMark" }
local TOTEM_BY_KEY = { none = NONE_TOTEM }
for el, list in pairs(TOTEMS) do for _, t in ipairs(list) do t.element = el TOTEM_BY_KEY[t.key] = t end end

local TOTEM_TALENTS = {
    -- match = lower-case text looked for in talent names; spells = classic rank spell IDs (checked too)
    { key = "resto", name = "Restorative Totems", short = "Resto", tip = "Stronger Mana Spring and Healing Stream",
      match = "restorative totem", spells = { 16187, 16205, 16206, 16207, 16208 } },
    { key = "tide",  name = "Mana Tide Totem",    short = "Tide",  tip = "Has Mana Tide Totem (cooldown)",
      match = "mana tide", spell = 16190 },
    { key = "guard", name = "Guardian Totems",    short = "Guard", tip = "Stronger Stoneskin and Windwall",
      match = "guardian totem", spells = { 16258, 16293 } },
    { key = "flame", name = "Call of Flame",      short = "Flame", tip = "Stronger fire totems",
      match = "call of flame", spells = { 16038, 16160, 16161 } },
}

local function TotemStore()
    if G.preview then G.pvTotems = G.pvTotems or {} return G.pvTotems end
    return DB.totems
end
-- Talents that change what a player provides. Checked by talent name and spell.
local BUFF_TALENTS = {
    { key = "lotp",     name = "Leader of the Pack", spell = 17007 },
    { key = "moonkin",  name = "Moonkin Form",       spell = 24858 },
    { key = "trueshot", name = "Trueshot Aura",      spell = 19506 },
    { key = "kings",    name = "Blessing of Kings",  spell = 20217 },
    { key = "conc",     name = "Concentration Aura", spell = 19746 },
    { key = "ve",       name = "Vampiric Embrace",   spell = 15286 },
}

-- Preview: entries = "reported by addon"; missing names = no addon (unknown).
local function TalentStore()
    if G.preview then
        G.pvTalents = G.pvTalents or {
            Rainsong = { resto = true, tide = true }, Stormhorn = { guard = true }, Tidecaller = {},
            Mossbeard = { lotp = true }, Briarleaf = { moonkin = true }, Fernwhisper = {},
            Arrowind = { trueshot = true }, Talonfire = {},
            Lightbeard = { kings = true, conc = true }, Sunmantle = {},
            Umbra = { ve = true }, Halcyon = {}, Solace = {},
        }
        return G.pvTalents
    end
    return DB.shamanTalents -- manual marks for players without the addon
end

-- true if this shaman's plan includes the totem (or they have no plan yet)
local function ShamanCovers(m, totemKey)
    local a = TotemStore()[m.name]
    if not a then return true end
    for _, el in ipairs(ELEMENTS) do if a[el] == totemKey then return true end end
    return false
end

local HasTalent -- forward

local function ProviderState(m, buff)
    if m.class ~= buff.class then return nil end
    if buff.totem and not ShamanCovers(m, buff.totem) then return nil end
    if not buff.talent then return "yes" end
    local has, known = HasTalent(m, buff.talent)
    if has then return "yes" end
    if known then return nil end
    return "maybe"
end

-- "yes", "maybe" (talent unknown) or nil
local function BuffCovered(buff, list)
    local best
    for _, m in ipairs(list) do
        local st = ProviderState(m, buff)
        if st == "yes" then return "yes" end
        if st == "maybe" then best = "maybe" end
    end
    return best
end

local function Shamans()
    local out = {}
    for _, m in ipairs(G.members) do if m.class == "SHAMAN" then table.insert(out, m) end end
    table.sort(out, function(a, b) if a.group ~= b.group then return a.group < b.group end return a.name < b.name end)
    return out
end

local myTalentCache, myTalentTime
local MatchTalents
local function Knows(spell)
    if not spell then return false end
    return (IsPlayerSpell and IsPlayerSpell(spell)) or (IsSpellKnown and IsSpellKnown(spell)) or false
end

local function KnowsAny(tl)
    if Knows(tl.spell) then return true end
    for _, id in ipairs(tl.spells or {}) do if Knows(id) then return true end end
    return false
end

-- Every talent the client lists: { name, rank, maxRank }
-- Forever keeps talents in the trait system (same as Blizzard's talent window):
--   yourself  -> your active talent config
--   inspected -> Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID (-1), valid after INSPECT_READY
local INSPECT_CONFIG_ID = (Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID) or -1

local function MyConfigID()
    local id = C_ClassTalents and C_ClassTalents.GetActiveConfigID and C_ClassTalents.GetActiveConfigID()
    if not id and C_SpecializationInfo and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local group = (C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup())
            or (GetActiveSpecGroup and GetActiveSpecGroup()) or 1
        id = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)
    end
    return id
end

local function SpellName(id)
    if not id then return nil end
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- Returns { name, rank, max, spellID } for every talent node in a trait config.
local function TraitScan(configID)
    local out = {}
    if not (configID and C_Traits and C_Traits.GetConfigInfo) then return out end
    local okC, info = pcall(C_Traits.GetConfigInfo, configID)
    if not okC or not info or not info.treeIDs then return out end
    for _, treeID in ipairs(info.treeIDs) do
        local okT, nodes = pcall(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(okT and nodes or {}) do
            local okN, node = pcall(C_Traits.GetNodeInfo, configID, nodeID)
            if okN and node and node.ID and node.ID ~= 0 then
                local rank = node.activeRank or node.currentRank or node.ranksPurchased or 0
                local entryID = (node.activeEntry and node.activeEntry.entryID) or (node.entryIDs and node.entryIDs[1])
                local okE, entry = pcall(C_Traits.GetEntryInfo, configID, entryID or 0)
                local def = okE and entry and entry.definitionID and C_Traits.GetDefinitionInfo(entry.definitionID)
                local spellID = def and (def.spellID or def.overriddenSpellID)
                local name = (def and def.overrideName ~= "" and def.overrideName) or SpellName(spellID)
                if name then
                    table.insert(out, { name = name, rank = tonumber(rank) or 0, max = tonumber(node.maxRanks) or 0, spellID = spellID })
                end
            end
        end
    end
    return out
end

-- Older talent API, used only if the trait system gives nothing (non-Forever clients).
local function ClassicScan(isInspect)
    local out = {}
    if not (GetNumTalentTabs and GetTalentInfo and GetNumTalents) then return out end
    local okTabs, tabs = pcall(GetNumTalentTabs, isInspect)
    for tab = 1, (okTabs and tabs or 0) do
        local okN, n = pcall(GetNumTalents, tab, isInspect)
        for i = 1, (okN and n or 0) do
            local ok, name, _, _, _, rank, maxRank = pcall(GetTalentInfo, tab, i, isInspect)
            if ok and type(name) == "string" then table.insert(out, { name = name, rank = tonumber(rank) or 0, max = tonumber(maxRank) or 0 }) end
        end
    end
    return out
end

-- isInspect = read the current inspect target instead of yourself (after INSPECT_READY).
local function ScanTalents(isInspect)
    local list = TraitScan(isInspect and INSPECT_CONFIG_ID or MyConfigID())
    if #list == 0 then list = ClassicScan(isInspect) end
    return list
end

-- Turns a talent list into our flag table (resto, guard, moonkin, ...).
MatchTalents = function(list, t)
    t = t or {}
    for _, tal in ipairs(list) do
        if tal.rank > 0 then
            local lname = tal.name:lower()
            for _, tl in ipairs(TOTEM_TALENTS) do
                if lname:find(tl.match, 1, true) then t[tl.key] = true end
            end
            for _, tl in ipairs(BUFF_TALENTS) do
                if lname == tl.name:lower() then t[tl.key] = true end
            end
        end
    end
    return t
end

local function MyTalents()
    if myTalentCache and GetTime() - myTalentTime < 5 then return myTalentCache end
    local t = {}
    for _, tl in ipairs(BUFF_TALENTS) do if KnowsAny(tl) then t[tl.key] = true end end
    for _, tl in ipairs(TOTEM_TALENTS) do if KnowsAny(tl) then t[tl.key] = true end end
    MatchTalents(ScanTalents(), t)
    myTalentCache, myTalentTime = t, GetTime()
    return t
end

local function EncodeTalents(t)
    local parts = {}
    for key in pairs(t) do table.insert(parts, key) end
    table.sort(parts)
    return table.concat(parts, ",")
end

local TAL = {}
-- One quiet message; every Burb Raid Tools user whispers back their talent flags once.
function BRT:ProbeTalents(force)
    local now = GetTime()
    local wait = force and 5 or 60
    if TAL.last and now - TAL.last < wait then return end
    TAL.last = now
    if G.preview then return end
    local chan = GroupChannel()
    if not chan then return end
    TAL.nonce = tostring(math.random(100000, 999999))
    SendComm("T1|" .. TAL.nonce, chan)
end

BRT.ProbeTotemTalents = BRT.ProbeTalents

-- /brt talents: show what the addon detects on your own character.
function BRT:PrintMyTalents()
    myTalentCache = nil
    local t = MyTalents()
    local names = {}
    for _, tl in ipairs(TOTEM_TALENTS) do if t[tl.key] then table.insert(names, tl.name) end end
    for _, tl in ipairs(BUFF_TALENTS) do if t[tl.key] then table.insert(names, tl.name) end end
    Print(#names > 0 and ("Detected talents: " .. table.concat(names, ", ")) or "No tracked totem or buff talents detected.")
    local scan, shown = ScanTalents(), {}
    for _, tal in ipairs(scan) do
        local l = tal.name:lower()
        if l:find("totem", 1, true) or l:find("flame", 1, true) then
            table.insert(shown, ("%s %d/%d"):format(tal.name, tal.rank, tal.max))
        end
    end
    if #scan == 0 then
        Print("The game didn't return a talent list to the addon.")
    elseif #shown > 0 then
        Print("Totem talents the game reports: " .. table.concat(shown, ", "))
    end
end

function BRT:OnTalentQuery(nonce, sender)
    local now = GetTime()
    if TAL.replied == nonce or (TAL.lastAsk and TAL.lastAsk[sender] and now - TAL.lastAsk[sender] < 10) then return end
    TAL.replied = nonce
    TAL.lastAsk = TAL.lastAsk or {}
    TAL.lastAsk[sender] = now
    SendComm("T2|" .. nonce .. "|" .. EncodeTalents(MyTalents()), "WHISPER", sender)
end

function BRT:OnTalentReply(nonce, flags, sender)
    if nonce ~= TAL.nonce then return end
    local t = {}
    for key in (flags or ""):gmatch("[^,]+") do t[key] = true end
    DB.reportedTalents[sender] = t
    Render()
end

-- Returns has, known. known = we have real data (you, an addon report, or preview).
local INSPECT_MAX_AGE = 6 * 3600 -- seconds an inspect result stays trusted

local function InspectedFor(m)
    local e = DB.inspectedTalents[NormName(m.name)]
    if e and time() - (e.at or 0) < INSPECT_MAX_AGE then return e end
end

-- Second return: where it came from ("you", "addon", "inspect", "preview")
local function TalentReport(m)
    if IsMe(m) then return MyTalents(), "you" end
    if G.preview then return TalentStore()[m.name], "preview" end
    local r = DB.reportedTalents[NormName(m.name)]
    if r then return r, "addon" end
    local e = InspectedFor(m)
    if e then return e, "inspect" end
end

HasTalent = function(m, key)
    local t = TalentReport(m)
    if t then return t[key] and true or false, true end
    local manual = TalentStore()[m.name]
    if manual and manual[key] then return true, false end
    return false, false
end

-- Inspect fallback -------------------------------------------------------
-- For players without Burb Raid Tools: inspect them (one at a time, nearby, out of combat)
-- and read their talents. Only classes whose talents change a buff or totem are inspected.
local INSPECT_CLASSES = { DRUID = true, HUNTER = true, PALADIN = true, PRIEST = true, SHAMAN = true }
-- The server throttles inspect requests, so this is a paced queue:
--  * one request at a time, then wait for INSPECT_READY (or a timeout)
--  * start ~2s apart; every unanswered request slows the queue down, answers speed it back up
--  * unanswered players go to the back of the queue and are retried (up to 3 tries)
local INSPECT_BASE_DELAY, INSPECT_MAX_DELAY, INSPECT_TIMEOUT, INSPECT_TRIES = 2.0, 8.0, 5.0, 3
local INS = { queue = {}, done = 0, far = 0, failed = 0, total = 0, delay = INSPECT_BASE_DELAY }

local InspectStep
local function ScheduleInspect(delay)
    if INS.scheduled then return end
    INS.scheduled = true
    C_Timer.After(delay or INS.delay, function()
        INS.scheduled = false
        InspectStep()
    end)
end

local function InspectProgress()
    local handled = INS.done + INS.far + INS.failed
    GStatus(("Inspecting players without the addon... %d/%d"):format(handled, INS.total))
end

local function FinishInspects()
    INS.running = false
    if INS.total == 0 then return end
    local parts = { ("Inspected %d of %d player%s without the addon"):format(INS.done, INS.total, INS.total == 1 and "" or "s") }
    if INS.far > 0 then table.insert(parts, INS.far .. " couldn't be inspected") end
    if INS.failed > 0 then table.insert(parts, INS.failed .. " didn't answer") end
    GStatus(table.concat(parts, " - ") .. ((INS.far + INS.failed > 0) and ". Refresh again later to retry." or "."))
end

InspectStep = function()
    if not INS.running then return end
    local now = GetTime()
    -- waiting on an answer
    if INS.busy then
        if now - INS.busy.at < INSPECT_TIMEOUT then ScheduleInspect(0.5) return end
        -- no answer: most likely throttled. Slow down and retry this player later.
        local job = INS.busy.job
        INS.busy = nil
        if ClearInspectPlayer then ClearInspectPlayer() end
        INS.delay = math.min(INSPECT_MAX_DELAY, INS.delay + 1.5)
        job.tries = (job.tries or 0) + 1
        if job.tries < INSPECT_TRIES then table.insert(INS.queue, job) else INS.failed = INS.failed + 1 end
        InspectProgress()
        INS.nextAt = now + INS.delay
        ScheduleInspect(INS.delay)
        return
    end
    -- keep the gap between requests
    if INS.nextAt and now < INS.nextAt then ScheduleInspect(INS.nextAt - now) return end
    -- pause (keep the queue) while fighting, while the inspect window is open, or with our window closed
    if InCombatLockdown() or (InspectFrame and InspectFrame:IsShown()) or not (gwin and gwin:IsShown()) then
        ScheduleInspect(2)
        return
    end
    local job = table.remove(INS.queue, 1)
    if not job then FinishInspects() return end
    local u = job.unit
    if not (u and UnitExists(u) and UnitFullName(u) == job.name and UnitIsConnected(u)) then
        INS.failed = INS.failed + 1
        ScheduleInspect(0.1)
        return
    end
    if CanInspect and not CanInspect(u) then
        INS.far = INS.far + 1
        InspectProgress()
        ScheduleInspect(0.1) -- no request was sent, so no need to wait
        return
    end
    INS.busy = { job = job, guid = UnitGUID(u), at = now }
    INS.nextAt = now + INS.delay
    NotifyInspect(u)
    InspectProgress()
    ScheduleInspect(0.5)
end

function BRT:QueueInspects()
    if G.preview or not IsInGroup() or not NotifyInspect then return end
    if INS.running then return end -- already working through the raid
    wipe(INS.queue)
    INS.done, INS.far, INS.failed = 0, 0, 0
    for _, m in ipairs(G.members) do
        if INSPECT_CLASSES[m.class] and m.unit and m.online and not IsMe(m)
            and not DB.reportedTalents[NormName(m.name)] and not InspectedFor(m) then
            table.insert(INS.queue, { name = m.name, unit = m.unit })
        end
    end
    INS.total = #INS.queue
    if INS.total > 0 then
        INS.running = true
        INS.nextAt = nil
        InspectProgress()
        ScheduleInspect(0.1)
    end
end

function BRT:OnInspectReady(guid)
    local b = INS.busy
    if not b or guid ~= b.guid then return end -- someone else's inspect (another addon or the default UI)
    INS.busy = nil
    -- trait data can land a moment after the event; read it on the next tick
    C_Timer.After(0.1, function() BRT:ReadInspected(b) end)
end

function BRT:ReadInspected(b)
    local list = ScanTalents(true)
    local spent = 0
    for _, tal in ipairs(list) do spent = spent + tal.rank end
    if ClearInspectPlayer then ClearInspectPlayer() end
    INS.delay = math.max(INSPECT_BASE_DELAY, INS.delay - 0.5) -- answered: speed back up
    if spent == 0 then
        INS.failed = INS.failed + 1 -- no usable data; don't record a false "doesn't have it"
    else
        local t = MatchTalents(list)
        t.at = time()
        DB.inspectedTalents[NormName(b.job.name)] = t
        INS.done = INS.done + 1
        Render()
    end
    InspectProgress()
    -- the next request waits for INS.nextAt; the check already scheduled while busy picks it up
    INS.nextAt = math.max(INS.nextAt or 0, GetTime() + INS.delay)
    ScheduleInspect(0.5)
end

-- Talent-aware plan: raid-wide totems go to shamans without healing/guardian talents first.
local function AutoSuggestTotems()
    local sh = Shamans()
    if #sh == 0 then GStatus("No shamans in the raid.") return end
    local plan = {}
    for _, m in ipairs(sh) do plan[m.name] = { Earth = "none", Fire = "none", Water = "none", Air = "none" } end

    local function score(m) -- lower = better pick for raid-wide duty
        local sc = 0
        if HasTalent(m, "resto") then sc = sc + 2 end
        if HasTalent(m, "guard") then sc = sc + 1 end
        if HasTalent(m, "tide") then sc = sc + 1 end
        return sc
    end
    local load = {}
    local function pick(el)
        local best
        for _, m in ipairs(sh) do
            if plan[m.name][el] == "none" then
                local sc = score(m) * 10 + (load[m.name] or 0)
                if not best or sc < best.sc then best = { m = m, sc = sc } end
            end
        end
        return best and best.m
    end
    -- Windfury and Flametongue don't stack in Forever, so only Windfury is handed out.
    for _, key in ipairs({ "windfury", "soe", "goa" }) do
        local t = TOTEM_BY_KEY[key]
        local m = pick(t.element)
        if m then
            plan[m.name][t.element] = key
            load[m.name] = (load[m.name] or 0) + 1
        end
    end
    for _, m in ipairs(sh) do
        local a = plan[m.name]
        if a.Water == "none" then a.Water = HasTalent(m, "resto") and "healingstream" or "manaspring" end
        if a.Earth == "none" then a.Earth = "stoneskin" end
        if a.Fire == "none" then a.Fire = "searing" end
        if a.Air == "none" then a.Air = HasTalent(m, "guard") and "windwall" or "grounding" end
    end
    -- If the raid is short on Mana Spring (resto shamans took Healing Stream), give one back.
    local springs = 0
    for _, m in ipairs(sh) do if plan[m.name].Water == "manaspring" then springs = springs + 1 end end
    if springs == 0 then plan[sh[1].name].Water = "manaspring" end

    local store = TotemStore()
    for name, a in pairs(plan) do store[name] = a end
    GStatus("Auto-suggest filled in totems for " .. #sh .. " shaman" .. (#sh == 1 and "" or "s") .. ".")
    Render()
end

local function TotemWarnings(sh)
    local store = TotemStore()
    local used, w = {}, {}
    for _, m in ipairs(sh) do
        local a = store[m.name]
        if a then
            for _, el in ipairs(ELEMENTS) do
                local t = TOTEM_BY_KEY[a[el] or "none"]
                if t and t.raid then used[t.key] = used[t.key] or {} table.insert(used[t.key], ShortName(m.name)) end
            end
        end
    end
    for _, el in ipairs(ELEMENTS) do
        for _, t in ipairs(TOTEMS[el]) do
            local who = used[t.key]
            if who and #who > 1 then
                table.insert(w, ("|cffffb347! %s is on %s - it's raid-wide, one is enough.|r"):format(t.short, table.concat(who, " and ")))
            end
        end
    end
    if used.windfury and used.flametongue then
        table.insert(w, "|cffffb347! Windfury and Flametongue don't stack - pick one of them.|r")
    end
    local missing = {}
    if not used.windfury and not used.flametongue then table.insert(missing, "Windfury or Flametongue") end
    for _, key in ipairs({ "goa", "soe" }) do
        if not used[key] then table.insert(missing, TOTEM_BY_KEY[key].short) end
    end
    if #missing > 0 and #sh > 0 then table.insert(w, "|cffffb347! Not assigned: " .. table.concat(missing, ", ") .. "|r") end
    for _, m in ipairs(sh) do
        local a = store[m.name]
        if a and a.Water == "manatide" then
            table.insert(w, ("|cffaaaaaa- %s's Water slot is Mana Tide, a short cooldown - their group has no steady water totem.|r"):format(ShortName(m.name)))
        end
        if a and a.Water == "manatide" and not HasTalent(m, "tide") then
            table.insert(w, ("|cffffb347! %s isn't marked as having Mana Tide.|r"):format(ShortName(m.name)))
        end
    end
    if #w == 0 and #sh > 0 then return "|cff7fd88aAll key raid-wide totems covered, no duplicates.|r" end
    return table.concat(w, "\n")
end

local function TotemLine(m)
    local a = TotemStore()[m.name]
    if not a then return nil end
    local parts = {}
    for _, el in ipairs(ELEMENTS) do table.insert(parts, (TOTEM_BY_KEY[a[el] or "none"] or NONE_TOTEM).short) end
    return ("%s (G%d): %s"):format(ShortName(m.name), m.group, table.concat(parts, " / "))
end

local function PostTotems()
    local sh = Shamans()
    local lines = {}
    for _, m in ipairs(sh) do local l = TotemLine(m) if l then table.insert(lines, l) end end
    if #lines == 0 then GStatus("No totem assignments to post - try Auto-suggest.") return end
    if G.preview then GStatus(("Would post %d lines to raid chat (preview)."):format(#lines + 1)) return end
    Send("TOTEMS (Earth / Fire / Water / Air)\n" .. table.concat(lines, "\n"), "RAID")
    GStatus("Posted totem assignments to raid chat.")
end

local function WhisperTotems()
    local sh = Shamans()
    local n = 0
    for _, m in ipairs(sh) do
        local l = TotemLine(m)
        if l then
            n = n + 1
            if not G.preview then
                local target, msg = m.name, "Your totems (Earth / Fire / Water / Air): " .. l:gsub("^.-: ", "")
                C_Timer.After((n - 1) * 0.5, function()
                    local ok = pcall(SendChat, msg, "WHISPER", nil, target)
                    if not ok then Print("Couldn't whisper " .. ShortName(target) .. ".") end
                end)
            end
        end
    end
    GStatus(n == 0 and "No totem assignments to whisper." or
        ("Whispered %d shaman%s their own totems%s."):format(n, n == 1 and "" or "s", G.preview and " (preview)" or ""))
end

local function SetTotem(m, el, key)
    local store = TotemStore()
    store[m.name] = store[m.name] or { Earth = "none", Fire = "none", Water = "none", Air = "none" }
    store[m.name][el] = key
    Render()
end

local function TotemMenu(btn)
    local m, el = btn.member, btn.element
    if not m then return end
    local cur = (TotemStore()[m.name] or {})[el] or "none"
    local options = {}
    for _, t in ipairs(TOTEMS[el]) do table.insert(options, t) end
    table.insert(options, NONE_TOTEM)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(btn, function(_, root)
            root:CreateTitle(ShortName(m.name) .. " - " .. el)
            for _, t in ipairs(options) do
                local label = ("|T%s:14:14|t %s%s"):format(t.key == "none" and "Interface\\Buttons\\UI-GroupLoot-Pass-Up" or SpellIcon(t.id, t.icon),
                    t.name, t.raid and " |cff3fc7eb(raid)|r" or "")
                if root.CreateRadio then
                    root:CreateRadio(label, function() return cur == t.key end, function() SetTotem(m, el, t.key) end)
                else
                    root:CreateButton(label, function() SetTotem(m, el, t.key) end)
                end
            end
        end)
    else
        local idx = 1
        for i, t in ipairs(options) do if t.key == cur then idx = i end end
        SetTotem(m, el, options[idx % #options + 1].key)
    end
end

local totemRows = {}
local function TotemRow(i)
    local r = totemRows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, gwin, "BackdropTemplate")
    r:SetHeight(26)
    Reg(r, "panel")
    r.name = Label(r, "", F_TEXT)
    r.name:SetPoint("LEFT", 6, 0)
    r.name:SetWidth(100)
    r.name:SetWordWrap(false)
    r.slots = {}
    for _, el in ipairs(ELEMENTS) do
        local b = Button(r, "", 90, 20)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 3, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local fs = b:GetFontString()
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", 22, 0)
        fs:SetPoint("RIGHT", -3, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        b.element = el
        b:SetScript("OnClick", TotemMenu)
        b:HookScript("OnEnter", function(self)
            local m = self.member
            if not m then return end
            local key = (TotemStore()[m.name] or {})[self.element] or "none"
            local t = TOTEM_BY_KEY[key] or NONE_TOTEM
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.element .. ": " .. t.name, 1, 1, 1)
            if t.raid then GameTooltip:AddLine("Raid-wide", 0.25, 0.78, 0.92)
                if t.key == "windfury" then GameTooltip:AddLine("Doesn't stack with Flametongue Totem.", 1, 0.7, 0.3)
                elseif t.key == "flametongue" then GameTooltip:AddLine("Doesn't stack with Windfury Totem.", 1, 0.7, 0.3) end
            elseif t.key ~= "none" then GameTooltip:AddLine("Affects only group " .. m.group, 0.7, 0.7, 0.7) end
            GameTooltip:AddLine("Click to change", 0.5, 0.5, 0.5)
            GameTooltip:Show()
        end)
        b:HookScript("OnLeave", GameTooltip_Hide)
        r.slots[el] = b
    end
    r.tags = {}
    for _, tl in ipairs(TOTEM_TALENTS) do
        local tag = Button(r, tl.short, 40, 18)
        tag.talent = tl
        tag:SetScript("OnClick", function(self)
            local m = self.member
            if not m then return end
            if TalentReport(m) and not G.preview then
                GStatus(ShortName(m.name) .. "'s talents come from their addon, so they can't be changed here.")
                return
            end
            local store = TalentStore()
            store[m.name] = store[m.name] or {}
            store[m.name][tl.key] = not store[m.name][tl.key] or nil
            Render()
        end)
        tag:HookScript("OnEnter", function(self)
            local m = self.member
            if not m then return end
            local has, known = HasTalent(m, tl.key)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(tl.name, 1, 1, 1)
            GameTooltip:AddLine(tl.tip, 0.8, 0.8, 0.8)
            if known then
                local _, src = TalentReport(m)
                local who = (src == "you" and "your talents") or (src == "inspect" and "inspecting them") or "their Burb Raid Tools"
                if has then GameTooltip:AddLine("Has it (from " .. who .. ")", 0.45, 0.95, 0.5)
                else GameTooltip:AddLine("Doesn't have it (from " .. who .. ")", 0.9, 0.45, 0.45) end
            elseif has then
                GameTooltip:AddLine("Marked by you (no addon report) - click to unmark", 0.8, 0.8, 0.5, true)
            else
                GameTooltip:AddLine("No addon report - click to mark it yourself", 0.5, 0.5, 0.5, true)
            end
            GameTooltip:Show()
        end)
        tag:HookScript("OnLeave", GameTooltip_Hide)
        r.tags[tl.key] = tag
    end
    totemRows[i] = r
    return r
end

-- Lays out the totem section starting at y; returns the new y.
local function RenderTotems(y, W)
    for _, r in ipairs(totemRows) do r:Hide() end
    local sec = gwin.totemSec
    if not DB.totemsShow then sec:Hide() return y end
    sec:Show()
    sec:ClearAllPoints()
    sec:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12, -y)
    sec:SetWidth(W)
    y = y + 28

    local sh = Shamans()
    local nameW, tagsW, gap = 104, 4 * 42, 4
    local slotW = math.floor((W - nameW - tagsW - 12 - 4 * gap) / 4)

    gwin.totemHdr:ClearAllPoints()
    gwin.totemHdr:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12, -y)
    gwin.totemHdr:SetWidth(W)
    for i, el in ipairs(ELEMENTS) do
        local fs = gwin.totemHdr.cols[el]
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", gwin.totemHdr, "LEFT", 6 + nameW + (i - 1) * (slotW + gap), 0)
    end
    gwin.totemHdr.tal:ClearAllPoints()
    gwin.totemHdr.tal:SetPoint("LEFT", gwin.totemHdr, "LEFT", 6 + nameW + 4 * (slotW + gap) + 4, 0)
    gwin.totemHdr:Show()
    y = y + 16

    if #sh == 0 then
        gwin.totemWarn:ClearAllPoints()
        gwin.totemWarn:SetPoint("TOPLEFT", gwin, "TOPLEFT", 14, -y)
        gwin.totemWarn:SetText("No shamans in the raid.")
        return y + 20
    end

    local store = TotemStore()
    for i, m in ipairs(sh) do
        local r = TotemRow(i)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12, -y)
        r:SetWidth(W)
        r:Show()
        r.name:SetText(ShortName(m.name) .. " |cff777777G" .. EG(m) .. "|r")
        r.name:SetTextColor(ClassColor("SHAMAN"))
        local a = store[m.name]
        for idx, el in ipairs(ELEMENTS) do
            local b = r.slots[el]
            b.member = m
            b:SetWidth(slotW)
            b:ClearAllPoints()
            b:SetPoint("LEFT", r, "LEFT", 6 + nameW + (idx - 1) * (slotW + gap), 0)
            local t = TOTEM_BY_KEY[(a and a[el]) or "none"] or NONE_TOTEM
            if not a then
                b:SetText("|cff777777not set|r")
                b.icon:SetTexture(nil)
            else
                b:SetText(t.short .. (t.raid and " |cff3fc7ebR|r" or ""))
                if t.key == "none" then b.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
                else b.icon:SetTexture(SpellIcon(t.id, t.icon)) end
            end
            local c = ELEMENT_COLOR[el]
            if IsModern() then b:SetBackdropBorderColor(c[1] * 0.5, c[2] * 0.5, c[3] * 0.5, 1) end
        end
        local tx = 6 + nameW + 4 * (slotW + gap) + 4
        for _, tl in ipairs(TOTEM_TALENTS) do
            local tag = r.tags[tl.key]
            local has = HasTalent(m, tl.key)
            tag.member = m
            tag:ClearAllPoints()
            tag:SetPoint("LEFT", r, "LEFT", tx, 0)
            tag:SetSelected(has)
            tag:SetAlpha(1)
            -- Make "has this talent" unmistakable: green tag + green text; otherwise grey.
            tag:SetText(has and ("|cff8dff8d" .. tl.short .. "|r") or ("|cff7a7a7a" .. tl.short .. "|r"))
            if IsModern() then
                if has then
                    tag:SetBackdropColor(0.12, 0.30, 0.15, 1)
                    tag:SetBackdropBorderColor(0.30, 0.75, 0.35, 1)
                else
                    tag:SetBackdropColor(0.09, 0.09, 0.10, 1)
                    tag:SetBackdropBorderColor(0, 0, 0, 1)
                end
            end
            tx = tx + 42
        end
        y = y + 28
    end

    gwin.totemWarn:ClearAllPoints()
    gwin.totemWarn:SetPoint("TOPLEFT", gwin, "TOPLEFT", 14, -(y + 2))
    gwin.totemWarn:SetWidth(W - 4)
    gwin.totemWarn:SetText(TotemWarnings(sh))
    return y + gwin.totemWarn:GetStringHeight() + 8
end

-- Rendering -------------------------------------------------------------
local function StyleSlot(slot, m)
    slot.member = m
    if IsModern() then
        Flat(slot, m and M.btn or { 0.05, 0.05, 0.06, 0.8 }, M.edge)
    else
        slot:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
        slot:SetBackdropColor(0, 0, 0, m and 0.45 or 0.2)
        slot:SetBackdropBorderColor(0.3, 0.3, 0.3, m and 0.6 or 0.3)
    end
    slot.moved:Hide()
    slot.hs:Hide()
    slot.text:SetPoint("RIGHT", -3, 0)
    if not m then
        slot.text:SetText("")
        return
    end
    if DB.hsShow then
        local st = HSState(m)
        if st then
            slot.text:SetPoint("RIGHT", -20, 0)
            local t = slot.hs
            t:Show()
            t:SetDesaturated(false)
            t:SetVertexColor(1, 1, 1)
            t:SetAlpha(1)
            if st == "have" then
                t:SetTexture(HSIcon())
            elseif st == "none" then
                t:SetTexture(HSIcon())
                t:SetDesaturated(true)
                t:SetAlpha(0.35)
            elseif st == "pending" then
                t:SetTexture("Interface\\RaidFrame\\ReadyCheck-Waiting")
            else -- noaddon / offline
                t:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                t:SetDesaturated(true)
                t:SetAlpha(0.5)
            end
        end
    end
    local mark = ""
    if m.rank == 2 then mark = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t "
    elseif m.rank == 1 then mark = "|TInterface\\GroupFrame\\UI-Group-AssistantIcon:12:12|t " end
    if m.isML then mark = mark .. "|TInterface\\GroupFrame\\UI-Group-MasterLooter:12:12|t " end
    slot.text:SetText(mark .. ShortName(m.name))
    if m.online then slot.text:SetTextColor(ClassColor(m.class)) else slot.text:SetTextColor(0.45, 0.45, 0.45) end
    if G.plan and G.plan[m.name] and G.plan[m.name] ~= m.group then slot.moved:Show() end
    if G.selected == m.name then slot:SetBackdropBorderColor(Accent()) end
end

Render = function()
    if not gwin or not gwin:IsShown() then return end
    ResetBadges()
    G.members = CollectMembers()

    -- toolbar
    local words = DB.groupsDisplay == "words"
    gwin.iconsBtn:SetSelected(not words)
    gwin.wordsBtn:SetSelected(words)
    gwin.planBtn:SetText(G.plan and "Plan mode: on" or "Plan mode: off")
    gwin.planBtn:SetSelected(G.plan ~= nil)
    gwin.previewBtn:SetText(G.preview and "Exit preview" or "Preview")
    gwin.previewBtn:SetSelected(G.preview)
    gwin.hsBtn:SetSelected(DB.hsShow)
    gwin.totemBtn:SetSelected(DB.totemsShow)
    if DB.hsShow then gwin.hint:SetText(HSSummary())
    else gwin.hint:SetText("Drag or click to move - right-click for loot options") end
    do
        local methodName, isMaster = GetLootInfo()
        local ml
        for _, m in ipairs(G.members) do if m.isML then ml = ShortName(m.name) end end
        if isMaster and ml then
            gwin.lootText:SetText("Loot: |cffffffff" .. methodName .. "|r - |TInterface\\GroupFrame\\UI-Group-MasterLooter:12:12|t " .. ml)
        else
            gwin.lootText:SetText("Loot: |cffffffff" .. methodName .. "|r")
        end
    end

    local W = gwin:GetWidth() - 24
    local y = 66
    local raidClasses = {}
    for _, m in ipairs(G.members) do if m.class then raidClasses[m.class] = true end end

    gwin.raidLabel:ClearAllPoints()
    gwin.raidLabel:SetPoint("TOPLEFT", 12, -y)
    gwin.raidLabel:SetText(G.preview and "Raid-wide  |cffffd100(preview raid)|r" or "Raid-wide")
    y = y + 18
    local list = {}
    for _, buff in ipairs(RAID_BUFFS) do
        local b = Badge(gwin)
        StyleBadge(b, buff, BuffCovered(buff, G.members), "raid")
        table.insert(list, b)
    end
    y = y + Flow(list, gwin, 12, y, W, 3) + 10

    if G.plan then
        gwin.planBar:ClearAllPoints()
        gwin.planBar:SetPoint("TOPLEFT", 12, -y)
        gwin.planBar:SetWidth(W)
        local n = PendingMoves()
        gwin.planBar.text:SetText(("Plan mode: %d pending move%s - drags are only a preview until you apply"):format(n, n == 1 and "" or "s"))
        gwin.planBar:Show()
        y = y + 32
    else
        gwin.planBar:Hide()
    end

    gwin.groupsLabel:ClearAllPoints()
    gwin.groupsLabel:SetPoint("TOPLEFT", 12, -y)
    gwin.hint:ClearAllPoints()
    gwin.hint:SetPoint("TOPRIGHT", -12, -y - 1)
    y = y + 18

    local avail = {}
    for _, buff in ipairs(GROUP_BUFFS) do if raidClasses[buff.class] then table.insert(avail, buff) end end

    local byGroup = {}
    for k = 1, 8 do byGroup[k] = {} end
    for _, m in ipairs(G.members) do
        local g = EG(m)
        if byGroup[g] then table.insert(byGroup[g], m) end
    end

    local gap = 6
    local colW = math.floor((W - 3 * gap) / 4)
    local slotTop, slotH = 22, 20
    for row = 0, 1 do
        local rowH = 0
        for col = 0, 3 do
            local k = row * 4 + col + 1
            local gf = groupFrames[k]
            gf:ClearAllPoints()
            gf:SetPoint("TOPLEFT", gwin, "TOPLEFT", 12 + col * (colW + gap), -y)
            gf:SetWidth(colW)
            gf.count:SetText(#byGroup[k] .. "/5")
            for s, slot in ipairs(gf.slots) do
                slot.group = k
                slot:SetWidth(colW - 10)
                StyleSlot(slot, byGroup[k][s])
            end
            local blist = {}
            for _, buff in ipairs(avail) do
                local b = Badge(gf)
                StyleBadge(b, buff, BuffCovered(buff, byGroup[k]), "group")
                table.insert(blist, b)
            end
            local top = slotTop + 5 * slotH + 3
            local h = top + Flow(blist, gf, 5, top, colW - 10, 2) + 6
            rowH = math.max(rowH, h)
        end
        for col = 0, 3 do groupFrames[row * 4 + col + 1]:SetHeight(rowH) end
        y = y + rowH + gap
    end

    gwin.totemWarn:SetText("")
    gwin.totemHdr:Hide()
    y = RenderTotems(y, W)

    gwin.status:ClearAllPoints()
    gwin.status:SetPoint("TOPLEFT", 12, -y - 2)
    gwin:SetHeight(y + 26)
end
BRT.RenderGroups = function() Render() end

local function CreateGroupsWindow()
    gwin = CreateWindow("BurbRaidToolsGroups", "Raid Groups", 660, 560)
    MakeResizable(gwin, "groups", "RIGHT", 660, 200, 1200, 2000, function() if gwin:IsShown() then Render() end end)
    gwin:SetScript("OnShow", function()
        BRT:ProbeTalents()
        Render()
        C_Timer.After(2.5, function() if gwin:IsShown() then BRT:QueueInspects() end end)
    end)
    gwin:HookScript("OnHide", function() G.selected = nil end)

    local function TB(text, w, fn)
        local b = Button(gwin, text, w, 22, fn)
        return b
    end
    gwin.iconsBtn = TB("Icons", 56, function() DB.groupsDisplay = "icons" Render() end)
    gwin.iconsBtn:SetPoint("TOPLEFT", 12, -34)
    gwin.wordsBtn = TB("Words", 56, function() DB.groupsDisplay = "words" Render() end)
    gwin.wordsBtn:SetPoint("LEFT", gwin.iconsBtn, "RIGHT", 3, 0)
    gwin.planBtn = TB("Plan mode: off", 104, function()
        if G.plan then
            local n = PendingMoves()
            G.plan = nil
            GStatus(n > 0 and "Plan discarded." or "")
        else
            G.plan = {}
            GStatus("Plan mode: drag players around, then Apply.")
        end
        Render()
    end)
    gwin.planBtn:SetPoint("LEFT", gwin.wordsBtn, "RIGHT", 8, 0)
    Tooltip(gwin.planBtn, "Plan mode", "Off: every move happens in the raid right away.",
        "On: moves are a preview until you click Apply.")
    gwin.refreshBtn = TB("Refresh", 64, function()
        -- If the chat box (or any text box) has the keyboard, let go of it first.
        local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
        if focus and focus.ClearFocus then focus:ClearFocus() end
        myTalentCache = nil
        BRT:ProbeTalents(true)
        if DB.hsShow then BRT:ProbeHealthstones(false, true) end
        Render()
        C_Timer.After(2.5, function() if gwin:IsShown() then BRT:QueueInspects() end end)
        GStatus("Refreshed at " .. date("%H:%M:%S") .. (IsInGroup() and " - asked addon users for updates." or "."))
    end)
    gwin.refreshBtn:SetPoint("LEFT", gwin.planBtn, "RIGHT", 3, 0)
    gwin.hsBtn = TB("Healthstones", 96, function()
        if DB.hsShow and HS.nonce and not HS.pending and GetTime() - (HS.lastProbe or 0) < 15 then
            DB.hsShow = false
        else
            DB.hsShow = true
            BRT:ProbeHealthstones()
        end
        Render()
    end)
    gwin.hsBtn:SetPoint("LEFT", gwin.refreshBtn, "RIGHT", 3, 0)
    Tooltip(gwin.hsBtn, "Healthstones", "Click to check who has a healthstone (one quiet check).",
        "Click again right after to hide the icons.",
        "Players without Burb Raid Tools show a grey question mark.")
    gwin.totemBtn = TB("Totems", 66, function()
        DB.totemsShow = not DB.totemsShow
        if DB.totemsShow then BRT:ProbeTotemTalents() end
        Render()
    end)
    gwin.totemBtn:SetPoint("LEFT", gwin.hsBtn, "RIGHT", 3, 0)
    Tooltip(gwin.totemBtn, "Totem assignments", "Plan each shaman's Earth, Fire, Water and Air totem.",
        "Shamans with Burb Raid Tools report their totem talents automatically.")

    local sec = CreateFrame("Frame", nil, gwin)
    sec:SetHeight(24)
    sec.label = Label(sec, "Totem assignments")
    sec.label:SetPoint("LEFT", 0, 0)
    local wb = Button(sec, "Whisper shamans", 120, 22, function() WhisperTotems() end)
    wb:SetPoint("RIGHT", 0, 0)
    local pbtn = Button(sec, "Post to raid", 96, 22, function() PostTotems() end)
    pbtn:SetPoint("RIGHT", wb, "LEFT", -3, 0)
    local ab = Button(sec, "Auto-suggest", 100, 22, function() AutoSuggestTotems() end)
    ab:SetPoint("RIGHT", pbtn, "LEFT", -3, 0)
    Tooltip(ab, "Auto-suggest", "Spreads Windfury, Strength of Earth and Grace of Air across your shamans",
        "favouring shamans without healing totem talents, then fills the rest for their groups.")
    sec:Hide()
    gwin.totemSec = sec

    local hdr = CreateFrame("Frame", nil, gwin)
    hdr:SetHeight(14)
    hdr.cols = {}
    for _, el in ipairs(ELEMENTS) do
        local fs = Label(hdr, el, F_SMALL)
        local c = ELEMENT_COLOR[el]
        fs:SetTextColor(c[1], c[2], c[3])
        hdr.cols[el] = fs
    end
    hdr.tal = Label(hdr, "Totem talents", F_SMALL)
    local nm = Label(hdr, "Shaman", F_SMALL)
    nm:SetPoint("LEFT", 6, 0)
    hdr:Hide()
    gwin.totemHdr = hdr
    gwin.totemWarn = Label(gwin, "", F_SMALL)
    gwin.totemWarn:SetJustifyV("TOP")

    gwin.previewBtn = TB("Preview", 90, function() BRT:ToggleGroups(not G.preview and "preview" or "live") end)
    gwin.previewBtn:SetPoint("LEFT", gwin.totemBtn, "RIGHT", 3, 0)
    Tooltip(gwin.previewBtn, "Preview", "Fill the panel with a sample 38-player raid to try it out.",
        "Nothing you do in preview touches a real group.")

    gwin.lootText = Label(gwin, "", F_SMALL)
    gwin.lootText:SetPoint("TOPRIGHT", -14, -68)
    gwin.lootText:SetJustifyH("RIGHT")
    gwin.raidLabel = Label(gwin, "Raid-wide")
    gwin.groupsLabel = Label(gwin, "Groups")
    gwin.hint = Label(gwin, "Drag or click to move - right-click for loot options", F_SMALL)

    local pb = CreateFrame("Frame", nil, gwin, "BackdropTemplate")
    pb:SetHeight(26)
    pb:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    pb:SetBackdropColor(0.16, 0.14, 0.06, 0.95)
    pb:SetBackdropBorderColor(0.35, 0.29, 0.07, 1)
    pb.text = Label(pb, "", F_SMALL)
    pb.text:SetPoint("LEFT", 8, 0)
    pb.text:SetTextColor(1, 0.82, 0)
    local reset = Button(pb, "Reset", 60, 20, function() G.plan = {} GStatus("Plan reset to the current raid.") Render() end)
    reset:SetPoint("RIGHT", -3, 0)
    local apply = Button(pb, "Apply moves", 96, 20, function() ApplyPlan() end)
    apply:SetPoint("RIGHT", reset, "LEFT", -3, 0)
    pb:Hide()
    gwin.planBar = pb

    for k = 1, 8 do
        local gf = CreateFrame("Frame", nil, gwin, "BackdropTemplate")
        Reg(gf, "panel")
        gf.header = Label(gf, "Group " .. k)
        gf.header:SetPoint("TOPLEFT", 6, -6)
        gf.count = Label(gf, "", F_SMALL)
        gf.count:SetPoint("TOPRIGHT", -6, -7)
        gf.slots = {}
        for s = 1, 5 do
            local slot = CreateFrame("Button", nil, gf, "BackdropTemplate")
            slot:SetHeight(18)
            slot:SetPoint("TOPLEFT", 5, -(22 + (s - 1) * 20))
            slot.text = Label(slot, "", F_TEXT)
            slot.text:SetPoint("LEFT", 5, 0)
            slot.text:SetPoint("RIGHT", -3, 0)
            slot.text:SetWordWrap(false)
            slot.hs = slot:CreateTexture(nil, "OVERLAY")
            slot.hs:SetSize(14, 14)
            slot.hs:SetPoint("RIGHT", -3, 0)
            slot.hs:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            slot.moved = slot:CreateTexture(nil, "OVERLAY")
            slot.moved:SetColorTexture(1, 0.82, 0, 1)
            slot.moved:SetPoint("TOPLEFT", 1, -1)
            slot.moved:SetPoint("BOTTOMLEFT", 1, 1)
            slot.moved:SetWidth(2)
            local hl = slot:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(1, 1, 1, 0.07)
            slot:RegisterForDrag("LeftButton")
            slot:SetScript("OnDragStart", StartDrag)
            slot:SetScript("OnDragStop", StopDrag)
            slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            slot:SetScript("OnClick", SlotClick)
            slot:SetScript("OnEnter", function(self)
                local m = self.member
                if not m then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(ShortName(m.name), ClassColor(m.class))
                GameTooltip:AddLine(ClassName(m.class), 0.8, 0.8, 0.8)
                if m.rank == 2 then GameTooltip:AddLine("Raid leader", 1, 0.82, 0)
                elseif m.rank == 1 then GameTooltip:AddLine("Assistant", 1, 0.82, 0) end
                if m.isML then GameTooltip:AddLine("Master looter", 1, 0.82, 0) end
                if DB.hsShow then
                    local st, r = HSState(m)
                    if st == "have" then GameTooltip:AddLine("Healthstone: yes" .. (r.count > 1 and (" (" .. r.count .. ")") or ""), 0.4, 0.9, 0.4)
                    elseif st == "none" then GameTooltip:AddLine("Healthstone: none", 0.9, 0.4, 0.4)
                    elseif st == "pending" then GameTooltip:AddLine("Healthstone: checking...", 0.8, 0.8, 0.8)
                    elseif st == "noaddon" then GameTooltip:AddLine("Healthstone: unknown (no Burb Raid Tools)", 0.6, 0.6, 0.6)
                    elseif st == "offline" then GameTooltip:AddLine("Healthstone: unknown (offline)", 0.6, 0.6, 0.6) end
                end
                if not m.online then GameTooltip:AddLine("Offline", 0.6, 0.6, 0.6) end
                GameTooltip:AddLine("Right-click: loot options", 0.5, 0.5, 0.5)
                if G.plan and G.plan[m.name] and G.plan[m.name] ~= m.group then
                    GameTooltip:AddLine(("Planned: group %d -> %d"):format(m.group, G.plan[m.name]), 1, 0.82, 0)
                end
                GameTooltip:Show()
            end)
            slot:SetScript("OnLeave", GameTooltip_Hide)
            gf.slots[s] = slot
        end
        groupFrames[k] = gf
    end

    gwin.status = Label(gwin, "", F_SMALL)

    ghost = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    ghost:SetFrameStrata("TOOLTIP")
    ghost:SetHeight(20)
    Flat(ghost, { 0.1, 0.1, 0.12, 0.9 }, { 0, 0, 0, 1 })
    ghost.text = Label(ghost, "", F_TEXT)
    ghost.text:SetPoint("CENTER")
    ghost:Hide()
    ghost:SetScript("OnUpdate", function(self)
        local x, yy = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / s + 12, yy / s)
    end)
end

-- mode: nil = toggle, "preview" = open in preview, "live" = open on the real raid
function BRT:ToggleGroups(mode)
    if not gwin then return end
    if mode == "preview" or mode == "live" then
        local wantPreview = (mode == "preview")
        if wantPreview ~= G.preview then
            G.preview = wantPreview
            G.plan, G.selected, G.applying = nil, nil, false
            if wantPreview then
                G.previewML = "Thorgrim"
                G.pvTotems, G.pvTalents = nil, nil
                G.previewRoster = {}
                for _, p in ipairs(PREVIEW_ROSTER) do
                    table.insert(G.previewRoster, { name = p[1], class = p[2], group = p[3], rank = p[4] })
                end
                GStatus("Preview: a sample raid. Nothing here touches a real group.")
            else
                GStatus("")
            end
        end
        gwin:Show()
        Render()
    elseif gwin:IsShown() then
        gwin:Hide()
    else
        gwin:Show()
    end
end

------------------------------------------------------------------------
-- Auto-invite (whisper a keyword) and auto-promote (names list)
------------------------------------------------------------------------
local function Keywords()
    local set = {}
    for word in (DB.autoInvite.keywords or ""):gmatch("[^,]+") do
        word = word:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if word ~= "" then set[word] = true end
    end
    return set
end

local function IsGuildmate(name)
    if not IsInGuild() then return false end
    if C_GuildInfo and C_GuildInfo.MemberExistsByName then
        if C_GuildInfo.MemberExistsByName(name) then return true end
        local short = Ambiguate and Ambiguate(name, "short")
        if short and short ~= name and C_GuildInfo.MemberExistsByName(short) then return true end
        return false
    end
    if IsGuildMember then return IsGuildMember(name) and true or false end
    return false
end

local invitedAt = {}
function BRT:OnWhisper(msg, sender)
    local ai = DB.autoInvite
    if not ai.enabled or type(msg) ~= "string" or type(sender) ~= "string" then return end
    if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
    local text = msg:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    if not Keywords()[text] then return end
    if ai.guildOnly and not IsGuildmate(sender) then return end
    if UnitInRaid(sender) or UnitInParty(sender) then return end
    if invitedAt[sender] and GetTime() - invitedAt[sender] < 10 then return end -- ignore repeat whispers
    if IsInGroup() and not (UnitIsGroupLeader("player") or (IsInRaid() and UnitIsGroupAssistant("player"))) then
        Print(ShortName(sender) .. " asked for an invite, but you're not leader or assist.")
        return
    end
    local count = GetNumGroupMembers()
    if IsInRaid() and count >= 40 then
        Print("Raid is full - couldn't invite " .. ShortName(sender) .. ".")
        return
    end
    if not IsInRaid() and count >= 5 then
        if ai.convertToRaid and UnitIsGroupLeader("player") then
            if C_PartyInfo and C_PartyInfo.ConvertToRaid then C_PartyInfo.ConvertToRaid() elseif ConvertToRaid then ConvertToRaid() end
        else
            Print("Party is full - couldn't invite " .. ShortName(sender) .. ".")
            return
        end
    end
    invitedAt[sender] = GetTime()
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if invite then
        pcall(invite, sender)
        Print("Auto-invited " .. ShortName(sender) .. ".")
    end
end

local function PromoteList()
    local set = {}
    for line in ((DB.autoPromote.names or "") .. "\n"):gmatch("([^\n,]*)[\n,]") do
        line = line:gsub("^%s+", ""):gsub("%s+$", ""):lower()
        if line ~= "" then set[line] = true end
    end
    return set
end

local promotePending
function BRT:AutoPromote()
    if promotePending then return end
    promotePending = true
    C_Timer.After(1, function() -- let roster changes settle first
        promotePending = false
        if not DB.autoPromote.enabled or not IsInRaid() or not UnitIsGroupLeader("player") then return end
        local list = PromoteList()
        if not next(list) then return end
        -- Forever names are "First Last". Match the full name; a bare first name in the list
        -- also matches, but only if exactly one raider has that first name.
        local roster, firstCount = {}, {}
        for i = 1, GetNumGroupMembers() do
            local name, rank = GetRaidRosterInfo(i)
            if name and not (issecretvalue and issecretvalue(name)) then
                local full = ShortName(name):lower()
                local first = full:match("^(%S+)%s") or full
                firstCount[first] = (firstCount[first] or 0) + 1
                table.insert(roster, { i = i, rank = rank, full = full, raw = name:lower(), first = first })
            end
        end
        for _, r in ipairs(roster) do
            if r.rank == 0 then
                local hit = list[r.full] or list[r.raw] or (list[r.first] and firstCount[r.first] == 1)
                if hit and PromoteToAssistant then pcall(PromoteToAssistant, "raid" .. r.i) end
            end
        end
    end)
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
local function Help()
    Print("commands:")
    print("  /brt - open/close the window")
    print("  /brt bar - show/hide the quick bar")
    print("  /brt lock - lock/unlock the quick bar")
    print("  /brt raidonly - only show the quick bar in a raid")
    print("  /brt minimap - show/hide the minimap icon")
    print("  /brt theme - switch between Modern Dark and Forever Classic")
    print("  /brt groups - raid groups and buff coverage (/brt groups preview for a sample raid)")
    print("  /brt ml <name> - make someone master looter")
    print("  /brt hs - check healthstones (players need Burb Raid Tools to report)")
    print("  /brt totems - open totem assignments")
    print("  /brt talents - show which totem/buff talents are detected on you")
    print("  /brt rc - ready check")
    print("  /brt pull [sec] | /brt cancelpull")
    print("  /brt break [min] | /brt cancelbreak")
    print("  /brt roll [item link] | /brt endroll | /brt cancelroll")
    print("  /brt send <message name> - send a saved message")
end

SLASH_BURBRAIDTOOLS1 = "/brt"
SLASH_BURBRAIDTOOLS2 = "/burbraid"
SlashCmdList.BURBRAIDTOOLS = function(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" then BRT:ToggleMain()
    elseif cmd == "help" then Help()
    elseif cmd == "bar" then
        DB.bar.shown = not DB.bar.shown
        BRT:LayoutBar()
        if DB.bar.shown and DB.bar.leadOnly and not (IsInGroup() and InLeadRole()) then
            Print("Quick bar is on, but only shows when you're raid lead or assist (change this in Settings).")
        end
    elseif cmd == "raidonly" then
        DB.bar.raidOnly = not DB.bar.raidOnly
        BRT:LayoutBar()
        Print(DB.bar.raidOnly and "Quick bar will only show in a raid." or "Quick bar shows everywhere.")
    elseif cmd == "lock" then
        DB.bar.locked = not DB.bar.locked
        BRT:LayoutBar()
        Print(DB.bar.locked and "Bar locked." or "Bar unlocked.")
    elseif cmd == "minimap" then DB.minimap.hide = not DB.minimap.hide BRT:UpdateMinimapButton()
    elseif cmd == "theme" then
        DB.theme = IsModern() and "forever" or "modern"
        BRT:ApplyTheme()
        Print("Theme: " .. THEME_NAMES[DB.theme])
    elseif cmd == "groups" or cmd == "g" then
        if rest == "preview" then BRT:ToggleGroups("preview") else BRT:ToggleGroups() end
    elseif cmd == "ml" then BRT.SetMasterLooterByName(rest)
    elseif cmd == "hs" or cmd == "stones" then BRT:OpenHealthstones()
    elseif cmd == "talents" then BRT:PrintMyTalents()
    elseif cmd == "totems" then
        DB.totemsShow = true
        BRT:ToggleGroups(G.preview and "preview" or "live")
        BRT:ProbeTotemTalents()
    elseif cmd == "rc" or cmd == "ready" then BRT:ReadyCheck()
    elseif cmd == "pull" then BRT:Pull(rest ~= "" and rest or nil)
    elseif cmd == "cancelpull" then BRT:CancelPull()
    elseif cmd == "break" then BRT:StartBreak(rest ~= "" and rest or nil)
    elseif cmd == "cancelbreak" then BRT:CancelBreak()
    elseif cmd == "roll" then BRT:StartRoll(rest, DB.rollSec)
    elseif cmd == "endroll" then BRT:FinishRoll()
    elseif cmd == "cancelroll" then BRT:CancelRoll()
    elseif cmd == "send" then
        for _, m in ipairs(DB.messages) do
            if m.name:lower() == rest:lower() then Send(m.text, m.channel) return end
        end
        Print("No message named \"" .. rest .. "\".")
    else Help() end
end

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
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(COMM_PREFIX) end
BRT:SetScript("OnEvent", function(self, event, arg1, arg2, arg3, arg4)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        BurbRaidToolsDB = BurbRaidToolsDB or {}
        DB = BurbRaidToolsDB
        if DB.messages == nil then DB.messages = DeepCopy(DEFAULT_MESSAGES) end
        CopyDefaults(DEFAULTS, DB)
        ApplyFonts()
    elseif event == "PLAYER_LOGIN" then
        CreateMain()
        CreateBar()
        CreateMinimapButton()
        CreateGroupsWindow()
        self:ApplyTheme()
        self:UpdateMinimapButton()
    elseif event == "CHAT_MSG_ADDON" then
        self:OnAddonMessage(arg1, arg2, arg3, arg4)
    elseif event == "READY_CHECK" then
        self:OnReadyCheck(arg1)
    elseif event == "INSPECT_READY" then
        self:OnInspectReady(arg1)
    elseif event == "CHAT_MSG_WHISPER" then
        self:OnWhisper(arg1, arg2)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PARTY_LEADER_CHANGED" then
        self:LayoutBar()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if self.layoutPending then self.layoutPending = nil self:LayoutBar() end
    elseif event == "CHAT_MSG_SYSTEM" then
        self:OnSystemMessage(arg1)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LOOT_METHOD_CHANGED" then
        if event == "GROUP_ROSTER_UPDATE" then
            self:LayoutBar()
            self:AutoPromote()
        end
        if not G.preview and not G.applying then self.RenderGroups() end
    end
end)

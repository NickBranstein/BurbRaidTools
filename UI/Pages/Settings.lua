-- Main window: Settings tab.
local _, ns = ...
local BRT = ns.BRT
local Button, Edit, Label, Check, Reg = ns.Button, ns.Edit, ns.Label, ns.Check, ns.Reg
local IsModern, ACCENTS, THEME_NAMES = ns.IsModern, ns.ACCENTS, ns.THEME_NAMES
local F_TEXT, F_SMALL, F_EDIT = ns.F_TEXT, ns.F_SMALL, ns.F_EDIT
local DB
ns.OnLoad(function(db) DB = db end)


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
    -- Two columns, so the whole left column fits the window's default height.
    for i, it in ipairs({ { "readycheck", "Ready Check" }, { "pull", "Pull Timer" }, { "breaktimer", "Break Timer" },
        { "roll", "Start Roll" }, { "groups", "Raid Groups" }, { "stones", "Healthstones" }, { "markers", "World Markers" } }) do
        local key = it[1]
        local c = Check(page, it[2], function() return bs.show[key] end, function(v) bs.show[key] = v BRT:LayoutBar() end)
        c:SetPoint("TOPLEFT", (i % 2 == 1) and 12 or 152, y)
        if i % 2 == 0 then y = y - 26 end
    end
    y = y - 26
    local sepRow = Row("Markers on their own movable bar", function() return bs.markersSeparate end,
        function(v) bs.markersSeparate = v BRT:LayoutBar() end, 20)
    ns.Tooltip(sepRow, "Marker bar", "Unlock the quick bar, then drag the marker bar's bottom-right corner",
        "to change its rows and columns.")
    Label(page, "Message buttons: tick \"Show on quick bar\"\non the Messages tab.", F_SMALL):SetPoint("TOPLEFT", 12, y - 4)

    Label(page, "Master Loot"):SetPoint("TOPLEFT", 10, y - 44)
    local ml = Check(page, "Master loot window", function() return DB.masterLootWindow end,
        function(v) DB.masterLootWindow = v if not v then ns.HideMasterLoot() end end)
    ml:SetPoint("TOPLEFT", 12, y - 66)
    ns.Tooltip(ml, "Master loot window", "When you loot a corpse as master looter, lists the items to hand out,",
        "with a Roll and a Give button for each.", "Also hides Blizzard's master loot menu while it's on.")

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
    local aiGuild
    local function UpdAI() aiGuild:SetAlpha(ai.enabled and 1 or 0.45) end
    Check(page, "Invite people who whisper a keyword", function() return ai.enabled end,
        function(v) ai.enabled = v UpdAI() end):SetPoint("TOPLEFT", x3 + 2, -28)
    aiGuild = Check(page, "Guild members only", function() return ai.guildOnly end,
        function(v) ai.guildOnly = v end)
    aiGuild:SetPoint("TOPLEFT", x3 + 22, -54)
    page:HookScript("OnShow", UpdAI)
    Label(page, "Keywords (comma-separated, whole message)", F_SMALL):SetPoint("TOPLEFT", x3, -80)
    local kw = Edit(page, 200)
    kw:SetPoint("TOPLEFT", x3, -96)
    kw:SetMaxLetters(100)
    kw:SetScript("OnShow", function(self) self:SetText(ai.keywords or "") end)
    kw:SetScript("OnTextChanged", function(self) ai.keywords = self:GetText() end)
    Check(page, "Turn the party into a raid when full", function() return ai.convertToRaid end,
        function(v) ai.convertToRaid = v end):SetPoint("TOPLEFT", x3 + 2, -126)

    Label(page, "Auto-promote to assist"):SetPoint("TOPLEFT", x3, -166)
    Check(page, "Promote these players when they join", function() return ap.enabled end,
        function(v) ap.enabled = v if v then BRT:AutoPromote() end end):SetPoint("TOPLEFT", x3 + 2, -188)
    Label(page, "Names (one per line)", F_SMALL):SetPoint("TOPLEFT", x3, -216)
    local box = CreateFrame("Frame", nil, page, "BackdropTemplate")
    box:SetPoint("TOPLEFT", x3, -232)
    box:SetSize(200, 96)
    Reg(box, "input")
    local sf = CreateFrame("ScrollFrame", nil, box)
    sf:SetPoint("TOPLEFT", 6, -6)
    sf:SetPoint("BOTTOMRIGHT", -6, 6)
    local names = CreateFrame("EditBox", nil, sf)
    names:SetMultiLine(true)
    names:SetAutoFocus(false)
    names:SetFontObject(F_EDIT)
    names:SetWidth(186)
    names:SetHeight(84)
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
    local apNote = Label(page, "Needs raid leader. Full name (First Last),\nor just a first name if it's unique in the raid.", F_SMALL)
    apNote:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -4)

    local honk = Check(page, "Honk", function() return DB.honk end, function(v) DB.honk = v end)
    honk:SetPoint("TOPLEFT", apNote, "BOTTOMLEFT", 2, -14)
    ns.Tooltip(honk, "Honk")

    Button(page, "Reset All Settings", 150, 22, ns.ResetAllSettings):SetPoint("BOTTOMLEFT", 10, 4)

    page:HookScript("OnShow", function() UpdScale() RefreshLook() end)
end

ns.Pages.settings = BuildSettingsPage

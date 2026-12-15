-- Main window: Messages tab.
local _, ns = ...
local BRT = ns.BRT
local Print, Send, CHANNELS, CHANNEL_LABEL = ns.Print, ns.Send, ns.CHANNELS, ns.CHANNEL_LABEL
local Button, Edit, Label, Check, Tooltip, Reg = ns.Button, ns.Edit, ns.Label, ns.Check, ns.Tooltip, ns.Reg
local linkTargets, F_EDIT, F_SMALL = ns.linkTargets, ns.F_EDIT, ns.F_SMALL
local DB
ns.OnLoad(function(db) DB = db end)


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

ns.Pages.messages = BuildMessagesPage

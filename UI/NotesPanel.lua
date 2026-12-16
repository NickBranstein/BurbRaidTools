-- Raid Groups window: the notes panel attached to its right edge.
local _, ns = ...
local Button, Label, Tooltip, Reg, CreateWindow = ns.Button, ns.Label, ns.Tooltip, ns.Reg, ns.CreateWindow
local F_EDIT, F_SMALL = ns.F_EDIT, ns.F_SMALL
local NOTES, CurrentRaid, SelectedNote, SelectNote = ns.NOTES, ns.CurrentRaid, ns.SelectedNote, ns.SelectNote
local NoteText, SaveNote = ns.NoteText, ns.SaveNote
local linkTargets = ns.linkTargets
local DB
ns.OnLoad(function(db) DB = db end)

local WIDTH, GAP = 300, 2
local panel

local function PickNote(btn)
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(btn, function(_, root)
            root:CreateTitle("Raid notes")
            for _, note in ipairs(NOTES) do
                root:CreateRadio(note.name, function() return SelectedNote() == note end, function() SelectNote(note) end)
            end
        end)
    else
        local idx = 1
        for i, note in ipairs(NOTES) do if note == SelectedNote() then idx = i end end
        SelectNote(NOTES[idx % #NOTES + 1])
    end
end

-- Shows the selected note. The text box remembers which note it holds, so typing always saves there.
local function RefreshNotes()
    if not panel then return end
    local note, edit = SelectedNote(), panel.edit
    if edit.note ~= note then
        edit.note = note
        edit:SetText(NoteText(note))
        edit:SetCursorPosition(0)
        panel.scroll:SetVerticalScroll(0)
    end
    panel.pick:SetText(note.name)
    panel.here:SetText(CurrentRaid() == note and "You're in this raid" or "")
end

-- Opens or closes the panel to match the saved setting.
local function LayoutNotes()
    local gwin = ns.gwin
    panel:SetShown(DB.notesShown)
    gwin.notesBtn:SetSelected(DB.notesShown)
    -- Keep the panel on screen too when the window is dragged to the right edge.
    gwin:SetClampRectInsets(0, DB.notesShown and WIDTH + GAP or 0, 0, 0)
    RefreshNotes()
end

local function ShowNotes(shown)
    DB.notesShown = shown
    LayoutNotes()
end

local function CreateNotesPanel(gwin)
    panel = CreateWindow("BurbRaidToolsNotes", "Raid Notes", WIDTH, 400)
    panel:SetParent(gwin)
    panel:SetToplevel(false)
    panel:SetClampedToScreen(false) -- the Raid Groups window is clamped for both
    panel:SetMovable(false)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", gwin, "TOPRIGHT", GAP, 0)
    panel:SetPoint("BOTTOMLEFT", gwin, "BOTTOMRIGHT", GAP, 0)
    panel.header:SetWidth(230)
    panel:SetScript("OnDragStart", function() gwin:StartMoving() end)
    panel:SetScript("OnDragStop", function() gwin:StopMovingOrSizing() end)
    panel.close:SetScript("OnClick", function() ShowNotes(false) end)

    panel.pick = Button(panel, "", WIDTH - 28, 22, PickNote)
    panel.pick:SetPoint("TOPLEFT", 14, -34)
    local arrow = panel.pick:CreateTexture(nil, "OVERLAY")
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    arrow:SetRotation(-math.pi / 2)
    arrow:SetSize(12, 12)
    arrow:SetPoint("RIGHT", -6, 0)
    Tooltip(panel.pick, "Choose a note", "Switches by itself when you enter a raid on the list.")
    panel.here = Label(panel, "", F_SMALL)
    panel.here:SetPoint("TOPLEFT", 16, -61)
    panel.here:SetTextColor(0.4, 0.9, 0.4)

    local box = CreateFrame("Frame", nil, panel, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 14, -77)
    box:SetPoint("BOTTOMRIGHT", -14, 32)
    Reg(box, "input")
    local sf = CreateFrame("ScrollFrame", nil, box)
    sf:SetPoint("TOPLEFT", 8, -8)
    sf:SetPoint("BOTTOMRIGHT", -8, 8)
    local edit = CreateFrame("EditBox", nil, sf)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFontObject(F_EDIT)
    edit:SetWidth(WIDTH - 44)
    edit:SetHeight(200)
    edit:SetMaxLetters(10000)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnTextChanged", function(self)
        if self.note then SaveNote(self.note, self:GetText()) end
    end)
    edit:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top, view = sf:GetVerticalScroll(), sf:GetHeight()
        y = -y
        if y < top then sf:SetVerticalScroll(y)
        elseif y + h > top + view then sf:SetVerticalScroll(y + h - view) end
    end)
    sf:SetScrollChild(edit)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        local max = self:GetVerticalScrollRange()
        self:SetVerticalScroll(math.max(0, math.min(max, self:GetVerticalScroll() - delta * 20)))
    end)
    box:EnableMouse(true)
    box:SetScript("OnMouseDown", function() edit:SetFocus() end)
    table.insert(linkTargets, edit)
    panel.scroll, panel.edit = sf, edit

    Label(panel, "Saves as you type. Only you can see this.", F_SMALL):SetPoint("BOTTOMLEFT", 16, 14)

    ns.notesPanel = panel
    -- Escape closes both windows, so reopen the panel with the main one.
    gwin:HookScript("OnShow", LayoutNotes)
    LayoutNotes()
end

ns.CreateNotesPanel = CreateNotesPanel
ns.RefreshNotes = RefreshNotes
ns.ShowNotes = ShowNotes

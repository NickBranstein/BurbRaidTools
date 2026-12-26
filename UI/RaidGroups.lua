-- Raid Groups panel: who is in which group and which buffs they cover.
local _, ns = ...
local BRT = ns.BRT
local FLAT, M, Flat, Reg, IsModern, Accent = ns.FLAT, ns.M, ns.Flat, ns.Reg, ns.IsModern, ns.Accent
local F_TEXT, F_SMALL = ns.F_TEXT, ns.F_SMALL
local Button, Label, Tooltip, CreateWindow, MakeResizable = ns.Button, ns.Label, ns.Tooltip, ns.CreateWindow, ns.MakeResizable
local ShortName, ClassColor, ClassName, SpellIcon = ns.ShortName, ns.ClassColor, ns.ClassName, ns.SpellIcon
local G, GStatus, EG, CollectMembers, PendingMoves = ns.G, ns.GStatus, ns.EG, ns.CollectMembers, ns.PendingMoves
local GetLootInfo, SetMasterLooter, MovePlayer, SwapPlayers, ApplyPlan =
    ns.GetLootInfo, ns.SetMasterLooter, ns.MovePlayer, ns.SwapPlayers, ns.ApplyPlan
local HS, HSIcon, HSState, HSSummary = ns.HS, ns.HSIcon, ns.HSState, ns.HSSummary
local BuffCovered, RenderTotems = ns.BuffCovered, ns.RenderTotems
local WhisperTotems, PostTotems, AutoSuggestTotems = ns.WhisperTotems, ns.PostTotems, ns.AutoSuggestTotems
local RAID_BUFFS, GROUP_BUFFS, PREVIEW_ROSTER = ns.RAID_BUFFS, ns.GROUP_BUFFS, ns.PREVIEW_ROSTER
local ELEMENTS, ELEMENT_COLOR = ns.ELEMENTS, ns.ELEMENT_COLOR
local ROLES, ROLE_BY_KEY = ns.ROLES, ns.ROLE_BY_KEY
local RoleOf, RoleOverride, SetRoleOverride, CountRoles, CountClasses =
    ns.RoleOf, ns.RoleOverride, ns.SetRoleOverride, ns.CountRoles, ns.CountClasses
local DB
ns.OnLoad(function(db) DB = db end)


local gwin, ghost
local groupFrames = {}
local badges, nBadges = {}, 0

local Render -- forward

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
            local sub = root:CreateButton("Role")
            local function Pick(text, role)
                sub:CreateRadio(text, function() return RoleOverride(m) == role end, function() SetRoleOverride(m, role) end)
            end
            Pick("Automatic", nil)
            for _, r in ipairs(ROLES) do Pick(r.name, r.key) end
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

-- "Players: 38   Tanks: 3   Healers: 9 ..." for the whole raid.
local function RoleCountText()
    local counts = CountRoles(G.members)
    local parts = { ("Players: |cffffffff%d|r"):format(counts.total) }
    for _, r in ipairs(ROLES) do
        local c = r.color
        table.insert(parts, ("|cff%02x%02x%02x%s:|r |cffffffff%d|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, r.plural, counts[r.key]))
    end
    return table.concat(parts, "     ")
end

-- "Warrior 5    Paladin 3 ..." in class colors.
local function ClassCountText()
    local parts = {}
    for _, c in ipairs(CountClasses(G.members)) do
        local r, g, b = ClassColor(c.class)
        table.insert(parts, ("|cff%02x%02x%02x%s|r |cffffffff%d|r"):format(r * 255, g * 255, b * 255, ClassName(c.class), c.count))
    end
    return table.concat(parts, "    ")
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
    else gwin.hint:SetText("Drag or click to move - right-click for loot and role") end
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

    gwin.roleCounts:SetText(RoleCountText())
    gwin.classCounts:SetText(ClassCountText())
    y = y + 42

    gwin.lootText:ClearAllPoints()
    gwin.lootText:SetPoint("TOPRIGHT", -14, -y - 2)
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
ns.Render = Render

local function CreateGroupsWindow()
    gwin = CreateWindow("BurbRaidToolsGroups", "Raid Groups", 660, 560)
    ns.gwin = gwin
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
        ns.InvalidateMyTalents()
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

    gwin.notesBtn = TB("Notes", 60, function() ns.ShowNotes(not DB.notesShown) end)
    gwin.notesBtn:SetPoint("LEFT", gwin.previewBtn, "RIGHT", 3, 0)
    Tooltip(gwin.notesBtn, "Raid notes", "Your own notes for each raid, such as which boss needs a certain totem.")
    ns.CreateNotesPanel(gwin)

    gwin.lootText = Label(gwin, "", F_SMALL)
    gwin.lootText:SetJustifyH("RIGHT")
    gwin.roleCounts = Label(gwin, "")
    gwin.roleCounts:SetPoint("TOP", 0, -67)
    gwin.classCounts = Label(gwin, "")
    gwin.classCounts:SetPoint("TOP", 0, -87)
    gwin.raidLabel = Label(gwin, "Raid-wide")
    gwin.groupsLabel = Label(gwin, "Groups")
    gwin.hint = Label(gwin, "Drag or click to move - right-click for loot and role", F_SMALL)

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
                local role, source = RoleOf(m)
                if role then
                    local how = source == "manual" and " (set by you)" or source == "guess" and " (guess - talents unknown)" or ""
                    local r = ROLE_BY_KEY[role]
                    GameTooltip:AddLine(r.name .. how, unpack(r.color))
                end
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
                GameTooltip:AddLine("Right-click: loot and role options", 0.5, 0.5, 0.5)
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
                G.pvTotems, G.pvTalents, G.pvRoles = nil, nil, nil
                G.previewRoster = {}
                for _, p in ipairs(PREVIEW_ROSTER) do
                    table.insert(G.previewRoster, { name = p[1], class = p[2], group = p[3], rank = p[4], role = p[5] })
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

ns.CreateGroupsWindow = CreateGroupsWindow

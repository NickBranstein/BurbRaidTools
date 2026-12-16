-- Raid notes: one private note per raid, plus a general one.
local _, ns = ...
local DB
ns.OnLoad(function(db) DB = db end)

-- Every note you can pick: { id, name }. Ids are the keys of DB.raidNotes.
local GENERAL = { id = "general", name = "General" }
local NOTES, NOTE_BY_ID = { GENERAL }, { [GENERAL.id] = GENERAL }
for _, r in ipairs(ns.RAIDS) do
    table.insert(NOTES, r)
    NOTE_BY_ID[r.id] = r
end

-- The listed raid you are inside, or nil.
local function CurrentRaid()
    if not GetInstanceInfo then return nil end
    local _, kind, _, _, _, _, _, id = GetInstanceInfo()
    if kind ~= "raid" then return nil end
    for _, r in ipairs(ns.RAIDS) do if r.id == id then return r end end
end

local function SelectedNote() return NOTE_BY_ID[DB.selectedNote] or GENERAL end
local function NoteText(note) return DB.raidNotes[note.id] or "" end

local function SaveNote(note, text)
    DB.raidNotes[note.id] = text:find("%S") and text or nil
end

local function SelectNote(note)
    DB.selectedNote = note.id
    ns.RefreshNotes()
end

-- After a loading screen: switch to the note for the raid you're in. Elsewhere, leave it alone.
local function SelectCurrentRaidNote()
    local raid = CurrentRaid()
    if raid then DB.selectedNote = raid.id end
    ns.RefreshNotes()
end

ns.NOTES = NOTES
ns.CurrentRaid = CurrentRaid
ns.SelectedNote = SelectedNote
ns.NoteText = NoteText
ns.SaveNote = SaveNote
ns.SelectNote = SelectNote
ns.SelectCurrentRaidNote = SelectCurrentRaidNote

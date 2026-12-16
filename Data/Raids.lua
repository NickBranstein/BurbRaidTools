-- Raids that can have a note in the Raid Groups notes panel, in menu order.
local _, ns = ...

-- id = the instance ID, the 8th value of GetInstanceInfo(). To find a new raid's, look it up in the
-- game's Map table (https://wago.tools/db2/Map). Notes are saved under the id, so never change one.
-- Raids are listed by hand because the game also flags some outdoor areas as raids.
-- Announced but not live yet: Scarlet Enclave = 2856.
local RAIDS = {
    { id = 3052, name = "The Barrow Deeps" },
    { id = 2981, name = "Hyjal Summit" },
    { id = 249,  name = "Onyxia's Lair" },
}

ns.RAIDS = RAIDS

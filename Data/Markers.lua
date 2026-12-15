local _, ns = ...


-- World markers, in raid icon order. wm = world marker index, icon = raid icon texture.
local MARKERS = {
    { wm = 5, icon = 1, name = "Star" },     { wm = 6, icon = 2, name = "Circle" },
    { wm = 3, icon = 3, name = "Diamond" },  { wm = 2, icon = 4, name = "Triangle" },
    { wm = 7, icon = 5, name = "Moon" },     { wm = 1, icon = 6, name = "Square" },
    { wm = 4, icon = 7, name = "Cross" },    { wm = 8, icon = 8, name = "Skull" },
}

ns.MARKERS = MARKERS

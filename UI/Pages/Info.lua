-- Main window: Features and Changelog tabs.
local _, ns = ...
local FEATURES, CHANGELOG, ChangelogSections = ns.FEATURES, ns.CHANGELOG, ns.ChangelogSections
local ScrollText, AccentHex = ns.ScrollText, ns.AccentHex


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
            for _, part in ipairs(ChangelogSections(e)) do
                table.insert(out, "|cffffffff" .. part[1] .. "|r")
                for _, line in ipairs(part[2]) do table.insert(out, "  -  " .. line) end
            end
            table.insert(out, " ")
        end
        return table.concat(out, "\n")
    end)
end

ns.Pages.features = BuildFeaturesPage
ns.Pages.changelog = BuildChangelogPage

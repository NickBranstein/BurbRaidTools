-- Changelog output built from Data/Changelog.lua, the single source for release notes
-- (it also feeds the in-game Changelog tab).
--   luajit scripts/changelog.lua                    print the full history (CHANGELOG.md format)
--   luajit scripts/changelog.lua --write            write CHANGELOG.md (`make changelog`)
--   luajit scripts/changelog.lua --notes [version]  print one version's notes, default the newest.
--     Used for the per-release notes the packager uploads (RELEASE_NOTES.md); exits 1 if the
--     version has no entry.
local ns = {}
assert(loadfile("Data/Changelog.lua"))("BurbRaidTools", ns)

local function Entry(out, e)
    for _, sec in ipairs(ns.ChangelogSections(e)) do
        table.insert(out, "### " .. sec[1])
        table.insert(out, "")
        for _, line in ipairs(sec[2]) do table.insert(out, "- " .. line) end
        table.insert(out, "")
    end
end

local function Full()
    local out = { "# Changelog", "" }
    for _, e in ipairs(ns.CHANGELOG) do
        table.insert(out, "## " .. e.version)
        table.insert(out, "")
        Entry(out, e)
    end
    return table.concat(out, "\n")
end

local function Notes(version)
    version = version or ns.CHANGELOG[1].version
    for _, e in ipairs(ns.CHANGELOG) do
        if e.version == version then
            local out = { "## Burb Raid Tools " .. e.version, "" }
            Entry(out, e)
            return table.concat(out, "\n")
        end
    end
end

if arg[1] == "--write" then
    local f = assert(io.open("CHANGELOG.md", "w"))
    f:write(Full())
    f:close()
elseif arg[1] == "--notes" then
    local md = Notes(arg[2])
    if not md then
        io.stderr:write(("No entry for version %s in Data/Changelog.lua\n"):format(tostring(arg[2])))
        os.exit(1)
    end
    io.write(md)
else
    io.write(Full())
end

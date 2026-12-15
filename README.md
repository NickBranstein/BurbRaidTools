# Burb Raid Tools

A raid-leading addon for **WoW: Forever**: a quick bar and main window with message buttons,
MS/OS rolls, world markers, ready check, pull and break timers, raid groups, healthstone checks
and totem assignments.

## Usage

- `/brt` (or `/burbraid`): open the main window
- `/brt help`: list all commands
- Also opens from the minimap button and the addon compartment.

## Development

Tools (Homebrew): `brew install luajit luacheck bash` (bash 4.3+ is needed by the packager)

```sh
make check      # luacheck + tests (run before committing)
make changelog  # regenerate CHANGELOG.md after editing Data/Changelog.lua
make package    # check, then build .release/ with the BigWigs packager (no upload)
```

`make package` downloads a pinned, checksum-verified copy of the
[BigWigs packager](https://github.com/BigWigsMods/packager) into `.tools/` on first use, so local
zips are built exactly like releases. Like the release build, it packages **tracked files only**:
`git add` new files before packaging.

The repo root is the addon folder, so it can be dropped (or symlinked) into `Interface/AddOns` as is.
Use `/reload` in game for Lua changes; new files, renamed files and `.toc` edits need a full client restart.

Tests run the addon in LuaJIT against a stubbed WoW API (`tests/wow_stub.lua`): they load every
file in TOC order, build every window, run every slash command, and unit-test the logic (rolls,
chat splitting, channels, talents, settings). They can't catch layout or real-API problems, so
still check changes in game.

Editor support: VS Code with the Lua and WoW API extensions (see `.vscode/extensions.json`).

## Layout

| Path | Purpose |
| --- | --- |
| `BurbRaidTools.toc` | Manifest: interface versions, version, saved variables, file load order |
| `Core/` | Namespace, saved-variable defaults, chat/addon messaging, slash commands, events |
| `Data/` | Static tables: buffs, totems, markers, preview raid, changelog/features text |
| `Modules/` | Feature logic: timers, rolls, roster/plan mode, healthstones, talents, totems, auto-invite |
| `UI/` | Theme and widgets, main window + `UI/Pages/` tabs, quick bar, minimap, Raid Groups |
| `Media/` | Icon (64x64 32-bit TGA) |
| `tests/` | Stubbed WoW environment and test runner |
| `scripts/changelog.lua` | Generates `CHANGELOG.md` (full history) and per-release notes from `Data/Changelog.lua` |
| `.github/workflows/release.yml` | Tag-triggered release: check, package, publish |
| `.pkgmeta` | BigWigs packager config (package name, release notes, files left out of the zip) |

## License

[MIT](LICENSE)

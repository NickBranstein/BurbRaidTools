# Burb Raid Tools

WoW addon for the **WoW: Forever** client (raid-leading helpers). Lua 5.1, WoW UI API.

## Commands
- `make check`: luacheck + tests. Run after every change; both must be clean.
- `make changelog`: regenerate CHANGELOG.md after editing `Data/Changelog.lua` (a test fails if it's stale).
- `make package`: builds `.release/` with the pinned BigWigs packager (no upload). Packages tracked files only.
- Tests: `luajit tests/run.lua` (needs `brew install luajit luacheck`; packaging also needs `bash`).

## Structure
- Repo root = addon folder; the folder name must stay `BurbRaidTools` to match the TOC.
- `BurbRaidTools.toc` lists every Lua file in load order. New files must be added there (a test checks this).
- Folders: `Core/` (namespace, DB, chat/comm, slash commands, `Events.lua` loads last), `Data/` (static tables),
  `Modules/` (logic), `UI/` (theme, widgets, windows; main-window tabs in `UI/Pages/`).

## How files share code
- Every file starts `local _, ns = ...`; `ns` is the addon's private table. Export with `ns.Name = Name` at the
  bottom of a file and import with `local Name = ns.Name` at the top of a later file.
- Something defined in a *later* file must be looked up at call time (`ns.Render()`, `ns.gwin`, `ns.main`),
  not captured at load. Modules call the Raid Groups renderer through `local function Render() ns.Render() end`.
- Saved variables: files that need them declare `local DB` + `ns.OnLoad(function(db) DB = db end)`.
  New settings go in `DEFAULTS` (Core/Core.lua); `CopyDefaults` fills missing keys, so additions need no migration.
  Renaming, moving or changing the meaning of a saved setting needs a migration: bump `SCHEMA` and add
  `MIGRATIONS[SCHEMA]` in Core/Core.lua.
- Intended globals only: `BurbRaidTools`, `BurbRaidToolsDB`, `BurbRaidTools_OnAddonCompartmentClick`,
  `SLASH_BURBRAIDTOOLS*`, `SlashCmdList`/`StaticPopupDialogs` entries, and named frames.
- New WoW API names: add them to `read_globals` in `.luacheckrc`, and to `tests/wow_stub.lua` if load/login needs them.

## Releases
- `.github/workflows/release.yml` runs only on pushed tags starting with a digit: `make check`, then the BigWigs
  packager publishes. Keep its packager pin in step with `PACKAGER_VERSION` in the Makefile.
- Never commit `.env` (packager API tokens).
- Uploads use per-release notes: `RELEASE_NOTES.md` (generated, gitignored, not shipped) holds only the released
  version's entry, via `scripts/changelog.lua --notes`. `.pkgmeta`: keep comments on their own lines (the
  packager's YAML reader treats inline comments as part of the value).

## Conventions
- 4-space indent, LF line endings.
- The TOC targets WoW: Forever only (`16001`); the packager turns each interface number into a CurseForge game
  version, so don't add retail ones. Guard APIs that may not exist on the client:
  `(C_AddOns and C_AddOns.X) or LegacyX`.
- Two themes ("modern" and "forever"); create widgets through the `ns.Button/Edit/Check/...` helpers or `ns.Reg`
  so theme switching restyles them.
- The version is the git tag (no `v` prefix). The TOC's `## Version` is the packager token and must stay that way;
  the addon reads it as `ns.VERSION`, which is `dev` when unpackaged. Never write the literal token in a `.lua`
  file: the packager replaces it in Lua too.
- For user-visible changes, add a `CHANGELOG` entry (Data/Changelog.lua, newest first, version = the tag it will
  ship as; split into `features` and `fixes`), run `make changelog`, and update `FEATURES` if needed. Don't hand-edit CHANGELOG.md.

## Testing limits
Tests use a permissive widget stub: they catch load errors, nil references, broken logic and leaked globals,
not layout or real-API behaviour. Verify UI changes in game (`/reload`; restart for new files or TOC changes).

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

## Versioning and releases

The version is the git tag. `## Version` in the TOC is the packager's `@project-version@` token,
which the packager replaces with the tag; the addon reads it at runtime (`ns.VERSION`). Running
straight from the repo, the addon shows `dev`. Untagged builds get a version like `1.0.0-3-gabc1234`
(or just the commit hash before the first tag).

Tags have no `v` prefix. The tag also sets the release type on CurseForge / Wago:
`1.1.0-alpha` publishes as alpha, `1.1.0-beta` as beta, `1.1.0` as a release.

To release:

1. Add an entry at the top of `CHANGELOG` in `Data/Changelog.lua` whose version is the tag you'll create.
2. `make changelog`, then `make package` and check the zip in `.release/`.
   Each upload's release notes contain only that version's entry (like most addon pages);
   the full history stays in `CHANGELOG.md` and the in-game Changelog tab.
3. Commit, then tag that commit (`git tag 1.0.0`). `make check` on a tagged commit fails if the tag
   and the top changelog entry don't match.
4. Push the tag (`git push origin 1.0.0`). `.github/workflows/release.yml` runs `make check`, then the
   same pinned packager, and publishes. Nothing is built or published on ordinary pushes; only tags
   that start with a digit trigger it.

One-time publishing setup:

- Push the repo to GitHub. Every tag then gets a GitHub Release with the zip.
- CurseForge: add `## X-Curse-Project-ID: <id>` to the TOC and a `CF_API_TOKEN` repository secret.
- Wago: add `## X-Wago-ID: <id>` to the TOC and a `WAGO_API_TOKEN` repository secret.
- Each site is skipped until both its ID and its token exist, so these can be added one at a time.

For local experiments with tokens, the packager also reads a `.env` file in the repo root (gitignored).
`make package` never uploads, even with tokens present.

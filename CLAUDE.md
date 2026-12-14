# Burb Raid Tools

WoW addon for the **WoW: Forever** client (raid-leading helpers). Lua 5.1, WoW UI API.

## Structure
- Repo root = addon folder. Folder name must stay `BurbRaidTools` to match `BurbRaidTools.toc`.
- `BurbRaidTools.toc` lists every Lua file to load, in order. Add new files there.
- `BurbRaidTools.lua` holds all code (single file, ~3.9k lines), organized into sections with `----` banner comments.
- Saved variables: `BurbRaidToolsDB`. New settings go in `DEFAULTS`; `CopyDefaults` fills missing keys on load, so no migration is needed for additions.

## Conventions
- 4-space indent, LF line endings.
- Keep everything `local`; the only intended globals are `BurbRaidTools`, `BurbRaidToolsDB`, `BurbRaidTools_OnAddonCompartmentClick`, and the `SLASH_BURBRAIDTOOLS*` / `SlashCmdList` entries. Mutually recursive helpers use forward-declared locals (`local Render -- forward`).
- The TOC targets several interface versions (`16001, 120105, 120107`). Guard APIs that may not exist on every client, following the existing pattern: `(C_AddOns and C_AddOns.X) or LegacyX`.
- Two themes ("modern" and "forever"); register new widgets through the `Skin`/`Reg` helpers so theme switching restyles them.
- When shipping user-visible changes, add a `CHANGELOG` entry (newest first) and update `FEATURES` if needed; bump `## Version` in the TOC.

## Testing
No test harness or local Lua; changes are verified in game (`/reload`; restart the client for new files or TOC changes).

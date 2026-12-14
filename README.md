# Burb Raid Tools

A raid-leading addon for **WoW: Forever**: a quick bar and main window with message buttons,
MS/OS rolls, world markers, ready check, pull and break timers, raid groups and healthstone checks.

## Usage

- `/brt` (or `/burbraid`): open the main window
- `/brt help`: list all commands
- Also opens from the minimap button and the addon compartment.

## Development

The repo root is the addon folder, so link it straight into your AddOns directory:

```sh
ln -s "$PWD" "/Applications/World of Warcraft/<flavor>/Interface/AddOns/BurbRaidTools"
```

Replace `<flavor>` with the client folder for WoW: Forever (for example `_classic_`).
Use `/reload` in game to pick up Lua changes. New or renamed files (including `Media/`) and `.toc` edits need a full client restart.

Editor support: VS Code with the [Lua](https://marketplace.visualstudio.com/items?itemName=sumneko.lua)
and [WoW API](https://marketplace.visualstudio.com/items?itemName=ketho.wow-api) extensions (see `.vscode/extensions.json`).

## Layout

| Path | Purpose |
| --- | --- |
| `BurbRaidTools.toc` | Addon manifest (interface versions, saved variables, file list) |
| `BurbRaidTools.lua` | All addon code |
| `Media/icon.tga` | Minimap / addon-list icon (64x64 32-bit TGA) |
| `.pkgmeta` | Packaging config for the BigWigs packager |

## Releasing

1. Bump `## Version` in `BurbRaidTools.toc`.
2. Add an entry to the top of `CHANGELOG` in `BurbRaidTools.lua` (shown in the in-game Changelog tab).
3. Tag the commit (`git tag v1.0.1`) and package with the BigWigs packager, or zip the folder without the dev files listed in `.pkgmeta`.

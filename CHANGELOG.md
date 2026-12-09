# Changelog

## 2.5.0

- European Portuguese: set `Config.Locale = 'pt-pt'` (`locales/pt-pt.lua`).
- Update check: at start and then once a day the server (never a player's client) asks GitHub for the latest release. The menu title shows the installed version. When a newer one exists, the console prints a line and a pink "Update available" badge replaces the version next to the title (also in menus that are already open); hovering shows both versions and clicking opens the release page. One request to api.github.com, nothing about your server or players is sent. Turn it off with `Config.UpdateCheck = { enabled = false }`; point `repo` at your own fork if you have one.

## 2.4.1

- Fix: after **Check cameras** the list shows only the problem cameras, and that filter stayed on after you deleted them, hiding every new camera. Deleting a camera now refreshes the problem list, the filter turns itself off when nothing is left, and creating new cameras also switches it off.

## 2.4.0

- Languages are files: `Config.Locale = 'pt'` loads `locales/pt.lua`. `locales/en.lua` lists every text (copy it to start a new language). `Config.Messages` stays for single texts and wins over the file. Replaces `messages-template.lua`.

## 2.3.1

- New cameras show up in My cameras: their group opens by itself, and if the search or a filter hides a new camera you get a note saying so.

## 2.3.0

- The menu is translatable: buttons, labels, hints, placeholders and lists now go through `Config.Messages`, like the in-game messages. `messages-template.lua` lists all 289 texts, ready to copy into `config.lua`.

## 2.2.0

- More settings in `config.lua`: `Config.Checks`, `CheckDistance`, `CheckLines`, `UndoSteps`, `NearbyMax`, `Blips` (sprite, size, colours), `TypeColours`, `RememberMenu`. Each has a fallback, so an older `config.lua` keeps working.

## 2.1.0

- **Nearby**: a Type box next to the group, so cameras from **Create all nearby** arrive with their type.
- A checkbox on each group heading ticks or unticks the whole group.
- `Config.TypeJobs`: jobs a camera gets with its type (new cameras, and ticked cameras without jobs).
- **Limits** for ticked cameras: min and max zoom, tilt and turn in one go.
- The menu remembers its tab, sorting, filters and ticked-cameras action.
- With the problem filter on, Previous/Next become Previous/Next problem, and saving a camera refreshes the problem list.

## 2.0.0

- **Undo** for bulk actions (Type, Group, Name, Jobs, Numbering, Import, Match props, Create cameras, Delete, Renumber): up to 5 steps, while nothing else has changed the list.
- **Renumber** button on cameras with a repeated number in the problem list; the list refreshes afterwards.
- The type of each camera shows as a coloured tag in My cameras.

## 1.9.3

- **Tick all** ticks every camera, also in closed groups. Group headings show how many of their cameras are ticked. Closing a group no longer unticks its cameras.

## 1.9.2

- Shorter text in the problem bar.

## 1.9.1

- My cameras is less crowded: search has its own row, the group and type filters share the next one; ticked cameras get one action row picked from a list (Group, Type, Name, Jobs) instead of four; **Export ticked** only shows once something is ticked; **New IDs from** moved into Tools.

## 1.9.0

- **Check cameras** now filters My cameras to just the cameras with a problem, tagged with the reason. **Check again** and **Show all** sit in a bar above the list.

## 1.8.1

- Fix: **Type ticked** did nothing (the menu sent the type under the name of the message itself).

## 1.8.0

- Messages shown in game (notifications and results) can be translated or reworded with `Config.Messages`. Menu buttons and labels stay English. A translation with the wrong placeholders falls back to English.

## 1.7.0

- **Show cameras on the map**: one map dot per saved camera, coloured by type and named with its name and type.

## 1.6.0

- **Check cameras**: lists numbers used twice, cameras in the same place and cameras without a name. Changes nothing.

## 1.5.0

- **Export by type**: one file per type (`export-bank.lua`...), with the same numbers as a single export.
- New cameras with a type take their number from their type's gap (after its highest number, below the next other camera). Other new cameras go above every number once types are in use, so reserved gaps stay free.
- **Export ticked** and previews number new cameras against the whole list, so a number is never given twice.

## 1.4.0

- **Number by type** orders cameras inside a type by group (A to Z), then by name (`Bank #2` before `Bank #10`), and no longer renames cameras.
- `Robberies` added to the default `Config.Types`.

## 1.3.0

- **Number all groups** is now **Number by type**: cameras are numbered type by type in the order of `Config.Types`, leaving `Config.NumberGap` (default 10) free numbers after each type for cameras added later. Groups stay together inside a type.

## 1.2.0

- **Type**: a fixed category for each camera (police department, courthouse, hospital, bank...), picked from a dropdown in the camera panel or set for ticked cameras with **Type ticked**. The list is `Config.Types`.
- My cameras can be filtered by type next to the group filter; search also finds types.
- `type` can be ticked in the export format (off by default).

## 1.1.0

- **Number all groups** now counts up from **New IDs from** (default 1), group after group, instead of reusing each group's old numbers, so the list no longer starts at 60 or so. Numbers held by cameras without a group are skipped.

## 1.0.0 (2026-12-06)

First release.

- Find CCTV camera props in the map, look through them, adjust and save the view in game.
- Starting views for 23 stock camera models that learn from your saved cameras, with named presets per model.
- Groups, sorting by distance, bulk naming and renumbering; per-camera zoom, tilt and turn limits.
- Import of an existing camera list, and Lua export with your own field names, order and extra fields.
- Jobs per camera, written to the export for your camera script.
- Access by ACE permission, framework job or group (ESX, QBCore, Qbox). A bypass for test servers is off as shipped.
- Command, key, menu look, controls and messages set in `config.lua`.
- Every option shows its default and whether to change it, and has a fallback if your `config.lua` lacks it.
- Everything the menu sends is checked on the server; menu messages are ignored until the server has let the player in. Requests are rate limited per player (`Config.RateLimit`), and cameras, presets and backups are capped (`Config.MaxCameras`, `MaxPresets`, `MaxBackups`).

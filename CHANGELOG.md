# Changelog

## 1.2.4 (2026-12-26)

### Fixes and small improvements

- Hardened the menu: the Update button only opens GitHub links, and the menu ignores messages it does not know.

## 1.2.3 (2026-12-24)

### Fixes and small improvements

- Two people editing at once: saving over a camera someone else changed or deleted is now refused. Your values stay in the editor, and saving again replaces the other person's changes. When you update, copy all the files together.
- Damaged data in server storage no longer stops the resource from starting.
- A save is no longer refused when another admin's bulk action included the camera but did not change it.
- A `cameras.json` that is valid JSON but not a list is kept as a backup instead of being overwritten with an empty list.
- Backups are never written over (`cameras.json.bak`, `cameras.json.2.bak`...). When `cameras.json` or `presets.json` differs from the data last saved, the file still wins, the other copy is kept as `.saved.bak` and the server console says so.
- The duck in the menu is the new Quack duck, the same one in every Quack tool. It keeps its own colours when you pick an accent colour.

## 1.2.2 (2026-12-19)

### Fixes and small improvements

- Presets show turn, tilt, roll, zoom and offset on separate lines instead of one long sentence.

## 1.2.1 (2026-12-19)

### New features

- **Accent colour**: each player picks their own from the round button at the top (eight colours, a rainbow slider or `#rrggbb`). The menu shows a colour while you point at it or drag. **Reset** goes back to `Config.UiAccent`.

## 1.2.0 (2026-12-10)

### New features

- **Photos** tab: tick cameras and take a picture of each one's view, saved on the server. It lists the files the cameras will get, has a resolution list (240p to 1080p) and a **Preview** of the first ticked camera. Pictures are scaled down, never cut or enlarged (default: at most 1280x720 webp). `/cctvphotos` photographs every saved camera, or only the numbers you type after it, and **G** in the camera view photographs the view you are editing. It needs the [screenshot-basic](https://github.com/citizenfx/screenshot-basic) resource; without it the tab says so and the server ignores uploads. `Config.Photos` sets the folder, the resource to save into, the file name (`cam-{id}`, `{group}`, `{type}`), `names` for fixed names per camera number, `onlyNamed`, format, size, quality and the wait at each camera. `Config.PhotoCommand` renames or removes the command.
- **Move up / down**: untick **By distance** and each camera gets ▲ and ▼ buttons that swap its number with the neighbour above or below, so you choose the order. **Undo** reverts it. Both cameras need a number.
- **Name ticked** numbers the names in that list order when **By distance** is unticked.
- **Renumber names** keeps each ticked name and renumbers its `#n` in camera number order, so the lowest-numbered `DBC` camera becomes `DBC #1`.
- **Delete** in the ticked-cameras list removes every ticked camera at once. It asks for a second click and **Undo** brings them back.
- **Export** is its own tab: the field checklist, preview, **Export ticked** / **Export all** / **By type** and the result in one box. **Reset to default** forgets the saved field choice.

### Changes

- The export writes only `label`, `coords` and `r` by default. Tick the fields your script reads in the **Export** tab; the choice is saved on the server for every later export.

### Bug fixes

- A zoom or limit field (`fov`, `minFov`, `maxFov`, tilt, turn) ticked in the export checklist was still left out of cameras that kept the default value. A ticked field is now written for every camera.

### Upgrading from 1.1.0

Open the **Export** tab and check the preview before your next export.
- If you never touched the checklist, the export now has only `label`, `coords` and `r`. Tick `canRotate`, `isOnline` and anything else your script reads.
- If you ticked or unticked any box before, that choice was saved with every box. Fields that were ticked, including the zoom, tilt and turn limits, are now written for every camera. Untick the ones you do not need, or press **Reset to default**.

## 1.1.0 (2026-12-09)

### New features

- **Type**: a fixed category for each camera (police department, courthouse, hospital, bank, robberies and so on), chosen from a list in the camera panel or set on ticked cameras with **Type ticked**. The list is `Config.Types`. You can filter My cameras by type, search finds types, each camera shows its type as a coloured tag, and `type` can be added to the export (off by default).
- **Number by type** replaces **Number all groups**. Cameras are numbered type by type in the order of `Config.Types`, from **New IDs from** (default 1), with `Config.NumberGap` free numbers (default 10) left after each type for cameras you add later. Inside a type they go by group, then by name (`Bank #2` before `Bank #10`). Names are not changed.
- New cameras with a type take a free number from their type's gap. Other new cameras go above every number once types are in use, so the reserved gaps stay free.
- **Check cameras** finds numbers used twice, cameras in the same place and cameras without a name. My cameras then lists only those, each with its reason, and **Check again** and **Show all** sit above the list. **Renumber** gives a repeated number a free one. With the problem filter on, Previous and Next step through the problem cameras only.
- **Undo** for bulk actions (Type, Group, Name, Jobs, Numbering, Import, Match props, Create cameras, Delete, Renumber). Up to 5 steps, kept in server memory, and only while nothing else has changed the list.
- **Export by type** writes one file per type (`export-bank.lua` and so on), numbered like a single export.
- **Show cameras on the map**: one dot per saved camera, coloured by type and labelled with its name and type.
- **Limits** for ticked cameras: minimum and maximum zoom, tilt and turn in one go.
- A Type box on **Nearby**, so cameras from **Create all nearby** arrive with their type.
- `Config.TypeJobs`: jobs a camera gets with its type.
- A checkbox on each group heading ticks the whole group. **Tick all** also ticks cameras in closed groups.
- The menu remembers its tab, sorting, filters and the action chosen for ticked cameras, even after a game restart.
- **Languages are files.** `Config.Locale = 'pt-pt'` loads `locales/pt-pt.lua`. `locales/en.lua` lists every text, so you can copy it to start another language. `Config.Messages` still works for single texts and wins over the file. European Portuguese is included.
- **Update check.** At start and then once a day, the server (never a player's client) asks GitHub for the latest release. When a newer one exists, the console prints a line and an **Update available** badge appears next to the menu title, also in menus that are already open. Hovering shows both versions and clicking opens the release page. It sends one request to api.github.com and nothing about your server or players. Turn it off with `Config.UpdateCheck = { enabled = false }`; set `repo` if you use a fork.
- New settings in `config.lua`: `Config.UpdateCheck`, `Locale`, `Types`, `NumberGap`, `TypeJobs`, `TypeColours`, `Checks`, `CheckDistance`, `CheckLines`, `UndoSteps`, `NearbyMax`, `Blips` and `RememberMenu`. Each has a fallback, so an older `config.lua` keeps working.

### Changes

- Numbering counts up from **New IDs from** (default 1). **Number all groups** used to hand each group its own old numbers again, so a list imported with numbers around 60 kept starting there. Numbers held by cameras with neither type nor group are skipped.
- My cameras is less crowded. Search has its own row, the group and type filters share the next one, ticked cameras get one action row chosen from a list (Group, Type, Name, Jobs, Limits), and **New IDs from** moved into Tools.
- New cameras show up in the list: their group opens by itself, and if the search or a filter hides a new camera, a note says so.
- The menu title shows the installed version.
- Menu text, in-game messages and results all go through the language file or `Config.Messages`. A translation with the wrong `%s` or `%d` markers falls back to English.
- `Robberies` is added to the default `Config.Types`.

### Bug fixes

- **Export ticked** and the export preview gave a camera that had no number yet a number that could already belong to a camera you had not ticked, so two cameras could end up with the same number. New numbers are now worked out over the whole list, and the result matches **Export all**.

## 1.0.0 (2026-12-06)

First release.

- Find CCTV camera props in the map, look through them, adjust and save the view in game.
- Starting views for 23 stock camera models that learn from your saved cameras, with named presets per model.
- Groups, sorting by distance, bulk naming and renumbering; per-camera zoom, tilt and turn limits.
- Import of an existing camera list, and Lua export with your own field names, order and extra fields.
- Jobs per camera, written to the export for your camera script.
- Access by ACE permission, framework job or group (ESX, QBCore, Qbox). A bypass for test servers is off by default.
- Command, key, menu look, controls and messages set in `config.lua`.
- Every option shows its default and whether to change it, and has a fallback if your `config.lua` lacks it.
- Everything the menu sends is checked on the server; menu messages are ignored until the server has let the player in. Requests are rate limited per player (`Config.RateLimit`), and cameras, presets and backups are capped (`Config.MaxCameras`, `MaxPresets`, `MaxBackups`).

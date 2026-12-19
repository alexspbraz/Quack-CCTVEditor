# Quack-CCTVEditor: CCTV camera editor for FiveM

<a href="https://ko-fi.com/alexquack"><img src="https://img.shields.io/badge/Ko--fi-support%20me-ff7ac8?style=for-the-badge&logo=kofi&logoColor=white" alt="Support me on Ko-fi"></a>

An in-game tool for setting up CCTV cameras. Instead of guessing coordinates and rotations and restarting to test them, you walk up to a camera prop, look through it, adjust the view live, save it and export ready-to-paste Lua.

It is only an editor: your CCTV script still runs the cameras and reads the entries the editor exports.

Changes are listed in the [changelog](CHANGELOG.md).

<p>
  <img src="docs/saved.png" alt="My cameras: filters, cameras under their group with type tags, and the actions for ticked cameras" width="270">
  <img src="docs/edit.png" alt="Edit panel with name, group, type, jobs and sliders for position, angle and zoom" width="270">
  <img src="docs/problems.png" alt="Check cameras lists only the cameras with a problem, each with its reason" width="270">
</p>

Screenshots of the panel with sample data.

## Contents

[Features](#features) · [Install](#install) · [Permissions](#permissions) · [Update](#update) · [Quick start](#quick-start) · [The menu](#the-menu) · [Controls](#controls-while-a-camera-is-open) · [Groups, order and numbering](#groups-types-and-numbering) · [Starting views, learning and presets](#starting-views-learning-and-presets) · [Zoom and view limits](#zoom-and-view-limits) · [Import](#import-your-existing-cameras) · [Export](#export) · [Your data](#your-data) · [Configuration](#configuration) · [Troubleshooting](#troubleshooting)

## Features

- Finds CCTV camera props already in the map; aim at anything the scan misses
- Live preview through a real scripted camera, with keys, mouse, sliders and number inputs
- Starting views for 23 stock camera models that learn from the cameras you save; named presets per model
- Groups, a fixed camera type (police, bank, hospital...), and numbering by type that leaves free numbers for later
- Check cameras finds repeated numbers, cameras in the same place and cameras without a name
- Undo for bulk actions; import of an existing camera list; Lua export of all, ticked or per-type cameras
- Photos of the cameras' views, scaled down and compressed, saved as image files
- Jobs, zoom, tilt and turn limits per camera, and an export format you shape
- English and European Portuguese included; a language is one file
- Each player picks their own accent colour
- Access by ACE permission or framework job or group; no framework needed and no dependencies

## Requirements

A FiveM server with Lua 5.4 support. Works with any framework or none.

## Install

1. Download the zip from the [latest release](https://github.com/alexspbraz/Quack-CCTVEditor/releases/latest) and copy the `Quack-CCTVEditor` folder in it into your server's `resources`.
2. Add to `server.cfg`:
   ```
   ensure Quack-CCTVEditor
   ```
3. Give yourself access: see [Permissions](#permissions). Without it nobody can open the editor.
4. Type `/cctv` in game.

## Permissions

All of this is in `config.lua` and `server.cfg`; restart the resource after changing `config.lua`. Pick one:

**1. ACE permission** (the shipped setting). Add to `server.cfg`, with your own license:

```
add_ace group.admin quackcctv allow
add_principal identifier.license:YOUR_LICENSE group.admin
```

**2. No permission check (test server only).** Every player who joins can teleport to cameras and edit, delete, renumber, import and export them. No `server.cfg` lines needed.

```lua
Config.BypassPermission = true
```

**3. Framework jobs or groups, no ACE for this resource.** Anyone matching is let in:

```lua
Config.Access = {
    jobs = { police = 2, mechanic = 0 },  -- job = lowest grade; { 'police' } = any grade
    groups = { 'admin' },                 -- ESX: the player's group. QBCore / Qbox / standalone: an ACE of that name
}
```

Jobs need ESX, QBCore or Qbox. For a multi-job script, also set `Config.GetJobs` (see [Configuration](#configuration)). A standalone server has no jobs, so use 1 or 2.

The server limits how fast one player can send requests (`Config.RateLimit`), and stops at `Config.MaxCameras`, `Config.MaxPresets` and `Config.MaxBackups`.

These settings only decide who opens the editor. Who may **view** a camera in your CCTV script is set per camera: [Jobs per camera](#jobs-per-camera).

## Update

1. Back up the `Quack-CCTVEditor` folder on the server.
2. Copy the new `fxmanifest.lua`, `client/`, `server/`, `shared/`, `html/` and `locales/` over it. Copy them all together: mixing versions causes errors.
3. Copy `config.lua` only if you have not changed yours, or merge your changes into the new one.
4. Run `refresh`, then `restart Quack-CCTVEditor`.

Never delete the server folder or its `.json` files: they hold your cameras and presets.

When a newer release exists, the menu title shows an **Update available** badge; click it to open the release page. The server looks once at start and then once a day (see `Config.UpdateCheck`).

## Quick start

1. `/cctv`, then **Nearby > Find in world**. The menu hides and found cameras get markers.
2. Aim at one (its marker turns green) and press **E** or left click. **Right click** or **Backspace** returns to the menu.
3. Adjust with the sliders, **drag the game view** to look around, use the **wheel** on it to zoom, and move with the keys. `Tab` or **Hide menu** gives a clear view; click to bring it back.
4. Type a name and press **Save camera**.
5. Open the **Export** tab, tick the fields your script reads, press **Export ticked** or **Export all**, then **Copy**.

## The menu

`/cctv` opens and closes the editor (rename or disable it with `Config.Command`). Size, side and colours of the menu are in `config.lua`; each player can also pick their own accent colour with the round button at the top.

### Nearby

| Control | Does |
|---|---|
| **Find in world** | walk around, aim at a camera, press E to open it |
| **Refresh** | scan again |
| **New from my view** | start a camera with no prop, from where you are looking |
| **Create all nearby** | add a camera to every listed prop within `Config.ScanRadius` that has none |
| **Debug markers** | numbered markers on found props while you walk, menu open or closed; prints model sizes in F8 |
| **Edit** / **View** | open the prop's camera, or start one; you are not teleported |

**Create all nearby** never replaces or deletes. New cameras are marked **to redo** and are not learned from until you save them. They are numbered in distance order. With a group name typed, they go into that group (created if needed), nearby cameras without a group join it, and cameras already in another group stay there.

If a prop is never detected, aim at it and press E anyway, or add its model name to `Config.Models`. Cameras that are part of a building mesh have no prop, so they give only a starting point and are not learned from.

### My cameras

| Control | Does |
|---|---|
| Search, group list, type list | filter the cameras; search also finds types |
| **By distance** | order group by group with nearby cameras together. Untick it to list by number: each camera then has ▲ ▼ buttons that swap its number with the camera above or below, so you choose the order |
| **Tick all** / **Untick all** | tick or clear every camera that matches the filters, also in closed groups |
| Group heading checkbox | ticks or unticks the whole group |
| **Undo** | brings back the cameras as they were before the last bulk action |
| **Edit** / **View** | open the camera and teleport you to it |
| **Go to** | teleport only; the menu stays open |
| **x**, then **Sure?** | delete the camera |
| **Tools** | **Check cameras**, **Number by type**, **Import cctv.lua**, **Match props**, and **New IDs from** (the first number for cameras that have none) |
| **Export** (tab) | tick the fields the export writes, with a preview, and press **Export ticked** / **Export all** / **By type**. Only `label`, `coords` and `r` are on until you tick more; the choice is saved for later exports |
| **Group / Type / Name / Jobs / Limits / Delete** | once something is ticked, pick the action, fill it in and press the button. Empty boxes in **Limits** are left as they are. **Delete** asks for a second click, and **Undo** brings the cameras back |
| **Copy** (in the **Export** tab) | puts the exported Lua on the clipboard |
| **Show cameras on the map** (on **Nearby**) | one map dot per saved camera, coloured by type |

With **By distance** on, every group starts closed: click its heading to open it. Searching or picking one group shows the matching cameras straight away. Changing a filter or the search unticks the cameras it hides, so a button never acts on a camera you cannot see. The menu remembers its tab, sorting, filters and ticked-cameras action, also after a game restart.

### Editing a camera

- **Name**, **Group**, **Type**, **Jobs**, **Online** and **Users can rotate** at the top, then **Presets** (one click loads a preset or the model's **Usual view**).
- **Position**, **Angle** (with quick turn and tilt buttons) and **Zoom**; each slider has its own reset.
- **View limits**, **Presets for this model** (save, overwrite, delete, make default) and **More** (**Undo all changes**, **Move camera to the prop's lens**, **Normal view**) are folded.
- **Save camera**, **Save + next**, **Back to list** (discards unsaved changes).

**Previous camera** and **Next camera** follow the order and filter of **My cameras**, open the next camera in the same mode and teleport you to it. They are disabled while you have unsaved changes. After **Check cameras** they step through the problem cameras only.

**View** shows a camera as a viewer gets it: drag and zoom inside its limits, without changing it. **Stop viewing** ends it. Teleports put you on the floor just in front of the camera; if no floor loads there, you are told.

### Presets

Lists each model's **Usual view** (worked out from your saved work) and every named preset, with **Make default** / **Unset default**, **Delete**, **Add all nearby** and, under **presets.json**, export and import.

## Controls while a camera is open

| Key | Does |
|---|---|
| Drag the game view / wheel on it | look around / zoom |
| Tab, or click while the menu is hidden | hide or show the menu |
| W A S D | move along the camera heading |
| E / Q | up / down |
| Arrows | tilt and turn |
| Z / C | roll |
| Right mouse (hold) | mouse look |
| Shift / Ctrl | fine (x0.1) / coarse (x5) |
| Backspace | show the menu again, or stop viewing; unsaved values are kept |

Keys are set in `Config.Keys`.

## Groups, types and numbering

Groups sort cameras inside the editor; the standard export leaves them out. Set one in the edit panel, or tick cameras, type a name and press **Group ticked** (an empty name removes the group).

**Type** is a fixed category from `Config.Types`, set in the camera panel or on ticked cameras with **Type ticked**. Because it is a choice from a list, it can be filtered and exported without typos (tick `type` in the export format).

**Renumber names** keeps every ticked name and renumbers its `#n` in camera-number order: the lowest-numbered `DBC` camera becomes `DBC #1`, the next `DBC #2`. Tick every camera of a name. Names without a `#n` are left alone.

**Name ticked** (press twice) renames the ticked cameras to `name #1`, `#2`... in distance order, or in number order when **By distance** is unticked (the order of the list, so after moving cameras up or down the names follow it). Old names are lost; numbers do not change.

**Check cameras** looks for numbers used twice, cameras less than half a metre apart and cameras without a name. It changes nothing. My cameras then lists only the cameras with a problem, each with its reason, so you can **Edit** them straight away; **Check again** and **Show all** sit above the list. A repeated number gets a **Renumber** button that gives it a free number.

**Undo** covers Type, Group, Name, Jobs, Numbering, Import, Match props, Create cameras, Delete and Renumber. It keeps up to 5 steps in the server's memory (gone after a restart), and only while nothing else has changed the list: saving a camera ends it.

**Number by type** (press twice) numbers every camera that has a type or a group:

- types go in the order of `Config.Types`, counting up from **New IDs from** (default 1);
- `Config.NumberGap` numbers (default 10) are left free after each type, so you can add cameras later without renumbering;
- inside a type: groups A to Z, then names, with numbers read as numbers (`Bank #2` before `Bank #10`). Names are not changed;
- cameras with a group but no type come last. Cameras with neither are not touched.

Numbers move between cameras, so afterwards **Export all**, replace the whole list in your CCTV script, update anything else that refers to a camera number, and **do not import your old `cctv.lua` again**. To undo it, stop the resource, copy the matching `cameras.before-numbering-<n>.json` over `cameras.json` in the server folder, and start the resource.

## Starting views, learning and presets

A new camera starts from, in this order:

1. a preset you marked with **Make default**;
2. for the stock models in `Config.Models`: the measured lens position, with tilt, zoom and limits learned from your saved work;
3. for other models: what was learned from your saved cameras and presets of that model;
4. otherwise the prop's likely lens, guessed from the model's size, or a generic view tilted by `Config.DefaultPitch`.

If a model starts wrong, place one camera properly, save it as a preset and press **Make default**. Saved cameras and presets are stored relative to the prop's rotation, and a new prop of the same model starts from their median, so one odd camera does not spoil it. Deleting a camera or preset removes it from what is learned. The result is called **Usual view**; **Use usual view** or **Unset default** goes back to it. **Add all nearby** configures every unconfigured prop of a model at once.

`presets.json` is kept up to date automatically; **Export presets.json** only rewrites it. **Import presets.json** merges a file you replaced while the resource runs (do this before saving anything else). A preset with the same model and name is replaced.

## Zoom and view limits

Each camera has a starting **FOV** (`Config.DefaultFov`, 90) and **Closest / Widest allowed** zoom (`Config.MinFov` / `MaxFov`, 50 and 105; a lower FOV is more zoomed in).

**Lowest / Highest tilt** are the angle itself (default -50 to 0); the saved angle is always allowed. **Turn right / Turn left** are degrees from the saved direction (default -180 and 180: no limit). Roll has no limit.

## Photos

Tick cameras in **My cameras**, open the **Photos** tab, pick a resolution and press **Take photos**. The tab lists the file each ticked camera will get. A camera that would reuse a file name is crossed out and skipped. **Preview** shows the first ticked camera's picture in the menu without saving it. To photograph every saved camera, type `/cctvphotos`, or `/cctvphotos 150 152` for only those numbers.

The menu hides and each camera is shown for `Config.Photos.settle` milliseconds. The picture is scaled down to fit the chosen size (240p to 1080p; the default is `Config.Photos.width` x `height`, 1280x720), compressed and saved on the server. It is never cut or enlarged. **Backspace** stops. Files go to `Config.Photos.folder` (default `photos`, which must exist) in this resource, or in the resource named in `Config.Photos.resource`.

- In the camera view, **G** (`Config.Keys.photo`) photographs the view you are editing and saves it under that camera's name. The camera must be saved first.
- It needs the [screenshot-basic](https://github.com/citizenfx/screenshot-basic) resource to be started. Without it the **Photos** tab says it is needed.
- The file name comes from `Config.Photos.name` (default `cam-{id}`). `Config.Photos.names` gives single cameras a fixed name by number (`{ [149] = 'bank-front' }`) when another resource expects those names, and `onlyNamed = true` photographs only those cameras. With `{group}` or `{type}` only the first ticked camera of each group or type is photographed, which gives one picture for all of them.
- A resource's web files reach players when it starts, so after saving into another resource, restart that resource. Its `fxmanifest.lua` must also list the folder and format in `files`.
- The pictures hold what the game renders, so things like fog, weather and the time of day show in them.

## Import your existing cameras

If your CCTV script keeps its list in `Config.SecurityCameras.cameras`:

1. Put a copy of that file, named `cctv.lua`, in the `Quack-CCTVEditor` folder on the server (`Config.ImportFile`). It is not in the manifest, so it is only read when you import.
2. **My cameras > Tools > Import cctv.lua**. Cameras keep their numbers. Importing again adds only numbers that are not there, which also brings back deleted ones.
3. The editor then matches each camera to the closest camera prop within `Config.LinkDistance` (3 m). It loads the map around each camera without moving you, so a long list takes a few minutes. **Backspace** stops it and **Match props** runs it again. Cameras marked **no prop** found none; you can still view, edit and export them.

Labels listed in `Config.ImportNoLearn` (default `24/7`) are not learned from until you save them in the editor.

## Export

Cameras that already have a number keep it. A new camera with a type takes the first free number after the highest number of its type, as long as that is below the next other camera. Any other new camera takes the first free number from **New IDs from**, or goes above every number once types are in use. Numbers are worked out over the whole list, so **Export ticked** and **Export by type** give the same numbers as **Export all**.

**Export by type** writes one file per type next to the export file (`export-bank.lua`...; cameras without a type go to `export-no-type.lua`). The text also appears in the panel and is written to `export.lua` (`Config.ExportFile`).

```lua
-- Corner Shop #1
[70] = {
    label = "Corner Shop #1",
    coords = vector3(120.500000, -450.250000, 30.750000),
    r = {x = -25.0, y = 0.0, z = 120.00},
    canRotate = true,
    isOnline = true
},
```

`coords` and `r` are final values: do not add your own offsets.

### Jobs per camera

Type them in the **Jobs** box of a camera (`police, sheriff:2`, the number is the lowest grade), or tick cameras and press **Jobs ticked**. New cameras start with `Config.DefaultJobs`. A camera with jobs is exported with one more line:

```lua
    jobs = { police = 0, sheriff = 2 },
```

The editor only writes it; **your camera script has to check it**. A client-side example for QBCore (a modified client can skip it, so check on the server too if that matters):

```lua
local function mayView(cam)
    local job = QBCore.Functions.GetPlayerData().job
    if not job then return false end
    if not cam.jobs then return job.name:match('^police') ~= nil end -- your rule for cameras without jobs
    local least = cam.jobs[job.name]
    return least ~= nil and job.grade.level >= least
end
```

Call it after your script has looked up the camera, in place of any earlier "police only" return, and skip cameras it refuses when stepping to the next or previous one.

### Export format

`Config.Export` in `config.lua` sets each field's name, the line order, the shape of `coords`, `r` and `jobs`, and any fixed extra fields. The **Export** tab switches fields on and off and shows a preview; the choice is saved on the server for everyone, and **Reset to default** forgets it. `coords` and the rotation are always written. **Import** reads your field names back, and the standard ones, including jobs and groups. It does not read `model`: the editor matches each camera to its prop in game.

The export writes only `label`, `coords` and `r` until you tick more in the **Export** tab. Check the preview; the choice is saved on the server for every later export. A ticked field is written for every camera, so `fov`, `minFov`, `maxFov`, `minTilt`, `maxTilt`, `minTurn` and `maxTurn` appear with their values even when they equal the defaults. A field switched on in `Config.Export` with `when = 'changed'` and never ticked in the menu is written only when it differs from `config.lua`. The editor does not change your CCTV script, so your script has to read them:

```lua
local cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA',
    entry.coords.x, entry.coords.y, entry.coords.z,
    entry.r.x, entry.r.y, entry.r.z, entry.fov or 90.0, false, 2)

local minFov, maxFov = entry.minFov or 50.0, entry.maxFov or 105.0
local minTilt, maxTilt = entry.minTilt or -50.0, entry.maxTilt or 0.0
local minTurn, maxTurn = entry.minTurn or -180.0, entry.maxTurn or 180.0
-- while viewing: clamp zoom to minFov..maxFov, tilt to minTilt..maxTilt (always allowing entry.r.x),
-- and the offset from entry.r.z to minTurn..maxTurn
```

### Match the preview to your script

- `Config.RotOrder`: the rotation order your script passes to `CreateCamWithParams` / `SetCamRot`.
- `Config.DefaultFov`: the FOV it uses. If it sets none, use the "game default" FOV shown when you tick **Debug markers**.

## Your data

Files in the `Quack-CCTVEditor` folder on the server:

| File | Holds |
|---|---|
| `cameras.json` | your cameras, written on every change |
| `presets.json` | your named presets |
| `export.lua` | the last export |
| `export-<type>.lua` | the last **Export by type**, one file per type |
| `cameras.before-numbering-<n>.json` | the list as it was before **Number by type** |

The server also keeps a second copy of your cameras and presets inside itself; on start a file wins over that copy. An unreadable file is kept as `.bak` before it is rewritten. To move to another server, copy `cameras.json` and `presets.json` into its `Quack-CCTVEditor` folder.

## Configuration

Everything is in `Quack-CCTVEditor/config.lua`. If you keep an older `config.lua` when updating, settings it lacks use their defaults.

Each default is also the recommended value unless the "Change it?" column says otherwise. **Keep** means leave it alone unless you have a reason.

### Opening and access

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.PhotoCommand` | `'cctvphotos'` | Optional | photographs every saved camera, or the numbers you type after it; `false` = none |
| `Config.Command` | `'cctv'` | Optional. Change if another resource uses `/cctv` | chat command; `false` = none. With the key also off, use `exports['Quack-CCTVEditor']:Toggle()` |
| `Config.OpenKey` | `''` | Optional. Set a key such as `F6` if you want one | default key; `''` = players may bind one, `false` = no key binding |
| `Config.BypassPermission` | `false` | Keep `false`. Use `true` only on a private test server | `true` = no permission check at all |
| `Config.Ace` | `'quackcctv'` | Keep. If you change it, change your `add_ace` line too | ACE permission that opens the editor |
| `Config.Framework` | `'auto'` | Keep. Force one only if detection picks wrong | `'qbox'`, `'qb'`, `'esx'` or `'standalone'` |
| `Config.Access` | empty | Set if staff should get in by job or group | jobs (`{ police = 2 }`, lowest grade, or `{ 'police' }`) and groups allowed besides the ACE |
| `Config.GetJobs` | not set | Set only with a multi-job script on QBCore or ESX | function returning a player's jobs (`name = grade`). Qbox jobs all count already |
| `Config.RateLimit` | `{ burst = 60, perSecond = 5 }` | Keep. Raise if normal use shows "Too many requests"; `false` only on a test server | requests one player may send at once, then per second |

### Messages and menu

**Languages.** Menu and in-game texts come from a file in the `locales` folder. English (`en`, built in) and European Portuguese (`pt-pt`) are included; set `Config.Locale = 'pt-pt'` to use it. To add a language, copy `locales/en.lua` to `locales/<name>.lua`, change the text after each `=`, and set `Config.Locale = '<name>'`. Keep the same `%s` and `%d` markers in each line, or that line shows in English. `Config.Messages` changes single texts on top of the file. Copy the whole `locales` folder when you update.

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.Notifications` | `'default'` | Optional. Match what your server uses | game feed, `'framework'` or `'ox'` |
| `Config.NotifyPrefix` | `'[CCTV] '` | Optional | text in front of game feed messages |
| `Config.Notify` | not set | Set only for your own notification system | function that shows a message; replaces the two above |
| `Config.UiScale` | `1.0` | Optional. 0.9 to 1.2 suits most screens | menu size |
| `Config.UiSide` | `'right'` | Optional | `'right'` or `'left'` |
| `Config.UiAccent` | `'#ff7ac8'` | Optional | accent colour; each player can pick another from the round button at the top of the menu |
| `Config.UiAccentText` | `'#2b0a1c'` | Change together with `UiAccent` so text stays readable | text colour on the accent |
| `Config.PanelKey` | `'Tab'` | Keep. Change together with `Keys.panel` and `KeyLabels` | browser key that hides the menu |
| `Config.AllowTeleport` | `true` | Keep. Set `false` if editors must walk to cameras | teleporting to saved cameras |
| `Config.HideHud` | `true` | Keep | hides HUD and radar in camera view |

### Matching your CCTV script

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.RotOrder` | `2` | Must match your CCTV script | rotation order of the preview |
| `Config.DefaultFov` | `90.0` | Must match your CCTV script | zoom every new or imported camera starts with |
| `Config.MinFov` | `50.0` | Match the zoom limits your script uses | closest zoom of new cameras |
| `Config.MaxFov` | `105.0` | Match the zoom limits your script uses | widest zoom of new cameras |
| `Config.MinTilt` | `-50.0` | Match your script | lowest tilt a viewer may reach |
| `Config.MaxTilt` | `0.0` | Match your script | highest tilt |
| `Config.MinTurn` | `-180.0` | Match your script. `-180` with `180` means no limit | how far a viewer may turn right of the saved direction |
| `Config.MaxTurn` | `180.0` | Match your script | how far a viewer may turn left |
| `Config.DefaultPitch` | `-25.0` | Optional | tilt of a camera with nothing to start from |

### Export and import

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.Types` | 11 kinds of place | Change to the places you have | the categories offered in the Type dropdown |
| `Config.Checks` | all three on | Turn off a check you do not need | `number`, `place`, `name`: which problems **Check cameras** looks for |
| `Config.CheckDistance` | `0.5` | Raise it if cameras legitimately sit close together, 0 turns the place check off | metres below which two cameras count as the same place |
| `Config.CheckLines` | `100` | Optional | most problems listed in the result box |
| `Config.UndoSteps` | `5` | 0 turns Undo off; fewer on very large lists | how many bulk actions Undo can step back (server memory only) |
| `Config.NearbyMax` | `100` | Raise for dense areas, lower if the server hitches | most cameras **Create all nearby** makes at once |
| `Config.Blips` | small dot, 10 colours | Change sprite, size or colours to match your map | `sprite`, `scale`, `noType` colour, `shortRange`, `colours` list (by type order) |
| `Config.TypeColours` | 10 colours near the map dots | Any CSS colour | the type tags in the menu list, by type order |
| `Config.RememberMenu` | `true` | Set false to always start fresh | the menu keeps its tab, sorting, filters and ticked-cameras action |
| `Config.TypeJobs` | none | Set per type if each kind of place belongs to other jobs | jobs a camera gets with a type: new cameras of it, and ticked cameras that have no jobs (**Type ticked**). Jobs already set are kept |
| `Config.UpdateCheck` | `{ enabled = true, repo = 'alexspbraz/Quack-CCTVEditor' }` | `enabled = false` to turn off; `repo` is `'owner/name'` | the server asks GitHub for the latest release at start and once a day (players' clients never do), and shows a badge next to the menu title and a console line when a newer one exists. One request to api.github.com, nothing about your server is sent |
| `Config.Photos` | `{ resource = '', folder = 'photos', name = 'cam-{id}', names = {}, onlyNamed = false, format = 'webp', width = 1280, height = 720, quality = 0.75, settle = 3000 }` | Set `resource` and `folder` to where your pictures belong; raise `settle` if pictures come out unloaded | where and how **Photo** saves pictures; see [Photos](#photos) |
| `Config.Locale` | `'en'` | Set to the name of a file in `locales` | the language: `locales/<name>.lua` gives every text the editor shows, in game and in the menu. `'en'` is the built-in English |
| `Config.Messages` | empty | Leave empty unless one text needs other wording | single texts on top of the language file (this wins): English text to your text. Key names on screen: `Config.KeyLabels` |
| `Config.NumberGap` | `10` | Raise it if you expect many more cameras of one kind | numbers left free after each type by **Number by type** |
| `Config.ExportStartId` | `1` | Set above the highest number in your script's list | first number for cameras that have none |
| `Config.DefaultJobs` | empty | Set if most cameras belong to the same jobs | jobs every new camera starts with |
| `Config.Export` | writes `label`, `coords` and `r`; tick the rest in the menu | Change only to fit your script; keep the `key` values | field names, order, shapes and extra fields of the export |
| `Config.ImportFile` | `'cctv.lua'` | Keep, or set your file name | camera list that Import reads |
| `Config.ImportNoLearn` | `{ '24/7' }` | Optional. List labels whose imported angles you do not trust | imported cameras not learned from until saved |
| `Config.LinkDistance` | `3.0` | Keep. Raise a little if imports find no prop | metres between an imported camera and its prop |

### Files and limits

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.CamerasFile` | `'cameras.json'` | Keep. Changing it later means renaming the file on the server | saved cameras |
| `Config.PresetsFile` | `'presets.json'` | Keep, for the same reason | saved presets |
| `Config.ExportFile` | `'export.lua'` | Optional | copy of the last export |
| `Config.MaxCameras` | `5000` | Keep. Raise only if you reach it | most cameras saved |
| `Config.MaxPresets` | `1000` | Keep | most presets, all models together |
| `Config.MaxBackups` | `50` | Keep. Delete old backups instead of raising it | most numbering backup files |

### Finding props

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.ScanRadius` | `30.0` | Keep. Raise if props are not listed | metres searched around you |
| `Config.ScanInterval` | `2000` | Keep. A lower number scans more often and costs more | milliseconds between scans |
| `Config.Marker` | red and green spheres | Optional | markers while finding cameras |
| `Config.Models` | 23 stock models | Add your custom camera props; keep the stock ones | prop names to look for |

### Controls

| Setting | Default | Change it? | What it does |
|---|---|---|---|
| `Config.MoveSpeed` | `0.5` | Optional, to taste | metres per second |
| `Config.RotSpeed` | `20.0` | Optional, to taste | degrees per second |
| `Config.FovStep` | `1.0` | Optional | zoom per wheel notch |
| `Config.MouseSpeed` | `6.0` | Optional | mouse look speed |
| `Config.Fine` | `0.1` | Keep | speed factor while Shift is held |
| `Config.Coarse` | `5.0` | Keep | speed factor while Ctrl is held |
| `Config.Keys` | W A S D and friends | Change only on a conflict, together with `KeyLabels` | game [control IDs](https://docs.fivem.net/docs/game-references/controls/) |
| `Config.KeyLabels` | matches Keys | Change whenever you change `Keys` | key names shown in the on-screen help |

## Troubleshooting

| Problem | Check |
|---|---|
| "Too many requests" | wait a few seconds; if normal use triggers it, raise `Config.RateLimit` |
| "Camera limit reached" or "Preset limit reached" | delete some, or raise `Config.MaxCameras` / `Config.MaxPresets` |
| "Delete old cameras.before-numbering files first" | remove old backups from the server folder, or raise `Config.MaxBackups` |
| "No permission" | [Permissions](#permissions): the `add_ace` and `add_principal` lines (restart the server), `Config.Access`, or the bypass |
| `attempt to call a nil value` after updating | files from different versions: copy the whole set again |
| Menu looks unstyled or scattered after updating | `html/style.css` was not copied |
| No props found | get closer, raise `Config.ScanRadius`, or aim and press E in **Find in world** |
| "Unsaved changes" when opening another camera | **Save camera**, **Save + next** or **More > Undo all changes** |
| A deleted camera is back | **Import cctv.lua** or **Create all nearby** made it again |
| View differs in your CCTV script | rotation order, FOV, and any offset your script adds to `coords` |
| The **Photos** tab says screenshot-basic is needed | start `screenshot-basic`, then reopen the menu |
| "Photos: 0 saved" | the folder must exist inside the target resource; the server console names the path it could not write |
| "Update available" badge you do not want | `Config.UpdateCheck = { enabled = false }` |
| Odd starting view | delete the badly saved camera, or set a default preset |

## Support

<div align="center">

### 🦆 Did this save you time? Toss the duck a crumb

A tip helps me keep gobbling bugs and hatching features.

<a href="https://ko-fi.com/alexquack"><img src="https://img.shields.io/badge/Ko--fi-support%20me-ff7ac8?style=for-the-badge&logo=kofi&logoColor=white" alt="Support me on Ko-fi"></a>

**This script is free and I don't sell it.** A tip is a voluntary gift, not payment for the script. It gets you nothing in return: no download, extra features, early access or priority support.

</div>

## License

Copyright (C) 2026 Alex Quack (alexspbraz). [GNU GPL version 3](LICENSE): free to use, change and share. If you share it or a changed version, it stays under the GPL, with source and this notice. It comes with no warranty.

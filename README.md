<div align="center">

<img src="docs/duck.svg" width="128" alt="The Quack duck">

# Quack-CCTVEditor

[<img src="https://img.shields.io/badge/Download-latest%20release-2563C9?style=for-the-badge" height="36" alt="Download Quack-CCTVEditor">](https://github.com/alexspbraz/Quack-CCTVEditor/releases/latest)

[<img src="https://storage.ko-fi.com/cdn/kofi2.png?v=3" height="36" alt="Support me on Ko-fi">](https://ko-fi.com/alexquack)

**CCTV camera editor for FiveM**

</div>

An in-game tool for setting up CCTV cameras. Instead of guessing coordinates and rotations and restarting to test them, you walk up to a camera prop, look through it, adjust the view live, save it and export ready-to-paste Lua.

It is only an editor: your CCTV script still runs the cameras and reads the entries the editor exports.

Changes are listed in the [changelog](CHANGELOG.md).

<p>
  <img src="docs/saved.png" alt="My cameras: filters, cameras under their group with type tags, and the actions for ticked cameras" width="408" align="top">
  <img src="docs/edit.png" alt="Edit panel with name, group, type, jobs and sliders for position, angle and zoom" width="408" align="top">
</p>
<p>
  <img src="docs/problems.png" alt="Check cameras lists only the cameras with a problem, each with its reason" width="408" align="top">
  <img src="docs/presets.png" alt="Presets tab with the starting views saved for a camera model" width="408" align="top">
</p>

## What it does

- Finds the CCTV camera props already in the map; if the scan misses one, aim at it and press E
- Live preview through a real scripted camera, with keys, mouse, sliders and number inputs
- Starting views for 23 stock camera models, which learn from the cameras you save, and named presets for each model
- Cameras sorted into groups and types (police, bank, hospital...), and numbered by type with free numbers left for cameras you add later
- **Check cameras** finds repeated numbers, cameras in the same place and cameras without a name
- Undo for bulk actions
- Import of your existing camera list, and Lua export of all cameras, only the ticked ones or one file per type
- Photos of what each camera sees, saved as small image files
- Jobs and zoom, tilt and turn limits for each camera, and an export format you can change
- English and European Portuguese included; each language is one file, so you can add your own
- Each player picks their own accent colour
- Access by ACE permission, framework job or framework group
- No framework needed; only photos need another resource (screenshot-basic)

## Requirements

A FiveM server with Lua 5.4 support. It works with any framework or none. Photos also need [screenshot-basic](https://github.com/citizenfx/screenshot-basic).

Written in Lua with an HTML, CSS and JavaScript menu. There is no build step and no database: data is kept in JSON files.

## Install

1. Download the zip from the [latest release](https://github.com/alexspbraz/Quack-CCTVEditor/releases/latest), unzip it and copy the `Quack-CCTVEditor` folder into your server's `resources` folder.
2. Add this line to `server.cfg`:
   ```
   ensure Quack-CCTVEditor
   ```
3. Give yourself access: see [Permissions](READMORE.md#permissions). Without it nobody can open the editor.
4. Type `/cctv` in game. To check it works, press **Nearby > Find in world** near a CCTV camera, open it and save it.

## Read more

**[READMORE.md](READMORE.md)** covers permissions, updating, a quick start, the menu, controls while a camera is open, groups, types and numbering, starting views, learning and presets, zoom and view limits, photos, importing your existing cameras, exporting, your data, configuration and troubleshooting.

## Licence

Copyright (C) 2026 Alex Quack (alexspbraz). [GNU GPL version 3](LICENSE): free to use, change and share. If you share it, changed or not, keep it under the GPL and include the source and this notice. It comes with no warranty.

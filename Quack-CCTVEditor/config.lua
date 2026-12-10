Config = {}
-- Every option has a line like "[default: x] advice". "Keep" means leave it unless you have a reason.

-- opening the editor ------------------------------------------------------
-- [default: 'cctv'] Optional. Change if another resource uses /cctv.
Config.Command = 'cctv'  -- chat command that opens the editor; false = no chat command
Config.PhotoCommand = 'cctvphotos' -- [default: 'cctvphotos'] photographs every saved camera, or only the numbers you type: /cctvphotos 150 152. Same permissions as the editor. false = no command
-- default key that opens it, e.g. 'F6'. '' = no default (players can still bind one in FiveM),
-- false = no key binding at all. The binding uses its own command, quackcctv_toggle, so renaming or
-- disabling Config.Command leaves players' keys alone.
-- [default: ''] Optional. Set a key such as 'F6' if you want one.
Config.OpenKey = ''
-- with both false, open it from another script: exports['Quack-CCTVEditor']:Toggle()

-- who may use it ----------------------------------------------------------
-- 'auto' finds qbx_core, qb-core or es_extended; or force 'qbox', 'qb', 'esx', 'standalone'
-- [default: 'auto'] Keep. Force one only if detection picks wrong.
Config.Framework = 'auto'
-- allowed IN ADDITION to the ace below. jobs: name = lowest grade. groups: ESX player group, or on
-- QBCore / Qbox / standalone an ace permission of that name
-- [default: empty] Set if staff should get in by job or group.
Config.Access = {
    jobs = {},    -- as many as you like: { police = 2, mechanic = 0 } (lowest grade), or { 'police', 'sheriff' }
    groups = {},  -- { 'admin', 'superadmin' }
}
-- Players with several jobs: on Qbox every job they hold counts, not only the active one. For a multi-job
-- script on QBCore or ESX, return the player's jobs as name = grade; they are added to the framework's:
-- [default: not set] Set only with a multi-job script on QBCore or ESX.
-- Config.GetJobs = function(src) return exports['my-multijob']:getJobs(src) end
-- [default: 'quackcctv'] Keep. If you change it, change your add_ace line too.
Config.Ace = 'quackcctv' -- server.cfg: add_ace group.admin quackcctv allow
-- true = no permission check: EVERY player can teleport, edit, delete and export. Test servers only.
-- [default: false] Keep false. true only on a private test server.
Config.BypassPermission = false
-- how fast one player may send requests: 'burst' at once, then 'perSecond'. false = no limit
-- [default: { burst = 60, perSecond = 5 }] Keep. Raise if normal use shows "Too many requests"; false only on a test server.
Config.RateLimit = { burst = 60, perSecond = 5 }
-- how much the server keeps at most. Nothing already saved is removed when you lower these
-- [default: 5000] Keep. Raise only if you reach it.
Config.MaxCameras = 5000
-- [default: 1000] Keep.
Config.MaxPresets = 1000 -- all models together
-- [default: 50] Keep. Delete old backups instead of raising it.
Config.MaxBackups = 50   -- cameras.before-numbering files; delete old ones to make room


-- messages ----------------------------------------------------------------
-- [default: 'default'] Optional. Match what your server uses.
Config.Notifications = 'default'  -- 'default' (game feed), 'framework' (ESX / QBCore / Qbox), 'ox' (ox_lib)
-- [default: '[CCTV] '] Optional.
Config.NotifyPrefix = '[CCTV] '   -- in front of game feed messages
-- [default: not set] Set only for your own notification system.
-- Config.Notify = function(text) exports.myNotify:send(text) end  -- your own system; replaces the above

-- menu --------------------------------------------------------------------
-- [default: 1.0] Optional. 0.9 to 1.2 suits most screens.
Config.UiScale = 1.0              -- size of the menu: 0.9 smaller, 1.2 bigger
-- [default: 'right'] Optional.
Config.UiSide = 'right'           -- 'right' or 'left'
-- [default: '#ff7ac8'] Optional.
Config.UiAccent = '#ff7ac8'       -- accent colour, #rrggbb
-- [default: '#2b0a1c'] Change together with UiAccent so text stays readable.
Config.UiAccentText = '#2b0a1c'   -- text on top of the accent colour
-- [default: 'Tab'] Keep. Change together with Keys.panel and KeyLabels.
Config.PanelKey = 'Tab'           -- keyboard key (browser name) that hides the menu; goes with Keys.panel and KeyLabels.panel / .back
-- [default: true] Keep. false if editors must walk to cameras.
Config.AllowTeleport = true       -- false: no "Go to", and opening a saved camera leaves the player where they are
-- [default: true] Keep.
Config.HideHud = true             -- hide HUD and radar while looking through a camera

-- the camera --------------------------------------------------------------

-- Match these to your CCTV script, or the preview will differ from it.
-- [default: 2] Must match your CCTV script.
Config.RotOrder = 2
-- [default: 90.0] Must match your CCTV script.
Config.DefaultFov = 90.0 -- zoom every new or imported camera starts with
-- zoom limits a camera starts with (FOV: lower is more zoomed in)
-- [default: 50.0] Match the zoom limits your script uses.
Config.MinFov = 50.0
-- [default: 105.0] Match the zoom limits your script uses.
Config.MaxFov = 105.0

-- how far a viewer may turn a camera, until a camera sets its own. Tilt is the angle itself;
-- turn is in degrees from the saved direction (negative = right), -180 to 180 is no limit
-- [default: -50.0] Match your script.
Config.MinTilt = -50.0
-- [default: 0.0] Match your script.
Config.MaxTilt = 0.0
-- [default: -180.0] Match your script. -180 with 180 means no limit.
Config.MinTurn = -180.0
-- [default: 180.0] Match your script.
Config.MaxTurn = 180.0

-- [default: -25.0] Optional.
Config.DefaultPitch = -25.0
-- [default: 1] Set above the highest number in your script's list.
Config.ExportStartId = 1
-- how many numbers Number by type leaves free after each type, for cameras you add later
-- [default: 10] Raise it if you expect many more cameras of one kind. 0 = no gaps.
Config.NumberGap = 10

-- jobs every new camera starts with, e.g. { 'police' } or { police = 0, sheriff = 2 }
-- [default: empty] Set if most cameras belong to the same jobs.
Config.DefaultJobs = {}

-- the categories a camera can be given in the menu (a dropdown, also used to filter the list)
-- [default: the list below] Change to the kinds of place you have; a camera whose type is no longer here loses it when saved.
Config.Types = {
    'Robberies', 'Police department', 'Courthouse', 'Hospital', 'Prison', 'Bank', 'Jewelry store',
    'Store', 'Gas station', 'Government', 'Other',
}

-- photos: the editor can take a small picture of each camera's view and save it as a file, for example for the
-- pictures of a camera list. Tick cameras, choose Photo, press the button. It needs the
-- screenshot-basic resource (github.com/citizenfx/screenshot-basic) to be started; without it the Photo action is hidden.
-- Each camera is shown for a moment, the picture is scaled down to the size below and saved on the server.
--   resource  [default: '']  where the files go: '' = this resource, or the name of another resource that shows the pictures.
--             A resource's web files only reach players when that resource starts, so restart it after a run.
--   folder    [default: 'photos']  folder inside that resource, created by you if it does not exist. Letters, numbers, / _ -
--   name      [default: 'cam-{id}']  file name without the extension. {id} {uid} {label} {group} {type} are replaced by
--             the camera's values (cleaned up to letters, numbers and -). When several cameras give the same name,
--             only the first of them is photographed, so '{group}' or '{type}' gives one picture per group or type.
--   names     [default: {}]  file names for single cameras, by camera number: { [149] = 'bank-front' }. A listed camera gets
--             that name instead of the pattern. Handy when another resource expects fixed file names.
--   onlyNamed [default: false]  true = photograph only the cameras listed in names (the others are skipped).
--   format    [default: 'webp']  'webp', 'jpg' or 'png'. webp is the smallest.
--   width, height  [default: 1280, 720]  the largest size of a picture, in pixels. A bigger view is scaled down to fit,
--             keeping its shape; it is never cut and never enlarged. 1280x720 turns a 1080p view into 720p.
--   quality   [default: 0.75]  0.1 to 1 for webp and jpg. Higher is sharper and bigger.
--   settle    [default: 3000]  milliseconds to wait at each camera for the map to load. Raise it if pictures come out unloaded.
Config.Photos = { resource = '', folder = 'photos', name = 'cam-{id}', names = {}, onlyNamed = false, format = 'webp', width = 1280, height = 720, quality = 0.75, settle = 3000 }

-- the update check: at start and then once a day, the server (never a player's client) asks GitHub for the latest release of this editor and, when it is
-- newer than this one, tells you in the console and in the menu. One request to api.github.com with a generic
-- user agent; nothing about your server or players is sent.
--   enabled  [default: true] false turns the check off.
--   repo     [default: 'alexspbraz/Quack-CCTVEditor'] 'owner/name' of the GitHub repository; change it for your own fork.
Config.UpdateCheck = { enabled = true, repo = 'alexspbraz/Quack-CCTVEditor' }

-- the language: the name of a file in the locales folder, without .lua. locales/en.lua lists every text the
-- editor shows (in game and in the menu); to add a language copy it to, say, locales/pt.lua, translate what
-- follows each =, and set Config.Locale = 'pt'. Keep the %s / %d markers (the same number of them, in the
-- same order): a text with a different number is ignored and the English one is shown.
-- [default: 'en'] English, built in. Set to the name of a file in locales to change language.
Config.Locale = 'en'
-- single texts worded your way, on top of the language file (this wins over it). Same format: English text
-- = your text, for example
--   Config.Messages = { ['Camera saved'] = 'Cámara guardada', ['camera'] = 'cámara', ['cameras'] = 'cámaras' }
-- Counts use the words 'camera' / 'cameras' (and 'model', 'preset', 'camera prop'...), as in locales/en.lua.
-- The key names shown on screen are Config.KeyLabels.
-- [default: empty] Leave empty unless one text needs a different wording.
Config.Messages = {}

-- Check cameras: which problems are looked for, how close two cameras may be, and how many lines are listed
-- [default: all on, 0.5 m, 100 lines] Turn off a check you do not need; raise the distance if your cameras
-- legitimately sit close together (the same pole), lower it to 0.1 for exact duplicates only. 0 = no place check.
Config.Checks = { number = true, place = true, name = true }
Config.CheckDistance = 0.5
Config.CheckLines = 100
-- how many bulk actions Undo can step back (kept in the server's memory only)
-- [default: 5] 0 turns Undo off. Each step keeps a copy of the whole list, so very large lists want fewer.
Config.UndoSteps = 5
-- the most cameras Create all nearby makes in one go
-- [default: 100] Raise it for dense areas; lower it if the server hitches.
Config.NearbyMax = 100
-- the map dots of Show cameras on the map. Types take the colours in order, then start over
-- [default: small dot, colours red green blue yellow orange violet light green light blue pink light red]
-- sprite and colour ids: https://docs.fivem.net/docs/game-references/blips/
Config.Blips = {
    sprite = 1, scale = 0.7, noType = 4, shortRange = true,
    colours = { 1, 2, 3, 5, 17, 7, 11, 12, 8, 6 },
}
-- the colour tag of each type in the menu list, in the order of Config.Types, then start over
-- [default: close to the map dot colours] Any CSS colour.
Config.TypeColours = { '#e03232', '#71cb72', '#5db6e5', '#f0c800', '#f2a02b', '#a083ff', '#9be37a', '#8fd0f0', '#e66dc3', '#e87b7b' }
-- the menu remembers its tab, sorting, filters and ticked-cameras action, also after a game restart
-- [default: true] Set false to always start fresh.
Config.RememberMenu = true

-- jobs given to a camera when it gets a type: new cameras of that type, and ticked cameras that have no
-- jobs yet (Type ticked). A camera that already has jobs keeps them. Same shape as Config.DefaultJobs.
-- [default: none] Set per type if each kind of place belongs to different jobs, for example:
--   Config.TypeJobs = { ['Police department'] = { police = 0, sheriff = 0 }, ['Hospital'] = { ambulance = 0 } }
Config.TypeJobs = {}

-- what one exported camera looks like. The lines are written in this order.
--   key    what the value is (do not change)       name   the field's name in your script
--   on     false = unticked by default             when   zoom/limits: 'changed' (only if not the default) or 'always'
--   format coords: 'vector3' or 'table'; rotation: 'table' or 'vector3'; jobs: 'map' { police = 0 } or 'list' { "police" }
-- coords and rotation are always written. In the menu, My cameras > Export format ticks fields on and off
-- (saved on the server, and then it wins over 'on' here). A zoom or limit field ticked there is written for every camera;
-- `when = 'changed'` only applies to a field switched on here and never ticked in the menu.
-- [default: only label, coords and r are written] Tick the fields your script reads in My cameras > Export format; that choice is saved on the server
-- and used for every later export. Or set `on = true` on a line here to start with it ticked. Keep the key values.
Config.Export = {
    comment = true,                       -- "-- label" line above each entry
    fields = {
        { key = 'label', name = 'label' },
        { key = 'coords', name = 'coords', format = 'vector3' },
        { key = 'rotation', name = 'r', format = 'table' },
        { key = 'jobs', name = 'jobs', format = 'map', on = false },    -- left out for cameras without jobs
        { key = 'fov', name = 'fov', when = 'changed', on = false },
        { key = 'minFov', name = 'minFov', when = 'changed', on = false },
        { key = 'maxFov', name = 'maxFov', when = 'changed', on = false },
        { key = 'minTilt', name = 'minTilt', when = 'changed', on = false },
        { key = 'maxTilt', name = 'maxTilt', when = 'changed', on = false },
        { key = 'minTurn', name = 'minTurn', when = 'changed', on = false },
        { key = 'maxTurn', name = 'maxTurn', when = 'changed', on = false },
        { key = 'canRotate', name = 'canRotate', on = false },
        { key = 'isOnline', name = 'isOnline', on = false },
        { key = 'group', name = 'group', on = false },
        { key = 'type', name = 'type', on = false },
        { key = 'model', name = 'model', on = false },
    },
    extra = {},                           -- fixed fields added to every camera, e.g. { type = 'cctv', hideRadar = true }
}

-- My cameras > Import in the editor reads this file from the resource folder
-- [default: 'cctv.lua'] Keep, or set your file name.
Config.ImportFile = 'cctv.lua'
-- your data, written to the resource folder on every change so it can be copied; read back on start
-- [default: 'cameras.json'] Keep. Changing it later means renaming the file on the server.
Config.CamerasFile = 'cameras.json'
-- [default: 'presets.json'] Keep, for the same reason.
Config.PresetsFile = 'presets.json'
-- [default: 'export.lua'] Optional.
Config.ExportFile = 'export.lua' -- the last export is also written here
-- imported cameras whose label contains one of these are not learned from until you save them in the editor
-- [default: { '24/7' }] Optional. List labels whose imported angles you do not trust.
Config.ImportNoLearn = { '24/7' }
-- [default: 3.0] Keep. Raise a little if imports find no prop.
Config.LinkDistance = 3.0 -- metres between an imported camera and the prop it belongs to

-- [default: 30.0] Keep. Raise if props are not listed.
Config.ScanRadius = 30.0
-- [default: 2000] Keep. Lower scans more often and costs more.
Config.ScanInterval = 2000 -- ms, only while finding cameras in the world
-- marker on each prop while finding: https://docs.fivem.net/docs/game-references/markers/ ; colours { r, g, b, alpha }
-- [default: red and green spheres] Optional.
Config.Marker = { type = 28, size = 0.12, color = { 255, 60, 60, 160 }, aimed = { 60, 255, 60, 160 } }

-- [default: 0.5] Optional, to taste.
Config.MoveSpeed = 0.5 -- metres per second
-- [default: 20.0] Optional, to taste.
Config.RotSpeed = 20.0 -- degrees per second
-- [default: 1.0] Optional.
Config.FovStep = 1.0   -- per scroll notch
-- [default: 6.0] Optional.
Config.MouseSpeed = 6.0
-- [default: 0.1] Keep.
Config.Fine = 0.1
-- [default: 5.0] Keep.
Config.Coarse = 5.0

-- control IDs: https://docs.fivem.net/docs/game-references/controls/
-- [default: W A S D and friends] Change only on a conflict, with KeyLabels.
Config.Keys = {
    forward = 32, back = 33, left = 34, right = 35, -- W S A D
    up = 38, down = 44,                             -- E Q
    pitchUp = 172, pitchDown = 173,                 -- arrows up / down
    yawLeft = 174, yawRight = 175,                  -- arrows left / right
    rollLeft = 20, rollRight = 26,                  -- Z C
    fovIn = 241, fovOut = 242,                      -- scroll wheel
    fine = 21, coarse = 36,                         -- Shift / Ctrl
    mouseLook = 25,                                 -- hold right mouse
    select = 38,                                    -- E: open the camera you aim at (Find in world)
    panel = 37,                                     -- Tab: give the mouse to the panel (also change PanelKey and KeyLabels.panel / .back)
    exit = 194,                                     -- Backspace
    click = 24,                                     -- left mouse: back from the hidden menu, open in Find in world
    photo = 47,                                     -- G: take a photo of the view you are editing (needs screenshot-basic and a saved camera)
}

-- what the on-screen help calls those keys: change these when you change Config.Keys
-- [default: matches Keys] Change whenever you change Keys.
Config.KeyLabels = {
    move = 'W A S D', height = 'E / Q', angle = 'Arrows', roll = 'Z / C', zoom = 'Wheel',
    look = 'Right mouse', speed = 'Shift / Ctrl', back = 'Click / Tab',
    panel = 'Tab',                                         -- the "Hide menu" button
    click = 'Click', select = 'E', cancel = 'Right click', -- the Find in world hint
    photo = 'G',                                           -- the photo shortcut
}

-- prop names to look for; names the game does not have are simply never found
-- [default: 23 stock models] Add your custom camera props; keep the stock ones.
Config.Models = {
    'prop_cctv_cam_01a', 'prop_cctv_cam_01b', 'prop_cctv_cam_02a', 'prop_cctv_cam_03a',
    'prop_cctv_cam_04a', 'prop_cctv_cam_04b', 'prop_cctv_cam_04c', 'prop_cctv_cam_05a',
    'prop_cctv_cam_06a', 'prop_cctv_cam_07a',
    'prop_cctv_pole_01a', 'prop_cctv_pole_02', 'prop_cctv_pole_03', 'prop_cctv_pole_04',
    'prop_cs_cctv', 'p_cctv_s',
    'hei_prop_bank_cctv_01', 'hei_prop_bank_cctv_02',
    'v_serv_securitycam_1a', 'v_serv_securitycam_03',
    'ch_prop_ch_cctv_cam_01a', 'ch_prop_ch_cctv_cam_02a', 'tr_prop_tr_cctv_cam_01a',
}

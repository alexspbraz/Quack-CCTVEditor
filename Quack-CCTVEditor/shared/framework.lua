-- Optional framework support: jobs and groups that may use the resource, and framework notifications.
-- The framework is looked up when needed, because it may start after this resource.
Framework = {}

local order = { { 'qbox', 'qbx_core' }, { 'qb', 'qb-core' }, { 'esx', 'es_extended' } } -- qbox first: it also answers as qb-core

function Framework.name()
    local want = Config.Framework or 'auto'
    if want ~= 'auto' then return want end
    for _, f in ipairs(order) do
        if GetResourceState(f[2]) == 'started' then return f[1] end
    end
    return 'standalone'
end

-- client: true when the message was handed to ox_lib or the framework
function Framework.notify(text)
    local style = Config.Notifications or 'default'
    if style == 'ox' and GetResourceState('ox_lib') == 'started' then
        TriggerEvent('ox_lib:notify', { description = text })
        return true
    end
    if style ~= 'framework' then return false end
    local name = Framework.name()
    if name == 'esx' then TriggerEvent('esx:showNotification', text)
    elseif name == 'qb' then exports['qb-core']:Notify(text)
    elseif name == 'qbox' then exports.qbx_core:Notify(text)
    else return false end
    return true
end

-- settings missing from a config.lua kept from an older version get these
local function defaults(into, from)
    for k, v in pairs(from) do
        if into[k] == nil then into[k] = v end
    end
end
defaults(Config, {
    Command = 'cctv', PhotoCommand = 'cctvphotos', OpenKey = '', Framework = 'auto', Access = { jobs = {}, groups = {} }, Notifications = 'default',
    NotifyPrefix = '[CCTV] ', UiAccent = '#ff7ac8', UiAccentText = '#2b0a1c', UiSide = 'right', PanelKey = 'Tab',
    AllowTeleport = true, HideHud = true, RateLimit = { burst = 60, perSecond = 5 },
    MaxCameras = 5000, MaxPresets = 1000, MaxBackups = 50, ExportFile = 'export.lua',
    Ace = 'quackcctv', BypassPermission = false, UiScale = 1.0, RotOrder = 2, DefaultFov = 90.0, MinFov = 50.0, MaxFov = 105.0,
    MinTilt = -50.0, MaxTilt = 0.0, MinTurn = -180.0, MaxTurn = 180.0, DefaultPitch = -25.0, ExportStartId = 1, NumberGap = 10, Locale = 'en', Messages = {}, TypeJobs = {}, UndoSteps = 5, CheckDistance = 0.5, CheckLines = 100, NearbyMax = 100, RememberMenu = true,
    TypeColours = { '#e03232', '#71cb72', '#5db6e5', '#f0c800', '#f2a02b', '#a083ff', '#9be37a', '#8fd0f0', '#e66dc3', '#e87b7b' }, DefaultJobs = {},
    Types = { 'Robberies', 'Police department', 'Courthouse', 'Hospital', 'Prison', 'Bank', 'Jewelry store', 'Store', 'Gas station', 'Government', 'Other' },
    ImportFile = 'cctv.lua', CamerasFile = 'cameras.json', PresetsFile = 'presets.json', ImportNoLearn = { '24/7' }, LinkDistance = 3.0,
    ScanRadius = 30.0, ScanInterval = 2000, MoveSpeed = 0.5, RotSpeed = 20.0, FovStep = 1.0, MouseSpeed = 6.0, Fine = 0.1, Coarse = 5.0,
    Models = {
        'prop_cctv_cam_01a', 'prop_cctv_cam_01b', 'prop_cctv_cam_02a', 'prop_cctv_cam_03a',
        'prop_cctv_cam_04a', 'prop_cctv_cam_04b', 'prop_cctv_cam_04c', 'prop_cctv_cam_05a',
        'prop_cctv_cam_06a', 'prop_cctv_cam_07a',
        'prop_cctv_pole_01a', 'prop_cctv_pole_02', 'prop_cctv_pole_03', 'prop_cctv_pole_04',
        'prop_cs_cctv', 'p_cctv_s',
        'hei_prop_bank_cctv_01', 'hei_prop_bank_cctv_02',
        'v_serv_securitycam_1a', 'v_serv_securitycam_03',
        'ch_prop_ch_cctv_cam_01a', 'ch_prop_ch_cctv_cam_02a', 'tr_prop_tr_cctv_cam_01a',
    },
})
-- Config.Locale: locales/<name>.lua gives the texts in another language. 'en' is the built-in English.
-- Config.Messages is added on top, so a line there wins over the file.
local function loadLocale()
    local name = Config.Locale
    if type(name) ~= 'string' or name == '' or name == 'en' then return end
    if not name:match('^[%w_%-]+$') then return print('[Quack-CCTVEditor] Config.Locale must be a file name without a path: ' .. tostring(name)) end
    local text = LoadResourceFile(GetCurrentResourceName(), 'locales/' .. name .. '.lua')
    local chunk = text and load(text, 'locales/' .. name .. '.lua', 't', {})
    local ok, list = pcall(chunk or function() end)
    if not ok or type(list) ~= 'table' then
        return print('[Quack-CCTVEditor] locales/' .. name .. '.lua not found or not readable: English is used')
    end
    Config.Messages = type(Config.Messages) == 'table' and Config.Messages or {}
    for k, v in pairs(list) do
        if type(k) == 'string' and type(v) == 'string' and Config.Messages[k] == nil then Config.Messages[k] = v end
    end
end
loadLocale()
Config.Blips = type(Config.Blips) == 'table' and Config.Blips or {}
defaults(Config.Blips, { sprite = 1, scale = 0.7, colours = { 1, 2, 3, 5, 17, 7, 11, 12, 8, 6 }, noType = 4, shortRange = true })
if type(Config.Blips.colours) ~= 'table' or #Config.Blips.colours == 0 then Config.Blips.colours = { 1 } end
Config.Photos = type(Config.Photos) == 'table' and Config.Photos or {}
defaults(Config.Photos, { resource = '', folder = 'photos', name = 'cam-{id}', names = {}, onlyNamed = false, format = 'webp', width = 1280, height = 720, quality = 0.75, settle = 3000 })
do -- bad values fall back to the defaults instead of breaking the run
    local p = Config.Photos
    if type(p.resource) ~= 'string' or (p.resource ~= '' and not p.resource:match('^[%w_%-%.]+$')) then p.resource = '' end
    if type(p.folder) ~= 'string' or not p.folder:match('^[%w_%-/]+$') or p.folder:find('//', 1, true) or p.folder:find('^/') then p.folder = 'photos' end
    if type(p.name) ~= 'string' or p.name == '' then p.name = 'cam-{id}' end
    if type(p.names) ~= 'table' then p.names = {} end
    p.onlyNamed = p.onlyNamed == true
    if p.format ~= 'webp' and p.format ~= 'jpg' and p.format ~= 'png' then p.format = 'webp' end
    for _, k in ipairs({ 'width', 'height' }) do
        if type(p[k]) ~= 'number' or p[k] < 16 or p[k] > 3840 then p[k] = k == 'width' and 1280 or 720 end
        p[k] = math.floor(p[k])
    end
    if type(p.quality) ~= 'number' or p.quality < 0.1 or p.quality > 1 then p.quality = 0.75 end
    if type(p.settle) ~= 'number' or p.settle < 500 or p.settle > 30000 then p.settle = 3000 end
end
Config.UpdateCheck = type(Config.UpdateCheck) == 'table' and Config.UpdateCheck or {}
defaults(Config.UpdateCheck, { enabled = true, repo = 'alexspbraz/Quack-CCTVEditor' })
Config.Checks = type(Config.Checks) == 'table' and Config.Checks or {}
defaults(Config.Checks, { number = true, place = true, name = true })
Config.Keys = Config.Keys or {}
defaults(Config.Keys, {
    forward = 32, back = 33, left = 34, right = 35, up = 38, down = 44, pitchUp = 172, pitchDown = 173,
    yawLeft = 174, yawRight = 175, rollLeft = 20, rollRight = 26, fovIn = 241, fovOut = 242, fine = 21, coarse = 36,
    mouseLook = 25, select = 38, panel = 37, exit = 194, click = 24, photo = 47,
})
Config.KeyLabels = Config.KeyLabels or {}
defaults(Config.KeyLabels, {
    move = 'W A S D', height = 'E / Q', angle = 'Arrows', roll = 'Z / C', zoom = 'Wheel', look = 'Right mouse',
    speed = 'Shift / Ctrl', back = 'Click / Tab', panel = 'Tab', click = 'Click', select = 'E', cancel = 'Right click', photo = 'G',
})
Config.Marker = Config.Marker or {}
defaults(Config.Marker, { type = 28, size = 0.12, color = { 255, 60, 60, 160 }, aimed = { 60, 255, 60, 160 } })

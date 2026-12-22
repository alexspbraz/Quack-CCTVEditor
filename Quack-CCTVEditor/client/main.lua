local cameras, presets = {}, {}
local say = Camera.say
local exportFormat = {}
local authorized = false -- set by a reply from the server, which sends one only after its permission check
local found, picked = {}, {} -- scanned props and manually picked ones, by key
local panelOpen, uiFocus = false, false
local finding, findRun = false, 0 -- walking around with markers on, panel hidden
local session, cam, frozen -- session: the camera being edited; cam: scripted camera while viewing
local showPanel, startFinding, viewPhoto -- defined further down
local typing = false -- a text box in the panel has the keyboard
local nextUid -- camera to open once the running save is confirmed
local saving -- the camera that running save belongs to
local staleAt -- when a save was last refused
local viewGen = 0 -- a new camera can reuse the old handle, so view threads are told apart by this

local names = {}
for _, name in ipairs(Config.Models) do
    if not Camera.notCameras[name] then names[GetHashKey(name)] = name end
end

local function notify(text)
    SendNUIMessage({ type = 'toast', text = text })
    if Config.Notify then return Config.Notify(text) end
    if Framework.notify(text) then return end
    BeginTextCommandThefeedPost('STRING')
    AddTextComponentSubstringPlayerName(Config.NotifyPrefix .. text)
    EndTextCommandThefeedPostTicker(false, false)
end

local function request(action, data, intent)
    TriggerServerEvent('quackcctv:req', action, data, intent)
end

-- detection ---------------------------------------------------------------

local checked = false

local shapes, boxes = {}, {} -- per model hash: where its lens probably is, and its size

local function shape(hash, model)
    if Camera.lenses[model] then return Camera.place(model) end
    if shapes[hash] == nil then
        local lo, hi = GetModelDimensions(hash)
        if not lo or (hi.x == lo.x and hi.z == lo.z) then return nil end -- not loaded: ask again later
        shapes[hash] = Camera.lens(lo, hi) or false
        boxes[model or hash] = { lo, hi, shapes[hash] }
    end
    return shapes[hash] or nil
end

-- coords and rotation are copied: map prop handles change when the prop streams out and in
local function describe(entity)
    local p, r = GetEntityCoords(entity), GetEntityRotation(entity, 2)
    local hash = GetEntityModel(entity)
    local model = names[hash] or GetEntityArchetypeName(entity)
    if not model or model == '' then model = 'hash:' .. hash end
    local origin = { x = p.x, y = p.y, z = p.z, rx = r.x, ry = r.y, h = r.z }
    -- self-check of the rotation maths against the game, on the first tilted prop met
    if not checked and math.abs(r.x) + math.abs(r.y) > 5.0 then
        checked = true
        local game = GetOffsetFromEntityInWorldCoords(entity, 1.0, 2.0, 3.0)
        local x, y, z = Camera.propPoint(origin, 1.0, 2.0, 3.0)
        local off = math.abs(game.x - x) + math.abs(game.y - y) + math.abs(game.z - z)
        print(string.format('[Quack-CCTVEditor] tilted prop rotation check on %s: off by %.3f m', model, off))
    end
    local lens, aim = shape(hash, model), nil
    if lens then
        local x, y, z = Camera.propPoint(origin, lens.offset.x, lens.offset.y, lens.offset.z)
        aim = { x = x, y = y, z = z } -- markers and aiming go to the head, not the foot of a pole
    end
    return {
        key = string.format('%s@%.1f,%.1f,%.1f', model, p.x, p.y, p.z),
        model = model, hash = hash, origin = origin, lens = lens, aim = aim,
        rot = { x = r.x, y = r.y, z = r.z },
    }
end

-- map props are often missing from the object pool, so also probe around the player
-- limit: GetClosestObjectOfType returns one prop per model per probe; add probes if neighbours get missed
local function probes(p)
    local R = Config.ScanRadius
    local list = { { p.x, p.y, R } }
    for _, ring in ipairs({ { 0.35, 0.3 }, { 0.7, 0.35 } }) do
        for i = 0, 7 do
            local a = i * math.pi / 4
            list[#list + 1] = { p.x + math.cos(a) * R * ring[1], p.y + math.sin(a) * R * ring[1], R * ring[2] }
        end
    end
    return list
end

local function sorted()
    local p = GetEntityCoords(PlayerPedId())
    local all, list = {}, {}
    for k, v in pairs(found) do all[k] = v end
    for k, v in pairs(picked) do all[k] = v end
    for _, item in pairs(all) do
        local o = item.origin
        item.distance = math.sqrt((o.x - p.x) ^ 2 + (o.y - p.y) ^ 2 + (o.z - p.z) ^ 2)
        list[#list + 1] = item
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)
    return list
end

local nearby = {}
local linking = {} -- imported cameras already reported to the server

local function linkImported()
    local list = {}
    for _, c in ipairs(cameras) do
        if c.id and not c.model and not linking[c.uid] then
            local best, range = nil, Config.LinkDistance
            for _, item in ipairs(nearby) do
                local d = item.model and Camera.distance(c, item.origin)
                if d and d <= range then best, range = item, d end
            end
            if best then
                linking[c.uid] = true
                list[#list + 1] = { uid = c.uid, model = best.model, origin = best.origin }
            end
        end
    end
    if #list > 0 then TriggerServerEvent('quackcctv:req', 'link', list) end
end

local function scan()
    local p = GetEntityCoords(PlayerPedId())
    local result = {}
    local function add(entity)
        if entity == 0 or not DoesEntityExist(entity) then return end
        if #(GetEntityCoords(entity) - p) > Config.ScanRadius then return end
        local item = describe(entity)
        result[item.key] = item
    end
    for _, entity in ipairs(GetGamePool('CObject')) do
        if names[GetEntityModel(entity)] then add(entity) end
    end
    for _, probe in ipairs(probes(p)) do
        for hash in pairs(names) do
            add(GetClosestObjectOfType(probe[1], probe[2], p.z + 3.0, probe[3], hash, false, false, false))
        end
    end
    found = result
    nearby = sorted()
    if panelOpen then SendNUIMessage({ type = 'nearby', nearby = nearby }) end
    linkImported()
    return #nearby
end

local function direction(rx, rz)
    local f = Camera.axes(rz)
    local c = math.cos(math.rad(rx))
    return f.x * c, f.y * c, math.sin(math.rad(rx))
end

-- manual selection: whatever is in the middle of the screen
local function pick()
    local from, rot = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local dx, dy, dz = direction(rot.x, rot.z)
    local ray = StartShapeTestLosProbe(from.x, from.y, from.z, from.x + dx * 60, from.y + dy * 60, from.z + dz * 60,
        1 | 16, PlayerPedId(), 7)
    local state, hit, at, _, entity
    repeat
        Wait(0)
        state, hit, at, _, entity = GetShapeTestResult(ray)
    until state ~= 1
    if state ~= 2 or not (hit == 1 or hit == true) then return notify(say('Nothing there. Aim closer to the camera')) end
    local item
    if entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 3 then
        item = describe(entity)
    else
        -- part of a building: no prop to read, so face back towards where you aimed from
        item = {
            key = string.format('point@%.1f,%.1f,%.1f', at.x, at.y, at.z),
            origin = { x = at.x, y = at.y, z = at.z, h = Camera.wrap(rot.z + 180.0) },
        }
    end
    picked[item.key] = item
    nearby = sorted()
    SendNUIMessage({ type = 'nearby', nearby = nearby })
    return item
end

-- preview camera ----------------------------------------------------------

local function applyCam()
    local c = session.cam
    SetCamCoord(cam, c.x, c.y, c.z)
    SetCamRot(cam, c.rx, c.ry, c.rz, Config.RotOrder)
    SetCamFov(cam, c.fov)
    SetFocusPosAndVel(c.x, c.y, c.z, 0.0, 0.0, 0.0)
end

local function sendSession()
    if not session then return SendNUIMessage({ type = 'session' }) end
    local c = session.cam
    local ox, oy, oz = Camera.toLocal(session.origin, c.x, c.y, c.z)
    local shown = {} -- with the limits filled in, as a viewer gets them
    for k, v in pairs(c) do shown[k] = v end
    for k, v in pairs(Camera.limits(c, session.preview and session.start.cam)) do shown[k] = v end
    SendNUIMessage({ type = 'session', session = {
        uid = session.uid, id = session.id, model = session.model, label = session.label, group = session.group, type = session.type, isOnline = session.isOnline, jobs = session.jobs,
        source = session.source, preview = session.preview, viewing = cam ~= nil, dirty = session.dirty, origin = session.origin,
        cam = shown, offset = { x = ox, y = oy, z = oz },
    } })
end

-- with the cursor up over a camera view the game still gets the keys, unless you are typing
local function keepInput()
    SetNuiFocusKeepInput(uiFocus and cam ~= nil and not typing)
end

local function setFocus(on)
    uiFocus = on
    if not on then typing = false end
    SetNuiFocus(on, on)
    keepInput()
    SendNUIMessage({ type = 'focus', on = on })
end

local function leaveView()
    if not cam then return end
    viewGen = viewGen + 1
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(cam, false)
    ClearFocus()
    if frozen then FreezeEntityPosition(frozen, false) end
    cam, frozen = nil, nil
    keepInput()
end

local function hidePanel()
    panelOpen = false
    setFocus(false)
    SendNUIMessage({ type = 'panel', open = false })
end

local function close()
    leaveView()
    -- only unsaved work is worth coming back to; otherwise /cctv opens on the list
    if session and (session.preview or not session.dirty) then session = nil end
    hidePanel()
end

local function axis(plus, minus)
    return (IsDisabledControlPressed(0, plus) and 1 or 0) - (IsDisabledControlPressed(0, minus) and 1 or 0)
end

local function readControls()
    local K, c = Config.Keys, session.cam
    local mult = 1.0
    if IsDisabledControlPressed(0, K.fine) then mult = Config.Fine
    elseif IsDisabledControlPressed(0, K.coarse) then mult = Config.Coarse end
    local dt = GetFrameTime()
    local move, turn = Config.MoveSpeed * mult * dt, Config.RotSpeed * mult * dt
    local before = { c.x, c.y, c.z, c.rx, c.ry, c.rz, c.fov }

    local f, r = Camera.axes(c.rz)
    local ahead, side = axis(K.forward, K.back), axis(K.right, K.left)
    c.x = c.x + (f.x * ahead + r.x * side) * move
    c.y = c.y + (f.y * ahead + r.y * side) * move
    c.z = c.z + axis(K.up, K.down) * move
    c.rx = c.rx + axis(K.pitchUp, K.pitchDown) * turn
    c.rz = c.rz + axis(K.yawLeft, K.yawRight) * turn
    c.ry = c.ry + axis(K.rollRight, K.rollLeft) * turn
    -- with the cursor up the panel sends drag and wheel itself
    if not uiFocus and IsDisabledControlPressed(0, K.mouseLook) then
        c.rz = c.rz - GetDisabledControlNormal(0, 1) * Config.MouseSpeed * mult
        c.rx = c.rx - GetDisabledControlNormal(0, 2) * Config.MouseSpeed * mult
    end
    if not uiFocus and IsDisabledControlJustPressed(0, K.fovIn) then c.fov = c.fov - Config.FovStep * mult end
    if not uiFocus and IsDisabledControlJustPressed(0, K.fovOut) then c.fov = c.fov + Config.FovStep * mult end
    Camera.clampView(c)

    local after = { c.x, c.y, c.z, c.rx, c.ry, c.rz, c.fov }
    for i = 1, #after do
        if math.abs(after[i] - before[i]) > 0.000001 then
            session.dirty = true
            return true
        end
    end
    return false
end

local function enterView()
    if cam or not session then return end
    local c = session.cam
    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', c.x, c.y, c.z, c.rx, c.ry, c.rz, c.fov, false, Config.RotOrder)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    local ped = PlayerPedId()
    frozen = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
    FreezeEntityPosition(frozen, true)
    keepInput()
    viewGen = viewGen + 1
    local mine = viewGen
    CreateThread(function()
        local pending, sentAt = false, 0
        while viewGen == mine do
            DisableAllControlActions(0)
            if Config.HideHud then HideHudAndRadarThisFrame() end
            if typing then -- the keys belong to the text box
            elseif session.preview then
                if IsDisabledControlJustPressed(0, Config.Keys.exit) then
                    leaveView()
                    session = nil
                    showPanel()
                end
            elseif not uiFocus and (IsDisabledControlJustPressed(0, Config.Keys.exit)
                    or IsDisabledControlJustPressed(0, Config.Keys.panel)
                    or IsDisabledControlJustPressed(0, Config.Keys.click)) then
                setFocus(true)
            elseif not uiFocus and IsDisabledControlJustPressed(0, Config.Keys.photo) then
                viewPhoto()
            else
                pending = readControls() or pending
            end
            if viewGen ~= mine then break end
            applyCam()
            if pending and GetGameTimer() - sentAt > 100 then
                pending, sentAt = false, GetGameTimer()
                sendSession()
            end
            Wait(0)
        end
    end)
end

-- editing -----------------------------------------------------------------

-- a preview is only a look: anything else may simply replace it
local function endPreview()
    if not (session and session.preview) then return end
    leaveView()
    session = nil
    SendNUIMessage({ type = 'session' })
end

local function copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

local function defaultPreset(model)
    for _, p in ipairs(model and presets[model] or {}) do
        if p.default then return p end
    end
end

local function presetNamed(model, name)
    for _, p in ipairs(model and presets[model] or {}) do
        if p.name == name then return p end
    end
end

-- what a prop starts from: a default chosen by hand, else what was learned, else nothing
local function startPreset(model)
    local p = defaultPreset(model)
    if p then return p, 'preset ' .. p.name end
    p = Camera.learn(cameras, model, presets[model])
    if p then
        local from = {}
        if p.count > 0 then from[#from + 1] = Camera.count(p.count, 'saved camera') end
        if p.presetCount > 0 then from[#from + 1] = Camera.count(p.presetCount, 'preset') end
        return p, 'usual view of ' .. table.concat(from, ' and ')
    end
    return nil, 'generic start'
end

-- a preset chosen as default; else the measured model with what was learned; else what was
-- learned alone; for a model with none of that, the shape of the prop
local function startFor(item)
    local p, source = startPreset(item.model)
    if Camera.lenses[item.model] and not defaultPreset(item.model) then
        return Camera.place(item.model, p), p and ('model data, ' .. source) or 'model data'
    end
    if not p and item.lens then return item.lens, "the prop's shape" end
    return p, source
end

-- what was learned, placed on the measured model
local function learnedFor(model)
    local p = Camera.learn(cameras, model, presets[model])
    return p and Camera.place(model, p)
end

local problemsOn = false -- the menu lists only cameras with a problem: a save refreshes that list
local undoName = false -- what the last bulk action was, while it can still be undone
local function sendData()
    local learned = {}
    for _, c in ipairs(cameras) do
        if c.model and not learned[c.model] then learned[c.model] = learnedFor(c.model) end
    end
    for model, list in pairs(presets) do
        if not learned[model] then learned[model] = learnedFor(model) end
    end
    for i, c in ipairs(Camera.byGroup(cameras)) do c.near = i end -- the list's distance order
    SendNUIMessage({ type = 'data', cameras = cameras, presets = presets, learned = learned, format = exportFormat, undo = undoName })
end

local function remember()
    session.start = { cam = copy(session.cam), label = session.label, group = session.group, type = session.type, isOnline = session.isOnline, jobs = session.jobs }
    session.dirty = false
end

local function open(s, preview)
    if session and session.dirty then
        return notify(say('Unsaved changes: Save camera, Save + next, or More > Undo all changes'))
    end
    nextUid = nil
    leaveView()
    session = s
    session.preview = preview
    remember()
    panelOpen = true
    SendNUIMessage({ type = 'panel', open = true })
    setFocus(true)
    enterView()
    sendSession()
    return true
end

local function fromSaved(uid)
    for _, c in ipairs(cameras) do
        if c.uid == uid then
            return {
                uid = uid, rev = c.rev, id = c.id, model = c.model, origin = copy(c.origin), label = c.label, group = c.group, type = c.type, isOnline = c.isOnline, jobs = c.jobs,
                cam = Camera.clampView(Camera.copyLimits({ x = c.x, y = c.y, z = c.z, rx = c.rx, ry = c.ry, rz = c.rz,
                    fov = c.fov, minFov = c.minFov, maxFov = c.maxFov, canRotate = c.canRotate }, c)),
            }
        end
    end
end

local function belongs(c, item)
    if c.model == item.model and Camera.distance(c.origin, item.origin) < 0.3 then return true end
    return c.id and not c.model and Camera.distance(c, item.origin) <= Config.LinkDistance
end

-- the saved camera that already belongs to a prop: the closest one on it, else an import still
-- without a prop for which no other prop nearby is closer
local function savedFor(item)
    local best, range = nil, math.huge
    for _, c in ipairs(cameras) do
        if c.model == item.model and belongs(c, item) then
            local d = Camera.distance(c.origin, item.origin)
            if d < range then best, range = c, d end
        end
    end
    if best then return best end
    for _, c in ipairs(cameras) do
        if not c.model and belongs(c, item) then
            local d = Camera.distance(c, item.origin)
            for _, other in ipairs(nearby) do
                if other.key ~= item.key and names[other.hash] and Camera.distance(c, other.origin) < d then d = nil break end
            end
            if d and d < range then best, range = c, d end
        end
    end
    return best
end

local function fromNearby(key, preview)
    for _, item in ipairs(nearby) do
        if item.key == key then
            local old = item.model and savedFor(item)
            if old then
                local s = fromSaved(old.uid)
                s.model, s.origin, s.source = item.model, copy(item.origin), 'saved camera'
                -- an import that is still to be redone starts fresh, but keeps its number and label
                local p, source = startFor(item)
                if old.auto and old.id and not preview then
                    s.cam, s.source = Camera.fromPreset(item.origin, p), 'redoing #' .. old.id .. ', ' .. source
                end
                return s
            end
            local p, source = startFor(item)
            return {
                model = item.model, origin = copy(item.origin), label = '', isOnline = true, jobs = Camera.jobs(Config.DefaultJobs),
                cam = Camera.fromPreset(item.origin, p), source = source,
            }
        end
    end
end

local function here()
    local p, r = GetGameplayCamCoord(), GetGameplayCamRot(2)
    local origin = { x = p.x, y = p.y, z = p.z, h = r.z }
    local c = Camera.fromPreset(origin)
    c.rx, c.ry = r.x, r.y
    return { origin = origin, label = '', isOnline = true, jobs = Camera.jobs(Config.DefaultJobs), cam = Camera.clampView(c) }
end

local function record(s)
    local c = copy(s.cam)
    c.rev = s.rev
    c.uid, c.id, c.model, c.origin, c.label, c.group, c.type, c.isOnline, c.jobs = s.uid, s.id, s.model, s.origin, s.label, s.group, s.type, s.isOnline, s.jobs
    return c
end

local function setField(field, value)
    local c = session.cam
    if field == 'label' then
        session.label = Camera.text(value)
    elseif field == 'group' then
        session.group = Camera.text(value)
    elseif field == 'type' then
        session.type = Camera.type(value)
    elseif field == 'jobs' then
        session.jobs = Camera.jobs(value)
    elseif field == 'isOnline' then
        session.isOnline = value == true
    elseif field == 'canRotate' then
        c.canRotate = value == true
    else
        value = tonumber(value)
        if not value or value ~= value or math.abs(value) > 100000 then return end
        if field == 'ox' or field == 'oy' or field == 'oz' then
            local o = {}
            o.ox, o.oy, o.oz = Camera.toLocal(session.origin, c.x, c.y, c.z)
            o[field] = value
            c.x, c.y, c.z = Camera.toWorld(session.origin, o.ox, o.oy, o.oz)
        elseif field == 'minFov' or field == 'maxFov' or field == 'minTilt' or field == 'maxTilt'
                or field == 'minTurn' or field == 'maxTurn' then
            Camera.setLimit(c, field, value)
        elseif field == 'rx' or field == 'ry' or field == 'rz' or field == 'fov' then
            c[field] = value + 0.0
            Camera.clampView(c)
        else
            return
        end
    end
    session.dirty = true
end

-- reset one value to what it was when the camera was opened or last saved
local function resetField(field)
    local s = session.start
    if field == 'ox' or field == 'oy' or field == 'oz' then
        local o = {}
        o.ox, o.oy, o.oz = Camera.toLocal(session.origin, s.cam.x, s.cam.y, s.cam.z)
        setField(field, o[field])
    elseif field == 'label' or field == 'group' or field == 'type' or field == 'isOnline' or field == 'jobs' then
        setField(field, s[field])
    elseif field:match('Tilt$') or field:match('Turn$') then
        session.cam[field] = s.cam[field] -- may be unset, which setField cannot express
        session.dirty = true
    else
        setField(field, s.cam[field])
    end
end

-- a camera for every scanned prop that has none; model limits it to one kind of prop.
-- With a group, the cameras already there join it too; one that has a group keeps it
local function createNearby(model, group, kind)
    scan()
    local list, numbers, join, joinType = {}, {}, {}, {}
    for _, c in ipairs(group and cameras or {}) do
        for _, item in ipairs(nearby) do
            if not c.group and item.model and names[item.hash] and belongs(c, item) then
                join[#join + 1] = c.uid
                if not c.type then joinType[#joinType + 1] = c.uid end
                break
            end
        end
    end
    for _, item in ipairs(nearby) do
        -- listed models only: something picked by hand may be any object
        local wanted = item.model and (model and item.model == model or not model and names[item.hash])
        if wanted and #list < (math.tointeger(Config.NearbyMax) or 100) and not savedFor(item) then
            local p = startFor(item)
            local entry = record({ model = item.model, origin = item.origin, isOnline = true, group = group, type = kind, jobs = Camera.jobs(Config.DefaultJobs),
                cam = Camera.fromPreset(item.origin, p) })
            entry.auto, entry.generic = true, not p or nil
            list[#list + 1] = entry
        end
    end
    list = Camera.byDistance(list) -- numbered in the order My cameras lists them
    for _, entry in ipairs(list) do
        local prefix = group or entry.model
        numbers[prefix] = (numbers[prefix] or Camera.lastNumber(cameras, prefix)) + 1
        entry.label = prefix .. ' #' .. numbers[prefix]
    end
    if #join > 0 then request('setGroup', { uids = join, group = group }) end
    if kind and #joinType > 0 then request('setType', { uids = joinType, type = kind }) end
    if #list > 0 then
        request('addMany', list)
    elseif #join == 0 then
        notify(group and say('Nothing new nearby: no prop without a camera, no camera without a group')
            or say('No nearby camera prop without a camera'))
    end
end

-- NUI ---------------------------------------------------------------------

local ui = {}

function ui.close() close() end
function ui.keyboard()
    if cam then setFocus(false) end
end
function ui.scan() scan() end
function ui.find()
    endPreview()
    if session then return notify(say('Save or leave the current camera first')) end
    hidePanel()
    startFinding()
end
function ui.exportPresets() request('exportPresets') end
function ui.importPresets() request('importPresets') end
function ui.import()
    linking = {}
    request('import', nil, 'link') -- then match the new cameras to their props
end
function ui.here() open(here()) end
local moveRun = 0 -- stepping quickly starts a new move before the last one has landed

-- lands a little ahead of the lens, so in the room the camera looks at and not inside its wall
-- limit: a camera facing a close wall still lands in it; probe for a free spot if that happens
local function movePed(c, done)
    moveRun = moveRun + 1
    local mine = moveRun
    local f = Camera.axes(c.rz)
    local x, y, z, heading = c.x + f.x * 1.5, c.y + f.y * 1.5, c.z, (c.rz + 180.0) % 360.0 -- facing back at the camera
    CreateThread(function() -- the NUI request must not wait for the map to load
        local ped = PlayerPedId()
        local moved = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
        FreezeEntityPosition(moved, true)
        SetPedCoordsKeepVehicle(ped, x, y, z)
        local frames, found, ground = 0, false, nil
        repeat -- the floor can only be found once the place has loaded, which takes a while far away
            RequestCollisionAtCoord(x, y, z)
            Wait(0)
            if moveRun ~= mine then return end
            frames = frames + 1
            found, ground = GetGroundZFor_3dCoord(x, y, z, false)
        until found and HasCollisionLoadedAroundEntity(ped) or frames > 300
        if found then SetPedCoordsKeepVehicle(ped, x, y, ground) else done = say('Teleported, but found no floor there') end
        SetEntityHeading(moved, heading)
        if frozen ~= moved then FreezeEntityPosition(moved, false) end -- a camera view keeps it frozen
        scan()
        if done then notify(done) end
    end)
end

-- d.go: opening a saved camera from the list or stepping to it, so the ped comes along
function ui.edit(d)
    local s = d.uid and fromSaved(d.uid) or fromNearby(d.key, d.preview == true)
    if s and open(s, d.preview == true) and d.go and Config.AllowTeleport then movePed(s.cam) end
end
function ui.teleport(d)
    if not Config.AllowTeleport then return end
    local c = fromSaved(d.uid)
    if not c then return end
    leaveView()
    session = nil
    sendSession()
    setFocus(true) -- the menu stays up
    movePed(c.cam, 'Teleported')
end
function ui.delete(d) request('deleteCamera', d.uid) end
function ui.swap(d) request('swapNumbers', { a = d.a, b = d.b }) end
function ui.deleteCameras(d) request('deleteCameras', { uids = d.uids }) end
function ui.export(d) request('export', { uids = d.uids, startId = d.startId }) end
function ui.check() request('check') end
function ui.undo() request('undo') end
function ui.setLimits(d) request('setLimits', { uids = d.uids, limits = d.limits }) end
function ui.problemsOn(d) problemsOn = d.on == true end
function ui.fixNumber(d) request('fixNumber', { uid = d.uid }) end
function ui.exportByType(d) request('exportByType', { uids = d.uids, startId = d.startId }) end
function ui.deletePreset(d) request('deletePreset', { model = d.model, name = d.name }) end
function ui.defaultPreset(d) request('defaultPreset', { model = d.model, name = d.name }) end
function ui.applyAll(d)
    if not startPreset(d.model) then return notify(say('Nothing to start from: save one camera of that model first')) end
    createNearby(d.model)
end
function ui.createNearby(d) createNearby(nil, Camera.group(d.group), Camera.type(d.kind)) end
function ui.setGroup(d) request('setGroup', { uids = d.uids, group = d.group }) end
function ui.setType(d) request('setType', { uids = d.uids, type = d.kind }) end
function ui.setJobs(d) request('setJobs', { uids = d.uids, jobs = d.jobs }) end
function ui.preview(d) request('preview', { uids = d.uids, startId = d.startId }) end
function ui.resetExportTicks(d) request('resetExportTicks', { uids = d.uids, startId = d.startId }) end
function ui.exportTicks(d) request('exportTicks', { ticks = d.ticks, uids = d.uids, startId = d.startId }) end
function ui.rename(d) request('rename', { uids = d.uids, name = d.name, byNumber = d.byNumber == true }) end
function ui.renumberNames(d) request('renumberNames', { uids = d.uids }) end
function ui.numberGroups(d)
    endPreview()
    -- an open camera still holds its old number and would save it back
    if session then return notify(say('Save or leave the current camera first')) end
    request('numberGroups', { startId = d.startId })
end

function ui.typing(d)
    typing = d.on == true
    keepInput()
end

local function withSession(fn)
    return function(d)
        if not session then return end
        fn(d)
        if cam then applyCam() end
        sendSession()
    end
end

-- drag on the game view: dx and dy are fractions of the screen height, so a full drag turns one view
ui.look = withSession(function(d)
    local dx, dy = tonumber(d.dx), tonumber(d.dy)
    if not cam or not dx or not dy then return end
    local c = session.cam
    local k = c.fov * (d.fine and Config.Fine or 1.0)
    if session.preview then return Camera.turn(c, session.start.cam, -dx * k, -dy * k) end
    c.rz, c.rx = c.rz - dx * k, c.rx - dy * k
    Camera.clampView(c)
    session.dirty = true
end)
ui.zoom = withSession(function(d)
    local dir = tonumber(d.dir)
    if not cam or not dir or dir == 0 then return end
    local step = (dir > 0 and 1 or -1) * Config.FovStep * (d.fine and Config.Fine or 1.0)
    if session.preview then return Camera.zoom(session.cam, step) end
    session.cam.fov = session.cam.fov + step
    Camera.clampView(session.cam)
    session.dirty = true
end)
ui.set = withSession(function(d) setField(d.field, d.value) end)
ui.reset = withSession(function(d) resetField(d.field) end)
ui.resetAll = withSession(function()
    local was = session.start
    session.cam, session.label, session.group, session.type, session.isOnline, session.jobs = copy(was.cam), was.label, was.group, was.type, was.isOnline, was.jobs
    session.dirty = false
end)
ui.toProp = withSession(function()
    local c, o = session.cam, session.origin
    local lens = session.model and shape(GetHashKey(session.model), session.model)
    if lens then
        local at = Camera.fromPreset(o, lens)
        c.x, c.y, c.z = at.x, at.y, at.z
        local known = Camera.lenses[session.model]
        if not known or known.h then c.rz = at.rz end -- a dome keeps the way you pointed it
    else
        c.x, c.y, c.z = o.x, o.y, o.z
    end
    session.dirty = true
end)
ui.view = withSession(function()
    if cam then
        leaveView()
        hidePanel()
        notify(Config.Command and say('Normal view. /%s returns to the camera', Config.Command) or say('Normal view. Open the editor again to return'))
    else
        enterView()
    end
end)
local function save(thenOpen)
    -- the second click of a double-click must not count as saving again on purpose
    if staleAt and GetGameTimer() - staleAt < 1500 then return end
    nextUid, saving = thenOpen, session
    request('saveCamera', record(session))
end
ui.save = withSession(function() save(nil) end)
ui.saveNext = withSession(function(d) save(d.uid) end)
ui.savePreset = withSession(function(d)
    if not session.model then return notify(say('No model: presets need a prop')) end
    request('savePreset', { model = session.model, preset = Camera.toPreset(session.origin, session.cam, d.name) })
end)
ui.applyPreset = withSession(function(d)
    local p
    if d.learned then p = learnedFor(session.model) else p = presetNamed(session.model, d.name) end
    if not p then return end
    session.cam = Camera.fromPreset(session.origin, p)
    session.dirty = true
end)
ui.cancel = function()
    leaveView()
    session = nil
    sendSession()
    setFocus(true)
end

RegisterNUICallback('ui', function(data, reply)
    -- NUI devtools can post here without ever opening the menu: no free camera or teleport that way
    local fn = (authorized or data.type == 'close') and ui[data.type]
    if fn then fn(data) end
    reply({})
end)

-- debug draw --------------------------------------------------------------

local function drawText(x, y, text, scale)
    SetTextScale(scale, scale)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(x, y)
end

-- the FOV a script gets when it sets none
local function gameFov()
    local probe = CreateCam('DEFAULT_SCRIPTED_CAMERA', false)
    local fov = GetCamFov(probe)
    DestroyCam(probe, false)
    return fov
end

-- the found prop closest to the middle of the screen: small props are hard to hit with a ray
local function aimed()
    local best, range = nil, 0.06
    for _, item in ipairs(nearby) do
        local o = item.aim or item.origin
        local on, x, y = GetScreenCoordFromWorldCoord(o.x, o.y, o.z)
        local d = on and math.sqrt((x - 0.5) ^ 2 + (y - 0.5) ^ 2)
        if d and d < range then best, range = item, d end
    end
    return best
end

local function drawMarkers(target)
    for i, item in ipairs(nearby) do
        local o = item.aim or item.origin
        local green = item == target
        local mark = Config.Marker
        local size, colour = mark.size + 0.0, green and mark.aimed or mark.color
        DrawMarker(mark.type, o.x, o.y, o.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, size, size, size,
            colour[1], colour[2], colour[3], colour[4], false, false, 2, false, nil, nil, false)
        SetDrawOrigin(o.x, o.y, o.z + 0.35, 0)
        drawText(0.0, 0.0, string.format('#%d %s  %.1fm', i, item.model or 'map point', item.distance), 0.35)
        ClearDrawOrigin()
    end
end

-- map overview: one blip per saved camera, coloured by its type (the order of Config.Types), named
-- "name (type)". Rebuilt whenever the list changes
local blips, blipsOn = {}, false
local function clearBlips()
    for _, b in ipairs(blips) do RemoveBlip(b) end
    blips = {}
end
local function refreshBlips()
    clearBlips()
    if not blipsOn then return end
    local colour = {}
    local look = Config.Blips
    for i, t in ipairs(Config.Types or {}) do colour[t] = look.colours[(i - 1) % #look.colours + 1] end
    for _, c in ipairs(cameras) do
        local b = AddBlipForCoord(c.x + 0.0, c.y + 0.0, c.z + 0.0)
        SetBlipSprite(b, look.sprite)
        SetBlipScale(b, look.scale + 0.0)
        SetBlipColour(b, c.type and colour[c.type] or look.noType)
        SetBlipAsShortRange(b, look.shortRange == true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName((c.label ~= '' and c.label or 'Camera') .. (c.type and (' (' .. c.type .. ')') or ''))
        EndTextCommandSetBlipName(b)
        blips[#blips + 1] = b
    end
end
function ui.blips(d)
    blipsOn = d.on == true
    refreshBlips()
end

-- debug: markers that stay on while you walk around, menu open or not. Hidden while a camera or Find is up
local debugRun = 0
local reported = {}

-- model sizes in the F8 console, to correct a model whose lens is guessed wrong
local function reportShapes()
    for model, b in pairs(boxes) do
        if not reported[model] then
            reported[model] = true
            local lo, hi, lens = b[1], b[2], b[3]
            local at = lens and string.format('%.2f %.2f %.2f', lens.offset.x, lens.offset.y, lens.offset.z) or 'pivot'
            print(string.format('[Quack-CCTVEditor] %s box %.2f %.2f %.2f to %.2f %.2f %.2f, lens %s', model, lo.x, lo.y, lo.z, hi.x, hi.y, hi.z, at))
        end
    end
end

function ui.debug(d)
    debugRun = debugRun + 1
    if d.on ~= true then return end
    reported = {}
    notify(say('Debug on. Game default FOV %.1f, Config.DefaultFov %.1f', gameFov(), Config.DefaultFov))
    local mine, nextScan = debugRun, 0
    CreateThread(function()
        while debugRun == mine do
            if not cam and not finding then
                if GetGameTimer() >= nextScan then
                    scan()
                    reportShapes()
                    nextScan = GetGameTimer() + Config.ScanInterval
                end
                drawMarkers()
            end
            Wait(0)
        end
    end)
end

local function stopFinding()
    finding, findRun = false, findRun + 1
end

startFinding = function()
    stopFinding()
    finding = true
    local mine, nextScan = findRun, 0
    CreateThread(function()
        while findRun == mine do
            DisableControlAction(0, Config.Keys.select, true)
            DisableControlAction(0, Config.Keys.exit, true)
            DisableControlAction(0, Config.Keys.click, true)
            DisableControlAction(0, Config.Keys.mouseLook, true)
            if GetGameTimer() >= nextScan then
                scan()
                nextScan = GetGameTimer() + Config.ScanInterval
            end
            drawMarkers(aimed())
            DrawRect(0.5, 0.5, 0.003, 0.005, 255, 255, 255, 220)
            drawText(0.5, 0.9, ('Aim at a camera  |  ~g~%s~s~ or ~g~%s~s~ open it  |  ~r~%s~s~ back to menu'):format(
                Config.KeyLabels.click, Config.KeyLabels.select, Config.KeyLabels.cancel), 0.55)
            if IsDisabledControlJustPressed(0, Config.Keys.exit) or IsDisabledControlJustPressed(0, Config.Keys.mouseLook) then
                stopFinding()
                showPanel()
            elseif IsDisabledControlJustPressed(0, Config.Keys.select) or IsDisabledControlJustPressed(0, Config.Keys.click) then
                local item = aimed() or pick()
                if item and findRun == mine then
                    local s = fromNearby(item.key) -- before showPanel, whose rescan may miss this prop
                    stopFinding()
                    showPanel()
                    if s then open(s) end
                end
            end
            Wait(0)
        end
    end)
end

-- matching imported cameras to their props --------------------------------

-- the loaded camera prop closest to a camera's position
local function propAt(c)
    local best, range = nil, Config.LinkDistance
    for hash in pairs(names) do
        local entity = GetClosestObjectOfType(c.x, c.y, c.z, Config.LinkDistance, hash, false, false, false)
        if entity and entity ~= 0 and DoesEntityExist(entity) then
            local item = describe(entity)
            local d = Camera.distance(c, item.origin)
            if d <= range then best, range = item, d end
        end
    end
    return best
end

local sweep -- the running match, so it can be stopped

local function stopSweep()
    if not sweep then return end
    local s = sweep
    sweep = nil
    ClearFocus()
    FreezeEntityPosition(s.frozen, false)
    if #s.list > 0 then request('link', s.list) end
end

-- props only exist where the map is loaded, so move the streaming focus (not the player) to each camera
-- limit: the load time is a fixed frame count; raise it if cameras with a prop come back unmatched
local function linkAll()
    local todo = {}
    endPreview()
    for _, c in ipairs(cameras) do
        if c.id and not c.model then todo[#todo + 1] = c end
    end
    if #todo == 0 then return notify(say('Every imported camera already has its prop')) end
    if session or finding or sweep then return notify(say('Save or leave the current camera first')) end
    hidePanel()
    local ped = PlayerPedId()
    local mine = { list = {}, frozen = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped }
    sweep = mine
    FreezeEntityPosition(mine.frozen, true) -- the ground here can unload while the focus is away
    CreateThread(function()
        for i, c in ipairs(todo) do
            local item
            for frame = 1, 150 do
                if sweep ~= mine then return end
                SetFocusPosAndVel(c.x, c.y, c.z, 0.0, 0.0, 0.0)
                RequestCollisionAtCoord(c.x, c.y, c.z)
                DisableControlAction(0, Config.Keys.exit, true)
                drawText(0.5, 0.9, string.format('Matching props %d/%d  (%d found)  Backspace to stop', i, #todo, #mine.list), 0.55)
                if IsDisabledControlJustPressed(0, Config.Keys.exit) then
                    stopSweep()
                    return showPanel()
                end
                Wait(0)
                if frame % 50 == 0 then
                    item = propAt(c)
                    if item then break end
                end
            end
            if item then
                linking[c.uid] = true
                mine.list[#mine.list + 1] = { uid = c.uid, model = item.model, origin = item.origin }
            end
        end
        if sweep ~= mine then return end
        local found = #mine.list
        stopSweep()
        showPanel()
        SendNUIMessage({ type = 'panel', open = true, tab = 'saved' })
        notify(say('%d matched, %d without a prop', found, #todo - found))
    end)
end

function ui.linkAll() linkAll() end

-- photos --------------------------------------------------------------------

-- the menu gets the fixed photo names with text keys: JSON from a table with number keys that are not 1, 2, 3... can fail
local function photoNames()
    local out = {}
    for id, name in pairs(Config.Photos.names) do out[tostring(id)] = name end
    return out
end

local function photosReady() return GetResourceState('screenshot-basic') == 'started' end

local photoRun -- the running photo round, so it can be stopped
local photoAck -- the server's answer for the picture just sent: { uid, ok }
local photoWanted -- the camera numbers typed after the photo command; nil = every camera

RegisterNetEvent('quackcctv:photoAck', function(uid, ok) photoAck = { uid = uid, ok = ok } end)

-- the menu hands back the cut-down picture; it goes to the server in one latent message (the full-size capture stays here)
function ui.shot(d)
    if photoRun and d.data and photoRun.uid == d.uid then
        if photoRun.preview then photoAck = { uid = d.uid, ok = true } -- shown in the menu, not saved
        else TriggerLatentServerEvent('quackcctv:photo', 200000, d.uid, d.data) end
    else
        photoAck = { uid = d.uid, ok = false }
    end
end

-- the photo shortcut: a picture of the view being edited, saved under the saved camera's name
viewPhoto = function()
    if photoRun then return end
    if not photosReady() then return notify(say('Photos need the screenshot-basic resource to be started')) end
    if not (session and session.uid) then return notify(say('Save the camera first')) end
    local uid = session.uid
    photoRun, photoAck = { uid = uid }, nil
    SendNUIMessage({ type = 'panel', open = false }) -- the menu must not be in the picture
    CreateThread(function()
        ThefeedFlushQueue()
        local readyAt = GetGameTimer() + 500
        while GetGameTimer() < readyAt do ThefeedHideThisFrame(); Wait(0) end
        exports['screenshot-basic']:requestScreenshot({ encoding = 'jpg', quality = 0.92 }, function(data)
            SendNUIMessage({ type = 'shot', uid = uid, data = data })
        end)
        local giveUp = GetGameTimer() + 30000
        while not (photoAck and photoAck.uid == uid) and GetGameTimer() < giveUp do ThefeedHideThisFrame(); Wait(0) end
        local saved = photoAck and photoAck.ok
        photoRun = nil
        SendNUIMessage({ type = 'panel', open = true })
        notify(saved and say('Photo saved') or say('Photo failed'))
    end)
end

-- show each ticked camera's view for a moment, then take its picture. Nothing is drawn on the screen meanwhile.
local function photoRound(uids, preview)
    endPreview()
    if not photosReady() then return notify(say('Photos need the screenshot-basic resource to be started')) end
    if session or finding or sweep or photoRun then return notify(say('Save or leave the current camera first')) end
    local want, todo, seen = {}, {}, {}
    for _, uid in ipairs(uids) do want[uid] = true end
    for _, c in ipairs(cameras) do -- one picture per file name: the first camera that gives it
        local name = want[c.uid] and Camera.photoName(Config.Photos.name, c, Config.Photos)
        if name and not seen[name] then seen[name] = true todo[#todo + 1] = c end
    end
    if #todo == 0 then return notify(say('Tick some cameras first')) end
    if preview then todo = { todo[1] } end
    hidePanel()
    local ped = PlayerPedId()
    local frozen = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
    local mine = { preview = preview }
    photoRun = mine
    FreezeEntityPosition(frozen, true)
    if not preview then notify(say('Taking %d photos. Backspace stops', #todo)) end
    ThefeedFlushQueue()
    CreateThread(function()
        local saved, failed, stopped = 0, 0, false
        -- true while the round goes on; keeps the screen clean and listens for Backspace
        local function frame(c)
            SetFocusPosAndVel(c.x, c.y, c.z, 0.0, 0.0, 0.0)
            RequestCollisionAtCoord(c.x, c.y, c.z)
            HideHudAndRadarThisFrame()
            ThefeedHideThisFrame() -- notifications are drawn by the game, so they would be in the picture
            DisableControlAction(0, Config.Keys.exit, true)
            if IsDisabledControlJustPressed(0, Config.Keys.exit) then stopped = true end
            Wait(0)
            return photoRun == mine and not stopped
        end
        for _, c in ipairs(todo) do
            local view = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', c.x, c.y, c.z, c.rx, c.ry, c.rz, c.fov, false, Config.RotOrder)
            SetCamActive(view, true)
            RenderScriptCams(true, false, 0, true, true)
            local alive, untilAt = true, GetGameTimer() + Config.Photos.settle
            while alive and GetGameTimer() < untilAt do alive = frame(c) end
            if alive then
                mine.uid, photoAck = c.uid, nil
                exports['screenshot-basic']:requestScreenshot({ encoding = 'jpg', quality = 0.92 }, function(data)
                    SendNUIMessage({ type = 'shot', uid = c.uid, data = data, preview = preview })
                end)
                local giveUp = GetGameTimer() + 30000
                while alive and not (photoAck and photoAck.uid == c.uid) and GetGameTimer() < giveUp do alive = frame(c) end
                if photoAck and photoAck.uid == c.uid and photoAck.ok then saved = saved + 1 elseif alive then failed = failed + 1 end
            end
            RenderScriptCams(false, false, 0, true, true)
            DestroyCam(view, false)
            if not alive then break end
        end
        ClearFocus()
        FreezeEntityPosition(frozen, false)
        photoRun = nil
        showPanel()
        if preview then return end
        local where = Config.Photos.resource ~= '' and Config.Photos.resource or GetCurrentResourceName()
        notify(say('Photos: %d saved, %d failed%s', saved, failed, stopped and say(' (stopped)') or '')
            .. (saved > 0 and Config.Photos.resource ~= '' and ' ' .. say('Restart %s to load the new pictures', where) or ''))
    end)
end

function ui.photos(d) photoRound(type(d.uids) == 'table' and d.uids or {}, d.preview) end

-- commands and server replies --------------------------------------------

-- the one command. It asks the server first, which is where the permission is checked
local function toggle() request('sync', nil, 'editor') end
if Config.Command then RegisterCommand(Config.Command, toggle, false) end
if Config.PhotoCommand then
    RegisterCommand(Config.PhotoCommand, function(_, args)
        photoWanted = nil
        if #args > 0 then
            photoWanted = {}
            for _, a in ipairs(args) do photoWanted[tonumber(a) or -1] = true end
        end
        request('sync', nil, 'photos')
    end, false)
end
if Config.OpenKey then -- a key binding needs a command of its own
    RegisterCommand('quackcctv_toggle', toggle, false)
    RegisterKeyMapping('quackcctv_toggle', 'CCTV editor: open / close', 'keyboard', Config.OpenKey)
end
exports('Toggle', toggle)
if not Config.Command and not Config.OpenKey then
    print("[Quack-CCTVEditor] no command and no key: open it with exports['Quack-CCTVEditor']:Toggle()")
end

showPanel = function()
    panelOpen = true
    SendNUIMessage({ type = 'panel', open = true })
    sendData()
    scan()
    enterView()
    sendSession()
    setFocus(true)
end

local intents = {
    link = function() linkAll() end,
    editor = function()
        if sweep then
            stopSweep()
            showPanel()
        elseif finding then
            stopFinding()
            showPanel()
        elseif panelOpen or cam then
            close()
        else
            showPanel()
        end
    end,
    photos = function()
        local want, uids = photoWanted, {}
        photoWanted = nil
        for _, c in ipairs(cameras) do
            if not want or (c.id and want[c.id]) then uids[#uids + 1] = c.uid end
        end
        photoRound(uids)
    end,
    scan = function() notify(say('%s nearby', Camera.count(scan(), 'camera prop'))) end,
}

RegisterNetEvent('quackcctv:update', function(update)
    SendNUIMessage({ type = 'update', update = update })
end)

RegisterNetEvent('quackcctv:state', function(state)
    authorized = true
    cameras, presets, undoName = state.cameras, state.presets, state.undo or false
    refreshBlips()
    exportFormat = state.format or exportFormat
    SendNUIMessage({ type = 'config', version = GetResourceMetadata(GetCurrentResourceName(), 'version', 0), startId = Config.ExportStartId, types = Config.Types, messages = Config.Messages, typeColours = Config.TypeColours, remember = Config.RememberMenu ~= false, defaultFov = Config.DefaultFov, gameFov = gameFov(),
        scale = Config.UiScale, accent = Config.UiAccent, accentText = Config.UiAccentText, side = Config.UiSide,
        panelKey = Config.PanelKey, keys = Config.KeyLabels, teleport = Config.AllowTeleport,
        photos = { available = photosReady(), width = Config.Photos.width, height = Config.Photos.height, format = Camera.photoFormats[Config.Photos.format].mime, name = Config.Photos.name, names = photoNames(), onlyNamed = Config.Photos.onlyNamed, ext = Camera.photoFormats[Config.Photos.format].ext, quality = Config.Photos.quality } })
    sendData()
    -- the open camera may just have been matched to its prop; saving must not drop that
    if session and session.uid and not session.model then
        for _, c in ipairs(cameras) do
            if c.uid == session.uid and c.model then
                session.model, session.origin = c.model, copy(c.origin)
                sendSession()
            end
        end
    end
    -- the reply may arrive after another camera was opened: it must not take over the saved number
    if state.savedUid and session and session == saving then
        session.uid, session.rev = state.savedUid, state.savedRev
        remember()
        sendSession()
        notify(say('Camera saved'))
        if nextUid then ui.edit({ uid = nextUid, go = true }) end
    end
    if state.error then nextUid = nil end
    -- refused: the values stay. Saving again is then on purpose: it replaces, or adds a deleted camera anew.
    -- Only here (and after a save) does session.rev move: other replies carry changes this session never saw
    if state.stale and session and session == saving and session.uid == state.stale.uid then
        session.rev, session.dirty, staleAt = state.stale.rev, true, GetGameTimer()
        if not state.stale.rev then session.uid = nil end
        sendSession()
    end
    if (state.savedUid or state.deletedUid) and problemsOn then request('check', { quiet = true }) end
    if state.deletedUid and session and session.uid == state.deletedUid then
        if session.preview then
            endPreview() -- nothing to keep, and a "changed" preview would block opening others
        else
            session.uid, session.dirty = nil, true
            sendSession()
        end
    end
    if state.update then SendNUIMessage({ type = 'update', update = state.update }) end
    if state.problems then SendNUIMessage({ type = 'problems', list = state.problems }) end
    if state.export then SendNUIMessage({ type = 'export', text = state.export }) end
    if state.preview then SendNUIMessage({ type = 'preview', text = state.preview }) end
    if state.message then notify(state.message) end
    if state.error then notify(state.error) end
    if state.intent and intents[state.intent] then intents[state.intent]() end
end)

RegisterNetEvent('quackcctv:slow', function()
    nextUid, linking = nil, {} -- nothing was done: Save + next stays put, and props are reported again
    notify(say('Too many requests: wait a few seconds and try again'))
end)

RegisterNetEvent('quackcctv:denied', function()
    authorized = false
    ui.close()
    notify(say('No permission (ace: %s, or a job / group in Config.Access)', Config.Ace))
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    stopFinding()
    stopSweep()
    leaveView()
    clearBlips()
    SetNuiFocus(false, false)
end)

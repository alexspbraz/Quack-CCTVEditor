-- Pure maths, validation and Lua export. No natives here.
Camera = {}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

-- a config.lua kept from an older version has none of these
Config.MinTilt, Config.MaxTilt = Config.MinTilt or -50.0, Config.MaxTilt or 0.0
Config.MinTurn, Config.MaxTurn = Config.MinTurn or -180.0, Config.MaxTurn or 180.0

-- view limits: unset on a camera means the config value, so changing config.lua moves it
local limits = {
    { 'minTilt', 'MinTilt', -89.0, 89.0 }, { 'maxTilt', 'MaxTilt', -89.0, 89.0 },
    { 'minTurn', 'MinTurn', -180.0, 0.0 }, { 'maxTurn', 'MaxTurn', 0.0, 180.0 },
}
local function copyLimits(to, from)
    for _, l in ipairs(limits) do to[l[1]] = from and from[l[1]] end
    return to
end
Camera.copyLimits = copyLimits

-- what a viewer gets: the tilt range always contains the saved angle
function Camera.limits(c, home)
    local pitch = (home or c).rx
    return {
        minTilt = math.min(c.minTilt or Config.MinTilt, pitch), maxTilt = math.max(c.maxTilt or Config.MaxTilt, pitch),
        minTurn = c.minTurn or Config.MinTurn, maxTurn = c.maxTurn or Config.MaxTurn,
    }
end

function Camera.wrap(a)
    a = (a + 180.0) % 360.0 - 180.0
    return a == -180.0 and 180.0 or a
end

-- GTA: heading 0 looks along +Y, positive headings turn left (towards -X)
function Camera.axes(heading)
    local h = math.rad(heading)
    return { x = -math.sin(h), y = math.cos(h) }, { x = math.cos(h), y = math.sin(h) } -- forward, right
end

-- offsets are x = right, y = forward, z = up of the origin's heading (prop pitch/roll ignored on purpose)
function Camera.toWorld(origin, ox, oy, oz)
    local f, r = Camera.axes(origin.h)
    return origin.x + r.x * ox + f.x * oy, origin.y + r.y * ox + f.y * oy, origin.z + oz
end

function Camera.toLocal(origin, x, y, z)
    local f, r = Camera.axes(origin.h)
    local dx, dy = x - origin.x, y - origin.y
    return dx * r.x + dy * r.y, dx * f.x + dy * f.y, z - origin.z
end

function Camera.clampView(c)
    c.rx = clamp(c.rx, -89.0, 89.0)
    c.ry = Camera.wrap(c.ry)
    c.rz = Camera.wrap(c.rz)
    c.fov = clamp(c.fov, 1.0, 130.0)
    -- the zoom range always contains the starting FOV
    c.minFov = clamp(math.min(c.minFov or Config.MinFov, c.fov), 1.0, 130.0)
    c.maxFov = clamp(math.max(c.maxFov or Config.MaxFov, c.fov), 1.0, 130.0)
    for _, l in ipairs(limits) do
        if c[l[1]] then c[l[1]] = clamp(c[l[1]], l[3], l[4]) end
    end
    return c
end

-- turning as a viewer would, from the saved view home
function Camera.turn(c, home, dz, dx)
    if not c.canRotate then return end
    local l = Camera.limits(c, home)
    c.rx = clamp(c.rx + dx, l.minTilt, l.maxTilt)
    if l.maxTurn - l.minTurn >= 360.0 then
        c.rz = Camera.wrap(c.rz + dz)
    else -- as an offset from home: raw headings jump at 180
        c.rz = Camera.wrap(home.rz + clamp(Camera.wrap(c.rz - home.rz) + dz, l.minTurn, l.maxTurn))
    end
end

-- moving one limit past the starting FOV or the other limit drags them along
function Camera.setLimit(c, field, v)
    for _, l in ipairs(limits) do
        if l[1] == field then
            -- a side's limit typed without its sign still means that side
            if field == 'minTurn' then v = -math.abs(v) elseif field == 'maxTurn' then v = math.abs(v) end
            c[field] = clamp(v + 0.0, l[3], l[4])
            if field == 'minTilt' then
                c.rx = math.max(c.rx, c[field])
                if (c.maxTilt or Config.MaxTilt) < c[field] then c.maxTilt = c[field] end
            elseif field == 'maxTilt' then
                c.rx = math.min(c.rx, c[field])
                if (c.minTilt or Config.MinTilt) > c[field] then c.minTilt = c[field] end
            end
            return
        end
    end
    v = clamp(v + 0.0, 1.0, 130.0)
    c[field] = v
    if field == 'minFov' then
        c.fov, c.maxFov = math.max(c.fov, v), math.max(c.maxFov, v)
    else
        c.fov, c.minFov = math.min(c.fov, v), math.min(c.minFov, v)
    end
end

-- zooming as a viewer would: never outside the limits
function Camera.zoom(c, delta)
    c.fov = clamp(c.fov + delta, c.minFov, c.maxFov)
end

-- full prop rotation. GTA rotation order 2 is Rz(heading) * Rx(pitch) * Ry(roll)
local function matrix(rx, ry, rz)
    local a, b, c = math.rad(rx), math.rad(ry), math.rad(rz)
    local sa, ca, sb, cb, sc, cc = math.sin(a), math.cos(a), math.sin(b), math.cos(b), math.sin(c), math.cos(c)
    return {
        { cc * cb - sc * sa * sb, -sc * ca, cc * sb + sc * sa * cb },
        { sc * cb + cc * sa * sb, cc * ca, sc * sb - cc * sa * cb },
        { -ca * sb, sa, ca * cb },
    }
end

local function euler(m)
    local s = clamp(m[3][2], -1.0, 1.0)
    local rx = math.deg(math.asin(s))
    if math.abs(s) > 0.999999 then return rx, 0.0, math.deg(math.atan(m[2][1], m[1][1])) end
    return rx, math.deg(math.atan(-m[3][1], m[3][3])), math.deg(math.atan(-m[1][2], m[2][2]))
end

local function mul(a, b)
    local out = {}
    for i = 1, 3 do
        out[i] = {}
        for j = 1, 3 do out[i][j] = a[i][1] * b[1][j] + a[i][2] * b[2][j] + a[i][3] * b[3][j] end
    end
    return out
end

local function transpose(m)
    return { { m[1][1], m[2][1], m[3][1] }, { m[1][2], m[2][2], m[3][2] }, { m[1][3], m[2][3], m[3][3] } }
end

local function apply(m, x, y, z)
    return m[1][1] * x + m[1][2] * y + m[1][3] * z, m[2][1] * x + m[2][2] * y + m[2][3] * z,
        m[3][1] * x + m[3][2] * y + m[3][3] * z
end

local function propMatrix(origin) return matrix(origin.rx or 0.0, origin.ry or 0.0, origin.h) end

-- a point given in the prop's own axes (x right, y forward, z up), in world coords
function Camera.propPoint(origin, x, y, z)
    local dx, dy, dz = apply(propMatrix(origin), x, y, z)
    return origin.x + dx, origin.y + dy, origin.z + dz
end

-- starting camera for a prop at origin. Presets are relative to the prop's full rotation.
function Camera.fromPreset(origin, p)
    local o = p and p.offset or { x = 0.0, y = 0.0, z = 0.0 }
    local x, y, z = Camera.propPoint(origin, o.x, o.y, o.z)
    local rx, ry, rz = euler(mul(propMatrix(origin),
        matrix(p and p.pitch or Config.DefaultPitch, p and p.roll or 0.0, p and p.headingOffset or 0.0)))
    local canRotate = true
    if p then canRotate = p.canRotate end
    return Camera.clampView(copyLimits({ x = x, y = y, z = z, rx = rx, ry = ry, rz = rz,
        fov = p and p.fov or Config.DefaultFov, minFov = p and p.minFov, maxFov = p and p.maxFov, canRotate = canRotate }, p))
end

-- TVs despite the name; a config.lua kept from an older version still lists them
Camera.notCameras = { prop_cctv_01_sm = true, prop_cctv_02_sm = true }

-- measured on the exported models: where the lens is, relative to the prop's pivot (x right,
-- y forward, z up). h is the way a box camera points; domes have none, their view sits under the glass.
-- pole_02 and pole_03 carry two cameras, only one is listed
Camera.lenses = {
    prop_cctv_cam_01a = { x = 0.197, y = -0.717, z = 0.138, h = -150.0 },
    prop_cctv_cam_01b = { x = -0.197, y = -0.717, z = 0.137, h = 150.0 },
    prop_cctv_cam_02a = { x = 0.183, y = -0.316, z = -0.172, h = -150.0 },
    prop_cctv_cam_03a = { x = -0.513, y = -0.516, z = 0.280, h = 135.0 },
    prop_cctv_cam_04a = { x = 0.0, y = -0.788, z = 0.654 },
    prop_cctv_cam_04b = { x = 0.0, y = -0.651, z = 0.472 },
    prop_cctv_cam_04c = { x = 0.0, y = -0.286, z = -0.370 },
    prop_cctv_cam_05a = { x = -0.007, y = -0.348, z = -0.486, h = 180.0 },
    prop_cctv_cam_06a = { x = 0.0, y = -0.205, z = -0.310, h = 180.0 },
    prop_cctv_cam_07a = { x = 0.0, y = 0.0, z = -0.203 },
    hei_prop_bank_cctv_01 = { x = 0.0, y = -0.209, z = -0.248, h = 180.0 },
    hei_prop_bank_cctv_02 = { x = 0.0, y = 0.0, z = -0.255 },
    prop_cctv_pole_01a = { x = -0.465, y = -0.218, z = 7.211, h = 115.0 },
    prop_cctv_pole_02 = { x = 0.0, y = -0.585, z = 6.171 },
    prop_cctv_pole_03 = { x = -0.756, y = -0.182, z = 6.095, h = 120.0 },
    prop_cctv_pole_04 = { x = -0.736, y = -0.179, z = 4.341, h = 120.0 },
    prop_cs_cctv = { x = 0.0, y = -0.229, z = -0.175, h = 180.0 },
    p_cctv_s = { x = 0.0, y = -0.229, z = -0.175, h = 180.0 },
    v_serv_securitycam_1a = { x = 0.194, y = -0.693, z = 0.167, h = -150.0 },
    v_serv_securitycam_03 = { x = 0.0, y = -0.162, z = -0.374, h = 180.0 },
    ch_prop_ch_cctv_cam_01a = { x = 0.0, y = -0.390, z = 0.040, h = 180.0 },
    ch_prop_ch_cctv_cam_02a = { x = 0.0, y = -0.390, z = 0.040, h = 180.0 },
    tr_prop_tr_cctv_cam_01a = { x = 0.0, y = -0.390, z = 0.040, h = 180.0 },
}

-- a measured model decides where the view is (and, for a box camera, which way it points);
-- tilt, zoom, limits and a dome's direction still come from p, what was learned, if there is any
function Camera.place(model, p)
    local l = Camera.lenses[model]
    if not l then return p end
    local out = { canRotate = true }
    for k, v in pairs(p or {}) do out[k] = v end
    out.offset = { x = l.x, y = l.y, z = l.z }
    out.headingOffset = l.h or out.headingOffset or 180.0
    return out
end

-- for other models: where the lens probably is, from the model's bounding box (x right, y forward, z up): a prop's
-- pivot is usually its support, so the camera head is the end that reaches furthest from it.
-- nil when the box says nothing: small, or the pivot is near the middle
-- limit: a guess from the box alone; add per-model offsets if some model still starts wrong
function Camera.lens(lo, hi)
    local best
    for _, f in ipairs({
        { 'y', -lo.y, hi.y, -1, 180.0 }, { 'y', hi.y, -lo.y, 1, 0.0 },
        { 'x', -lo.x, hi.x, -1, 90.0 }, { 'x', hi.x, -lo.x, 1, -90.0 },
        { 'z', hi.z, -lo.z, 1, 180.0 }, { 'z', -lo.z, hi.z, -1, 180.0 },
    }) do
        if not best or f[2] > best[2] then best = f end
    end
    local axis, reach, back, sign, heading = table.unpack(best)
    if reach < 0.3 or back > reach * 0.6 then return nil end
    local offset = { x = (lo.x + hi.x) / 2, y = (lo.y + hi.y) / 2, z = (lo.z + hi.z) / 2 }
    offset[axis] = sign * (reach + 0.05) -- just clear of the model
    return { offset = offset, headingOffset = heading, canRotate = true }
end

function Camera.toPreset(origin, c, name)
    local inverse = transpose(propMatrix(origin))
    local ox, oy, oz = apply(inverse, c.x - origin.x, c.y - origin.y, c.z - origin.z)
    local pitch, roll, heading = euler(mul(inverse, matrix(c.rx, c.ry, c.rz)))
    return copyLimits({
        name = name, offset = { x = ox, y = oy, z = oz },
        pitch = pitch, roll = roll, headingOffset = Camera.wrap(heading),
        fov = c.fov, minFov = c.minFov, maxFov = c.maxFov, canRotate = c.canRotate,
    }, c)
end

local function median(list)
    table.sort(list)
    local n = #list
    return (list[(n + 1) // 2] + list[n // 2 + 1]) / 2
end

-- median around the most central sample, so that 179 and -179 do not average to 0
local function angleMedian(list)
    local centre, best
    for _, a in ipairs(list) do
        local total = 0.0
        for _, b in ipairs(list) do total = total + math.abs(Camera.wrap(b - a)) end
        if not best or total < best then centre, best = a, total end
    end
    local diffs = {}
    for i, a in ipairs(list) do diffs[i] = Camera.wrap(a - centre) end
    return Camera.wrap(centre + median(diffs))
end

-- the typical set-up of a model, relative to its prop, from the cameras saved by hand and its named presets
function Camera.learn(cameras, model, named)
    local samples = {}
    for _, c in ipairs(cameras) do
        if model and c.model == model and not c.auto then samples[#samples + 1] = Camera.toPreset(c.origin, c) end
    end
    local fromCameras = #samples
    for _, p in ipairs(model and named or {}) do samples[#samples + 1] = p end
    if #samples == 0 then return nil end
    local function column(get)
        local out = {}
        for i, s in ipairs(samples) do out[i] = get(s) end
        return out
    end
    local rotating = 0
    for _, s in ipairs(samples) do
        if s.canRotate then rotating = rotating + 1 end
    end
    local learned = {
        name = 'learned', count = fromCameras, presetCount = #samples - fromCameras,
        offset = {
            x = median(column(function(s) return s.offset.x end)),
            y = median(column(function(s) return s.offset.y end)),
            z = median(column(function(s) return s.offset.z end)),
        },
        pitch = angleMedian(column(function(s) return s.pitch end)),
        roll = angleMedian(column(function(s) return s.roll end)),
        headingOffset = angleMedian(column(function(s) return s.headingOffset end)),
        fov = Config.DefaultFov, -- zoom is not learned: only a preset chosen as default changes it
        minFov = median(column(function(s) return s.minFov or Config.MinFov end)),
        maxFov = median(column(function(s) return s.maxFov or Config.MaxFov end)),
        canRotate = rotating * 2 >= #samples,
    }
    for _, l in ipairs(limits) do
        local v = median(column(function(s) return s[l[1]] or Config[l[2]] end))
        if v ~= Config[l[2]] then learned[l[1]] = v end
    end
    return learned
end

-- validation: everything below returns a clean copy, or nil if the input is unusable
local function num(v)
    if type(v) ~= 'number' or v ~= v or math.abs(v) > 100000 then return nil end
    return v + 0.0
end

local function nums(t, keys)
    if type(t) ~= 'table' then return nil end
    local out = {}
    for _, k in ipairs(keys) do
        out[k] = num(t[k])
        if not out[k] then return nil end
    end
    return out
end

function Camera.text(v)
    if type(v) ~= 'string' then return '' end
    v = v:gsub('%c', ' ')
    if not utf8.len(v) then v = v:gsub('[\128-\255]', '?') end -- broken bytes could stop every later save
    local cut = utf8.offset(v, 65) -- 64 characters, never half of one
    return cut and v:sub(1, cut - 1) or v
end

-- editor-side only: groups are not exported
function Camera.group(v)
    local s = Camera.text(v):match('^%s*(.-)%s*$')
    local cut = utf8.offset(s, 41) -- 40, so a "group #n" label still fits
    s = cut and s:sub(1, cut - 1) or s
    return s ~= '' and s or nil
end

-- the fixed category (Config.Types), with the spelling from the list; anything else is none
function Camera.type(v)
    if type(v) ~= 'string' or type(Config.Types) ~= 'table' then return nil end
    for _, t in ipairs(Config.Types) do
        if type(t) == 'string' and t:lower() == v:lower() then return t end
    end
end

local function jobName(v)
    return type(v) == 'string' and #v <= 40 and v:match('^[%w_%-]+$') and v or nil
end

-- who may view a camera: name -> lowest grade. Takes the menu's text "police, sheriff:2", a list of
-- names or such a map; anything that is not a plain job name is dropped. No jobs at all is nil
function Camera.jobs(v)
    local found = {}
    if type(v) == 'string' then
        for part in v:gmatch('[^,;]+') do
            local name, grade = part:match('^%s*([^:%s]+)%s*:?%s*(%d*)%s*$')
            if name then found[#found + 1] = { name, tonumber(grade) or 0 } end
        end
    elseif type(v) == 'table' then
        for key, value in pairs(v) do
            if type(key) == 'string' then found[#found + 1] = { key, tonumber(value) or 0 }
            else found[#found + 1] = { value, 0 } end
        end
    end
    local out, names = {}, {}
    for _, e in ipairs(found) do
        local name, grade = jobName(e[1]), e[2]
        if name and grade == grade then
            if not out[name] then names[#names + 1] = name end
            out[name] = math.floor(clamp(grade, 0, 99))
        end
    end
    table.sort(names)
    for i = 21, #names do out[names[i]] = nil end
    return names[1] and out or nil
end

function Camera.cleanCamera(t)
    local c = nums(t, { 'x', 'y', 'z', 'rx', 'ry', 'rz', 'fov' })
    if not c then return nil end
    local origin = nums(t.origin, { 'x', 'y', 'z', 'h' })
    if not origin then return nil end
    c.minFov, c.maxFov = num(t.minFov), num(t.maxFov)
    for _, l in ipairs(limits) do c[l[1]] = num(t[l[1]]) end
    Camera.clampView(c)
    origin.rx, origin.ry = num(t.origin.rx) or 0.0, num(t.origin.ry) or 0.0
    c.origin = origin
    c.auto = t.auto == true or nil -- not saved by hand (bulk add, excluded import): not learned from
    local id = num(t.id)
    c.id = id and id >= 1 and math.floor(id) or nil -- the number it has in the CCTV script
    c.label = Camera.text(t.label)
    c.group = Camera.group(t.group)
    c.type = Camera.type(t.type)
    c.jobs = Camera.jobs(t.jobs)
    c.model = t.model and Camera.text(t.model) or nil
    c.canRotate = t.canRotate == true
    c.isOnline = t.isOnline == true
    return c
end

function Camera.cleanPreset(t)
    local p = nums(t, { 'pitch', 'roll', 'headingOffset', 'fov' })
    if not p then return nil end
    p.offset = nums(t.offset, { 'x', 'y', 'z' })
    p.name = Camera.text(t.name)
    if not p.offset or p.name == '' then return nil end
    p.minFov, p.maxFov = num(t.minFov), num(t.maxFov)
    for _, l in ipairs(limits) do
        local v = num(t[l[1]])
        p[l[1]] = v and clamp(v, l[3], l[4])
    end
    p.canRotate = t.canRotate == true
    return p
end

function Camera.distance(c, p)
    return math.sqrt((c.x - p.x) ^ 2 + (c.y - p.y) ^ 2 + (c.z - p.z) ^ 2)
end

local PLACE = 30.0 -- metres: cameras closer than this to one another belong to the same place

-- place by place, starting at its lowest number, each next camera the closest one to the last
function Camera.byDistance(list)
    local left, at = {}, {}
    for i, c in ipairs(list) do left[#left + 1], at[c] = c, i end
    table.sort(left, function(a, b)
        if (a.id or math.huge) ~= (b.id or math.huge) then return (a.id or math.huge) < (b.id or math.huge) end
        if (a.uid or 0) ~= (b.uid or 0) then return (a.uid or 0) < (b.uid or 0) end
        return at[a] < at[b] -- unsaved ones: keep the given order
    end)
    local out = {}
    while #left > 0 do
        local place = { table.remove(left, 1) }
        out[#out + 1] = place[1]
        while true do
            local pick, range = nil, math.huge
            for i, c in ipairs(left) do
                for _, member in ipairs(place) do
                    if Camera.distance(c, member) <= PLACE then
                        local d = Camera.distance(c, place[#place])
                        if d < range then pick, range = i, d end
                        break
                    end
                end
            end
            if not pick then break end
            local c = table.remove(left, pick)
            place[#place + 1], out[#out + 1] = c, c
        end
    end
    return out
end

-- the list's distance order: each group sorted on its own cameras only. Groups follow their
-- lowest number, cameras without a group come last
function Camera.byGroup(list)
    local members, groups = {}, {}
    for _, c in ipairs(list) do
        local name = c.group or ''
        local g = members[name]
        if not g then
            g = { name = name, first = math.huge }
            members[name], groups[#groups + 1] = g, g
        end
        g[#g + 1], g.first = c, math.min(g.first, c.id or math.huge)
    end
    table.sort(groups, function(a, b)
        if (a.name == '') ~= (b.name == '') then return b.name == '' end
        if a.first ~= b.first then return a.first < b.first end
        return a.name < b.name
    end)
    local out = {}
    for _, g in ipairs(groups) do
        for _, c in ipairs(Camera.byDistance(g)) do out[#out + 1] = c end
    end
    return out
end

-- the highest "prefix #n" among the labels, so new ones carry on from it
function Camera.lastNumber(list, prefix)
    local top, head = 0, prefix .. ' #'
    for _, c in ipairs(list) do
        local label = c.label or ''
        local n = label:sub(1, #head) == head and tonumber(label:sub(#head + 1))
        if n then top = math.max(top, math.floor(n)) end
    end
    return top
end

-- reads a CCTV script config (Config.SecurityCameras.cameras) in a sandbox that only knows vector3
-- the shape of an exported entry. Config.Export in config.lua changes it; without it this is used
local standard = {
    { key = 'label' },
    { key = 'coords', format = 'vector3' },
    { key = 'rotation', name = 'r', format = 'table' },
    { key = 'jobs', format = 'map', on = false },
    { key = 'fov', when = 'changed', on = false }, { key = 'minFov', when = 'changed', on = false }, { key = 'maxFov', when = 'changed', on = false },
    { key = 'minTilt', when = 'changed', on = false }, { key = 'maxTilt', when = 'changed', on = false },
    { key = 'minTurn', when = 'changed', on = false }, { key = 'maxTurn', when = 'changed', on = false },
    { key = 'canRotate', on = false }, { key = 'isOnline', on = false },
    { key = 'group', on = false }, { key = 'type', on = false }, { key = 'model', on = false },
}
local locked = { coords = true, rotation = true } -- no script, and no import, works without them
local known, standardName = {}, {}
for _, f in ipairs(standard) do known[f.key], standardName[f.key] = true, f.name or f.key end

function Camera.format()
    local set = type(Config.Export) == 'table' and Config.Export or {}
    local fields, seen = {}, {}
    for _, f in ipairs(type(set.fields) == 'table' and set.fields or standard) do
        if type(f) == 'table' and known[f.key] and not seen[f.key] then
            seen[f.key] = true
            fields[#fields + 1] = { key = f.key, name = type(f.name) == 'string' and f.name ~= '' and f.name or standardName[f.key],
                format = f.format, when = f.when, on = f.on ~= false or locked[f.key] == true }
        end
    end
    if not seen.type then -- a config.lua from before 1.1.0 has no type line
        fields[#fields + 1] = { key = 'type', name = 'type', on = false }
    end
    for i, key in ipairs({ 'coords', 'rotation' }) do
        if not seen[key] then
            table.insert(fields, i, { key = key, name = standardName[key], on = true })
        end
    end
    local extra, names = {}, {}
    for name in pairs(type(set.extra) == 'table' and set.extra or {}) do
        if type(name) == 'string' then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do extra[#extra + 1] = { name = name, value = set.extra[name] } end
    return { comment = set.comment ~= false, fields = fields, extra = extra }
end

-- the menu's tick boxes: what can be switched, and whether it is on now
function Camera.choices(ticks)
    ticks = type(ticks) == 'table' and ticks or {}
    local f, out = Camera.format(), {}
    local function add(id, name, on, fixed)
        local ticked = not fixed and type(ticks[id]) == 'boolean'
        if ticked then on = ticks[id] end
        out[#out + 1] = { id = id, name = name, on = on, locked = fixed or nil, ticked = ticked or nil }
    end
    for _, field in ipairs(f.fields) do add(field.key, field.name, field.on, locked[field.key]) end
    for _, e in ipairs(f.extra) do add('extra:' .. e.name, e.name, true) end
    return out
end

function Camera.import(source, noLearn)
    local env = { Config = {}, vector3 = function(x, y, z) return { x = x, y = y, z = z } end }
    local chunk, err = load(source, 'import', 't', env)
    if not chunk then return nil, err end
    local ok, failure = pcall(chunk)
    if not ok then return nil, failure end
    local root = type(env.Config) == 'table' and env.Config.SecurityCameras
    local entries = type(root) == 'table' and root.cameras
    if type(entries) ~= 'table' then return nil, 'Config.SecurityCameras.cameras not found' end
    local list, skipped = {}, 0
    local names = {}
    for _, f in ipairs(Camera.format().fields) do names[f.key] = f.name end
    for id, raw in pairs(entries) do
        local e = raw
        if type(raw) == 'table' then -- read renamed fields back; the standard names still work
            e = {}
            for key, std in pairs(standardName) do
                local v = names[key] and raw[names[key]]
                if v == nil then v = raw[std] end
                e[key] = v
            end
            e.coords, e.r = e.coords, e.rotation
        end
        local at, r = type(e) == 'table' and e.coords, type(e) == 'table' and e.r
        local c = type(at) == 'table' and type(r) == 'table' and math.type(id) == 'integer' and Camera.cleanCamera(copyLimits({
            id = id, x = at.x, y = at.y, z = at.z, rx = r.x, ry = r.y, rz = r.z, fov = e.fov or Config.DefaultFov, minFov = e.minFov, maxFov = e.maxFov,
            label = e.label, canRotate = e.canRotate, isOnline = e.isOnline, jobs = e.jobs, group = e.group, type = e.type,
            origin = { x = at.x, y = at.y, z = at.z, h = r.z },
        }, e))
        if c then
            for _, word in ipairs(noLearn or {}) do
                if c.label:find(word, 1, true) then c.auto = true end
            end
            list[#list + 1] = c
        else
            skipped = skipped + 1
        end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list, skipped
end

local function angle(v)
    local s = string.format('%.2f', v):gsub('0$', '')
    return s == '-0.0' and '0.0' or s
end

-- the file name (no extension) a photo of camera c gets from Config.Photos.name. Letters, numbers, - and _ only
-- photos (Config.Photos, optional) can name single cameras by number (photos.names) and skip the rest (photos.onlyNamed)
function Camera.photoName(pattern, c, photos)
    local named = photos and type(photos.names) == 'table' and c.id and photos.names[c.id]
    if type(named) == 'string' then
        named = named:gsub('[^%w_%-]', '')
        return named ~= '' and named or nil
    end
    if photos and photos.onlyNamed then return nil end
    local function clean(v)
        v = tostring(v == nil and '' or v):lower():gsub('[^%w]+', '-'):gsub('^%-+', ''):gsub('%-+$', '')
        return v
    end
    local name = tostring(pattern):gsub('{(%w+)}', function(key)
        if key == 'id' or key == 'uid' or key == 'label' or key == 'group' or key == 'type' then return clean(c[key]) end
        return ''
    end)
    name = name:gsub('[^%w_%-]', '')
    return name ~= '' and name or nil
end

local B64 = {}
for i = 1, 64 do B64[('ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'):byte(i)] = i - 1 end

-- base64 text to the bytes it stands for; nil when the text is not valid base64
function Camera.unbase64(text)
    if type(text) ~= 'string' or #text % 4 ~= 0 or not text:match('^[%w+/]*=?=?$') then return nil end
    local out = {}
    for i = 1, #text, 4 do
        local a, b, c, d = text:byte(i, i + 3)
        local n = (B64[a] << 18) | (B64[b] << 12) | ((B64[c] or 0) << 6) | (B64[d] or 0)
        local piece = string.char((n >> 16) & 255, (n >> 8) & 255, n & 255)
        if d == 61 then piece = piece:sub(1, c == 61 and 1 or 2) end
        out[#out + 1] = piece
    end
    return table.concat(out)
end

-- the formats a photo can be saved in: the MIME type the menu produces and the file extension
Camera.photoFormats = { webp = { mime = 'image/webp', ext = 'webp' }, jpg = { mime = 'image/jpeg', ext = 'jpg' }, png = { mime = 'image/png', ext = 'png' } }

-- whether version a ("v1.1.0" or "1.1.0") is newer than b: dotted numbers, anything after a - or + ignored
function Camera.newer(a, b)
    local function parts(v)
        local out = {}
        for n in tostring(v):gsub('^v', ''):gsub('[%-+].*$', ''):gmatch('%d+') do out[#out + 1] = tonumber(n) end
        return out
    end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(#x, #y) do
        if (x[i] or 0) ~= (y[i] or 0) then return (x[i] or 0) > (y[i] or 0) end
    end
    return false
end

-- a menu message: the English template, or the one set for it in Config.Messages. A translation that
-- does not fit its values falls back to English instead of failing
function Camera.say(text, ...)
    local custom = type(Config.Messages) == 'table' and Config.Messages[text]
    if type(custom) == 'string' then
        local ok, out = pcall(string.format, custom, ...)
        if ok then return out end
    end
    return string.format(text, ...)
end
function Camera.count(n, word) return n .. ' ' .. Camera.say(n == 1 and word or word .. 's') end

local function quote(s)
    return '"' .. s:gsub('\\', '\\\\'):gsub('"', '\\"') .. '"'
end

local keywords = {}
for w in ('and break do else elseif end false for function goto if in local nil not or repeat return then true until while'):gmatch('%a+') do keywords[w] = true end

local function key(name)
    if name:match('^[%a_][%w_]*$') and not keywords[name] then return name end
    return '[' .. quote(name) .. ']'
end

-- fixed extras from config.lua: strings, numbers, booleans and tables of those
local function literal(v, depth)
    local kind = type(v)
    if kind == 'string' then return (quote(v):gsub('\n', '\\n'):gsub('\r', '\\r')) end
    if kind == 'boolean' or math.type(v) == 'integer' then return tostring(v) end
    if kind == 'number' and v == v and math.abs(v) < math.huge then return tostring(v) end
    if kind ~= 'table' or depth > 3 then return nil end
    local parts, names = {}, {}
    for _, item in ipairs(v) do
        local text = literal(item, depth + 1)
        if text then parts[#parts + 1] = text end
    end
    for k in pairs(v) do
        if type(k) == 'string' then names[#names + 1] = k end
    end
    table.sort(names)
    for _, k in ipairs(names) do
        local text = literal(v[k], depth + 1)
        if text then parts[#parts + 1] = key(k) .. ' = ' .. text end
    end
    return '{ ' .. table.concat(parts, ', ') .. ' }'
end

local function jobsText(jobs, format)
    local names = {}
    for name in pairs(jobs) do names[#names + 1] = name end
    table.sort(names)
    for i, name in ipairs(names) do
        names[i] = format == 'list' and quote(name) or key(name) .. ' = ' .. jobs[name]
    end
    return '{ ' .. table.concat(names, ', ') .. ' }'
end

local defaultOf = { fov = 'DefaultFov', minFov = 'MinFov', maxFov = 'MaxFov' }
for _, l in ipairs(limits) do defaultOf[l[1]] = l[2] end

-- one field of one camera as Lua source; nil leaves the line out
local function value(field, c, label, ticked)
    local k = field.key
    if k == 'label' then return quote(label) end
    if k == 'coords' then
        local shape = field.format == 'table' and '{x = %.6f, y = %.6f, z = %.6f}' or 'vector3(%.6f, %.6f, %.6f)'
        return string.format(shape, c.x, c.y, c.z)
    end
    if k == 'rotation' then
        local z = string.format('%.2f', c.rz):gsub('^%-(0%.00)$', '%1')
        if field.format == 'vector3' then return 'vector3(' .. angle(c.rx) .. ', ' .. angle(c.ry) .. ', ' .. z .. ')' end
        return '{x = ' .. angle(c.rx) .. ', y = ' .. angle(c.ry) .. ', z = ' .. z .. '}'
    end
    if k == 'jobs' then return c.jobs and jobsText(c.jobs, field.format) end
    if k == 'canRotate' or k == 'isOnline' then return tostring(c[k] == true) end
    if k == 'group' or k == 'type' or k == 'model' then return c[k] and quote(c[k]) end
    -- zoom and view limits: written when they differ from config.lua, unless the field is ticked in the menu or set to 'always'
    local standardValue, v = Config[defaultOf[k]], c[k]
    if field.when == 'always' or ticked then return string.format('%.1f', v or standardValue) end
    if v and math.abs(v - standardValue) > 0.05 then return string.format('%.1f', v) end
end

-- the numbers cameras without one are given, against the whole list (so a part of it never reuses a
-- number): a camera with a type takes the first free number after its type's highest, as long as that
-- stays below the next other camera (the gap left by Number by type). Anything else takes the first free
-- number from startId, or above everything once types are in use, so reserved gaps stay free
function Camera.assign(all, startId)
    local taken, top, typed, ids = {}, {}, false, {} -- ids: by position in all
    local highest = 0
    for _, c in ipairs(all) do
        if c.id then
            taken[c.id], highest = true, math.max(highest, c.id)
            if c.type then top[c.type] = math.max(top[c.type] or 0, c.id) end
        end
        typed = typed or c.type ~= nil
    end
    local free = typed and math.max(startId, highest + 1) or startId
    for i, c in ipairs(all) do
        if not c.id then
            local id
            if c.type and top[c.type] then
                local limit = math.huge -- the lowest number of another camera above this type's block
                for j, o in ipairs(all) do
                    local oid = o.id or ids[j]
                    if oid and oid > top[c.type] and o.type ~= c.type then limit = math.min(limit, oid) end
                end
                id = top[c.type] + 1
                while taken[id] do id = id + 1 end
                if id >= limit then id = nil end
            end
            if not id then
                while taken[free] do free = free + 1 end
                id, free = free, free + 1
            end
            taken[id], ids[i] = true, id
            if c.type then top[c.type] = math.max(top[c.type] or 0, id) end
        end
    end
    return ids
end

-- problems worth a look: a number used twice, two cameras closer than 0.5 m (same place twice), a
-- camera without a name. Returns lines (at most `cap`), how many problems there were, and every camera
-- with a problem as { uid, why } so the menu can show just those
function Camera.check(list, cap)
    local lines, total, why, flagged = {}, 0, {}, {}
    local function flag(c, text, kind)
        local f = why[c]
        if not f then f = { uid = c.uid, why = text, kinds = {} }; why[c] = f; flagged[#flagged + 1] = f
        elseif not f.why:find(text, 1, true) then f.why = f.why .. ', ' .. text end
        f.kinds[kind] = true
    end
    local function add(text)
        total = total + 1
        if #lines < cap then lines[#lines + 1] = text end
    end
    local function name(c) return (c.id and ('#' .. c.id .. ' ') or '') .. (c.label ~= '' and c.label or Camera.say('no name')) end
    local on = type(Config.Checks) == 'table' and Config.Checks or {} -- a check set to false is skipped
    local near = tonumber(Config.CheckDistance) or 0.5
    local byId = {}
    for _, c in ipairs(list) do
        if c.label == '' and on.name ~= false then add(Camera.say('No name: %s', name(c))); flag(c, Camera.say('no name'), 'name') end
        if c.id and on.number ~= false then
            local other = byId[c.id]
            if other then
                add(Camera.say('Same number %d: %s and %s', c.id, name(other), name(c)))
                flag(other, Camera.say('same number'), 'number'); flag(c, Camera.say('same number'), 'number')
            else byId[c.id] = c end
        end
    end
    for i = 1, (on.place ~= false and near > 0) and #list or 0 do
        local a = list[i]
        for j = i + 1, #list do
            local b = list[j]
            local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
            if dx * dx + dy * dy + dz * dz < near * near then
                add(Camera.say('Same place: %s and %s', name(a), name(b)))
                flag(a, Camera.say('same place'), 'place'); flag(b, Camera.say('same place'), 'place')
            end
        end
    end
    return lines, total, flagged
end

-- cameras: what is written. all: the whole list the numbers are worked out against (default: cameras)
function Camera.export(cameras, startId, ticks, all)
    local list = all or cameras
    local ids, place, rows = Camera.assign(list, startId), {}, {}
    for i, c in ipairs(list) do place[c] = place[c] or i end
    for i, c in ipairs(cameras) do
        local id = c.id or ids[all and place[c] or i]
        if not id then id = Camera.assign({ c }, startId)[1] end -- not part of all
        rows[#rows + 1] = { id = id, camera = c }
    end
    table.sort(rows, function(a, b) return a.id < b.id end)
    local f, on, ticked = Camera.format(), {}, {}
    for _, choice in ipairs(Camera.choices(ticks)) do on[choice.id], ticked[choice.id] = choice.on, choice.ticked end
    local out = {}
    for _, row in ipairs(rows) do
        local id, c = row.id, row.camera
        local label = Camera.text(c.label)
        if label == '' then label = 'Camera ' .. id end
        local body = {}
        local function put(name, text) body[#body + 1] = '    ' .. key(name) .. ' = ' .. text end
        for _, field in ipairs(f.fields) do
            if on[field.key] then
                local text = value(field, c, label, ticked[field.key])
                if text then put(field.name, text) end
            end
        end
        for _, e in ipairs(f.extra) do
            if on['extra:' .. e.name] then
                local text = literal(e.value, 0)
                if text then put(e.name, text) end
            end
        end
        local entry = '[' .. id .. '] = {\n' .. table.concat(body, ',\n') .. '\n},'
        if f.comment then entry = '-- ' .. label:gsub('[\r\n]', ' ') .. '\n' .. entry end
        out[#out + 1] = entry
    end
    return table.concat(out, '\n\n') .. '\n'
end

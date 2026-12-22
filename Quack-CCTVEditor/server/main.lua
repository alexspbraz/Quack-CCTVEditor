-- Data lives in two JSON files in the resource folder (easy to copy) and in server KVP (survives
-- the folder being replaced). A file wins over KVP on start.
local function warn(text) print('^3[Quack-CCTVEditor] ' .. text .. '^7') end

local say = Camera.say

local files = { cameras = Config.CamerasFile, presets = Config.PresetsFile }

-- Undo: before a bulk action the list is kept as text. It can be undone while nothing else has changed
-- the list since (rev counts every save). Kept in memory only, the last few
local rev, undoStack, pending = 0, {}, nil
local function undoSteps() -- Config.UndoSteps: 0 = no undo
    local n = math.tointeger(Config.UndoSteps)
    return n and n >= 0 and n <= 50 and n or 5
end

-- Every change gives a camera a new revision, so a save made from an older one can be refused. In memory
-- only: a restart also ends every editor session. chain[uid] is who changed it last and the revision
-- that player's run of changes started from, so your own changes never lock you out
local lastRev, lastUid, actor, chain = 0, 0, nil, {}
local function touch(c)
    if not chain[c.uid] or chain[c.uid].src ~= actor then chain[c.uid] = { src = actor, since = c.rev or 0 } end
    lastRev = lastRev + 1
    c.rev = lastRev
end

local function store(key, value)
    if key == 'cameras' then
        rev = rev + 1
        if pending then
            pending.rev = rev
            undoStack[#undoStack + 1] = pending
            while #undoStack > undoSteps() do table.remove(undoStack, 1) end
            pending = nil
        end
    end
    local text = json.encode(value, { indent = true })
    SetResourceKvp(key, text)
    if not SaveResourceFile(GetCurrentResourceName(), files[key], text, -1) then warn('could not write ' .. files[key]) end
end

-- files can be edited by hand, so every record is checked
local function cleanCameras(data)
    if data[1] == nil and next(data) ~= nil then return nil end -- not a list: unreadable, not "no cameras"
    local out, bad, top = {}, 0, 0
    for _, raw in ipairs(data) do
        local c = Camera.cleanCamera(raw)
        if c then
            c.uid = math.type(raw.uid) and math.floor(raw.uid) or nil
            top = math.max(top, c.uid or 0)
            out[#out + 1] = c
        else
            bad = bad + 1
        end
    end
    local used = {}
    for _, c in ipairs(out) do
        if not c.uid or used[c.uid] then
            top = top + 1
            c.uid = top
        end
        used[c.uid] = true
    end
    return out, bad
end

local function cleanPresets(data)
    local out, bad = {}, 0
    for model, list in pairs(data) do
        for _, raw in ipairs(type(list) == 'table' and list or {}) do
            local p = Camera.cleanPreset(raw)
            if p and type(model) == 'string' then
                p.default = raw.default == true
                out[model] = out[model] or {}
                table.insert(out[model], p)
            else
                bad = bad + 1
            end
        end
    end
    return out, bad
end

local function decode(text)
    local ok, data = pcall(json.decode, text)
    return ok and type(data) == 'table' and data or nil
end

-- keeps a text in a file of its own: an earlier copy is never written over
local function backup(name, text, why)
    local path, n = name .. '.bak', 1
    local old = LoadResourceFile(GetCurrentResourceName(), path)
    while old and old ~= text do
        n = n + 1
        path = name .. '.' .. n .. '.bak'
        old = LoadResourceFile(GetCurrentResourceName(), path)
    end
    if not old and not SaveResourceFile(GetCurrentResourceName(), path, text, -1) then return warn(why .. ', and ' .. path .. ' could not be written') end
    warn(why .. ', kept as ' .. path)
end

local function restore(key, clean)
    local source = LoadResourceFile(GetCurrentResourceName(), files[key])
    local raw = GetResourceKvpString(key)
    if source then
        local data = decode(source)
        local value, bad
        if data then value, bad = clean(data) end
        if not value or bad > 0 then -- keep the original before it is written over
            backup(files[key], source, files[key] .. (value and ' has unreadable entries' or ' is not valid JSON or not a list'))
        end
        if value then
            -- store() writes the same text to both, so a difference means the file was edited, copied in or is old
            if raw and raw ~= source then
                backup(files[key] .. '.saved', raw, files[key] .. ' differs from the data last saved (the file wins)')
            end
            store(key, value)
            return value
        end
    end
    if not raw then return {} end
    local data = decode(raw)
    local value, bad
    if data then value, bad = clean(data) end
    if not value or bad > 0 then
        backup(files[key] .. '.saved', raw, 'the saved copy of ' .. files[key] .. ' in server storage is damaged')
    end
    if value and next(value) then store(key, value) end -- first start with files: write out what is already saved
    return value or {}
end

local cameras = restore('cameras', cleanCameras) -- list, each with a uid
local presets = restore('presets', cleanPresets) -- model -> list

-- once: data still carrying the first built-in zoom limits (20 to 90) moves to the ones in config.lua
if (Config.MinFov ~= 20.0 or Config.MaxFov ~= 90.0) and not GetResourceKvpString('zoomLimits') then
    local function move(item)
        if item.minFov ~= 20.0 or item.maxFov ~= 90.0 then return false end
        item.minFov, item.maxFov = Config.MinFov, Config.MaxFov
        return true
    end
    local moved, movedPresets = 0, 0
    for _, c in ipairs(cameras) do
        if move(c) then
            Camera.clampView(c) -- a zoom outside the new range widens it
            moved = moved + 1
        end
    end
    for _, list in pairs(presets) do
        for _, p in ipairs(list) do
            if move(p) then movedPresets = movedPresets + 1 end
        end
    end
    if moved > 0 then store('cameras', cameras) end
    if movedPresets > 0 then store('presets', presets) end
    SetResourceKvp('zoomLimits', '1')
    if moved + movedPresets > 0 then
        print(string.format('[Quack-CCTVEditor] zoom limits updated on %d cameras and %d presets', moved, movedPresets))
    end
end

for _, c in ipairs(cameras) do lastUid = math.max(lastUid, c.uid) end

local function indexOf(list, key, value)
    for i, item in ipairs(list) do
        if item[key] == value then return i end
    end
end

local function addCamera(c)
    if #cameras >= Config.MaxCameras then return nil end
    lastUid = lastUid + 1 -- a deleted camera's uid is not handed out again, a session may still hold it
    c.uid = lastUid
    touch(c)
    local typeJobs = c.type and type(Config.TypeJobs) == 'table' and Config.TypeJobs[c.type]
    if typeJobs then c.jobs = Camera.jobs(typeJobs) or c.jobs end -- a new camera of a type with its own jobs
    cameras[#cameras + 1] = c
    return c.uid
end

local actions = {}

function actions.sync() end

function actions.saveCamera(data)
    local c = Camera.cleanCamera(data)
    if not c then return { error = say('Invalid camera') } end
    local i = data.uid and indexOf(cameras, 'uid', data.uid)
    if data.uid and not i then
        return { error = say('This camera has been deleted. Nothing was saved: save again to add it as a new camera'), stale = { uid = data.uid } }
    end
    if i then
        c.uid = data.uid
        local old = cameras[i]
        local seen, own = tonumber(data.rev) or 0, chain[c.uid]
        if seen ~= (old.rev or 0) and not (own and own.src == actor and seen >= own.since) then
            return { error = say('Someone else changed this camera. Nothing was saved: save again to replace their changes, or go back to the list and open it again'), stale = { uid = c.uid, rev = old.rev } }
        end
        c.rev = old.rev
        touch(c)
        c.id = c.id or old.id
        if not c.model and old.model then c.model, c.origin = old.model, old.origin end -- linked while being edited
        cameras[i] = c
    elseif not addCamera(c) then
        return { error = say('Camera limit reached (%d)', Config.MaxCameras) }
    end
    store('cameras', cameras)
    return { savedUid = c.uid, savedRev = c.rev }
end

function actions.addMany(data)
    if type(data) ~= 'table' then return end
    local added, generic = 0, 0
    for i = 1, math.min(#data, 100) do
        local c = Camera.cleanCamera(data[i])
        if c then
            local taken = false -- the button pressed twice before the first reply
            for _, other in ipairs(cameras) do
                if c.model and other.model == c.model and Camera.distance(other.origin, c.origin) < 0.3 then taken = true end
            end
            if not taken and addCamera(c) then
                added = added + 1
                if data[i].generic then generic = generic + 1 end
            end
        end
    end
    store('cameras', cameras)
    local note = generic > 0 and say(', %d from a generic start', generic) or ''
    return { message = say('%s added', Camera.count(added, 'camera')) .. note }
end

local function pick(uids)
    if type(uids) ~= 'table' then return cameras end
    local want, picked = {}, {}
    for _, uid in ipairs(uids) do want[uid] = true end
    for _, c in ipairs(cameras) do
        if want[c.uid] then picked[#picked + 1] = c end
    end
    return picked
end

local function sameJobs(a, b)
    if not a or not b then return a == b end
    for name, grade in pairs(a) do if b[name] ~= grade then return false end end
    for name in pairs(b) do if a[name] == nil then return false end end
    return true
end

-- an empty text lets every camera script decide for itself: the camera gets no jobs
function actions.setJobs(data)
    if type(data) ~= 'table' or type(data.uids) ~= 'table' then return end
    local jobs, picked = Camera.jobs(data.jobs), pick(data.uids)
    for _, c in ipairs(picked) do
        if not sameJobs(c.jobs, jobs) then c.jobs = jobs; touch(c) end
    end
    local count = #picked
    if count == 0 then return { error = say('Tick some cameras first') } end
    store('cameras', cameras)
    return { message = (jobs and say('Jobs set on %s', Camera.count(count, 'camera')) or say('Jobs removed from %s', Camera.count(count, 'camera'))) }
end

-- which fields the export writes, shared by everyone who uses the editor
local function ticks()
    return decode(GetResourceKvpString('exportTicks')) or {}
end

-- the first number for new cameras, as typed in the menu: anything unusable means the config value
local function startId(v)
    local n = math.tointeger(tonumber(v))
    return n and n >= 1 and n <= 100000 and n or Config.ExportStartId
end
-- said after an action when a typed number was not used. An empty box arrives as 0: nothing to say
local function startNote(v)
    if v == nil or v == 0 or startId(v) == v then return '' end
    return say('. New IDs from must be 1 to 100000: used %d', Config.ExportStartId)
end

-- the first of the given cameras, or an example, exactly as it would be exported
local function preview(data)
    local c = pick(data.uids)[1] or cameras[1] or { id = 1, label = 'Example', x = 0.0, y = 0.0, z = 0.0, rx = -25.0, ry = 0.0, rz = 0.0,
        fov = Config.DefaultFov, canRotate = true, isOnline = true, jobs = { police = 0 } }
    return Camera.export({ c }, startId(data.startId), ticks(), cameras)
end

function actions.preview(data)
    if type(data) ~= 'table' then return end
    return { preview = preview(data) }
end

function actions.exportTicks(data)
    if type(data) ~= 'table' or type(data.ticks) ~= 'table' then return end
    local clean = {}
    for _, choice in ipairs(Camera.choices()) do -- only names the config knows
        if type(data.ticks[choice.id]) == 'boolean' then clean[choice.id] = data.ticks[choice.id] end
    end
    SetResourceKvp('exportTicks', json.encode(clean))
    return { preview = preview(data) }
end

-- forgets the ticked fields: the export goes back to what config.lua switches on
function actions.resetExportTicks(data)
    DeleteResourceKvp('exportTicks')
    return { preview = preview(type(data) == 'table' and data or {}) }
end

-- an empty name takes the cameras out of their group
function actions.setGroup(data)
    if type(data) ~= 'table' or type(data.uids) ~= 'table' then return end
    local group, picked = Camera.group(data.group), pick(data.uids)
    for _, c in ipairs(picked) do
        if c.group ~= group then c.group = group; touch(c) end
    end
    local count = #picked
    if count == 0 then return { error = say('Tick some cameras first') } end
    store('cameras', cameras)
    return { message = (group and say('%s moved to %s', Camera.count(count, 'camera'), group) or say('%s taken out of their group', Camera.count(count, 'camera'))) }
end

-- "name #n" in distance order; export numbers stay as they are
function actions.rename(data)
    if type(data) ~= 'table' or type(data.uids) ~= 'table' then return end
    local name = Camera.group(data.name) -- same trimming and length as a group, so " #n" fits
    if not name then return { error = say('Type a name first') } end
    local want, picked, others = {}, {}, {}
    for _, uid in ipairs(data.uids) do want[uid] = true end
    for _, c in ipairs(cameras) do
        local list = want[c.uid] and picked or others
        list[#list + 1] = c
    end
    if #picked == 0 then return { error = say('Tick some cameras first') } end
    local n = Camera.lastNumber(others, name)
    local order = Camera.byDistance(picked)
    if data.byNumber then -- the list in number order: cameras without a number come last, in distance order
        local rank = {}
        for i, c in ipairs(order) do rank[c] = i end
        table.sort(order, function(a, b)
            if a.id ~= b.id and (a.id or b.id) then return a.id ~= nil and (b.id == nil or a.id < b.id) end
            return rank[a] < rank[b]
        end)
    end
    for _, c in ipairs(order) do
        n = n + 1
        c.label = name .. ' #' .. n
        touch(c)
    end
    store('cameras', cameras)
    return { message = say('%s named %s', Camera.count(#picked, 'camera'), name) }
end

-- keeps every name and renumbers its "#n" in camera-number order: "DBC #6" holding the lowest DBC number becomes "DBC #1".
-- Names without a "#n" are left alone. Tick every camera of a name, or the unticked ones may repeat a number
function actions.renumberNames(data)
    if type(data) ~= 'table' or type(data.uids) ~= 'table' then return end
    local picked = pick(data.uids)
    if #picked == 0 then return { error = say('Tick some cameras first') } end
    local bases, order = {}, {}
    for _, c in ipairs(picked) do
        local base, n = (c.label or ''):match('^(.-)%s*#(%d+)$')
        if base then
            if not bases[base] then bases[base] = {}; order[#order + 1] = base end
            table.insert(bases[base], { cam = c, old = tonumber(n) })
        end
    end
    if #order == 0 then return { error = say('No ticked camera has a name ending in #number') } end
    local count = 0
    for _, base in ipairs(order) do
        local list = bases[base]
        table.sort(list, function(a, b)
            if a.cam.id ~= b.cam.id and (a.cam.id or b.cam.id) then return a.cam.id ~= nil and (b.cam.id == nil or a.cam.id < b.cam.id) end
            return a.old < b.old
        end)
        for i, item in ipairs(list) do
            local label = (base ~= '' and base .. ' ' or '') .. '#' .. i
            if item.cam.label ~= label then item.cam.label = label; touch(item.cam) end
            count = count + 1
        end
    end
    store('cameras', cameras)
    return { message = say('%s renumbered', Camera.count(count, 'camera')) }
end

-- cameras with a type or a group are numbered type by type, in the order of Config.Types, and a
-- block of Config.NumberGap numbers is left free after each type for cameras added later. Inside a
-- type: groups A to Z (cameras without a group last), then the cameras' names, "Bank #2" before
-- "Bank #10". Names are not changed. Cameras with neither type nor group are not touched
function actions.numberGroups(data)
    local pool = {}
    for _, c in ipairs(cameras) do
        if c.group or c.type then pool[#pool + 1] = c end
    end
    if #pool == 0 then return { error = say('Give cameras a type or a group first: tick cameras and press Type ticked or Group ticked') } end
    -- numbers and names are replaced, so keep what was there
    local backup, n = nil, 0
    repeat -- an earlier backup is never overwritten
        n = n + 1
        if n > Config.MaxBackups then return { error = say('Nothing changed: delete old cameras.before-numbering files first') } end
        backup = 'cameras.before-numbering-' .. n .. '.json'
    until not LoadResourceFile(GetCurrentResourceName(), backup)
    if not SaveResourceFile(GetCurrentResourceName(), backup, json.encode(cameras), -1) then
        return { error = say('Nothing changed: could not write the backup file') }
    end
    local gap = math.tointeger(Config.NumberGap)
    if not gap or gap < 0 or gap > 1000 then gap = 10 end
    local taken, top = {}, startId(type(data) == 'table' and data.startId) - 1
    for _, c in ipairs(cameras) do -- numbers of cameras with neither stay theirs
        if c.id and not (c.group or c.type) then taken[c.id] = true end
    end
    local rank, blocks = {}, {}
    for i, t in ipairs(Config.Types or {}) do rank[t] = i end
    for _, c in ipairs(pool) do -- no type, or one no longer in the list: last
        local r = rank[c.type] or math.huge
        blocks[r] = blocks[r] or {}
        table.insert(blocks[r], c)
    end
    local order = {}
    for r in pairs(blocks) do order[#order + 1] = r end
    table.sort(order)
    local function key(c) -- numbers inside a name count as numbers
        return ((c.label or ''):lower():gsub('%d+', function(d) return ('0'):rep(12 - #d) .. d end))
    end
    for _, r in ipairs(order) do
        table.sort(blocks[r], function(a, b)
            local ga, gb = a.group and a.group:lower() or '\255', b.group and b.group:lower() or '\255'
            if ga ~= gb then return ga < gb end
            local ka, kb = key(a), key(b)
            if ka ~= kb then return ka < kb end
            if (a.id or math.huge) ~= (b.id or math.huge) then return (a.id or math.huge) < (b.id or math.huge) end
            return a.uid < b.uid
        end)
        for _, c in ipairs(blocks[r]) do
            repeat top = top + 1 until not taken[top]
            if c.id ~= top then c.id = top; touch(c) end
        end
        top = top + gap
    end
    store('cameras', cameras)
    return { message = say('%s numbered. Old list kept in %s', Camera.count(#pool, 'camera'), backup) .. startNote(type(data) == 'table' and data.startId) }
end

-- an empty type takes the cameras out of their category
function actions.setType(data)
    if type(data) ~= 'table' or type(data.uids) ~= 'table' then return end
    local kind, picked = Camera.type(data.type), pick(data.uids)
    if #picked == 0 then return { error = say('Tick some cameras first') } end
    local typeJobs = kind and type(Config.TypeJobs) == 'table' and Config.TypeJobs[kind]
    for _, c in ipairs(picked) do
        local changed = c.type ~= kind
        c.type = kind
        if typeJobs and not c.jobs then -- jobs already there are kept
            c.jobs = Camera.jobs(typeJobs)
            changed = changed or c.jobs ~= nil
        end
        if changed then touch(c) end
    end
    store('cameras', cameras)
    return { message = (kind and say('%s set to %s', Camera.count(#picked, 'camera'), kind) or say('%s left without a type', Camera.count(#picked, 'camera'))) }
end

function actions.deleteCamera(uid)
    local i = indexOf(cameras, 'uid', uid)
    if i then table.remove(cameras, i) end
    store('cameras', cameras)
    return { deletedUid = uid }
end

-- moving a camera up or down in the list by number: it trades numbers with its neighbour
function actions.swapNumbers(data)
    if type(data) ~= 'table' then return end
    local a, b = pick({ data.a })[1], pick({ data.b })[1]
    if not a or not b or a == b then return end
    if not a.id or not b.id then return { error = say('Both cameras need a number first') } end
    if a.id == b.id then return { error = say('Same number %d: %s and %s', a.id, a.label or '', b.label or '') } end
    a.id, b.id = b.id, a.id
    touch(a)
    touch(b)
    store('cameras', cameras)
    return { message = say('Swapped #%d and #%d', a.id, b.id) }
end

function actions.deleteCameras(data)
    if type(data) ~= 'table' or type(data.uids) ~= 'table' then return end
    local picked = pick(data.uids)
    if #picked == 0 then return { error = say('Tick some cameras first') } end
    local gone = {}
    for _, c in ipairs(picked) do gone[c.uid] = true end
    for i = #cameras, 1, -1 do
        if gone[cameras[i].uid] then table.remove(cameras, i) end
    end
    store('cameras', cameras)
    return { message = say('%s deleted', Camera.count(#picked, 'camera')), deletedUid = picked[1].uid }
end

-- cameras already imported (same number) are left as they are, so edits survive a second import
function actions.import()
    local source = LoadResourceFile(GetCurrentResourceName(), Config.ImportFile)
    if not source then return { error = Config.ImportFile .. ' is not in the resource folder' } end
    local list, skipped = Camera.import(source, Config.ImportNoLearn)
    if not list then return { error = say('Import failed: %s', tostring(skipped)) } end
    local added, kept = 0, 0
    for _, c in ipairs(list) do
        if indexOf(cameras, 'id', c.id) then
            kept = kept + 1
        elseif addCamera(c) then
            added = added + 1
        else
            skipped = skipped + 1
        end
    end
    store('cameras', cameras)
    return { message = say('%d imported, %d already there, %d unreadable', added, kept, skipped) }
end

function actions.exportPresets()
    local models = 0
    for _ in pairs(presets) do models = models + 1 end
    if models == 0 then return { error = say('No saved presets to export') } end -- and never empty an existing file
    local ok = SaveResourceFile(GetCurrentResourceName(), Config.PresetsFile, json.encode(presets, { indent = true }), -1)
    if not ok then return { error = say('Could not write %s', Config.PresetsFile) } end
    return { message = say('Presets of %s exported to %s', Camera.count(models, 'model'), Config.PresetsFile) }
end

-- merges: a preset with the same model and name is replaced, all others are kept
function actions.importPresets()
    local source = LoadResourceFile(GetCurrentResourceName(), Config.PresetsFile)
    if not source then return { error = Config.PresetsFile .. ' is not in the resource folder' } end
    local ok, data = pcall(json.decode, source)
    if not ok or type(data) ~= 'table' then return { error = Config.PresetsFile .. ' is not valid JSON' } end
    local added, replaced, skipped, over, total = 0, 0, 0, 0, 0
    for _, list in pairs(presets) do total = total + #list end
    for key, incoming in pairs(data) do
        local model = Camera.text(key)
        for _, raw in ipairs(type(incoming) == 'table' and incoming or {}) do
            local p = model ~= '' and Camera.cleanPreset(raw)
            local list = p and (presets[model] or {})
            local i = p and indexOf(list, 'name', p.name)
            if p and not i and total >= Config.MaxPresets then
                over = over + 1
            elseif p then
                presets[model] = list
                p.default = raw.default == true
                if p.default then
                    for _, other in ipairs(list) do other.default = false end
                end
                if i then
                    list[i] = p
                    replaced = replaced + 1
                else
                    list[#list + 1] = p
                    added, total = added + 1, total + 1
                end
            else
                skipped = skipped + 1
            end
        end
    end
    local full = 'Preset limit reached (' .. Config.MaxPresets .. ')'
    if added + replaced == 0 then return { error = over > 0 and full or ('No usable presets in ' .. Config.PresetsFile) } end
    store('presets', presets)
    local note = over > 0 and say('. %s: %d left out', full, over) or ''
    return { message = say('Presets: %d added, %d replaced, %d unreadable', added, replaced, skipped) .. note }
end

-- an imported camera gets the prop it sits on; its view is not touched
function actions.link(data)
    if type(data) ~= 'table' then return end
    local count, at = 0, {}
    for i, c in ipairs(cameras) do at[c.uid] = i end
    for _, item in ipairs(data) do
        local i = type(item) == 'table' and item.uid and at[item.uid]
        local c = i and cameras[i]
        if c and not c.model then
            local copy = {}
            for k, v in pairs(c) do copy[k] = v end
            copy.model, copy.origin = item.model, item.origin
            local clean = Camera.cleanCamera(copy)
            if clean and clean.model then
                clean.uid, clean.rev = c.uid, c.rev -- no new revision: a save keeps the prop anyway
                cameras[i] = clean
                count = count + 1
            end
        end
    end
    if count == 0 then return end
    store('cameras', cameras)
    return { message = say('%s matched to props', Camera.count(count, 'imported camera')) }
end

-- same name overwrites. A default is only set by hand: without one, props start from the learned set-up
function actions.savePreset(data)
    if type(data) ~= 'table' then return end
    local model, p = Camera.text(data.model), Camera.cleanPreset(data.preset)
    if model == '' or not p then return { error = say('Preset needs a model and a name') } end
    local list = presets[model] or {}
    local i = indexOf(list, 'name', p.name)
    if not i then
        local total = 0
        for _, other in pairs(presets) do total = total + #other end
        if total >= Config.MaxPresets then return { error = say('Preset limit reached (%d)', Config.MaxPresets) } end
    end
    if i then
        p.default = list[i].default
        list[i] = p
    else
        p.default = false
        list[#list + 1] = p
    end
    presets[model] = list
    store('presets', presets)
    return { message = i and say('Preset overwritten: %s', p.name) or say('Preset saved: %s', p.name) }
end

function actions.deletePreset(data)
    if type(data) ~= 'table' then return end
    local list = presets[data.model]
    local i = list and indexOf(list, 'name', data.name)
    if not i then return end
    table.remove(list, i)
    if #list == 0 then presets[data.model] = nil end
    store('presets', presets)
end

function actions.defaultPreset(data)
    if type(data) ~= 'table' then return end
    local list = presets[data.model]
    if not list or (data.name and not indexOf(list, 'name', data.name)) then return end -- no name: unset
    for _, p in ipairs(list) do p.default = p.name == data.name end
    store('presets', presets)
end

function actions.check(data)
    local lines, total, flagged = Camera.check(cameras, math.tointeger(Config.CheckLines) or 100)
    if type(data) == 'table' and data.quiet then return { problems = flagged } end -- refreshing the list, no message
    if total == 0 then return { problems = {}, message = say('No problems found in %s', Camera.count(#cameras, 'camera')) } end
    if total > #lines then lines[#lines + 1] = say('... and %d more', total - #lines) end
    return { problems = flagged, export = table.concat(lines, '\n'), message = say(total == 1 and '1 problem found, listed below' or '%d problems found, listed below', total) }
end

-- a problem camera gets a number that is free: in its type's gap, or above everything. The list of
-- problems is worked out again, so the ones that are fixed leave the filtered list
function actions.fixNumber(data)
    if type(data) ~= 'table' then return end
    local at = indexOf(cameras, 'uid', data.uid)
    if not at then return end
    cameras[at].id = nil
    local id = Camera.assign(cameras, Config.ExportStartId)[at]
    cameras[at].id = id
    touch(cameras[at])
    store('cameras', cameras)
    local _, _, flagged = Camera.check(cameras, 0)
    return { problems = flagged, message = say('Camera numbered #%d', id) }
end

-- zoom and view limits of the ticked cameras; a field left out is not touched
local limitFields = { minFov = true, maxFov = true, minTilt = true, maxTilt = true, minTurn = true, maxTurn = true }
function actions.setLimits(data)
    if type(data) ~= 'table' or type(data.limits) ~= 'table' then return end
    local picked, done = pick(data.uids), 0
    if #picked == 0 then return { error = say('Tick some cameras first') } end
    for _, c in ipairs(picked) do
        for _, field in ipairs({ 'minFov', 'maxFov', 'minTilt', 'maxTilt', 'minTurn', 'maxTurn' }) do
            local v = tonumber(data.limits[field])
            if limitFields[field] and v and v == v and math.abs(v) <= 1000 then Camera.setLimit(c, field, v) end
        end
        Camera.clampView(c)
        touch(c)
        done = done + 1
    end
    store('cameras', cameras)
    return { message = say('Limits set on %s', Camera.count(done, 'camera')) }
end

-- brings back the list as it was before the last bulk action, if nothing changed it since
function actions.undo()
    local top = undoStack[#undoStack]
    if not top then return { error = say('Nothing to undo') } end
    if top.rev ~= rev then return { error = say('The cameras changed since: this can no longer be undone') } end
    local before = json.decode(top.before)
    if type(before) ~= 'table' then return { error = say('Nothing to undo') } end
    undoStack[#undoStack] = nil
    local now = {}
    for _, c in ipairs(cameras) do now[c.uid] = c.rev or 0 end
    for i = #cameras, 1, -1 do cameras[i] = nil end
    for i, c in ipairs(before) do
        cameras[i] = c
        if now[c.uid] and now[c.uid] ~= (c.rev or 0) then -- bringing an old state back is a change too
            c.rev = now[c.uid]
            touch(c)
        end
    end
    store('cameras', cameras)
    rev = top.from -- the list is what it was, so the step before this one can be undone too
    return { message = say('Undone: %s', top.name) }
end

-- all cameras, or the ticked ones
local function toExport(data)
    if type(data.uids) ~= 'table' then return cameras end
    local want, picked = {}, {}
    for _, uid in ipairs(data.uids) do want[uid] = true end
    for _, c in ipairs(cameras) do
        if want[c.uid] then picked[#picked + 1] = c end
    end
    return picked
end

-- one file per type, next to the main export: export.lua gives export-banks.lua, export-no-type.lua...
-- Numbers are worked out over the whole list, so they are the same as in a single export
function actions.exportByType(data)
    if type(data) ~= 'table' then return end
    local picked = toExport(data)
    if #picked == 0 then return { error = say('Nothing to export') } end
    local order, files, byFile = {}, {}, {}
    local listed = {}
    for _, t in ipairs(Config.Types or {}) do
        if not listed[t] then listed[t], order[#order + 1] = true, t end
    end
    order[#order + 1] = false
    for _, t in ipairs(order) do
        for _, c in ipairs(picked) do
            if (c.type or false) == t then
                local slug = t and t:lower():gsub('[^%w]+', '-'):gsub('^%-+', ''):gsub('%-+$', '') or 'no-type'
                if slug == '' then slug = 'type' end
                local file = Config.ExportFile:gsub('(%.[^.]*)$', '-' .. slug .. '%1')
                if file == Config.ExportFile then file = file .. '-' .. slug end
                if not byFile[file] then byFile[file] = {}; files[#files + 1] = file end
                table.insert(byFile[file], c)
            end
        end
    end
    local text, startAt = {}, startId(data.startId)
    for _, file in ipairs(files) do
        local part = Camera.export(byFile[file], startAt, ticks(), cameras)
        if not SaveResourceFile(GetCurrentResourceName(), file, part, -1) then
            return { error = say('Could not write %s', file) }
        end
        text[#text + 1] = '-- ' .. file .. '\n' .. part
    end
    return { export = table.concat(text, '\n'), message = say('%s exported to %d files: %s', Camera.count(#picked, 'camera'), #files, table.concat(files, ', ')) .. startNote(data.startId) }
end

function actions.export(data)
    if type(data) ~= 'table' then return end
    local picked = toExport(data)
    if #picked == 0 then return { error = say('Nothing to export') } end
    local text = Camera.export(picked, startId(data.startId), ticks(), cameras)
    SaveResourceFile(GetCurrentResourceName(), Config.ExportFile, text, -1)
    return { export = text, message = say('%s exported to %s', Camera.count(#picked, 'camera'), Config.ExportFile) .. startNote(data.startId) }
end

if Config.BypassPermission then print('^3[Quack-CCTVEditor] permission check OFF: every player can use the editor^7') end

-- Config.RateLimit, per player. Returns whether to go on, and whether to tell the player it did not:
-- that is said once a second at most, so a flood is not answered request by request
local buckets = {}
local function allow(src)
    local limit = Config.RateLimit
    if not limit then return true end
    local burst, per = limit.burst or 60, limit.perSecond or 5
    local now = GetGameTimer()
    local b = buckets[src] or { left = burst, at = now }
    buckets[src] = b
    b.left, b.at = math.min(burst, b.left + (now - b.at) * per / 1000), now
    if b.left >= 1 then
        b.left = b.left - 1
        return true
    end
    local tell = not b.told or now - b.told >= 1000
    if tell then b.told = now end
    return false, tell
end

-- what can be undone, and what it is called
local undoable = {
    setJobs = 'Jobs', setGroup = 'Group', setType = 'Type', rename = 'Names', renumberNames = 'Names', numberGroups = 'Numbering',
    import = 'Import', link = 'Match props', setLimits = 'Limits', addMany = 'Create cameras', deleteCamera = 'Delete', deleteCameras = 'Delete', swapNumbers = 'Order', fixNumber = 'New number',
}

local function permitted(src)
    return Config.BypassPermission or IsPlayerAceAllowed(src, Config.Ace) or Framework.allowed(src, Config.Access)
end

-- a photo made by a client: the menu cut it to size, here it is checked and written. The file name comes from our own
-- record of the camera, never from the client.
local MAX_PHOTO = 2000000 -- characters of base64: a 720p webp is about 100000, a png several times that
RegisterNetEvent('quackcctv:photo', function(uid, data)
    local src = source
    if GetResourceState('screenshot-basic') ~= 'started' then return end -- no screenshot resource, no photos
    if not allow(src) or not permitted(src) then return end
    local function done(ok, path) TriggerClientEvent('quackcctv:photoAck', src, uid, ok, path) end
    local p, i = Config.Photos, indexOf(cameras, 'uid', uid)
    local format = Camera.photoFormats[p.format]
    local prefix = 'data:' .. format.mime .. ';base64,'
    if not i or type(data) ~= 'string' or #data > MAX_PHOTO or data:sub(1, #prefix) ~= prefix then return done(false) end
    local bytes, name = Camera.unbase64(data:sub(#prefix + 1)), Camera.photoName(p.name, cameras[i], p)
    if not bytes or #bytes == 0 or not name then return done(false) end
    local path = p.folder .. '/' .. name .. '.' .. format.ext
    local resource = p.resource ~= '' and p.resource or GetCurrentResourceName()
    if GetResourceState(resource) == 'missing' then
        print(('[Quack-CCTVEditor] photos: there is no resource called "%s". Config.Photos.resource must be the exact name it is started with'):format(resource))
        return done(false)
    end
    if not SaveResourceFile(resource, path, bytes, #bytes) then
        print(('[Quack-CCTVEditor] could not write %s/%s: the folder %s must exist inside that resource'):format(resource, path, p.folder))
        return done(false)
    end
    done(true, path)
end)

RegisterNetEvent('quackcctv:req', function(action, data, intent)
    local src = source
    local go, tell = allow(src) -- before anything else: a flood costs next to nothing
    if not go then
        if tell then TriggerClientEvent('quackcctv:slow', src) end
        return
    end
    if not permitted(src) then
        TriggerClientEvent('quackcctv:denied', src)
        return
    end
    local handler = actions[action]
    if not handler then return end
    local label = undoSteps() > 0 and undoable[action]
    pending = label and { name = say(label), before = json.encode(cameras), from = rev } or nil
    actor = src
    local result = handler(data) or {}
    pending = nil
    local top = undoStack[#undoStack]
    result.undo = top and top.rev == rev and top.name or false
    result.update = Updates and Updates.latest or nil
    result.cameras, result.presets, result.intent = cameras, presets, intent
    result.format = Camera.choices(ticks())
    TriggerClientEvent('quackcctv:state', src, result)
end)

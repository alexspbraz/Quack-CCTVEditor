-- Jobs and groups from the framework. Server only; uses Framework.name() from shared/framework.lua.

-- every job the player holds (name -> grade), and the ESX group
local function character(src, name)
    local jobs, group = {}, nil
    local function add(job, grade)
        if job then jobs[job] = math.max(jobs[job] or 0, tonumber(grade) or 0) end
    end
    if name == 'esx' then
        local p = exports['es_extended']:getSharedObject().GetPlayerFromId(src)
        if p then
            if p.job then add(p.job.name, p.job.grade) end
            group = p.getGroup()
        end
    elseif name == 'qb' or name == 'qbox' then
        local p
        if name == 'qbox' then p = exports.qbx_core:GetPlayer(src)
        else p = exports['qb-core']:GetCoreObject().Functions.GetPlayer(src) end
        local data = p and p.PlayerData
        if data then
            if data.job then add(data.job.name, data.job.grade and data.job.grade.level) end
            if name == 'qbox' then
                for job, grade in pairs(data.jobs or {}) do add(job, grade) end -- all jobs held, not only the active one
            end
        end
    end
    return jobs, group
end

local function warn(what, why)
    print(('^3[%s] %s: %s^7'):format(GetCurrentResourceName(), what, tostring(why)))
end

-- server: access = { jobs = { police = 2 } or { 'police' }, groups = { 'admin' } }. An error means "no".
-- ESX groups are the player's group; elsewhere a group is an ace permission of that name.
function Framework.allowed(src, access)
    if not access then return false end
    local wanted, groups = access.jobs or {}, access.groups or {}
    if not next(wanted) and not next(groups) then return false end
    local name = Framework.name()
    local ok, jobs, group = pcall(character, src, name)
    if not ok then
        warn('could not read the ' .. name .. ' player', jobs)
        jobs, group = {}, nil
    end
    for _, g in ipairs(groups) do
        if (name == 'esx' and group == g) or (name ~= 'esx' and IsPlayerAceAllowed(src, g)) then return true end
    end
    if Config.GetJobs then -- jobs from a multi-job script
        local fine, more = pcall(function()
            for job, grade in pairs(Config.GetJobs(src) or {}) do
                jobs[job] = math.max(jobs[job] or 0, tonumber(grade) or 0)
            end
        end)
        if not fine then warn('Config.GetJobs failed', more) end
    end
    for key, value in pairs(wanted) do
        local job, least = key, value
        if type(key) == 'number' then job, least = value, 0 end -- list form: any grade
        if least and jobs[job] and jobs[job] >= least then return true end
    end
    return false
end

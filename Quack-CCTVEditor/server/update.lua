-- Looks on GitHub at start and then once a day (Config.UpdateCheck), and only from the server. Only one request goes out: a
-- GET of the repository's latest release at api.github.com, with a generic user agent. Nothing about the
-- server or the players is sent. Menus learn the result from the server's replies.
Updates = { latest = nil }

local function settings()
    local s = type(Config.UpdateCheck) == 'table' and Config.UpdateCheck or {}
    local repo = type(s.repo) == 'string' and s.repo:match('^[%w%-_%.]+/[%w%-_%.]+$') or nil
    return s.enabled ~= false and repo
end

-- status and body of the GitHub answer. A newer release is kept in Updates.latest, anything else clears it
function Updates.apply(status, body)
    local repo = settings()
    if status ~= 200 or type(body) ~= 'string' then return end
    local ok, data = pcall(json.decode, body)
    if not ok or type(data) ~= 'table' or type(data.tag_name) ~= 'string' then return end
    local current = GetResourceMetadata(GetCurrentResourceName(), 'version', 0) or '0'
    if not Camera.newer(data.tag_name, current) then
        Updates.latest = nil
        return
    end
    local url = type(data.html_url) == 'string' and data.html_url:match('^https://github%.com/') and data.html_url
        or ('https://github.com/' .. tostring(repo) .. '/releases/latest')
    local version = data.tag_name:gsub('^v', '')
    local first = not Updates.latest or Updates.latest.version ~= version
    Updates.latest = { version = version, current = current, url = url }
    if first then
        TriggerClientEvent('quackcctv:update', -1, Updates.latest) -- menus open right now show the bar at once
        print('^3[Quack-CCTVEditor] ' .. Camera.say('Version %s is available (you have %s): %s', version, current, url) .. '^7')
    end
end

if type(CreateThread) == 'function' then
    CreateThread(function()
        Wait(15000) -- the server has other things to do at start
        while true do
            local repo = settings()
            if not repo then return end
            PerformHttpRequest('https://api.github.com/repos/' .. repo .. '/releases/latest', function(status, body)
                Updates.apply(status, body)
            end, 'GET', '', { ['User-Agent'] = 'Quack-CCTVEditor-update-check', Accept = 'application/vnd.github+json' })
            Wait(24 * 3600000) -- once a day, for servers that stay up for weeks
        end
    end)
end

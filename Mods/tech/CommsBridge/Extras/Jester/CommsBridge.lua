-- CommsBridge.lua - for Jester in Heatblur's F-4E (optional): tells CommsBridge what the crew chief is asked for, as it is asked
-- Goes in Saved Games\DCS_F4E\jester\mods\init. Without it (or where a mission doesn't allow Jester mods) CommsBridge's crew
-- moves when the power or air is connected, some 10 seconds later.
--
-- It only listens. Every request - on the wheel, by key, by VAICOM - comes past Jester's Lua as an event ('power_connect'); each is
-- added as a line to Saved Games\DCS_F4E\jester\mods\CommsBridge.txt, which CommsBridge reads. Nothing is held or changed: once
-- asked, the crew chief can't be stopped (tested 24 Dec 2026). The file is started afresh each time the F-4E is entered.
if not mod_init then mod_init = {} end

local REQUESTS = {
    power_connect = 'power on', power_disconnect = 'power off',
    air_connect_left = 'air on', air_connect_right = 'air on', air_disconnect = 'air off',
}

-- the mods folder: from this file's own path, or from where Jester looks for its Lua files
local function findFile()
    local places = {}
    pcall(function() places[1] = debug.getinfo(1, 'S').source:gsub('^@', '') end)
    places[#places + 1] = tostring(package and package.path or '')
    for _, p in ipairs(places) do
        for one in p:gmatch('[^;]+') do
            local dir = one:match('^(.-[Jj]ester[\\/][Mm]ods)[\\/]')
            if dir and (dir:match('^%a:') or dir:match('^/')) then
                local name = dir .. '\\CommsBridge.txt'
                local f = io.open(name, 'w')
                if f then f:write('CommsBridge: requests to the crew chief\n'); f:close(); return name end
            end
        end
    end
end

mod_init[#mod_init + 1] = function()
    pcall(function()
        require 'base.Interactions'
        local file = findFile()
        if not file then
            if Log then Log('[CommsBridge] nowhere to write CommsBridge.txt') end
            return
        end
        local dispatch = Dispatch
        Dispatch = function(event, ...)
            local what = REQUESTS[tostring(event)]
            if what then
                pcall(function() local f = io.open(file, 'a'); if f then f:write(what, '\n'); f:close() end end)
            end
            return dispatch(event, ...)
        end
    end)
end

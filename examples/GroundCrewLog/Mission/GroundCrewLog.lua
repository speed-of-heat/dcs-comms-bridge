-- GroundCrewLog.lua - an example: says on the screen when ground power or air goes on or off, and for how long it was on
local settings = CommsBridge.config.GroundCrewLog or {}
CommsBridge.onConfig('GroundCrewLog', function(new) settings = new end)        -- (changed in flight: 'Apply changes to the settings files while in game')

local since = {}
local function say(text)
    trigger.action.outText(text, settings.seconds or 5)
    env.info('GroundCrewLog: ' .. text)
end
local function on(what) return function() since[what] = timer.getTime(); say(what .. ' on') end end
local function off(what)
    return function()
        if not since[what] then return end
        say(string.format('%s off, after %d s', what, timer.getTime() - since[what]))
        since[what] = nil
    end
end

CommsBridge.on('wMsgGroundCrewGroundPowerOn', on('Ground power'))
CommsBridge.on('wMsgGroundCrewGroundPowerOff', off('Ground power'))
CommsBridge.on('wMsgGroundCrewGroundAirOn', on('Ground air'))
CommsBridge.on('wMsgGroundCrewGroundAirOff', off('Ground air'))
env.info('GroundCrewLog: loaded')

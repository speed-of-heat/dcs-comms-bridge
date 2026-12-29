-- CommsBridge.lua - mission API
-- The bridge loads it into the mission by itself, nothing to add. A mission's own script uses it like this (docs/BUILDING.md):
--
--   CommsBridge.on(key, fn)   key = message name ('wMsgGroundCrewGroundAirOn'),
--                              numeric id (4483) or '*' for every message.
--   fn(msg)                    msg = { id, name, sender, receiver, text }; source = 'model' too when it was
--                              read from the jet and not heard (see the end of this file)
--   CommsBridge.config        settings: CommsBridge\Settings\Mission\*.lua, and an add-on's Settings\*.lua, by file name

CommsBridge = CommsBridge or {}
local CS = CommsBridge
CS.config = CS.config or {}
CS.handlers = CS.handlers or {}
CS.configHandlers = CS.configHandlers or {}

function CS.on(key, fn)
    CS.handlers[key] = CS.handlers[key] or {}
    table.insert(CS.handlers[key], fn)
end

function CS.onConfig(name, fn)
    CS.configHandlers[name] = CS.configHandlers[name] or {}
    table.insert(CS.configHandlers[name], fn)
end

-- called by the bridge when a settings file changed (live settings)
function CS.setConfig(name, t)
    CS.config[name] = t
    env.info('CommsBridge: settings changed - ' .. tostring(name))
    for _, fn in ipairs(CS.configHandlers[name] or {}) do
        local ok, err = pcall(fn, t)
        if not ok then env.info('CommsBridge: settings handler error ' .. tostring(err)) end
    end
end

function CS.dispatch(list)
    for _, m in ipairs(list) do
        for _, key in ipairs({ m.id, m.name, '*' }) do
            local hs = CS.handlers[key]
            if hs then
                for _, fn in ipairs(hs) do
                    local ok, err = pcall(fn, m)
                    if not ok then env.info('CommsBridge: handler error ' .. tostring(err)) end
                end
            end
        end
    end
end

-- The cart monitor, for jets that bring a cart of their own, asked for in the cockpit and not over the radio (the F-4E's crew chief,
-- on the Jester wheel): nothing goes through the comms menu, so there is nothing to hear (tested 13, 23 and
-- 24 Dec 2026). But their cart is part of the jet's model and shows what is connected. It is looked at twice a
-- second, and a change is handed on as the message any other jet's ground crew would have sent. Which jets, and
-- what to look at: Settings\Mission\CartMonitor.lua. The request itself isn't seen here: see
-- CommsBridgeAsked (the bridge's checkAsked).
do
    local MSG = {      -- (ids as in Logs\CommsBridge-MessageIds.csv)
        power = { [true]  = { 4477, 'wMsgGroundCrewGroundPowerOn',  'ground power is now on' },
                  [false] = { 4478, 'wMsgGroundCrewGroundPowerOff', 'ground power is now off' } },
        air   = { [true]  = { 4483, 'wMsgGroundCrewGroundAirOn',    'ground air supply is now connected' },
                  [false] = { 4484, 'wMsgGroundCrewGroundAirOff',   'ground air supply is now disconnected' } },
    }
    local born                     -- hosting: the unit a player was last born in (world.getPlayer() is single player's)
    local was = { power = false, air = false }
    local function jet()
        local ok, u = pcall(world.getPlayer)
        if not (ok and u) then u = born and Unit.getByName(born) end
        return u and u:isExist() and u or nil
    end
    local function look()
        local all = CS.config.CartMonitor
        local u = type(all) == 'table' and jet()
        local own = u and all[u:getTypeName()]
        if type(own) ~= 'table' then was = { power = false, air = false }; return end
        if was.unit ~= u:getName() then was = { unit = u:getName(), power = false, air = false } end    -- another jet: nothing on yet
        local v, now = u:getDrawArgumentValue(own.arg), nil
        for _, st in ipairs(own.shows) do
            if math.abs(v - st.value) <= (own.near or 0.03) then now = st end
        end
        if not now then
            if was.odd ~= v then
                was.odd = v
                env.info(string.format("CommsBridge: %s's own cart shows %.2f, which isn't in CartMonitor.lua", u:getTypeName(), v))
            end
            return
        end
        local cart = now.cart ~= false
        if cart ~= was.cart then
            if was.cart ~= nil or cart then                         -- (when does it go? The truck that would fetch it needs to know)
                local vel = u:getVelocity()
                env.info(string.format("CommsBridge: %s's own cart %s (the jet at %.1f km/h)", u:getTypeName(), cart and 'is there' or 'has gone',
                    math.sqrt(vel.x * vel.x + vel.z * vel.z) * 3.6))
            end
            was.cart = cart
        end
        local list = {}
        for _, kind in ipairs({ 'power', 'air' }) do
            local on = now[kind] == true
            if on ~= was[kind] then
                was[kind] = on
                local m = MSG[kind][on]
                list[#list + 1] = { id = m[1], name = m[2], receiver = tonumber(u.id_), text = 'Ground Crew: ' .. m[3], source = 'model', unit = was.unit }
                env.info(string.format("CommsBridge: %s (read from %s's own cart)", m[3], u:getTypeName()))
            end
        end
        if #list > 0 then CS.dispatch(list) end
    end
    world.addEventHandler({ onEvent = function(_, e)
        if e.id ~= world.event.S_EVENT_BIRTH then return end
        pcall(function() if e.initiator:getPlayerName() ~= nil then born = e.initiator:getName() end end)
    end })
    timer.scheduleFunction(function()
        local ok, err = pcall(look)
        if not ok and was.err ~= tostring(err) then
            was.err = tostring(err)
            env.info("CommsBridge: looking at the jet's own cart failed: " .. was.err)
        end
        return timer.getTime() + 0.5
    end, nil, timer.getTime() + 1)
end

env.info('CommsBridge: mission API loaded')

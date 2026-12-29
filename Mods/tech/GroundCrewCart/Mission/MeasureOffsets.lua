-- MeasureOffsets.lua - helper for positioning scripted objects around the player's jet
-- Add to a mission with a MISSION START trigger: DO SCRIPT FILE (does not need the bridge).
-- Hand-place statics around your jet in the Mission Editor, run the mission, and every
-- static within RADIUS metres is logged to dcs.log with its offset in the jet's frame:
--   MeasureOffsets: <type> '<name>' fwd=… right=… heading=…
-- (fwd/right in metres, heading in degrees relative to the jet's nose - the same values
-- the settings files use). Remove this script from the mission when you're done.
--
-- The Mission Editor doesn't show a player jet on a parking spot at its in-game
-- heading, so you can place a stand-in instead: a static of the same aircraft type,
-- at the spot and in-game heading, named 'MeasureRef'. Offsets are then measured
-- from it (and it is left out of the list).
-- Give the stand-in the player's coalition: a static aircraft of another coalition on the
-- airfield stops the AI ground crew responding (stock DCS behaviour).

local RADIUS = 40
local REF_NAME = 'MeasureRef'

local function measure()
    local u = StaticObject.getByName(REF_NAME)
    local what = 'stand-in ' .. REF_NAME
    if not u then u = world.getPlayer(); what = 'player jet' end
    if not u then env.info('MeasureOffsets: no player unit yet'); return false end
    local p, o = u:getPoint(), u:getPosition()
    local h = math.atan2(o.x.z, o.x.x)
    env.info(string.format('MeasureOffsets: reference = %s (%s) at x=%.2f y=%.2f hdg=%.1f',
        what, u:getTypeName(), p.x, p.z, math.deg(h) % 360))
    local n = 0
    for _, side in ipairs({ coalition.side.NEUTRAL, coalition.side.RED, coalition.side.BLUE }) do
        for _, s in ipairs(coalition.getStaticObjects(side) or {}) do
            local ok, sp = pcall(function() return s:getPoint() end)
            if ok and sp and s:getName() ~= REF_NAME then
                local dx, dz = sp.x - p.x, sp.z - p.z
                if dx * dx + dz * dz <= RADIUS * RADIUS then
                    local so = s:getPosition()
                    local rel = (math.deg(math.atan2(so.x.z, so.x.x) - h)) % 360
                    env.info(string.format("MeasureOffsets: %s '%s' fwd=%.2f right=%.2f heading=%.1f",
                        s:getTypeName(), s:getName(),
                        dx * o.x.x + dz * o.x.z, dx * o.z.x + dz * o.z.z, rel))
                    n = n + 1
                end
            end
        end
    end
    env.info(string.format('MeasureOffsets: %d statics within %d m', n, RADIUS))
    return true
end

-- Run once the player's jet exists
local done = false
local function try()
    if not done and measure() then done = true end
end
world.addEventHandler({
    onEvent = function(_, e)
        if e.id ~= world.event.S_EVENT_BIRTH then return end
        local ok, isPlayer = pcall(function() return e.initiator:getPlayerName() ~= nil end)
        if ok and isPlayer then timer.scheduleFunction(function() try() end, nil, timer.getTime() + 2) end
    end,
})
timer.scheduleFunction(function() try() end, nil, timer.getTime() + 2)

-- Height probe: ground units whose names start 'Probe' have their height above the ground
-- logged every second for two minutes - does a vehicle under a shade or in a shelter stand on
-- the ground or on the roof? If one is named 'Probe placed-1', a copy is spawned by script
-- 4.5 m behind it ('Probe scripted-1'), the way CommsBridge spawns its trucks.
--   MeasureOffsets: probe 'Probe placed-1' 0.0 m up; 'Probe driving-1' ...
local function probe()
    local names = {}
    for _, side in ipairs({ coalition.side.NEUTRAL, coalition.side.RED, coalition.side.BLUE }) do
        for _, g in ipairs(coalition.getGroups(side, Group.Category.GROUND) or {}) do
            for _, u in ipairs(g:getUnits() or {}) do
                if u:getName():find('^Probe') then names[#names + 1] = u:getName() end
            end
        end
    end
    if #names == 0 then return end
    local pl = Unit.getByName('Probe placed-1')
    if pl then
        local p, o = pl:getPoint(), pl:getPosition()
        local x, z = p.x - 4.5 * o.x.x, p.z - 4.5 * o.x.z
        local ok, err = pcall(coalition.addGroup, pl:getCountry(), Group.Category.GROUND, {
            name = 'Probe scripted', task = 'Ground Nothing',
            route = { points = { { x = x, y = z, type = 'Turning Point', action = 'Off Road', speed = 0 } } },
            units = { { name = 'Probe scripted-1', type = pl:getTypeName(), x = x, y = z,
                        heading = math.atan2(o.x.z, o.x.x), skill = 'Average' } } })
        env.info('MeasureOffsets: probe - scripted spawn ' .. (ok and 'done' or ('failed: ' .. tostring(err))))
        names[#names + 1] = 'Probe scripted-1'
    end
    local t0 = timer.getTime()
    timer.scheduleFunction(function()
        local parts = {}
        for _, n in ipairs(names) do
            local u = Unit.getByName(n)
            local s = 'gone'
            if u then
                local p = u:getPoint()
                s = string.format('%.1f m up', p.y - land.getHeight({ x = p.x, y = p.z }))
            end
            parts[#parts + 1] = "'" .. n .. "' " .. s
        end
        env.info('MeasureOffsets: probe ' .. table.concat(parts, '; '))
        if timer.getTime() - t0 < 120 then return timer.getTime() + 1 end
    end, nil, timer.getTime() + 1)
end
timer.scheduleFunction(function()
    local ok, err = pcall(probe)
    if not ok then env.info('MeasureOffsets: probe failed: ' .. tostring(err)) end
end, nil, timer.getTime() + 3)

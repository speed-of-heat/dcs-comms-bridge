-- MeasureParking.lua - helper: log the parking spots around the player's jet
-- Add to a mission with a MISSION START trigger: DO SCRIPT FILE (does not need the bridge).
-- Once the player's jet exists, every parking spot of the nearest airbase within RADIUS
-- metres is logged to dcs.log in the jet's frame (the same fwd/right the settings use):
--   MeasureParking: spot <n> type=<t> fwd=… right=… dist=… [occupied] [player spot]
-- Use it to see how close the cart sits to neighbouring spots. Re-run any time from
-- F10 > Measure parking. Also logs a survey of every airfield's spot types (F10 > Survey
-- airfields). Remove this script from the mission when you're done.
-- Term_Type (DCS): 16 runway, 40 helicopter only, 68 hardened shelter,
--                  72 aircraft only (open), 104 aircraft and helicopters.

local RADIUS = 80

local function nearestAirbase(p)
    local best, bd
    for _, ab in ipairs(world.getAirbases() or {}) do
        local ok, ap = pcall(function() return ab:getPoint() end)
        if ok and ap then
            local d = (ap.x - p.x) ^ 2 + (ap.z - p.z) ^ 2
            if not bd or d < bd then best, bd = ab, d end
        end
    end
    return best
end

local function measure()
    local u = world.getPlayer()
    if not u then env.info('MeasureParking: no player unit yet'); return false end
    local p, o = u:getPoint(), u:getPosition()
    local ab = nearestAirbase(p)
    if not ab then env.info('MeasureParking: no airbase found'); return true end
    local spots = ab:getParking() or {}
    env.info(string.format('MeasureParking: %s (%s) hdg=%.1f at %s, %d spots in total',
        u:getTypeName(), u:getName(), math.deg(math.atan2(o.x.z, o.x.x)) % 360,
        ab:getName(), #spots))

    local rows, own, ownD = {}, nil, nil
    for _, s in ipairs(spots) do
        local v = s.vTerminalPos
        local dx, dz = v.x - p.x, v.z - p.z
        local d = math.sqrt(dx * dx + dz * dz)
        if d <= RADIUS then
            rows[#rows + 1] = { s = s, d = d,
                fwd = dx * o.x.x + dz * o.x.z, right = dx * o.z.x + dz * o.z.z }
            if not ownD or d < ownD then own, ownD = s, d end
        end
    end
    table.sort(rows, function(a, b) return a.d < b.d end)
    for _, r in ipairs(rows) do
        env.info(string.format('MeasureParking: spot %s type=%s fwd=%.2f right=%.2f dist=%.2f%s%s',
            tostring(r.s.Term_Index), tostring(r.s.Term_Type), r.fwd, r.right, r.d,
            r.s.TO_AC and ' [occupied]' or '', r.s == own and ' [player spot]' or ''))
    end
    env.info(string.format('MeasureParking: %d spots within %d m', #rows, RADIUS))
    return true
end

-- Run once the player's jet exists, and on demand from the F10 menu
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
missionCommands.addCommand('Measure parking', nil, function() measure() end)

-- Survey: every airfield on the map with its parking spots counted by type, e.g.
--   MeasureParking: survey Nellis: 251 spots (72=251)
-- and a summary of airfields with hardened shelters (type 68). Runs once at start.
-- Scenery whose outline contains a point (DCS finds scenery by its bounds)
local function structuresAt(x, z)
    local names = {}
    pcall(function()
        local p = { x = x, y = land.getHeight({ x = x, y = z }) + 2, z = z }
        world.searchObjects(Object.Category.SCENERY,
            { id = world.VolumeType.SPHERE, params = { point = p, radius = 1 } },
            function(obj)
                local ok, t = pcall(function() return obj:getTypeName() end)
                if ok and t then names[#names + 1] = tostring(t) end
                return true
            end)
    end)
    return names
end

local function survey()
    local withShelters = {}
    local mapTypes, mapKeys = {}, {}     -- structure type -> { n, example }
    for _, ab in ipairs(world.getAirbases() or {}) do
        local ok, spots = pcall(function() return ab:getParking() end)
        if ok and spots and #spots > 0 then
            local counts, keys = {}, {}
            for _, sp in ipairs(spots) do
                local t = tostring(sp.Term_Type)
                if not counts[t] then counts[t] = 0; keys[#keys + 1] = t end
                counts[t] = counts[t] + 1
            end
            table.sort(keys, function(x, y) return (tonumber(x) or 0) < (tonumber(y) or 0) end)
            local parts = {}
            for _, k in ipairs(keys) do parts[#parts + 1] = k .. '=' .. counts[k] end
            env.info(string.format('MeasureParking: survey %s: %d spots (%s)', ab:getName(), #spots, table.concat(parts, ' ')))
            -- structures covering each aircraft spot
            local st, stKeys = {}, {}
            for _, sp in ipairs(spots) do
                if sp.Term_Type ~= 16 and sp.Term_Type ~= 40 then
                    local v = sp.vTerminalPos
                    for _, t in ipairs(structuresAt(v.x, v.z)) do
                        if not st[t] then st[t] = 0; stKeys[#stKeys + 1] = t end
                        st[t] = st[t] + 1
                        if not mapTypes[t] then
                            mapTypes[t] = { n = 0, example = string.format('%s spot %s (airdromeId=%s x=%.2f y=%.2f)',
                                ab:getName(), tostring(sp.Term_Index), tostring(ab:getID()), v.x, v.z) }
                            mapKeys[#mapKeys + 1] = t
                        end
                        mapTypes[t].n = mapTypes[t].n + 1
                    end
                end
            end
            if #stKeys > 0 then
                table.sort(stKeys)
                local sp2 = {}
                for _, k in ipairs(stKeys) do sp2[#sp2 + 1] = k .. '=' .. st[k] end
                env.info(string.format('MeasureParking: survey %s: structures at spots: %s', ab:getName(), table.concat(sp2, ', ')))
            end
            if counts['68'] then withShelters[#withShelters + 1] = ab:getName() .. ' (' .. counts['68'] .. ')' end
        end
    end
    table.sort(mapKeys)
    for _, k in ipairs(mapKeys) do
        env.info(string.format('MeasureParking: survey - structure %s: %d spots, e.g. %s', k, mapTypes[k].n, mapTypes[k].example))
    end
    env.info('MeasureParking: survey - airfields with hardened shelters (type 68): ' ..
        (#withShelters > 0 and table.concat(withShelters, ', ') or 'none'))
end
missionCommands.addCommand('Survey airfields', nil, function() survey() end)
timer.scheduleFunction(function() survey() end, nil, timer.getTime() + 3)

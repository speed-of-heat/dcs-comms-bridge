-- MeasureTurning.lua - how DCS really drives the ground vehicles CommsBridge uses
-- Add to a mission with a MISSION START trigger: DO SCRIPT FILE (does not need the bridge).
--
-- Put a trigger zone named 'MeasureTurning' on open, flat ground (a dry lake bed on Nevada is
-- ideal). Each vehicle type gets its own lane, LANE metres apart, side by side across the zone,
-- all facing north, so allow about 6 x 70 m = 420 m east-west and 80 m north-south of clear
-- ground around the zone's centre. The size of the zone itself doesn't matter.
--
-- For each speed it runs four tests on every type at once, one after another:
--   circle    - from a run-up, told to orbit a 2 m circle: it can't, so it circles at its
--               tightest - its minimum turning radius at that speed
--   corner90  - a straight run, then a 90 deg corner to the right: how wide it swings out and how
--               much it cuts in at our kind of waypoint corner
--   corner135 - the same with a 135 deg corner
--   rest90    - from standing, the first waypoint 8 m off to its right, square to the way it faces
--               (the vehicle leaving from beside the cart): how far it runs on before it turns
-- Every run is logged to dcs.log, one line each:
--   MeasureTurning: <type> <test> <speed> km/h: <result> | track: f,r/heading > ...
-- f and r are metres north and east of that lane's origin, heading in degrees (0 = north).
-- Rounds 2 and 3 take about 3 minutes (ROUND below picks the set). Remove the script from the mission when you're done.

local ROUND  = 3           -- which set of tests (1, 2, 3: below)
local ZONE   = 'MeasureTurning'
local TYPES  = { 'Hummer', 'FORD150', 'Land_Rover_109_S3', 'Land_Rover_101_FC', 'M92_M151A2', 'Ural-4320 APA-5D' }
local SPEEDS = ROUND == 3 and { 7 } or { 20, 7 }   -- km/h: CommsBridge's driveSpeed and driveSlowSpeed
local LANE   = 70          -- metres between the lanes
local DT     = 0.2         -- seconds between samples
local GAP    = 3           -- seconds between runs

-- Round 1 (20 Dec) measured circle, corner90, corner135 and rest90. circle didn't work (DCS stops at
-- an orbit that tight) and rest90 showed that DCS turns a freshly spawned vehicle to face its first
-- waypoint at once - so round 2 measures the real case: a vehicle that has driven up and stopped,
-- then is given a new route off to its side or back past where it came from.
local TESTS = ({
    { -- round 1
        { name = 'circle', time = 30, start = { -30, 0 }, pts = (function()
            local p = { { -5, 0 } }
            for k = 0, 23 do
                local a = math.pi - k * math.pi / 6
                p[#p + 1] = { 5 + 2 * math.cos(a), 2 * math.sin(a) }
            end
            return p
        end)() },
        { name = 'corner90',  time = 20, start = { -30, 0 }, pts = { { 0, 0 }, { 0, 30 } } },
        { name = 'corner135', time = 20, start = { -30, 0 }, pts = { { 0, 0 }, { -21.2, 21.2 } } },
        { name = 'rest90',    time = 15, start = { 0, 0 },   pts = { { 0, 8 }, { 0, 30 } } },
    },
    { -- round 2: drives north 20 m and stops at (0,0) (its last waypoint 6 m on, as CommsBridge
      -- does), then at 'at' s it is given the new route from where it stands
        { name = 'parked90',  time = 30, start = { -20, 0 }, pts = { { 0, 0 }, { 6, 0 } }, at = 12,
          then_ = { { 0, 8 }, { 0, 30 } } },
        { name = 'parked135', time = 30, start = { -20, 0 }, pts = { { 0, 0 }, { 6, 0 } }, at = 12,
          then_ = { { -6, 6 }, { -25, 25 } } },
        { name = 'parked180', time = 35, start = { -20, 0 }, pts = { { 0, 0 }, { 6, 0 } }, at = 12,
          then_ = { { -8, 4 }, { -30, 4 } } },
    },
    { -- round 3: as round 2, then a U-turn to the right on a 10 m radius (centre 10 m to its right
      -- of where it was told to stop) with waypoints about 5, 10 and 15 m apart, then 20 m back
      -- south: which spacing does DCS steer round? (Sinai 06 auto-test: 5 m spacing, no turn)
        { name = 'arc5',  time = 40, start = { -20, 0 }, pts = { { 0, 0 }, { 6, 0 } }, at = 12, arc = true,
          then_ = { { 11.0, 1.3 }, { 14.7, 5.0 }, { 16.0, 10.0 }, { 14.7, 15.0 }, { 11.0, 18.7 }, { 6.0, 20.0 }, { -14.0, 20.0 } } },
        { name = 'arc10', time = 40, start = { -20, 0 }, pts = { { 0, 0 }, { 6, 0 } }, at = 12, arc = true,
          then_ = { { 14.7, 5.0 }, { 14.7, 15.0 }, { 6.0, 20.0 }, { -14.0, 20.0 } } },
        { name = 'arc15', time = 40, start = { -20, 0 }, pts = { { 0, 0 }, { 6, 0 } }, at = 12, arc = true,
          then_ = { { 16.0, 10.0 }, { 6.0, 20.0 }, { -14.0, 20.0 } } },
    },
})[ROUND]

local zone = trigger.misc.getZone(ZONE)
if not zone then
    env.info('MeasureTurning: no trigger zone named ' .. ZONE .. ' - nothing measured')
    return
end
local C = { x = zone.point.x, z = zone.point.z }
local CTRY = (country.id.CJTF_BLUE or country.id.USA)

local function angDiff(a, b)
    local d = (a - b) % (2 * math.pi)
    if d > math.pi then d = d - 2 * math.pi end
    return d
end

local function origin(i) return C.x, C.z + (i - (#TYPES + 1) / 2) * LANE end

-- what one run's track says
local function analyse(test, tr)
    local n = #tr
    if n < 5 then return 'no track' end
    local moved = math.sqrt((tr[n].f - tr[1].f) ^ 2 + (tr[n].r - tr[1].r) ^ 2)
    if moved < 1 then return 'did not move' end
    if test.arc then
        -- the U-turn: how far round it got, how far outside/inside the 10 m circle round (6,10)
        local k0
        for k, s in ipairs(tr) do if s.t >= test.at then k0 = k; break end end
        if not k0 then return 'no track after the new route' end
        local turned, out, inn, prevH = 0, 0, 0, tr[k0].h
        for k = k0, n do
            local s = tr[k]
            turned = turned + angDiff(s.h, prevH); prevH = s.h
            local d = math.sqrt((s.f - 6) ^ 2 + (s.r - 10) ^ 2) - 10
            if math.abs(turned) < math.rad(170) then out, inn = math.max(out, d), math.min(inn, d) end
        end
        return string.format('turned %.0f deg in all, %.1f m outside the circle at most, %.1f m inside; ended at %.1f,%.1f facing %.0f',
            math.deg(turned), out, -inn, tr[n].f, tr[n].r, math.deg(tr[n].h) % 360)
    end
    if test.then_ then
        -- from where it stood when given the new route: how far on it ran (the way it faced) before
        -- it had turned 45 deg, its furthest ahead, and how far it swung to its left (away from the turn)
        local k0
        for k, s in ipairs(tr) do if s.t >= test.at then k0 = k; break end end
        if not k0 then return 'no track after the new route' end
        local p0 = tr[k0]
        local cx, cz = math.cos(p0.h), math.sin(p0.h)
        local runOn, maxF, maxL, moved = nil, 0, 0, false
        for k = k0, n do
            local s = tr[k]
            local df, dr = s.f - p0.f, s.r - p0.r
            local fa, ri = df * cx + dr * cz, -df * cz + dr * cx
            if math.abs(fa) + math.abs(ri) > 0.3 then moved = true end
            maxF, maxL = math.max(maxF, fa), math.max(maxL, -ri)
            if not runOn and moved and math.abs(angDiff(s.h, p0.h)) >= math.pi / 4 then runOn = fa end
        end
        if not moved then return string.format('stopped at %.1f,%.1f facing %.0f and never moved off', p0.f, p0.r, math.deg(p0.h) % 360) end
        return string.format('stood at %.1f,%.1f facing %.0f: ran on %.1f m before it had turned 45 deg, %.1f m furthest ahead, swung %.1f m to its left',
            p0.f, p0.r, math.deg(p0.h) % 360, runOn or maxF, maxF, maxL)
    elseif test.name == 'circle' then
        -- radius = distance / turn over each 1 s, once it is circling (after 8 s)
        local w, rs = math.floor(1 / DT + 0.5), {}
        for i = 1, n - w do
            if tr[i].t >= 8 then
                local ds = 0
                for k = i + 1, i + w do ds = ds + math.sqrt((tr[k].f - tr[k - 1].f) ^ 2 + (tr[k].r - tr[k - 1].r) ^ 2) end
                local dh = math.abs(angDiff(tr[i + w].h, tr[i].h))
                if dh > 0.15 and ds > 0.3 then rs[#rs + 1] = ds / dh end
            end
        end
        if #rs < 3 then return 'not circling' end
        table.sort(rs)
        return string.format('radius median %.1f m, tightest %.1f m (%d samples)', rs[math.ceil(#rs / 2)], rs[math.max(1, math.floor(#rs * 0.1))], #rs)
    elseif test.name == 'rest90' then
        -- how far north it runs before it is heading east of 45 deg, and its furthest north
        local runOn, maxF = nil, -1e9
        for _, s in ipairs(tr) do
            maxF = math.max(maxF, s.f)
            if not runOn and math.abs(angDiff(s.h, 0)) >= math.pi / 4 then runOn = s.f end
        end
        return string.format('ran on %.1f m before it had turned 45 deg, %.1f m furthest ahead', runOn or maxF, maxF)
    else
        -- off the commanded line (run-in, corner at (0,0), leg out), outside (left: the turns are to
        -- the right) and inside: each sample against the nearer of the two legs
        local e = test.pts[#test.pts]
        local legs = { { test.start[1], test.start[2], 0, 0 }, { 0, 0, e[1], e[2] } }
        local wide, cut = 0, 0
        for _, s in ipairs(tr) do
            local best, bside
            for _, L in ipairs(legs) do
                local dx, dz = L[3] - L[1], L[4] - L[2]
                local len2 = dx * dx + dz * dz
                local t = math.max(0, math.min(1, ((s.f - L[1]) * dx + (s.r - L[2]) * dz) / len2))
                local px, pz = L[1] + t * dx, L[2] + t * dz
                local d = math.sqrt((s.f - px) ^ 2 + (s.r - pz) ^ 2)
                if not best or d < best then
                    best = d
                    bside = (s.f - L[1]) * dz - (s.r - L[2]) * dx      -- > 0: left of the leg
                end
            end
            if bside > 0 then wide = math.max(wide, best) else cut = math.max(cut, best) end
        end
        return string.format('swung out %.1f m, cut in %.1f m', wide, cut)
    end
end

local function runOne(ti, si)
    local test, kmh = TESTS[ti], SPEEDS[si]
    local sp = kmh / 3.6
    local live = {}
    for i, typ in ipairs(TYPES) do
        local ox, oz = origin(i)
        local function wp(f, r)
            return { x = ox + f, y = oz + r, type = 'Turning Point', action = 'Off Road', speed = sp, speed_locked = true,
                     ETA = 0, ETA_locked = false, formation_template = '', task = { id = 'ComboTask', params = { tasks = {} } } }
        end
        local route = { wp(test.start[1], test.start[2]) }
        for _, p in ipairs(test.pts) do route[#route + 1] = wp(p[1], p[2]) end
        local name = string.format('MeasureTurning_%d_%d_%d', ti, si, i)
        local ok, err = pcall(coalition.addGroup, CTRY, Group.Category.GROUND, {
            name = name, task = 'Ground Nothing', visible = false, route = { points = route },
            units = { { name = name .. '_1', type = typ, x = ox + test.start[1], y = oz + test.start[2], heading = 0,
                        skill = 'Average', playerCanDrive = false } },
        })
        if ok and Group.getByName(name) then
            live[#live + 1] = { typ = typ, name = name, ox = ox, oz = oz, tr = {} }
        else
            env.info(string.format('MeasureTurning: %s not available (%s)', typ, tostring(err or 'not spawned')))
        end
    end
    local t0, test_sent = timer.getTime(), false
    local function sample()
        local t = timer.getTime() - t0
        for _, v in ipairs(live) do
            pcall(function()
                local u = Group.getByName(v.name):getUnit(1)
                local p, o = u:getPoint(), u:getPosition()
                v.tr[#v.tr + 1] = { t = t, f = p.x - v.ox, r = p.z - v.oz, h = math.atan2(o.x.z, o.x.x) }
            end)
        end
        if test.then_ and not test_sent and t >= test.at then
            test_sent = true
            for _, v in ipairs(live) do
                pcall(function()
                    local g = Group.getByName(v.name)
                    local p = g:getUnit(1):getPoint()
                    local route = { { x = p.x, y = p.z, type = 'Turning Point', action = 'Off Road', speed = sp, speed_locked = true,
                                      ETA = 0, ETA_locked = false, formation_template = '', task = { id = 'ComboTask', params = { tasks = {} } } } }
                    for _, q in ipairs(test.then_) do
                        route[#route + 1] = { x = v.ox + q[1], y = v.oz + q[2], type = 'Turning Point', action = 'Off Road', speed = sp,
                            speed_locked = true, ETA = 0, ETA_locked = false, formation_template = '', task = { id = 'ComboTask', params = { tasks = {} } } }
                    end
                    g:getController():setTask({ id = 'Mission', params = { route = { points = route } } })
                    trigger.action.groupContinueMoving(g)
                end)
            end
        end
        if t < test.time then return timer.getTime() + DT end
        for _, v in ipairs(live) do
            local pts = {}
            for k = 1, #v.tr, 2 do
                local s = v.tr[k]
                pts[#pts + 1] = string.format('%.1f,%.1f/%.0f', s.f, s.r, math.deg(s.h) % 360)
            end
            env.info(string.format('MeasureTurning: %s %s %d km/h: %s | track: %s', v.typ, test.name, kmh,
                analyse(test, v.tr), table.concat(pts, ' > ')))
            pcall(function() Group.getByName(v.name):destroy() end)
        end
        -- next run
        local nti, nsi = ti + 1, si
        if nti > #TESTS then nti, nsi = 1, si + 1 end
        if nsi <= #SPEEDS then
            timer.scheduleFunction(function() runOne(nti, nsi) end, nil, timer.getTime() + GAP)
        else
            env.info('MeasureTurning: done')
            trigger.action.outText('MeasureTurning: done - results in dcs.log', 15)
        end
        return nil
    end
    timer.scheduleFunction(sample, nil, timer.getTime() + DT)
end

env.info(string.format('MeasureTurning: %d types x %d tests x %d speeds, lanes %d m apart at zone %s',
    #TYPES, #TESTS, #SPEEDS, LANE, ZONE))
trigger.action.outText('MeasureTurning: running round ' .. ROUND .. ' (about 3 minutes)', 10)
timer.scheduleFunction(function() runOne(1, 1) end, nil, timer.getTime() + 2)

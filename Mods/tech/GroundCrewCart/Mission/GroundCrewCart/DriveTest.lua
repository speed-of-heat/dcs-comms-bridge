-- DriveTest.lua - a part of GroundCrewCart.lua
-- Only loaded with the setting driveTest there from the start (GroundCrewCart.lua).
-- Vehicles sent down a route by themselves, for finding out how DCS drives.
-- Drive tests (diagnostics, setting driveTest): vehicles given a plain route, their tracks logged
-- every 0.5 s - is it the route or DCS? (Kabul 150: DCS wouldn't drive straight down one taxiway;
-- 21 Dec). driveTest = { { name, type, speed (km/h), secs, delay, action, stages, turn,
-- pts = { { x, z, km/h }, ... } }, ... }: the vehicle starts at the first point, facing the second.
-- stages: the route handed over a stretch at a time (to where it has turned `turn` deg), and how:
-- 'here' (the first point where it is now), 'ahead' (only the points ahead), 'behind' (from the
-- point it last passed), 'nocont' (as here, without groupContinueMoving), 'push' (pushTask).
-- jet: an F-5 standing there: { how = 'static' or 'ground' (uncontrolled), x, z, hdg (radians) }, or
-- { how = 'stand', airfield, spot }.
-- driveTestRun = n: with live settings, a new number runs driveTest again in the running mission.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.DriveTest = function(Cart)
Cart.testing = true                   -- (the detailed log)
local lastRun
local function runDriveTests(tests, run)
    env.info(string.format('GroundCrewCart: DRIVETEST run %s: %d drives', tostring(run), #tests))
    for i, t in ipairs(tests) do
    timer.scheduleFunction(function()
        local name = 'CommsBridge_DriveTest_' .. tostring(run) .. '_' .. i
        local pts, route = t.pts, {}
        if t.jet then
            local j, jn = t.jet, 'DriveTestJet ' .. tostring(run) .. ' ' .. i
            local us = (country and country.id and country.id.USA) or 2
            local okJ, errJ = pcall(function()
                if j.how == 'static' then
                    Cart.addStaticObject(us, { name = jn, type = 'F-5E-3', category = 'Planes', x = j.x, y = j.z, heading = j.hdg })
                    return
                end
                local pt = { type = 'TakeOffGround', action = 'From Ground Area', x = j.x, y = j.z }
                local unit = { name = jn, type = 'F-5E-3', skill = 'Average', x = j.x, y = j.z, heading = j.hdg or 0,
                               payload = { pylons = {}, fuel = 1000, flare = 0, chaff = 0, gun = 100 }, callsign = { 1, 1, 1 }, onboard_num = '01' }
                if j.how == 'stand' then
                    local ab = Airbase.getByName(j.airfield)
                    for _, sp in ipairs(ab:getParking()) do
                        if sp.Term_Index == j.spot then pt.x, pt.y = sp.vTerminalPos.x, sp.vTerminalPos.z end
                    end
                    pt.type, pt.action, pt.airdromeId = 'TakeOffParking', 'From Parking Area', ab:getID()
                    unit.x, unit.y, unit.parking = pt.x, pt.y, j.spot
                end
                local alt = land.getHeight({ x = pt.x, y = pt.y })
                pt.alt, pt.alt_type, pt.speed, pt.ETA, pt.ETA_locked, pt.speed_locked = alt, 'BARO', 0, 0, true, true
                pt.task, unit.alt = { id = 'ComboTask', params = { tasks = {} } }, alt
                Cart.addGroup(us, Group.Category.AIRPLANE, { name = jn, task = 'Nothing', uncontrolled = true,
                    route = { points = { pt } }, units = { unit } })
            end)
            timer.scheduleFunction(function()
                local u = j.how ~= 'static' and Unit.getByName(jn) or j.how == 'static' and StaticObject.getByName(jn)
                local where = 'NOT THERE' .. (okJ and '' or ': ' .. tostring(errJ))
                if u then pcall(function()
                    local q = u:getPosition()
                    where = string.format('at %.1f,%.1f heading %.0f', q.p.x, q.p.z, math.deg(math.atan2(q.x.z, q.x.x)) % 360)
                end) end
                env.info('GroundCrewCart: DRIVETEST ' .. i .. ' jet (' .. j.how .. ') ' .. where)
            end, nil, timer.getTime() + 3)
        end
        local function wp(x, z, sp)
            return { x = x, y = z, type = 'Turning Point', action = t.action or 'Off Road', speed = sp,
                     speed_locked = true, ETA = 0, ETA_locked = false, formation_template = '',
                     task = { id = 'ComboTask', params = { tasks = {} } } }
        end
        for _, q in ipairs(pts) do route[#route + 1] = wp(q[1], q[2], (tonumber(q[3]) or tonumber(t.speed) or 20) / 3.6) end
        local function stretchEnd(from)
            local turned, len = 0, 0
            for k = from + 1, #route - 1 do
                local h1 = math.atan2(route[k].y - route[k - 1].y, route[k].x - route[k - 1].x)
                local h2 = math.atan2(route[k + 1].y - route[k].y, route[k + 1].x - route[k].x)
                turned = turned + math.abs(math.deg((h2 - h1 + math.pi) % (2 * math.pi) - math.pi))
                len = len + math.sqrt((route[k].x - route[k - 1].x) ^ 2 + (route[k].y - route[k - 1].y) ^ 2)
                if turned > (t.turn or 60) and len >= 10 then return k end
            end
            return #route
        end
        local given, leg, lastGiven, points = #route, 1, timer.getTime(), route
        if t.stages then
            given, points = stretchEnd(1), {}
            for k = 1, given do points[k] = route[k] end
        end
        local hdg = math.atan2(pts[2][2] - pts[1][2], pts[2][1] - pts[1][1])
        local ok, err = pcall(Cart.addGroup, (country and country.id and country.id.USA) or 2, Group.Category.GROUND, {
            name = name, task = 'Ground Nothing', route = { points = points },
            units = { { name = name .. '_1', type = t.type or 'Hummer', x = pts[1][1], y = pts[1][2], heading = hdg,
                        skill = 'Average', playerCanDrive = false } } })
        env.info(string.format('GroundCrewCart: DRIVETEST %d %s: %s, %s, %d points%s', i, tostring(t.name),
            t.type or 'Hummer', t.action or 'Off Road', #pts, ok and '' or (' - not spawned: ' .. tostring(err))))
        local t0, out, n = timer.getTime(), {}, 0
        timer.scheduleFunction(function()
            local now = timer.getTime()
            local g = Group.getByName(name)
            local u = g and g:getUnit(1)
            local done = not u or now - t0 > (tonumber(t.secs) or 150)
            if u then
                local p, v = u:getPoint(), u:getVelocity()
                local sp = math.sqrt(v.x * v.x + v.z * v.z)
                n = n + 1
                if n % 5 == 0 then out[#out + 1] = string.format('%.1f,%.1f/%.1f', p.x, p.z, sp * 3.6) end
                if given < #route then
                    local bestD, ahead = nil, 0
                    for k = leg, given - 1 do
                        local a, b = route[k], route[k + 1]
                        local dx, dy = b.x - a.x, b.y - a.y
                        local L2 = dx * dx + dy * dy
                        local tt = L2 > 0 and math.max(0, math.min(1, ((p.x - a.x) * dx + (p.z - a.y) * dy) / L2)) or 0
                        local dd = math.sqrt((a.x + dx * tt - p.x) ^ 2 + (a.y + dy * tt - p.z) ^ 2)
                        if not bestD or dd < bestD - 0.2 then leg, bestD = k, dd end
                        ahead = ahead + math.sqrt(k == leg and (b.x - p.x) ^ 2 + (b.y - p.z) ^ 2 or L2)
                        if ahead > 8 then break end
                    end
                    local left = math.sqrt((route[leg + 1].x - p.x) ^ 2 + (route[leg + 1].y - p.z) ^ 2)
                    for k = leg + 1, given - 1 do left = left + math.sqrt((route[k + 1].x - route[k].x) ^ 2 + (route[k + 1].y - route[k].y) ^ 2) end
                    if sp > 0.8 and now - lastGiven >= 1 and left < 6 + 1.5 * sp then
                        local bi, nextPts = leg + 1, {}
                        local to = math.max(stretchEnd(bi), given + 1)
                        if t.stages == 'behind' then nextPts[1] = route[leg]
                        elseif t.stages ~= 'ahead' then nextPts[1] = wp(p.x, p.z, route[bi].speed) end
                        for k = bi, to do
                            local q = nextPts[#nextPts] or { x = p.x, y = p.z }
                            if k == to or (route[k].x - q.x) ^ 2 + (route[k].y - q.y) ^ 2 >= 2 * 2 then nextPts[#nextPts + 1] = route[k] end
                        end
                        local okS, errS = pcall(function()
                            local task = { id = 'Mission', params = { route = { points = nextPts } } }
                            if t.stages == 'push' then g:getController():pushTask(task) else g:getController():setTask(task) end
                            if t.stages ~= 'nocont' then trigger.action.groupContinueMoving(g) end
                        end)
                        given, lastGiven = to, now
                        env.info(string.format('GroundCrewCart: DRIVETEST %d at %.1f s handed on at %.1f,%.1f (%.1f km/h), to point %d of %d%s', i, now - t0,
                            p.x, p.z, sp * 3.6, to, #route, okS and '' or (' - ' .. tostring(errS))))
                    end
                end
            end
            if #out >= 25 or (done and #out > 0) then
                env.info(string.format('GroundCrewCart: DRIVETEST %d track (x,z/km/h): %s', i, table.concat(out, ' > ')))
                out = {}
            end
            if done then
                env.info(string.format('GroundCrewCart: DRIVETEST %d ended after %.0f s', i, now - t0))
                if g then pcall(function() g:destroy() end) end
                return nil
            end
            return now + 0.1
        end, nil, timer.getTime() + 0.1)
    end, nil, timer.getTime() + 8 + (tonumber(t.delay) or 0))
    end
end
local function look()
    local c = CommsBridge.config and CommsBridge.config.GroundCrewCart
    local tests, run = c and c.driveTest, c and c.driveTestRun or 0
    if type(tests) == 'table' and #tests > 0 and run ~= lastRun then
        lastRun = run
        runDriveTests(tests, run)
    end
end
look()
timer.scheduleFunction(function() pcall(look); return timer.getTime() + 5 end, nil, timer.getTime() + 5)
end

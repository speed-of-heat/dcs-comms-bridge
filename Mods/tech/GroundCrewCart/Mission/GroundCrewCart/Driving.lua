-- Driving.lua - a part of GroundCrewCart.lua
-- One drive: DCS is given its route, it's watched all the way (never near the jet), its track and its
-- score go into the log.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Driving = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local DRIVE_NAME, PARKED_NAME, env = Cart.take('DRIVE_NAME PARKED_NAME env')
local num, setting, toFrame = Cart.take('num setting toFrame')   -- from Basics
local aircraftAt, pathHits, runwayCrossings, unitHits = Cart.take('aircraftAt pathHits runwayCrossings unitHits')   -- from Surroundings
local objects, transform = Cart.take('objects transform')   -- from Placing

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    driveSpeed = 20,          -- km/h
    driveInSpeed = 7,         -- all the way in: any faster and DCS wanders off the route (22 Dec; 10 was too fast)
    driveSlowSpeed = 7,       -- the last stretch into its place
    driveOutSlow = 14,        -- as it sets off, by the jet and out of a shelter (at 7 it stalls)
    driveTimeout = 90,        -- seconds: taken away by then even if it hasn't arrived
    driveGap = 4.5,           -- metres (a truck is 2.5 m wide): less than this between the wingtip and the next aircraft on its side and it doesn't drive
    -- the safety net: near the jet (60 m), a vehicle more than driveGuardOff m off its route, or whose body is within 0.5 m of the jet or will be if it goes
    -- straight on for another 2.5 m, is stopped - taken away when leaving, put in its place when arriving
    driveGuardOff = 8,
})

-- Driving -----------------------------------------------------------------------
-- A parked cart that is a vehicle itself (drives = true: the APA truck of the MiG-21, MiG-29, Su-25, MiG-15) leaves when power and air are
-- off, and the crew go with it; asked for again it comes back and is put into its place, with the crew, when it stops
-- there. As the ones that tow a cart do. Its ways out and in are planned along the taxi lines (Leaving.lua, Arriving.lua)
local function removeDriving()
    local g = Group.getByName(DRIVE_NAME)
    if g then pcall(function() g:destroy() end) end
    S.driving = nil
end

local function vehiclePose()
    local pose
    pcall(function()
        local u = Group.getByName(DRIVE_NAME):getUnit(1)
        local p, o = u:getPoint(), u:getPosition()
        pose = { x = p.x, y = p.z, hdg = math.atan2(o.x.z, o.x.x) }
    end)
    return pose
end

-- Room to drive: the gap between the jet's wingtip and the nearest aircraft parked on its left, where the truck stands, as it is when the
-- truck is about to drive (its measured size); narrower than driveGap and it stays where it is.
local function driveRoom()
    local a = S.anchor
    local ownHalf = (S.box and S.box.half) or a.half or 5
    local side = S.layout.side == 'mirror' and 1 or -1
    local gap, who
    for _, n in ipairs(a.neighbours or {}) do
        -- what is on the spot now (it may have taxied away since the layout was made)
        local sz = n.r * side > 0 and aircraftAt(n) or nil
        if sz then
            local g = math.abs(n.r) - sz.half - ownHalf
            if not gap or g < gap then gap, who = g, tostring(n.index) .. ' ' .. tostring(sz.type) end
        end
    end
    local need = num('driveGap')
    return (not gap) or gap >= need, gap, who
end

local function canDrive(anyRoom, quiet)
    if not (setting('drives') and S.anchor and S.mode ~= 'crew' and S.mode ~= 'borrowed') then return false end
    if anyRoom or S.outside then return true end
    local ok, gap, who = driveRoom()
    if not ok and not quiet then
        env.info(string.format('GroundCrewCart: no room to drive (%.1f m between the wingtips and %s) - the truck stays',
            gap, who))
    end
    return ok
end

-- the parked cart object and where it stands (the jet's frame)
local function cartPose()
    for _, o in ipairs(objects()) do
        if o.name == PARKED_NAME then
            local f, r, h = transform(o, S.layout.side, S.layout.angle)
            return o, f, r, h
        end
    end
end

-- Spawn the truck as a vehicle at x, y facing hdg (world, radians) and drive it through pts. onEnd(why) when it arrives or times out.
-- final = { x, y, hdg }: drive in to this pose, at driveSlowSpeed for the last stretch, and stay there; opts.over: the route runs on past
-- it by that much (a vehicle stops short of its last point).
-- opts.reuse: give the unit that is there (the parked tow vehicle, or one on its way) this route instead of spawning one
-- Where the vehicle actually goes, near the jet: its pose every 0.5 s while it is within 40 m,
-- logged in the jet's frame (fwd, right, facing) - to see how DCS really drives our routes and its
-- turning circle (17 Dec). In the detailed log (Cart.detailed), the whole drive.
local trackRun, trackLast = 0, nil
local scoreRun                                   -- (below: needs unitHits)
local function trackVehicle(kind)
    if not S.anchor then return end
    local logIt = Cart.detailed()
    trackRun, trackLast = trackRun + 1, nil
    local run, a, out, t0, n = trackRun, S.anchor, {}, timer.getTime(), 0
    local pts, moved, still, lastP = {}, 0, 0, nil
    local function flush()
        if logIt and #out > 0 then env.info('GroundCrewCart: track ' .. kind .. ': ' .. table.concat(out, ' > ')) end
        out = {}
    end
    local done = false
    local function finish(how)
        if done then return end
        done = true
        flush()
        if scoreRun then pcall(scoreRun, kind, pts, how, timer.getTime() - t0) end
    end
    S.trackFinish = function(how) if run == trackRun then finish(how) end end
    local function step()
        if done then return nil end
        if run ~= trackRun then finish('replaced'); return nil end
        local p = vehiclePose()
        n = n + 1
        if not p then finish(kind == 'off' and 'gone' or 'vanished'); return nil end
        if n > 480 then finish('timed out'); return nil end
        local dx, dy = p.x - a.x, p.y - a.z
        local f, r = dx * a.fx + dy * a.fz, dx * a.rx + dy * a.rz
        if lastP then
            local d = math.sqrt((f - lastP[1]) ^ 2 + (r - lastP[2]) ^ 2)
            moved = moved + d
            if d < 0.1 then still = still + 1 else still = 0 end
        end
        lastP = { f, r }
        if f * f + r * r < 22500 and (#pts == 0 or (f - pts[#pts][1]) ^ 2 + (r - pts[#pts][2]) ^ 2 > 0.25) then
            pts[#pts + 1] = { f, r, math.atan2(math.cos(p.hdg) * a.rx + math.sin(p.hdg) * a.rz, math.cos(p.hdg) * a.fx + math.sin(p.hdg) * a.fz) }
        end
        if logIt then                                          -- (every 0.5 m near the jet, then every 4 m)
            local h = math.deg(math.atan2(math.cos(p.hdg) * a.rx + math.sin(p.hdg) * a.rz, math.cos(p.hdg) * a.fx + math.sin(p.hdg) * a.fz)) % 360
            local last = trackLast
            local gapSq = (f * f + r * r < 1600) and 0.25 or 16
            if not last or (f - last[1]) ^ 2 + (r - last[2]) ^ 2 > gapSq then
                out[#out + 1] = string.format('%.1f,%.1f/%.0f', f, r, h)
                trackLast = { f, r }
            end
            if #out >= 20 then flush() end
        end
        -- driving in: done once it has come and stood still 8 s
        if kind == 'in' and moved > 3 and still >= 16 then finish('stopped'); return nil end
        return timer.getTime() + 0.5
    end
    timer.scheduleFunction(function() return step() end, nil, timer.getTime() + 0.5)
end

-- How far a place is off a route (points { x, y }), on which leg of it, and how far along that leg (0 to 1)
local function offRoute(route, x, y)
    local best, leg, part
    for k = 1, #route - 1 do
        local ax, ay = route[k].x, route[k].y
        local dx, dy = route[k + 1].x - ax, route[k + 1].y - ay
        local L2 = dx * dx + dy * dy
        local t = L2 > 0 and math.max(0, math.min(1, ((x - ax) * dx + (y - ay) * dy) / L2)) or 0
        local d = math.sqrt((ax + dx * t - x) ^ 2 + (ay + dy * t - y) ^ 2)
        if not best or d < best - 0.05 then best, leg, part = d, k, t end
    end
    return best, leg, part
end
-- The place m metres on along a route from there: x, y, which way it goes, and the leg that's on. nil past its end
local function onRoute(route, leg, part, m)
    for k = leg, #route - 1 do
        local dx, dy = route[k + 1].x - route[k].x, route[k + 1].y - route[k].y
        local L = math.sqrt(dx * dx + dy * dy)
        local s = (k == leg and part * L or 0) + m
        if s <= L and L > 0 then return route[k].x + dx * s / L, route[k].y + dy * s / L, math.atan2(dy, dx), k end
        m = s - L
    end
end
-- Where it's put back on it: 3 m on, and 6 m more each time after that: DCS goes round the edge of a block of shelters, and drives on once it's well
-- inside (Nevatim 62, three times 3 m on at that edge: 'a bit confused' - 27 Dec) - or past a roof there, it would stand on that (Brand 3 was put
-- on it in the middle of the hangar)
-- Not on past `last`, the leg its place ends
local function backOn(route, leg, part, hops, last)
    for m = 3 + 6 * (hops or 0), 45, 3 do
        local x, y, h, on = onRoute(route, leg, part, m)
        if not x or on >= last then return nil end
        local f, r = toFrame(S.anchor, x, y)
        if not Cart.coveredAt(S.anchor, f, r) or Cart.onGround(S.anchor, f, r) ~= false then return x, y, h, on end
    end
end
-- Is it getting further from its route: straight on from there, 3 m further off it in 10 m and 6 m in 20? (Cutting a corner it comes back to it)
local function goingAway(route, x, y, hdg, off)
    local function on(m) return offRoute(route, x + m * math.cos(hdg), y + m * math.sin(hdg)) end
    return on(10) > off + 3 and on(20) > off + 6
end
-- Is it coming in by itself, off its route or not: straight on it passes within 5 m of its place (final), or it's getting nearer its route? Then it's left to
-- it: only cutting the corner, or straight for the nose a few metres beside its line ('it teleported on the way back in as it was lining up', Tabuk 133;
-- 'had a big jump', Punta Arenas 53: nose-on, 2.7 m beside it, 14 to 17 m to go - 27 Dec). Those that were going off that day would have missed it by
-- 7 to 10 m. If it goes on across its line, it's put in its place from the other side
local function comingIn(route, x, y, hdg, off, final)
    local c, s = math.cos(hdg), math.sin(hdg)
    local dx, dy = final.x - x, final.y - y
    if dx * c + dy * s > 0 and math.abs(dx * s - dy * c) < 5 then return true end
    return offRoute(route, x + 5 * c, y + 5 * s) < off - 0.5
end
-- Coming in, off its route: the last part from where it really is, straight on and then round to its place (final: x, y, hdg) on its turning circle.
-- The points of it, or nil. DCS follows a line of its own, often steadily some metres beside the one it's given - at Tabuk along the painted taxi
-- line, 10 m from DCS's own - and was sent out to its route again, to turn in from there ('and then it reaches this point and moves out
-- 10 meters' - 26 Dec)
Cart.lastLeg = function(typ, x, y, hdg, final)
    local a = S.anchor
    local f0, r0 = toFrame(a, x, y)
    local f1, r1 = toFrame(a, final.x, final.y)
    local h0, h1 = hdg - a.hdg, final.hdg - a.hdg
    local R, box = Cart.planRadius(typ), S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local c, s = math.cos(h0), math.sin(h0)
    local ways, most = {}, math.sqrt((f1 - f0) ^ 2 + (r1 - r0) ^ 2) * 1.5 + 10
    for on = 0, 40, 2 do
        local f, r = f0 + on * c, r0 + on * s
        if Cart.boxClear(f, r, box) < 3.5 then break end
        local path = Cart.dubinsClear(f, r, h0, f1, r1, h1, R, box)
        if path and on + path.len < most then ways[#ways + 1] = { on = on, path = path, cost = on + path.len + 0.4 * math.deg(path.t + path.q) } end
    end
    table.sort(ways, function(p, q) return p.cost < q.cost end)
    for i = 1, math.min(#ways, 6) do
        local w = ways[i]
        if not Cart.aimsAtJet(Cart.dubinsPoints(w.path, 2, true), box) then
            -- (from 6 m on: where it is itself it's driving already, and a vehicle set down there to look would stand on it)
            local check, pts = {}, {}
            for on = 6, w.on, 3 do check[#check + 1] = { f0 + on * c, r0 + on * s } end
            for k, q in ipairs(Cart.dubinsPoints(w.path, 3, true)) do
                if w.on + 3 * (k - 1) >= 6 then check[#check + 1] = { q[1], q[2] } end
            end
            if not Cart.throughRoofed(a, check) and not Cart.worldBlocked(a, check, { f1, r1 }, 12) then
                if w.on > 0 then pts[1] = { f0 + w.on * c, r0 + w.on * s } end
                for _, q in ipairs(Cart.dubinsPoints(w.path, 3)) do pts[#pts + 1] = { q[1], q[2] } end
                for k, q in ipairs(pts) do
                    local wx, wy = Cart.jetToWorld(q[1], q[2])
                    pts[k] = { x = wx, y = wy, slow = true }
                end
                return pts, w
            end
        end
    end
end
local drive
drive = function(kind, typ, x, y, hdg, pts, onEnd, final, opts)
    opts = opts or {}
    local existing = opts.reuse and Group.getByName(DRIVE_NAME)
    if not existing then removeDriving() end
    S.driveGen = (S.driveGen or 0) + 1
    local sc, gen = S, S.driveGen
    -- leaving, it may go its own way: it doesn't matter which way it goes, a shortcut or a small road out is fine, as long as it keeps
    -- clear of the jet and other aircraft and off the runways. So it gets its whole way at once and is left to it: not put back on it,
    -- planned again or stopped for leaving it (25 Dec. Of 2,388 that strayed and were let go, 2,240 got away; of 53 stands'
    -- trucks given it all at once with nobody watching all did, Chain waypoints). Only when it turns away from anywhere it's to go: below
    local leaving = kind == 'off'
    local speed = num('driveSpeed') / 3.6
    local fast, slow = speed, num('driveSlowSpeed') / 3.6
    local stray = opts.stray or 2.5                             -- coming in, that far off its route it's put back, or in its place
    -- Driving in, slow all the way: at 20, 15, 12 or even 10 km/h DCS left a straight line on its own,
    -- up to 100 m off; at 7 it kept to it (drive tests 6 and 7, 22 Dec: the 10 worst ways in - 7 km/h
    -- within 3 m at 7 of them, both times; faster at 1 or 2)
    if kind == 'in' then speed = num('driveInSpeed') / 3.6 end
    -- Setting off at 7 km/h it stalled: there after 4 m, it braked to half of that and crept on for seconds ('taxi out still stalls initially' -
    -- 26 Dec). Told 14 it doesn't, and keeps to its way as well (Drive test 5: 7, 10, 14 and 20 km/h at 12 stands)
    if leaving then slow = num('driveOutSlow') / 3.6 end
    local function wp(px, py, sp)
        return { x = px, y = py, type = 'Turning Point', action = 'Off Road', speed = sp or speed, speed_locked = true,
                 ETA = 0, ETA_locked = false, formation_template = '',
                 task = { id = 'ComboTask', params = { tasks = {} } } }
    end
    local route = { wp(x, y) }
    for _, p in ipairs(pts) do
        -- (not a point on top of the last: a leg of no length stopped it dead, 'stuck' - Funtington, 17 Dec)
        local q = route[#route]
        local L = math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2)
        if L >= 1.5 then
            -- a long leg in pieces of 25 m at most: given one 150 m leg along the taxiway, DCS found
            -- its own way round through the base and timed out (Kabul 150, 21 Dec)
            if L > 30 then
                local n = math.ceil(L / 25)
                for k = 1, n - 1 do
                    route[#route + 1] = wp(q.x + (p.x - q.x) * k / n, q.y + (p.y - q.y) * k / n, p.slow and slow or p.fast and fast or nil)
                end
            end
            route[#route + 1] = wp(p.x, p.y, p.slow and slow or p.fast and fast or nil)
        end
    end
    if final then
        -- it stops there itself, so its route runs on as much as DCS stops short of its last waypoint: stopping it on the line didn't
        -- work - it ran on (16 Dec)
        local over = tonumber(opts.over) or 6
        route[#route + 1] = wp(final.x + over * math.cos(final.hdg), final.y + over * math.sin(final.hdg), opts.stray and fast or slow)
    end
    if Cart.detailed() and S.anchor then
        local t = {}
        for _, q in ipairs(route) do
            local jf, jr = toFrame(S.anchor, q.x, q.y)
            t[#t + 1] = string.format('%.0f,%.0f', jf, jr)
        end
        env.info('GroundCrewCart: the route given to DCS (' .. kind .. '): ' .. table.concat(t, ' > '))
    end
    -- It gets all of it at once: in pieces it braked at each join, 'like a nervous driver tapping the brakes' (22 Dec)
    local was = {}                                              -- what's kept from one look at it to the next
    local ok, err
    if existing then
        ok, err = pcall(function()
            existing:getController():setTask({ id = 'Mission', params = { route = { points = route } } })
            trigger.action.groupContinueMoving(existing)
        end)
    else
        ok, err = pcall(Cart.addGroup, S.anchor.country, Group.Category.GROUND, {
            name = DRIVE_NAME, task = 'Ground Nothing', visible = false, route = { points = route },
            units = { { name = DRIVE_NAME .. '_1', type = typ, x = x, y = y, heading = hdg,
                        skill = 'Average', playerCanDrive = false } },
        })
    end
    if not ok or not Group.getByName(DRIVE_NAME) then
        env.info('GroundCrewCart: ' .. tostring(typ) .. ' could not drive (' .. tostring(err or 'not spawned') .. ')')
        return false
    end
    S.driving = kind
    local last, t0 = final or route[#route], timer.getTime()
    local tick = final and 0.2 or 0.5
    -- long enough for the route at the speeds it is told to drive (+50%, +20 s): the slow loop round
    -- the tail timed out at 90 s and it vanished half way along the taxiway (Sinai 06, 20 Dec)
    local need = 0
    for k = 2, #route do
        local d = math.sqrt((route[k].x - route[k - 1].x) ^ 2 + (route[k].y - route[k - 1].y) ^ 2)
        need = need + d / math.max(route[k].speed or speed, 0.5)
    end
    local timeout = math.max(num('driveTimeout'), need * 1.5 + 20)
    local stopped = 0
    local begun = not opts.hops                                 -- put on its line it stands a moment first: it hasn't come yet
    local nearAtPlace                                           -- its body's distance from the jet where it stands by it
    timer.scheduleFunction(function()
        if sc ~= S or sc.driveGen ~= gen then return nil end    -- a newer drive or scene took over
        local g = Group.getByName(DRIVE_NAME)
        if not g then sc.driving = nil; return nil end
        local why
        local okU, u = pcall(function() return g:getUnit(1) end)
        if not okU or not u then why = 'lost'
        elseif timer.getTime() - t0 > timeout then
            why = 'timed out'; S.runNotes = S.runNotes or {}; S.runNotes['TIMED OUT'] = true
            -- where it got to (the track is only logged within 40 m of the jet - Kabul 150 times out
            -- every run, out of sight)
            pcall(function()
                local p, v = u:getPoint(), u:getVelocity()
                local jf, jr = toFrame(S.anchor, p.x, p.z)
                local lx, ly = last.x, last.y
                env.info(string.format('GroundCrewCart: timed out at %.0f,%.0f (%.0f m from the end of its route), %.1f km/h, after %.0f s of %.0f',
                    jf, jr, math.sqrt((p.x - lx) ^ 2 + (p.z - ly) ^ 2), math.sqrt(v.x * v.x + v.z * v.z) * 3.6, timer.getTime() - t0, timeout))
            end)
        else
            local p = u:getPoint()
            local d = math.sqrt((p.x - last.x) ^ 2 + (p.z - last.y) ^ 2)
            local okV, v = pcall(function() return u:getVelocity() end)
            local sp = okV and v and math.sqrt(v.x * v.x + v.z * v.z) or 1
            stopped = (sp < 0.3) and stopped + 1 or 0
            begun = begun or sp > 0.5
            -- An aircraft on its way near it: DCS sees to that. The aircraft stops, the truck goes round it, up to 13 m off its line, and both go on (head on, 5 of 5; 31 Dec). So
            -- it isn't put back on its line or taken off for being off it, or for what's in front of it. Only when the aircraft can't stop any more, it's gone
            -- (across its nose an F-5 ran into it, 2 of 3). Nor where there's no way round: its own place by the jet is in that aircraft's lane as well (Nellis F20, 31 Dec: nose to
            -- nose for 16 s, then it crept on and through the F-14's nose), or they've stood nose to nose for 5 s anywhere
            local dodging, hit, facing, wait = false, nil, nil, 5
            if S.anchor then
                if timer.getTime() >= (was.looked or 0) then
                    was.looked = timer.getTime() + 0.5
                    was.near = Cart.traffic(math.sqrt((p.x - S.anchor.x) ^ 2 + (p.z - S.anchor.z) ^ 2) + 110)
                end
                for _, o in ipairs(was.near or {}) do
                    local far2 = (o.T.p.x - p.x) ^ 2 + (o.T.p.z - p.z) ^ 2
                    if o.onWay and o.top > 2 and Cart.comesOver(o, p.x, p.z, 2, 100) then
                        if kind == 'in' and final and Cart.comesOver(o, final.x, final.y, 2.5, 100) then facing, wait = o, 0.8
                        elseif o.v < 1 and sp < 2.5 and far2 < 60 * 60 then facing = facing or o end
                    end
                    if o.onWay and far2 < 40 * 40 then
                        was.dodge = timer.getTime() + 6
                        if o.v > 3 and okV and v then
                            local okO, h = pcall(function() local w = u:getPosition(); return math.atan2(w.x.z, w.x.x) end)
                            for _, e in ipairs(okO and { 0, 2.7, -2.7 } or {}) do
                                if Cart.sweeps(o, p.x + e * math.cos(h), p.z + e * math.sin(h), 1.3, 1.5, v.x, v.z) then hit = o end
                            end
                        end
                    end
                end
                dodging = timer.getTime() < (was.dodge or 0)
                was.facing = facing and (was.facing or timer.getTime()) or nil
                if facing and timer.getTime() - was.facing >= wait then hit = hit or facing end
            end
            local toEnd = kind == 'in' and final and S.anchor and math.sqrt((p.x - final.x) ^ 2 + (p.z - final.y) ^ 2)
            if toEnd and toEnd > 2.5 and toEnd < 100 and begun then
                local offNow, k, part = offRoute(route, p.x, p.z)
                local jf, jr = toFrame(S.anchor, p.x, p.z)
                local function again(x2, y2, h2, pts2, how)              -- the rest of its way, from there
                    local o2 = {}
                    for n, v2 in pairs(opts) do o2[n] = v2 end
                    for n, v2 in pairs(how) do o2[n] = v2 end
                    return drive('in', typ, x2, y2, h2, pts2, onEnd, final, o2)
                end
                -- DCS goes round the outline of a building from outside, even the one its place is in: on straight across the front of a shelter, and
                -- away from the taxiway some 40 m before it. Stopped there it jumped the last 15 to 22 m to its place ('had a big teleport
                -- returning' - 26 Dec, Tabuk 165). So it's put back on its line, 3 m on and facing along it: small hops, and it drives
                -- the rest. In the last 30 m whenever it's 2.5 m off. Within 22 m of its place it's put in it at once, as it is when it gets
                -- there: put back on its line that near it went off again (17 of 25), or crept in and jumped a second time to face its way out
                -- ('lets not do the double hop? lets just hop into place' - 27 Dec, Hatzerim 155). That's the last turn in: that day it
                -- went off its line 4 to 21 m from its place 46 times, and 12 times 29 m or more from it. Further out if it's getting further from it as well ('some veer off on respawn
                -- approach', H-3 40, 9 m; round the hangar at Brand 3, 19 m; 12 of 454 ways in did that)
                local hop = not dodging and (opts.hops or 0) < 4 and offNow > stray and timer.getTime() - t0 > (opts.hops and 1.5 or 4)
                if hop then
                    local o = u:getPosition()
                    local h = math.atan2(o.x.z, o.x.x)
                    if toEnd >= 30 then hop = goingAway(route, p.x, p.z, h, offNow) else hop = not comingIn(route, p.x, p.z, h, offNow, final) end
                end
                local qx, qy, qh, on = nil, nil, nil, nil
                if hop and toEnd <= 22 then
                    why = string.format('arrived near its place: %.1f m off its line at %.0f,%.0f, %.0f m from it', offNow, jf, jr, toEnd)
                    S.runNotes = S.runNotes or {}; S.runNotes['ended near its place'] = true
                elseif hop then qx, qy, qh, on = backOn(route, k, part, opts.hops, #route - 1) end
                if qx then
                    local rest = {}
                    for j = on + 1, #route - 1 do rest[#rest + 1] = { x = route[j].x, y = route[j].y, slow = true } end
                    local ef, er = toFrame(S.anchor, qx, qy)
                    env.info(string.format('GroundCrewCart: driving in, %.1f m off its line at %.0f,%.0f, %.0f m from its place - put on it at %.0f,%.0f facing %.0f',
                        offNow, jf, jr, toEnd, ef, er, math.deg(qh - S.anchor.hdg) % 360))
                    S.runNotes = S.runNotes or {}; S.runNotes['put on its line'] = true
                    if again(qx, qy, qh, rest, { reuse = false, hops = (opts.hops or 0) + 1 }) then return nil end
                    why = 'lost'
                end
                -- Beside its route, 45 m from its place: the last part from where it is. Further out it's left alone
                if not why and not dodging and toEnd < 45 and toEnd >= 30 and offNow > stray and not opts.fromHere and (was.tried or 0) < 3 and timer.getTime() - (was.triedAt or -9) > 2 then
                    was.tried, was.triedAt = (was.tried or 0) + 1, timer.getTime()
                    local okL, pts2, w = pcall(function()
                        local o = u:getPosition()
                        was.h = math.atan2(o.x.z, o.x.x)
                        return Cart.lastLeg(typ, p.x, p.z, was.h, final)
                    end)
                    env.info(string.format('GroundCrewCart: driving in, %.1f m beside its route at %.0f,%.0f, %.0f m from its place - %s', offNow, jf, jr, toEnd,
                        not okL and 'the last part could not be planned again: ' .. tostring(pts2) or pts2 and string.format('on from there: %.0f m straight, then %s %.0f m', w.on, w.path.word, w.path.len) or 'no way on from there'))
                    if okL and pts2 then
                        S.runNotes = S.runNotes or {}; S.runNotes['its last part planned from where it was'] = true
                        if again(p.x, p.z, was.h, pts2, { reuse = true, fromHere = true }) then return nil end
                    end
                end
            end
            -- Leaving, and it hasn't moved at all: there are stands where DCS never sets it off, with nothing in its way that shows (Tel Nof 23 and 24, Abu
            -- Suwayr 14 with the Ford: 3 of some 6,000 - 29 Dec: 'no obstructions'). It stood there for 25 s and was gone. Told again it doesn't
            -- either; from 7 m further on it drove out at once. So it sets off from there; if need be, 12 m further still. Not before 20 s: DCS lets one
            -- stand for 3 s as a rule, but 144 of the two nights' 23,787 for more than 10 (1 for more than 20), and at 10 s it hopped in front of the
            -- pilot at Bagram M25, where it always takes 9 (29 Dec)
            local still = opts.still or 0
            -- (Coming in there's no such cure: to Tel Nof 23 and 24 it stood still wherever it was put down along its way, four places of 24's, and however far
            -- short its way ended - 'hopped all the way in', 29 Dec. 7 of the two nights' 11,667 never moved, 4 of them those two's: DCS's own, to be
            -- left at that. After 25 s it's in its place, as before)
            if leaving and S.anchor and still < 2 and not opts.again and not opts.hops and stopped >= (still == 0 and 20 or 10) / tick
               and timer.getTime() - t0 - stopped * tick < 2 then
                local qx, qy, qh, on = onRoute(route, 1, 0, still == 0 and 8 or 12)
                if qx then
                    local rest, o2 = {}, {}
                    for j = on + 1, #route do rest[#rest + 1] = { x = route[j].x, y = route[j].y, slow = route[j].speed < speed - 0.01 } end
                    local jf, jr = toFrame(S.anchor, p.x, p.z)
                    local ef, er = toFrame(S.anchor, qx, qy)
                    env.info(string.format('GroundCrewCart: it has not moved from %.0f,%.0f in %.0f s - it sets off from %.0f,%.0f', jf, jr, timer.getTime() - t0, ef, er))
                    S.runNotes = S.runNotes or {}; S.runNotes['did not set off, tried again'] = true
                    for k2, v2 in pairs(opts) do o2[k2] = v2 end
                    o2.reuse, o2.still = false, still + 1
                    if drive('off', typ, qx, qy, qh, rest, onEnd, nil, o2) then return nil end
                end
            end
            -- Leaving, and gone off another way than its own from the start: at Hatzerim 157 its way was dead straight on, and it turned back round
            -- the hangar beside the jet, into a generator; at Nevatim 50 right instead of left ('it should have gone straight ahead' - 
            -- 27 Dec). There DCS counts a whole group of shelters as one building of 161 x 239 m, the jet in it. Set off on its line it keeps to
            -- it (Hatzerim 157: 8 of 8), so it's put on it, 3 m on. Of 3,995 drives out since 25 Dec 100 had done this, at 51 stands. (Noticed by the way it faced, not within 45 deg
            -- of anywhere its route goes in the next 25 m, Nevatim 62 was 13 m off, and jumped 14)
            if leaving and S.anchor and begun and not dodging and (opts.hops or 0) < 2 and timer.getTime() - t0 > 2 then
                local offNow, k, part = offRoute(route, p.x, p.z)
                if offNow > 4 then
                    local o = u:getPosition()
                    local qx, qy, qh, on = nil, nil, nil, nil
                    if goingAway(route, p.x, p.z, math.atan2(o.x.z, o.x.x), offNow) then qx, qy, qh, on = backOn(route, k, part, opts.hops, #route) end
                    if qx then
                        local rest = {}
                        for j = on + 1, #route do rest[#rest + 1] = { x = route[j].x, y = route[j].y, slow = route[j].speed < speed - 0.01 } end
                        local jf, jr = toFrame(S.anchor, p.x, p.z)
                        local ef, er = toFrame(S.anchor, qx, qy)
                        env.info(string.format('GroundCrewCart: leaving another way than its own, %.1f m off it at %.0f,%.0f - put on it at %.0f,%.0f facing %.0f',
                            offNow, jf, jr, ef, er, math.deg(qh - S.anchor.hdg) % 360))
                        S.runNotes = S.runNotes or {}; S.runNotes['put on its line'] = true
                        local o2 = {}
                        for n, v2 in pairs(opts) do o2[n] = v2 end
                        o2.reuse, o2.hops = false, (opts.hops or 0) + 1
                        if drive('off', typ, qx, qy, qh, rest, onEnd, nil, o2) then return nil end
                        why = 'lost'
                    end
                end
            end
            -- the safety net: near the jet, a vehicle that strays from its route (DCS drove round
            -- walls and pillars it can see and we can't - Sinai auto-test, 20 Dec) or comes too close
            -- to the jet is stopped and taken away - never touch the jet
            if S.anchor then
                local jf, jr = toFrame(S.anchor, p.x, p.z)
                -- coming, and lost: DCS took it 40 m off its way, through the hangars, for 4 minutes (Hatzerim 4, the one of 693
                -- drives in; 24 Dec). It's put in its place, as when it takes too long
                if kind == 'in' and not dodging and jf * jf + jr * jr >= 40 * 40 then
                    local off = offRoute(route, p.x, p.z)
                    -- (or 8 m off with something in front of it: into the hangars beside Tel Nof 22 and 108 it went, and a jet in there; 25 Dec)
                    if off and off > 25 or off and off > 8 and Cart.runsInto(u, jf, jr, true) then
                        why = string.format('timed out early: lost, %.0f m off its way at %.0f,%.0f', off, jf, jr)
                        S.runNotes = S.runNotes or {}; S.runNotes['TIMED OUT'] = true
                    end
                end
                if kind == 'off' and jf * jf + jr * jr >= 60 * 60 then
                    -- leaving, well away from the jet: off its route by more than 15 m, it's gone now -
                    -- DCS wouldn't drive to the end of the way out at Kabul 150 and wandered the base
                    -- (a drive test: a Hummer told to go 150 m down that taxiway turned off near its end
                    -- and circled; 20 m to the left it went straight there - 21 Dec)
                    local off = not dodging and offRoute(route, p.x, p.z) or nil
                    -- (sent on a new way: DCS takes some 5 s to turn onto it. Judged at once, it was sent on three times in 5.5 s and given up
                    -- on as it began to turn: Nevatim 132, 26 Dec)
                    if (opts.again or 0) > 0 and off then
                        local nearer = off < (was.lastOff or 0) - 0.05
                        was.lastOff = off
                        if timer.getTime() - t0 < 8 or nearer then off = nil end
                    end
                    -- (or 6 m off with something in front of it: round Hatzerim 181 it went on into a hangar, 24 Dec)
                    if off and off > 6 then
                        pcall(function()
                            -- (sent on already: not for an outline, only if it's really there)
                            if Cart.runsInto(u, jf, jr) and not ((opts.again or 0) > 0 and not Cart.runsInto(u, jf, jr, true)) then off = math.max(off, 16); was.into, was.maybe = true, true end
                        end)
                    end
                    was.offNow = off
                    if off and off > 15 and (was.into or jf * jf + jr * jr >= 100 * 100) then
                        why = string.format('gone early: %.0f m off its route at %.0f,%.0f, away from the jet', off, jf, jr)
                        S.runNotes = S.runNotes or {}; S.runNotes['gone early'] = true
                    end
                end
                if not why and jf * jf + jr * jr < 60 * 60 then
                    local bx = S.box or { nose = 7, tail = 7, half = S.anchor.half or 5 }
                    local gap = Cart.jetClear(jf, jr, bx) - 1.5
                    -- its body, and where that is in the next second or so if it goes straight on: DCS left out the
                    -- last curve beside the jet and went on at its nose (24 Dec). Never nearer than 0.5 m - or a
                    -- little nearer than it stands there, where that's closer (MiG-15: 0.7 m from the wingtip)
                    local tooNear
                    if jf * jf + jr * jr < 30 * 30 then
                        local okB, bh, body = pcall(function()
                            local o = u:getPosition()
                            return math.atan2(o.x.z, o.x.x) - S.anchor.hdg, Cart.vehBody(u)
                        end)
                        if okB and bh and body then
                            S.body = body
                            if not nearAtPlace then
                                if kind == 'in' and final then
                                    local ff, fr = toFrame(S.anchor, final.x, final.y)
                                    nearAtPlace = Cart.bodyGap(ff, fr, final.hdg - S.anchor.hdg, body, bx)
                                else nearAtPlace = Cart.bodyGap(jf, jr, bh, body, bx) end
                            end
                            local on = 0
                            if sp > 0.3 then
                                on = kind == 'in' and 2.5 or 1
                                if final then on = math.min(on, math.sqrt((p.x - final.x) ^ 2 + (p.z - final.y) ^ 2)) end
                            end
                            local near = Cart.bodyGap(jf, jr, bh, body, bx, on)
                            -- (coming in and nearly at its place: never nearer than 2 m, and then that's it. DCS cuts the last corner, and
                            -- the long Russian truck went on at the nose, till 0.3 m on - Tabuk 165 and Holzdorf 68, 26 Dec)
                            local there = toEnd and toEnd < 8
                            if near < math.min(there and 2 or 0.5, math.max(nearAtPlace - 0.2, 0.1)) then tooNear = near end
                            -- (nose on to it, its place beside the wing 11 to 15 m on: that's how it's to be - Falkenberg 44, Tempelhof 14, Balad 20, Al-Kut 55,
                            -- Maymana 01: 'fine', 29 Dec)
                            if tooNear and toEnd and toEnd < 16 and gap >= 0.5 then
                                why, tooNear = string.format('arrived, %.1f m from its place: any further is too near the jet', toEnd), nil
                            end
                        end
                    end
                    local off = not dodging and offRoute(route, p.x, p.z) or nil
                    local maxOff = num('driveGuardOff')
                    -- off its route: is there anything in front of it? (Its route was looked at when it was
                    -- planned, not the ground beside it - Creech 43 ran into something there.)
                    local ahead
                    if off and off > 2.5 and not leaving then
                        local okH, ph = pcall(function() local o = u:getPosition(); return math.atan2(o.x.z, o.x.x) - S.anchor.hdg end)
                        if okH and ph then
                            local cf, cr = math.cos(ph), math.sin(ph)
                            local line = { { jf + 3 * cf, jr + 3 * cr }, { jf + 11 * cf, jr + 11 * cr } }
                            local nA, wA = pathHits(S.anchor, line, 1.2, nil, true)
                            if nA == 0 then nA, wA = unitHits(S.anchor, line, 1) end
                            if nA > 0 then ahead = tostring(wA) end
                        end
                    elseif sp > 0.8 and not dodging then
                        -- on its route: an aircraft standing right in front of it, there since the route was planned (DCS drives through it: an F-14, 31 Dec)
                        local okH, ph = pcall(function() local o = u:getPosition(); return math.atan2(o.x.z, o.x.x) - S.anchor.hdg end)
                        if okH and ph then
                            local cf, cr = math.cos(ph), math.sin(ph)
                            local nA, wA = unitHits(S.anchor, { { jf + 3 * cf, jr + 3 * cr }, { jf + (leaving and 11 or 7) * cf, jr + (leaving and 11 or 7) * cr } }, 0.5)
                            if nA > 0 then ahead = tostring(wA) end
                        end
                    end
                    -- leaving, and coming back to the jet: gone while it's still well clear. DCS took a wide turn off its
                    -- route and came round again, to within 1.6 m (Hatzerim 103, Tabqa 12), and an older way led back past the
                    -- nose (Grosse Wiese 11: 0.9 m). Those were all of 1450 drives out (24 Dec)
                    local back = false
                    if kind == 'off' then
                        was.far = math.max(was.far or gap, gap)
                        back = gap < 8 and gap < was.far - 5 and gap < (was.gap or gap)
                            and (off and off > 3 or (S.runNotes or {})['no planned way out']) and true or false
                        was.gap = gap
                    end
                    if why then
                    elseif tooNear then
                        why = string.format('stopped by the safety net: %.1f m to the jet straight on from %.0f,%.0f', tooNear, jf, jr)
                    elseif back then
                        why = string.format('gone early: coming back towards the jet, %.1f m from it at %.0f,%.0f', gap, jf, jr)
                        S.runNotes = S.runNotes or {}; S.runNotes['came back'] = true
                    elseif gap < 0.5 then
                        why = string.format('stopped by the safety net: %.1f m from the jet at %.0f,%.0f', math.max(gap, 0), jf, jr)
                    elseif off and (off > 6 or ahead or off > 3.5 and (opts.hops or 0) >= 3) and kind == 'in' and final
                           and (p.x - final.x) ^ 2 + (p.z - final.y) ^ 2 < 15 * 15 then
                        -- off its route on the last stretch, too near the end to be put back on it: it's put in
                        -- its place now, as it would be at the end anyway. (Round the sides of hangars - 21 Dec;
                        -- Creech 43 cut the last corner and ran on 8 m to the side, into something there -
                        -- 22 Dec)
                        why = string.format('arrived near its place (%.0f m off its route, at %.0f,%.0f)', off, jf, jr)
                        S.runNotes = S.runNotes or {}; S.runNotes['ended near its place'] = true
                    elseif ahead then
                        why = string.format('stopped by the safety net: %s ahead of it, %.0f m off its route at %.0f,%.0f', ahead, off, jf, jr)
                    elseif off and off > (toEnd and toEnd > 30 and 25 or maxOff) and not leaving then      -- (beside its route further out: on from where it is, above)
                        why = string.format('stopped by the safety net: %.0f m off its route at %.0f,%.0f', off, jf, jr)
                    end
                    if leaving and off then was.most = math.max(was.most or 0, off) end
                    if why and why:find('safety net') then S.runNotes = S.runNotes or {}; S.runNotes['SAFETY NET'] = true end
                end
                -- off its way and about to go onto a runway: gone
                if leaving and not why and (was.most or 0) > 6 and sp > 0.8 then
                    local okR, onto = pcall(function()
                        local o = u:getPosition()
                        local h = math.atan2(o.x.z, o.x.x) - S.anchor.hdg
                        return runwayCrossings(S.anchor, { { jf, jr }, { jf + 15 * math.cos(h), jr + 15 * math.sin(h) } })
                    end)
                    if okR and onto > 0 then
                        why = string.format('gone early: on its way onto a runway at %.0f,%.0f', jf, jr)
                        S.runNotes = S.runNotes or {}; S.runNotes['towards a runway'] = true
                    end
                end
            end
            -- leaving its own way, and about to be given up on where the pilot can see it: on along the taxi line. Before it
            -- brakes for the end of its way, too; three times at most
            if leaving and S.anchor and not (S.runNotes or {})['SAFETY NET'] and not (S.runNotes or {})['came back'] and not (S.runNotes or {})['towards a runway'] then
                local jf, jr = toFrame(S.anchor, p.x, p.z)
                local far = jf * jf + jr * jr
                local seen = Cart.inView(jf, jr)
                -- (at once: it went on to the end of its way and stood by it for a few seconds - Tabuk, 26 Dec)
                if not Cart.inView(jf, jr, 10) and far > 45 * 45 and not why then why = string.format('gone, out of view at %.0f,%.0f', jf, jr) end
                local stuck = stopped >= (timer.getTime() - t0 - stopped * tick < 2 and (opts.again and 8 or opts.still and 14 or 25) or 4) / tick
                if seen and far < 130 * 130 and (stuck or d < ((opts.again or 0) > 0 and 4 or 15) or why and why:find('^gone early') or far >= 60 * 60 and (was.offNow or 0) > 15)
                   and (opts.again or 0) < 3 and timer.getTime() >= (was.asked or 0) and why ~= 'lost' and not (why and why:find('^timed out')) then
                    was.asked = timer.getTime() + 3
                    local okO, wp2, no = pcall(function()
                        local o = u:getPosition()
                        local h = math.atan2(o.x.z, o.x.x)
                        local w, n = Cart.onward(jf, jr, h - S.anchor.hdg)
                        return w and { w, h }, n
                    end)
                    local what = stuck and 'stuck' or d < 15 and 'at the end of its way' or why and 'a hangar ahead or far off its way' or 'gone its own way'
                    if not okO then env.info('GroundCrewCart: on along the taxi line: ' .. tostring(wp2)); wp2 = nil end
                    if wp2 then
                        S.runNotes = S.runNotes or {}; S.runNotes['on along the taxi line (' .. what .. ')'] = true
                        if drive('off', typ, p.x, p.z, wp2[2], wp2[1], onEnd, nil, { reuse = true, again = (opts.again or 0) + 1 }) then return nil end
                    elseif not was.told then
                        was.told = true
                        env.info(string.format('GroundCrewCart: %s at %.0f,%.0f, in view, but %s', what, jf, jr, tostring(no)))
                    end
                end
                -- (a hangar in front of it by its outline only: is it really there?)
                if why and was.into and was.maybe and okU and not Cart.runsInto(u, jf, jr, true) then why, was.into = nil, nil; S.runNotes['gone early'] = nil end
            end
            if hit and not (why and why:find('^arrived')) then
                why = string.format('out of the way of %s, taxiing at %.0f,%.0f', hit.T.t, hit.f, hit.r)
                S.runNotes = S.runNotes or {}; S.runNotes['out of an aircraft\'s way'] = true
            end
            if why then
            elseif final then
                local dd = math.sqrt((p.x - final.x) ^ 2 + (p.z - final.y) ^ 2)
                if dd < 8 and stopped >= 1 / tick and (begun or timer.getTime() - t0 > 12) then
                    why = string.format('arrived, stopped %.1f m from its place', dd)
                elseif dd < 8 then
                    -- past it: DCS goes on some metres beyond, or beside it, up to 5 m (Tabuk 165, 26 Dec). It's as near as it gets, so that's it
                    local _, k, part = offRoute(route, p.x, p.z)
                    was.least = math.min(was.least or dd, dd)
                    local _, _, _, on = onRoute(route, k, part, 5)          -- (less than 5 m of its way left: it isn't to come round again)
                    if dd > was.least + 0.3 and (on or k) >= #route - 1 then
                        why = string.format('arrived, going on past its place, %.1f m from it', dd)
                    end
                end
            elseif d < 2 then why = 'arrived' end
            -- (leaving: DCS stops it beside the end of its way, up to 14 m off, and there it stood for a while - Oldenburg 42, 29 Dec)
            if not why and not final and d < (leaving and 15 or 8) and stopped >= (leaving and 1 or 2) / tick then why = string.format('stopped %.1f m short', d) end
            -- (not moved at all yet: DCS can take a while over that, above all just after the mission starts - 13 of
            -- the first 35 trucks were taken away before they'd set off; 24 Dec)
            if not why and stopped >= (timer.getTime() - t0 - stopped * tick < 2 and (opts.again and leaving and 9 or opts.still and 14 or 25) or 5) / tick then
                why = string.format('stuck %.0f m away', d)
                if kind == 'off' then S.runStuck = (S.runStuck or 0) + 1 end
            end
        end
        if why then
            if (was.most or 0) > 6 then
                S.runNotes = S.runNotes or {}; S.runNotes[string.format('its own way, up to %.0f m off', was.most)] = true
            end
            if final and (why:find('^arrived') or why:find('^stopped')) then
                pcall(trigger.action.groupStopMoving, g)   -- it stays: parked where it stopped
                sc.driving = nil
            else
                removeDriving()
            end
            if onEnd then onEnd(why) end
            return nil
        end
        return timer.getTime() + tick
    end, nil, timer.getTime() + tick)
    if not opts.again and not opts.hops and not opts.fromHere and not opts.still then trackVehicle(kind) end
    return true
end
-- Score of one drive, from where it actually went (trackVehicle): how near the jet's box it came
-- (its own body; from its centre less VEH_HALF where that isn't known), scenery/statics and other units along its
-- track, how often it was stuck, what it fell back to, whether it got where it was going.
-- One line per drive: 'GroundCrewCart: SCORE ...' (20 Dec - the automated test mission).
local VEH_HALF = 1.5
-- (Cart.testLabel: the auto-test's slot name, in the SCORE lines)
scoreRun = function(kind, pts, how, secs)
    local a = S.anchor
    if not a then return end
    local b = S.box or {}
    local gap, at = 1e9, nil
    local body = S.body
    for _, q in ipairs(pts) do
        local d = body and q[3] and q[1] * q[1] + q[2] * q[2] < 900 and Cart.bodyGap(q[1], q[2], q[3], body, b)
            or Cart.jetClear(q[1], q[2], b) - VEH_HALF
        if d < gap then gap, at = d, q end
    end
    -- (standing beside the jet, where it's meant to be, some are nearer than 1 m: MiG-15, 0.7 m from the wingtip)
    local first = pts[1]
    local beside = kind == 'off' and first and body and first[3] and Cart.bodyGap(first[1], first[2], first[3], body, b) or 9
    local nS, wS, nU, wU, lights = 0, nil, 0, nil, 0
    if #pts >= 2 then
        -- not the jet's own shelter: it stands under it, so every track starts 'inside' it (Sinai 01)
        nS, wS, _, lights = pathHits(a, pts, 1.2, nil, true)
        nU, wU = unitHits(a, pts, 0.5)
        -- (one that's taxiing is somewhere else by now: Nellis F20, 31 Dec, an F-14 let the truck by and then went on over its track)
        for _, o in ipairs(nU > 0 and Cart.traffic(150) or {}) do
            if o.onWay and tostring(wU) == o.T.t then nU, wU = 0, nil; S.runNotes = S.runNotes or {}; S.runNotes['met an aircraft'] = true; break end
        end
        for _, h in ipairs(_G.CommsBridge.testHits or {}) do      -- (the auto-test: destroyed, so not found above)
            if timer.getTime() - h.t <= (secs or 0) + 5 then
                local f, r = toFrame(a, h.x, h.z)
                for _, q in ipairs(pts) do
                    if (q[1] - f) ^ 2 + (q[2] - r) ^ 2 < 7 * 7 then nS, wS = nS + 1, 'destroyed: ' .. h.what; break end
                end
            end
        end
    end
    if kind == 'off' and how == 'gone' and (S.runNotes or {})['TIMED OUT'] then how = 'timed out before the end' end
    local settled = (kind == 'off' and how == 'gone') or (kind == 'in' and how == 'stopped')
    local verdict
    local short = kind == 'off' and Cart.hoseShort() or 0
    if short > 1.5 then verdict = string.format('FAIL (its hose %.0f m from the jet)', short)
    elseif kind == 'off' and S.cartHigh then verdict = string.format('FAIL (it stood %.1f m up, on a roof)', S.cartHigh)
    elseif #pts == 0 then verdict = 'NO TRACK'
    elseif gap < 0.3 then verdict = 'FAIL (touched the jet?)'
    elseif nS > 0 or nU > 0 then verdict = 'FAIL (hit something)'
    elseif not settled then verdict = 'FAIL (' .. how .. ')'
    elseif (S.runNotes or {})['SAFETY NET'] then verdict = 'WARN (the safety net stopped it)'
    elseif kind == 'in' and (S.runNotes or {})['TIMED OUT'] then verdict = 'WARN (put in its place before it got there)'
    elseif (S.runNotes or {})['INTO A COVERED STAND'] then verdict = 'WARN (its way out ends in another covered stand)'
    elseif (S.runNotes or {})['came back'] then verdict = 'WARN (it came back towards the jet)'
    elseif gap < math.min(1, beside - 0.15) or (S.runStuck or 0) > 0 then verdict = 'WARN'
    else verdict = 'PASS' end
    local notes = {}
    for k in pairs(S.runNotes or {}) do notes[#notes + 1] = k end
    table.sort(notes)
    if (lights or 0) > 0 then notes[#notes + 1] = 'over ' .. lights .. ' taxi light(s)' end
    env.info(string.format('GroundCrewCart: SCORE %s%s spot %s %s - %s: nearest the jet %.1f m%s, scenery %d%s, units %d%s, stuck %d, %s in %.0f s; %s',
        Cart.testLabel and ('[' .. Cart.testLabel .. '] ') or a.shown and ('[stand ' .. a.shown .. '] ') or '', tostring(a.airbase or a.base or '?'), tostring(a.spotIndex or '?'), kind, verdict,
        gap < 1e8 and gap or -1, at and string.format(' (at %.0f,%.0f)', at[1], at[2]) or '',
        nS, wS and (' (' .. tostring(wS) .. ')') or '', nU, wU and (' (' .. tostring(wU) .. ')') or '',
        S.runStuck or 0, how, secs or 0, #notes > 0 and table.concat(notes, ', ') or 'no fallback'))
    Cart.lastScore = string.format('%s, nearest the jet %.1f m, %s in %.0f s', verdict, gap < 1e8 and gap or -1, how, secs or 0)      -- (for a test by hand)
    Cart.logStood(a)
end
Cart.removeDriving, Cart.vehiclePose, Cart.canDrive, Cart.cartPose, Cart.drive = removeDriving, vehiclePose, canDrive, cartPose, drive
end

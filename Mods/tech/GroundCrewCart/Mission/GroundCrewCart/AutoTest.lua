-- AutoTest.lua - a part of GroundCrewCart.lua
-- Only loaded in a test mission (GroundCrewCart.lua).
-- The test missions: power on and off, twice, at every stand, many side by side; what's hit is noted.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.AutoTest = function(Cart)
Cart.testing = true                   -- (the detailed log)
local S; Cart.eachScene(function(new) S = new end)
local INST, OWN_PREFIX, dispatchLocal, env, playerUnit = Cart.take('INST OWN_PREFIX dispatchLocal env playerUnit')
local num, setting = Cart.take('num setting')   -- from Basics
local resetScene, trySetup = Cart.take('resetScene trySetup')   -- from Scene

-- Its own figures: a test mission sets others (CommsBridge.config.GroundCrewCart)
Cart.figures({
    autoTestCycles = 1,       -- extra on/off rounds before the last drive in and out
    autoTestAirfield = '*',   -- no player: every aircraft stand of this airfield ('*': of every airfield on the map), an uncontrolled jet put on each;
                              -- '' = the mission's slots instead
    autoTestJet = 'F-5E-3',   -- the jet put on them
    autoTestOnly = {},        -- just these stands, by airfield: { Kandahar = { 1, 4 }, ... } ({} = every one)
    autoTestSkip = {},        -- left out, by airfield
    autoTestPerField = 30,    -- at an airfield at once
    autoTestMax = 120,        -- on the map at once
    autoTestGap = 100,        -- metres at least between two running at an airfield
    autoTestGapMin = 60,      -- the tail: with fewer than autoTestShrinkBelow running and every stand left within the gap of a running one, the gap
    autoTestShrinkBelow = 20, -- shrinks to this (logged)
    autoTestStagger = 1,      -- seconds between starting one and the next
})

-- Automated test (setting autoTest = true, or user flag CommsBridgeAutoTest set in the mission):
-- power on, power off, power on, power off by itself once the scene is up - the messages handed
-- straight to this scene's handlers, no radio - waiting each time until it has settled. Every
-- drive is scored (SCORE lines, scoreRun). With a player in a jet: that jet. With no player
-- (spectator): every slot of the mission - uncontrolled jets ('(auto)' test missions) or a static
-- of each player slot's type - each its own scene, side by side.
-- For the test missions only (20 Dec).
local function say(t, d) pcall(trigger.action.outText, 'CommsBridge auto-test: ' .. t, d or 8) end
local function cycleSteps()
    local steps = {}
    for _ = 1, num('autoTestCycles') do
        steps[#steps + 1] = 'wMsgGroundCrewGroundPowerOn'
        steps[#steps + 1] = 'wMsgGroundCrewGroundPowerOff'
    end
    -- the first 'on' connects the parked scene; the off after it is the first drive-off; then the
    -- vehicle comes back (on) and leaves again (off)
    steps[#steps + 1] = 'wMsgGroundCrewGroundPowerOn'
    steps[#steps + 1] = 'wMsgGroundCrewGroundPowerOff'
    return steps
end
local function settledOn()
    return S.connected and not S.arriving and not S.awaitConnect and not S.driving and not S.cartAway
end
local function settledOff() return not S.connected and not S.driving end
-- one message to the scene, then `onDone` 3 s after it's been settled for 5; what: which step, for the log
local function runStep(label, name, what, onDone)
    Cart.testLabel, Cart.lastScore = label, nil
    env.info(string.format('GroundCrewCart: AUTOTEST %s step %s: %s', label, what, name))
    if INST.main then say(string.format('%s - step %s - %s', label, what, name:find('On$') and 'power on' or 'power off')) end
    dispatchLocal({ { id = 0, name = name, text = 'auto-test' } })
    local t0, waited, isOn = timer.getTime(), 0, name:find('On$') ~= nil
    local function check()
        local ok = isOn and settledOn() or (not isOn and settledOff())
        if ok then waited = waited + 1 else waited = 0 end
        if waited >= 5 then                           -- settled for 5 s
            timer.scheduleFunction(function() onDone() end, nil, timer.getTime() + 3)
            return nil
        end
        if timer.getTime() - t0 > (isOn and 300 or 240) then
            env.info(string.format('GroundCrewCart: AUTOTEST %s step %s did not settle in %.0f s - going on', label, what, timer.getTime() - t0))
            timer.scheduleFunction(function() onDone() end, nil, timer.getTime() + 3)
            return nil
        end
        return timer.getTime() + 1
    end
    timer.scheduleFunction(function() return check() end, nil, timer.getTime() + 2)
end
local function runCycle(label, onDone)
    local steps, i = cycleSteps(), 0
    local function nextStep()
        i = i + 1
        if i > #steps then onDone(); return end
        runStep(label, steps[i], i .. '/' .. #steps, nextStep)
    end
    nextStep()
end

-- By hand (CommsBridgeTest.byHand in a mission): every jet has its scene, and nothing drives until SPACE is pressed, then only
-- the one on the screen (29 Dec: 'if i have Balad 20 on screen only balad 20 will run if i press space'). A mission can't see the camera or a
-- key: the test hook does, and calls CommsBridge.testScreen twice a second (tools/CommsBridgeChain.lua).
-- CommsBridgeTest.about = { [airfield] = { [stand's number] = { text = what went wrong, way = 'off' or 'in', at = { x, z } } } }
local function handPicked()
    local stands, on, saidAt, flareAt = {}, nil, -100, -100
    local H = {}
    local function line(h)
        if h.busy then return h.busy end
        local next = h.there and 'the truck leaves' or 'the truck comes back'
        return 'SPACE: ' .. next .. ((h.there and 'off' or 'in') == h.about.way and '  <- the drive that went wrong' or '')
    end
    local function show(h)
        saidAt = timer.getTime()
        trigger.action.outText(string.format('%s  (%s; %d jets here)\nIn the night: %s\n%s%s\nF2: the next jet. %s', h.title, h.jet, #stands, h.about.text or '-',
            h.last and 'Just now: ' .. h.last .. '\n' or '', line(h), CommsBridgeTest.last and 'This is the last map.' or 'SHIFT+SPACE: the next map.'), 12, true)
    end
    function H.add(sp, title, jet, inst, label, about)
        local h = { x = sp.x, z = sp.z, title = title, jet = jet, inst = inst, label = label, about = about or {}, busy = 'the crew connect, a moment ...' }
        stands[#stands + 1] = h
        inst.step(label, 'wMsgGroundCrewGroundPowerOn', 'by hand', function() h.there, h.busy = true, nil; if on == h then show(h) end end)
    end
    -- SPACE: the next drive of the one on the screen
    local function go(h)
        if h.busy then show(h); return end
        local leaves = h.there
        h.busy, h.last = leaves and 'the truck is leaving ...' or 'the truck is on its way ...', nil
        env.info(string.format('GroundCrewCart: AUTOTEST by hand: %s, %s', h.title, leaves and 'leaves' or 'comes back'))
        show(h)
        h.inst.step(h.label, leaves and 'wMsgGroundCrewGroundPowerOff' or 'wMsgGroundCrewGroundPowerOn', 'by hand', function()
            h.there, h.busy, h.last = not leaves, nil, h.inst.last()
            if on == h then show(h) end
        end)
    end
    -- x, z: where the camera is; ax, az: which way it looks (flat, any length); pressed: SPACE since the last time
    function H.screen(x, z, ax, az, pressed)
        local best, least = nil, nil
        local L = math.sqrt(ax * ax + az * az)
        for _, h in ipairs(stands) do
            local dx, dz = h.x - x, h.z - z
            local d = math.sqrt(dx * dx + dz * dz)
            if d < 1500 then
                -- (the nearest, and what's in the middle of the picture before what's at its edge or behind)
                local off = d > 5 and L > 0.05 and math.deg(math.acos(math.max(-1, math.min(1, (dx * ax + dz * az) / (d * L))))) or 0
                local c = (d + 20) * (1 + off / 30)
                if not least or c < least then best, least = h, c end
            end
        end
        if best ~= on then on = best; if on then show(on) end
        elseif on and timer.getTime() - saidAt > 10 then show(on) end
        if pressed and on then go(on) end
        if on and on.about.at and timer.getTime() - flareAt >= 10 then
            flareAt = timer.getTime()
            local p = on.about.at
            pcall(trigger.action.signalFlare, { x = p[1], y = land.getHeight({ x = p[1], y = p[2] }) + 0.2, z = p[2] }, trigger.flareColor.Green, 0)
        end
        return on and on.title
    end
    _G.CommsBridge.testScreen = H.screen
    return H
end

-- ready for the cycle: the scene is up and (where there is one) its taxi network has come;
-- 'skip' where there is no scene. The request for the network is made again until it comes:
-- the hook takes one request at a time, and side by side they come at once.
local function readyState()
    local an = S.anchor
    if not an then pcall(trySetup); return nil end
    if an.rule == 'hangar' or an.rule == 'carrier' or an.noScene then return 'skip', tostring(an.rule) end
    if not S.done then return nil end
    if an.taxiN then
        local lines = CommsBridge.taxiLines and CommsBridge.taxiLines[an.taxiN]
        if type(lines) ~= 'table' then
            pcall(trigger.action.setUserFlag, 'CommsBridgeTaxiWant', an.taxiN)
            return nil
        end
    end
    return 'ready'
end

-- the mission's slots: player slots (a static is put there) or uncontrolled jets (used as they are)
local function missionSlots()
    local out = {}
    pcall(function()
        for _, side in pairs(env.mission.coalition) do
            for _, c in ipairs(side.country or {}) do
                for _, cat in ipairs({ 'plane', 'helicopter' }) do
                    for _, g in ipairs((c[cat] and c[cat].group) or {}) do
                        local u = g.units and g.units[1]
                        if u and (u.skill == 'Client' or u.skill == 'Player' or g.uncontrolled) then
                            out[#out + 1] = { name = tostring(g.name), type = u.type, x = u.x, y = u.y,
                                              heading = u.heading or 0, country = c.id, cat = cat,
                                              unit = g.uncontrolled and u.name or nil }
                        end
                    end
                end
            end
        end
    end)
    table.sort(out, function(p, q) return p.name < q.name end)
    return out
end
local function slotJet(sl, k)
    if sl.spawn then local u, err = sl.spawn(); return u, nil, err end
    if sl.unit then return Unit.getByName(sl.unit), nil end
    local name = OWN_PREFIX .. 'TestJet_' .. k
    local ok, err = pcall(Cart.addStaticObject, sl.country, {
        name = name, type = sl.type, category = sl.cat == 'helicopter' and 'Helicopters' or 'Planes',
        x = sl.x, y = sl.y, heading = sl.heading, dead = false })
    return ok and StaticObject.getByName(name), name, err
end

-- all slots at once, each its own scene, started a few seconds apart
local function runSlotsParallel(slots, onAll)
    local left, started, insts = #slots, 0, {}
    env.info(string.format('GroundCrewCart: AUTOTEST - no player: %d slots side by side', #slots))
    if not onAll then say(string.format('no player - testing %d slots side by side', #slots), 10) end
    local function oneDone(label, why)
        left = left - 1
        env.info(string.format('GroundCrewCart: AUTOTEST %s finished (%s) - %d to go', label, why, left))
        if left == 0 then
            if onAll then onAll(insts); return end
            env.info('GroundCrewCart: AUTOTEST done (' .. #slots .. ' slots) - see the SCORE lines')
            say('done - SCORE lines in dcs.log', 15)
        end
    end
    for k, sl in ipairs(slots) do
        timer.scheduleFunction(function()
            local jet, _, err = slotJet(sl, k)
            if not jet then
                env.info(string.format('GroundCrewCart: AUTOTEST slot %s (%s): no jet (%s) - skipped', sl.name, tostring(sl.type), tostring(err)))
                oneDone(sl.name, 'no jet')
                return
            end
            local tag = sl.tag or ('_T' .. k)
            local inst = Cart.makeInstance({ tag = tag, jet = jet }).test
            insts[#insts + 1] = inst
            env.info(string.format('GroundCrewCart: AUTOTEST slot %d/%d %s (%s) - scene %s', k, #slots, sl.name, tostring(sl.type), tag))
            local tries = 0
            local function wait()
                tries = tries + 1
                local st, why = inst.ready()
                if st == 'skip' then
                    env.info(string.format('GroundCrewCart: AUTOTEST slot %s: no scene here (%s) - skipped', sl.name, why))
                    oneDone(sl.name, 'no scene')
                    return nil
                end
                if st == 'ready' then
                    inst.cycle(sl.name, function() oneDone(sl.name, 'cycle done') end)
                    return nil
                end
                if tries > 60 then
                    env.info('GroundCrewCart: AUTOTEST slot ' .. sl.name .. ': not ready in 60 s - skipped')
                    oneDone(sl.name, 'not ready')
                    return nil
                end
                return timer.getTime() + 1
            end
            timer.scheduleFunction(function() return wait() end, nil, timer.getTime() + 2)
        end, nil, timer.getTime() + 3 * (k - 1) + 1)
    end
end

-- Every aircraft stand of an airfield, or of every airfield on the map (autoTestAirfield = '*';
-- 21 Dec: 'pick the most complex airfield', then 'all airfields, 20 per field at a time'): an
-- uncontrolled jet (autoTestJet) put on each stand by DCS itself (so it faces as the stand does),
-- each its own scene, the cycle run, then the jet and scene cleared. A rolling pool: up to
-- autoTestPerField at an airfield and autoTestMax on the map at once, no two running at an airfield
-- nearer than autoTestGap m, started one every autoTestStagger s.
local spawnWays, spawnWay = { 'number', 'name', 'text' }, nil
local function spawnJet(ab, sp, gname, jetType)
    -- DCS honours the stand only with the right fields; the ways tried, the one that worked kept
    -- (Kandahar 21 Dec: parking_id = the number put every jet elsewhere)
    local p = sp.vTerminalPos
    local alt = land.getHeight({ x = p.x, y = p.z })
    local lastErr
    for _, way in ipairs(spawnWays) do
        if not spawnWay or spawnWay == way then
            local gn = gname .. (way == spawnWays[1] and '' or ('_' .. way))
            local unit = { name = gn, type = jetType, skill = 'Average', x = p.x, y = p.z, alt = alt,
                heading = 0, payload = { pylons = {}, fuel = 1000, flare = 0, chaff = 0, gun = 100 },
                callsign = { 1, 1, 1 }, onboard_num = '01' }
            if way == 'number' then unit.parking = sp.Term_Index
            elseif way == 'name' then unit.parking = sp.Term_Index; unit.parking_id = sp.Term_Name or tostring(sp.Term_Index)
            else unit.parking = tostring(sp.Term_Index) end
            local g = {
                name = gn, task = 'Nothing', uncontrolled = true,
                route = { points = { { type = 'TakeOffParking', action = 'From Parking Area', airdromeId = ab:getID(),
                    x = p.x, y = p.z, alt = alt, alt_type = 'BARO', speed = 0, ETA = 0, ETA_locked = true, speed_locked = true,
                    task = { id = 'ComboTask', params = { tasks = {} } } } } },
                units = { unit },
            }
            local ok, err = pcall(Cart.addGroup, country.id.USA, Group.Category.AIRPLANE, g)
            local u = ok and Unit.getByName(gn)
            if u then
                local up = u:getPoint()
                local d = math.sqrt((up.x - p.x) ^ 2 + (up.z - p.z) ^ 2)
                if d <= 20 then
                    if not spawnWay then
                        spawnWay = way
                        env.info('GroundCrewCart: AUTOTEST jets go on their stands with parking as ' .. way)
                    end
                    return u, gn
                end
                pcall(function() u:getGroup():destroy() end)
                lastErr = string.format('DCS put it %.0f m from the stand (parking as %s)', d, way)
            else
                lastErr = tostring(err or 'not spawned') .. ' (parking as ' .. way .. ')'
            end
        end
    end
    return nil, nil, lastErr
end

local function testAirfields()
    local want = setting('autoTestAirfield')
    if type(want) ~= 'string' or want == '' then return nil end
    want = want:lower()
    local all, exact, part = {}, nil, nil                -- (the name exactly first: Kandahar, not Kandahar_Heli)
    for _, ab in ipairs(world.getAirbases() or {}) do
        local ok, n, cat = pcall(function() return ab:getName(), ab:getDesc().category end)
        if ok and n and cat == Airbase.Category.AIRDROME then
            all[#all + 1] = ab
            if n:lower() == want then exact = ab end
            if not part and n:lower():find(want, 1, true) then part = ab end
        end
    end
    if want == '*' then return #all > 0 and all or nil end
    if exact or part then return { exact or part } end
    return nil
end

-- what the vehicles hit: an object that's destroyed is rubble by the time the drive is scored, and no
-- longer found (Creech 43 - 22 Dec)
local function watchHits()
    if _G.CommsBridge.testHits then return end
    _G.CommsBridge.testHits = {}
    local E = world.event or {}
    world.addEventHandler({ onEvent = function(_, e)
        pcall(function()
            if not e or not (e.id == (E.S_EVENT_HIT or 2) or e.id == (E.S_EVENT_DEAD or 8)) then return end
            local o = e.id == (E.S_EVENT_HIT or 2) and e.target or e.initiator
            if not o then return end
            local okN, nm = pcall(function() return o:getName() end)
            local okT, tp = pcall(function() return o:getTypeName() end)
            local p = o:getPoint()
            if not p then return end
            local what = (okT and tostring(tp) or '?') .. (e.id == (E.S_EVENT_HIT or 2) and ' hit' or ' destroyed')
            table.insert(_G.CommsBridge.testHits, { x = p.x, z = p.z, t = timer.getTime(), what = what })
            if #_G.CommsBridge.testHits <= 200 then
                env.info(string.format('GroundCrewCart: AUTOTEST something was %s (%s) at %.0f,%.0f', what, okN and tostring(nm) or '?', p.x, p.z))
            end
            -- a row of cars across Boulder City 3 never shows in the search for scenery before it's hit:
            -- what are they, and does anything see the ones still standing?
            _G.CommsBridge.testProbes = (_G.CommsBridge.testProbes or 0) + 1
            if _G.CommsBridge.testProbes <= 6 then
                local out = {}
                pcall(function() out[#out + 1] = 'category ' .. tostring(Object.getCategory(o)) end)
                pcall(function() local b = o:getDesc().box; out[#out + 1] = string.format('box %.1fx%.1fx%.1f', b.max.x - b.min.x, b.max.z - b.min.z, b.max.y - b.min.y) end)
                local gy = land.getHeight({ x = p.x, y = p.z })
                out[#out + 1] = string.format('%.1f m up', p.y - gy)
                for cn, cv in pairs(Object.Category) do
                    pcall(function()
                        local names = {}
                        world.searchObjects({ cv }, { id = world.VolumeType.SPHERE, params = { point = { x = p.x, y = gy, z = p.z }, radius = 15 } },
                            function(q)
                                local okQ, tq = pcall(function() return q:getTypeName() end)
                                if #names < 12 then names[#names + 1] = okQ and tostring(tq) or '?' end
                                return true
                            end)
                        if #names > 0 then out[#out + 1] = tostring(cn) .. ': ' .. table.concat(names, ' ') end
                    end)
                end
                pcall(function()
                    local zs = Disposition.getSimpleZones({ x = p.x, y = gy, z = p.z }, 15, 2, 5)
                    local s = {}
                    for i, z in ipairs(zs or {}) do s[i] = string.format('%.0f,%.0f', z.x or 0, z.y or z.z or 0) end
                    out[#out + 1] = 'clear zones ' .. #s .. ' ' .. table.concat(s, ' ')
                end)
                env.info('GroundCrewCart: AUTOTEST probe: ' .. table.concat(out, '; '))
            end
        end)
    end })
end

local function runAirfields(abs)
    watchHits()
    -- (a mission can say which jet, and only every so many stands: CommsBridgeTest = { jet = 'MiG-21Bis', every = 3 };
    -- and which stands, instead of autoTestOnly and autoTestSkip: only = { [airfield] = { numbers } or true }, skip = { ... })
    -- (or a jet for each stand, by its number: jets = { [airfield] = { [22] = 'MiG-21Bis' } })
    local jetType = type(CommsBridgeTest) == 'table' and CommsBridgeTest.jet or setting('autoTestJet') or 'F-5E-3'
    local jets = type(CommsBridgeTest) == 'table' and CommsBridgeTest.jets or {}
    local hand = type(CommsBridgeTest) == 'table' and CommsBridgeTest.byHand and handPicked()
    local every = type(CommsBridgeTest) == 'table' and tonumber(CommsBridgeTest.every) or 1
    -- (the limits are read again at each start: with live settings they can be changed mid-run)
    local perField, maxAll, gap, stagger, gapMin, shrinkBelow
    local function limits()
        perField = math.max(1, num('autoTestPerField'))
        maxAll = math.max(1, num('autoTestMax'))
        gap = num('autoTestGap')
        stagger = math.max(1, num('autoTestStagger'))
        gapMin = math.min(gap, num('autoTestGapMin'))
        shrinkBelow = num('autoTestShrinkBelow')
        if hand then gap, gapMin = 0, 0 end                -- (all there at once, each waits for its turn)
    end
    limits()
    local fields, total = {}, 0
    local mission = type(CommsBridgeTest) == 'table' and CommsBridgeTest or {}
    local skipAll = mission.skip or setting('autoTestSkip')   -- { [airfield] = { stand numbers already tested } }
    for _, ab in ipairs(abs) do
        local spots = {}
        local skip = {}
        if type(skipAll) == 'table' and type(skipAll[ab:getName()]) == 'table' then
            for _, n in ipairs(skipAll[ab:getName()]) do skip[tonumber(n)] = true end
        end
        -- (autoTestOnly: { [airfield] = { stand numbers } } - just those, every other airfield left out)
        local onlyAll = mission.only or setting('autoTestOnly')
        local only
        if type(onlyAll) == 'table' and next(onlyAll) and onlyAll[ab:getName()] ~= true then
            only = {}
            for _, n in ipairs(type(onlyAll[ab:getName()]) == 'table' and onlyAll[ab:getName()] or {}) do only[tonumber(n)] = true end
        end
        for _, sp in ipairs(ab:getParking() or {}) do
            -- (not runway spots, not helicopter-only ones, not those already tested)
            if sp.Term_Type ~= 16 and sp.Term_Type ~= 40 and sp.vTerminalPos and not skip[sp.Term_Index]
                and (not only or only[sp.Term_Index]) then spots[#spots + 1] = sp end
        end
        if every > 1 then
            local some = {}
            for i = 1, #spots, every do some[#some + 1] = spots[i] end
            spots = some
        end
        if #spots > 0 then
            fields[#fields + 1] = { ab = ab, name = ab:getName(), left = spots, active = {}, done = 0, n = #spots }
            total = total + #spots
        end
    end
    env.info(string.format('GroundCrewCart: AUTOTEST %d airfield(s), %d aircraft stands: up to %d at an airfield, %d in all, %.0f m apart, %s',
        #fields, total, perField, maxAll, gap, jetType))
    if not hand then say(string.format('%d airfield(s), %d stands - up to %d at once', #fields, total, maxAll), 15) end
    local running, finished, serial, t0, lastNote = 0, 0, 0, timer.getTime(), 0
    local function d2(a, b) return (a.x - b.x) ^ 2 + (a.z - b.z) ^ 2 end
    -- the stand at this field furthest from those running there (at least gap away), or nil
    local function pick(f, g)
        g = g or gap
        local bi, bm
        for i, sp in ipairs(f.left) do
            local m = math.huge
            for _, a in pairs(f.active) do
                local d = d2(sp.vTerminalPos, a)
                if d < m then m = d end
            end
            if m >= g * g and (not bm or m > bm) then bi, bm = i, m end
        end
        return bi and table.remove(f.left, bi) or nil
    end
    local function finish(f, key, gname, inst, label, why)
        env.info(string.format('GroundCrewCart: AUTOTEST %s finished (%s)', label, why))
        if gname then pcall(function() Group.getByName(gname):destroy() end) end      -- (the jet first, then the scene)
        timer.scheduleFunction(function()
            if inst and inst.reset then pcall(inst.reset, 'auto-test: stand done') end
            f.active[key] = nil
            f.done = f.done + 1
            running = running - 1
            finished = finished + 1
        end, nil, timer.getTime() + 1)
    end
    local function start(f, sp, near)
        serial = serial + 1
        local k = serial
        local key = 's' .. k
        f.active[key] = sp.vTerminalPos
        running = running + 1
        -- (its number in the game where it has one - 26 Dec; the scripts' own, #87, where it hasn't)
        local shown = Cart.shownAt(f.net, sp.vTerminalPos.x, sp.vTerminalPos.z)
        local label = string.format('%s spot %s (type %s)%s', f.name, tostring(sp.Term_Index), tostring(sp.Term_Type), shown and ' (stand ' .. shown .. ')' or '')
        local jet, gname, err = spawnJet(f.ab, sp,
            string.format('%s %s - T%d', f.name, shown or '#' .. tostring(sp.Term_Index), k), (jets[f.name] or {})[sp.Term_Index] or jetType)  -- its stand, for the info bar (22 Dec); not OWN_PREFIX: the others must see it
        if not jet then
            env.info(string.format('GroundCrewCart: AUTOTEST slot %s: no jet (%s) - skipped', label, tostring(err)))
            finish(f, key, nil, nil, label, 'no jet')
            return
        end
        local inst = Cart.makeInstance({ tag = '_T' .. k, jet = jet }).test
        local jp = jet:getPoint()
        local jh = 0
        pcall(function() local o = jet:getPosition().x; jh = math.deg(math.atan2(o.z, o.x)) % 360 end)
        -- the test jet itself stays where it is, always: said so if one ever moves (Vuojarvi, 23 Dec: 
        -- saw one drive out next to T879, or so it looked)
        local far = 0
        timer.scheduleFunction(function()
            local okP, q, v = pcall(function() local e = jet:isExist() and jet:getPoint(); return e or nil, e and jet:getVelocity() end)
            if not okP or not q then return nil end
            local d = math.sqrt((q.x - jp.x) ^ 2 + (q.z - jp.z) ^ 2)
            if d > far + 2 then
                far = d
                env.info(string.format('GroundCrewCart: AUTOTEST JET MOVED: T%d, %s, %.0f m from its stand, %.0f km/h', k, label, d,
                    v and math.sqrt(v.x * v.x + v.z * v.z) * 3.6 or -1))
            end
            return timer.getTime() + 2
        end, nil, timer.getTime() + 2)
        env.info(string.format('GroundCrewCart: AUTOTEST slot %s - scene _T%d (%d running) at %.1f,%.1f heading %.1f, %.1f m up%s', label, k, running, jp.x, jp.z, jh,
            jp.y - land.getHeight({ x = jp.x, y = jp.z }),      -- (Ramat David 88: only ground to be seen where the jet is; 24 Dec)
            near and string.format(' - gap shrunk: %.0f m from the nearest running', near) or ''))
        local tries = 0
        local function wait()
            tries = tries + 1
            -- DCS takes the jet away again at an airfield the mission's file doesn't list: 12 of Nevada's 16
            -- were tested, twice, without a jet (there was none at Henderson, 22 Dec)
            local okE, there = pcall(function() return jet:isExist() end)
            if not okE or not there then
                env.info(string.format('GroundCrewCart: AUTOTEST slot %s: NO JET - DCS took it away again (is the airfield in the mission file?) - skipped', label))
                finish(f, key, gname, inst, label, 'no jet')
                return nil
            end
            local st, why = inst.ready()
            if st == 'skip' then
                env.info(string.format('GroundCrewCart: AUTOTEST slot %s: no scene here (%s) - skipped', label, why))
                finish(f, key, gname, inst, label, 'no scene')
                return nil
            end
            if st == 'ready' and hand then
                local about = ((CommsBridgeTest.about or {})[f.name] or {})[sp.Term_Index]
                hand.add(jp, f.name .. ' ' .. (shown or '#' .. tostring(sp.Term_Index)), jet:getTypeName(), inst, label, about)
                return nil
            end
            if st == 'ready' then
                inst.cycle(label, function() finish(f, key, gname, inst, label, 'cycle done') end)
                return nil
            end
            if tries > 90 then
                env.info('GroundCrewCart: AUTOTEST slot ' .. label .. ': not ready in 90 s - skipped')
                finish(f, key, gname, inst, label, 'not ready')
                return nil
            end
            return timer.getTime() + 1
        end
        timer.scheduleFunction(function() return wait() end, nil, timer.getTime() + 2)
    end
    -- the stands' numbers come with an airfield's taxi lines: those asked for first, one airfield at a time (the bridge takes one request at a
    -- time), 10 s at most; true: they're here, or they won't come
    local function numbered(f)
        if f.net == nil then
            local idx, p = CommsBridge.taxiIndex, f.left[1] and f.left[1].vTerminalPos
            if type(idx) ~= 'table' or not p then f.net = false else f.net = Cart.netAt(idx, p.x, p.z) end
        end
        if not f.net or CommsBridge.taxiLines and CommsBridge.taxiLines[f.net] or (f.asked or 0) >= 10 / stagger then return true end
        return false
    end
    local function tick()
        local leftAll = 0
        for _, f in ipairs(fields) do leftAll = leftAll + #f.left end
        if leftAll == 0 and running == 0 then
            env.info(string.format('GroundCrewCart: AUTOTEST done - %d airfield(s), %d stands in %.0f min - see the SCORE lines',
                #fields, total, (timer.getTime() - t0) / 60))
            say('done - SCORE lines in dcs.log', 30)
            pcall(trigger.action.setUserFlag, 'CommsBridgeAutoTestDone', 1)       -- (a mission can load the next one on this)
            return nil
        end
        if timer.getTime() - lastNote >= 60 and not hand then
            lastNote = timer.getTime()
            env.info(string.format('GroundCrewCart: AUTOTEST progress: %d of %d stands done, %d running, %.0f min, the scripts\' memory %.0f MB',
                finished, total, running, (timer.getTime() - t0) / 60, (collectgarbage and collectgarbage('count') or 0) / 1024))
            say(string.format('%d of %d stands done, %d running', finished, total, running), 10)
        end
        local was = maxAll .. '/' .. perField
        limits()
        if maxAll .. '/' .. perField ~= was then
            env.info(string.format('GroundCrewCart: AUTOTEST limits now %d in all, %d at an airfield', maxAll, perField))
        end
        if running < maxAll then
            -- the airfield with the most stands left that has room (and a stand far enough away)
            table.sort(fields, function(a, b) return #a.left > #b.left end)
            local started, asks = false, nil
            for _, f in ipairs(fields) do
                if #f.left > 0 and not asks and not numbered(f) then
                    asks, f.asked = f, (f.asked or 0) + 1
                    pcall(trigger.action.setUserFlag, 'CommsBridgeTaxiWant', f.net)
                end
            end
            for _, f in ipairs(fields) do
                local nActive = 0
                for _ in pairs(f.active) do nActive = nActive + 1 end
                if #f.left > 0 and nActive < perField and numbered(f) then
                    local sp = pick(f)
                    if sp then start(f, sp); started = true; break end
                end
            end
            -- the tail: few running, and every stand left is within the gap of a running one -
            -- the gap shrinks (to autoTestGapMin) for the stand furthest from them (21 Dec:
            -- 140 of 155 done, 5 running, the rest waiting on their neighbours in hangar rows)
            if not started and running < shrinkBelow and gapMin < gap then
                for _, f in ipairs(fields) do
                    local nActive = 0
                    for _ in pairs(f.active) do nActive = nActive + 1 end
                    if #f.left > 0 and nActive < perField and numbered(f) then
                        local sp = pick(f, gapMin)
                        if sp then
                            local m = math.huge
                            for _, a in pairs(f.active) do m = math.min(m, d2(sp.vTerminalPos, a)) end
                            start(f, sp, math.sqrt(m))
                            break
                        end
                    end
                end
            end
        end
        return timer.getTime() + stagger
    end
    timer.scheduleFunction(function() return tick() end, nil, timer.getTime() + 1)
end

-- what to do from now on, once a second, tries: how many seconds it's been waited for already (GroundCrewCart.lua)
local function autoTest(tries)
    tries = tries - 1
    return function()
        tries = tries + 1
        if S.anchor and S.done then
            env.info('GroundCrewCart: AUTOTEST starting in 10 s (the player\'s jet)')
            say('starting in 10 s')
            timer.scheduleFunction(function()
                runCycle('player jet', function()
                    env.info('GroundCrewCart: AUTOTEST done - see the SCORE lines')
                    say('done - SCORE lines in dcs.log', 15)
                end)
            end, nil, timer.getTime() + 10)
            return nil
        end
        if tries >= 20 and not playerUnit() then
            local abs = testAirfields()
            if abs then runAirfields(abs); return nil end
            local slots = missionSlots()
            runSlotsParallel(slots)
            return nil
        end
        if tries > 120 then env.info('GroundCrewCart: AUTOTEST - no scene set up in 2 minutes'); return nil end
        return timer.getTime() + 1
    end
end

-- for GroundCrewCart.lua; test: what the auto-test does with another stand's scene
Cart.autoTest = autoTest
Cart.test = { cycle = runCycle, step = runStep, ready = readyState, last = function() return Cart.lastScore end, reset = function(why) INST.dead = true; resetScene(why) end }
end

-- Scene.lua - a part of GroundCrewCart.lua
-- What happens when: the ground crew's messages, requests held until the truck is there, taxiing, a new jet, changed
-- settings.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Scene = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local CONNECTED_NAME, INST, PARKED_NAME, env, newScene = Cart.take('CONNECTED_NAME INST PARKED_NAME env newScene')
local num, on, playerUnit, setting, size = Cart.take('num on playerUnit setting size')   -- from Basics
local fallbacksOf, inOwnPath, objects, placeState = Cart.take('fallbacksOf inOwnPath objects placeState')
local relayout, removeAll, removeState, removeStatic, swap = Cart.take('relayout removeAll removeState removeStatic swap')
local towObject = Cart.take('towObject')   -- from Placing
local taxiAsk = Cart.take('taxiAsk')   -- from Taxiways
local canDrive, removeDriving, vehiclePose = Cart.take('canDrive removeDriving vehiclePose')   -- from Driving
local driveOff = Cart.take('driveOff')   -- from Leaving
local connectNow, driveIn = Cart.take('connectNow driveIn')   -- from Arriving

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    recheckInterval = 10,     -- seconds between looks for aircraft arriving next door (0 = only at the start)
    taxiSpeed = 1,
    -- in the settings too
    holdGroundPower = true, holdMessage = "Ground Crew: ground power requested - it's on the way",
    holdGroundAir = true, holdAirMessage = "Ground Crew: ground air requested - it's on the way",
})

local function update(msg)
    if S.anchor and (S.anchor.rule == 'hangar' or S.anchor.rule == 'carrier' or S.anchor.noScene) then return end
    local want = S.airOn or S.powerOn or S.asked
    if want and not S.connected then
        S.connected = true
        S.runStuck, S.runNotes = 0, {}
        local back = false
        if S.cartAway then
            -- still driving off: it is taken away and a fresh one drives in as normal (turning it
            -- round took a long way round, through whatever was in its path - 15 Dec)
            -- (a tow vehicle driving off turns round: it is the same unit either way)
            local wait = S.driving == 'off'
            S.passing = nil
            local function come()                               -- (true: in place already; false: on its way, or no scene; nil: it waits for an aircraft)
                local how = driveIn()
                if how == 'waits' then return nil end
                if how then return false end                    -- no way in: back in place at once
                removeDriving()
                if Cart.overPlace() then                       -- (not under an aircraft)
                    timer.scheduleFunction(Cart.onceClear(function() S.cartAway = false; placeState('connected'); placeState('always') end), nil, timer.getTime() + 1)
                    return false
                end
                S.cartAway = false
                env.info('GroundCrewCart: ' .. (S.summoned and 'the cart is just there (no driveIn for this type)' or 'the truck is back in place'))
                return true
            end
            local function inAMoment()
                -- (the last one) goes, and another comes once it has: turned round it took an old way, round beside the jet - in
                -- a shelter through its wall (offline, 24 Dec). Or once the aircraft taxiing by its way has gone. A held request waits for it (placing)
                local sc, t0 = S, timer.getTime()
                S.placing, S.comeGen = true, (S.comeGen or 0) + 1
                local gen = S.comeGen
                if wait then env.info('GroundCrewCart: the last one is still leaving - another comes once it has gone') end
                timer.scheduleFunction(function()
                    if sc ~= S or gen ~= S.comeGen then return nil end
                    if not S.connected or S.anchor.taxiing then S.placing = nil; return nil end      -- (not wanted any more)
                    local out = timer.getTime() - t0 >= 150
                    if S.driving == 'off' and not out then wait = true; return timer.getTime() + 1 end
                    if S.driving == 'off' then removeDriving() end
                    if wait then wait = false; return timer.getTime() + 1.5 end  -- (a moment after it's gone)
                    if Cart.givesWay() then return timer.getTime() + 1 end
                    S.placing = nil
                    local there = come()
                    if there == nil then S.placing = true; return timer.getTime() + 1 end
                    if there then placeState('connected'); placeState('always') end
                    return nil
                end, nil, timer.getTime() + 1)
            end
            if not wait then back = come() end
            if wait or back == nil then inAMoment() end
        end
        local keep = fallbacksOf('connected')
        swap(function() removeState('parked', keep) end, function()
            placeState('connected')
            if back then placeState('always') end    -- the crew who left with the truck
        end)
        env.info(string.format('GroundCrewCart: %s (%s)', S.mode == 'crew' and 'crew to start positions' or 'connected', msg.name))
    elseif not want and S.connected then
        S.connected = false
        S.runStuck, S.runNotes = 0, {}
        if S.arriving or S.awaitConnect then         -- still standing with its arm stowed, crew out
            S.arriving, S.awaitConnect, S.supplyHeld, S.supplyReplied = false, false, nil, nil
            removeState('parked')
        end
        local sc, waited = S, false
        S.passing, S.leaveGen = nil, (S.leaveGen or 0) + 1
        local gen = S.leaveGen
        local leave
        -- It looks before it pulls out: that's across the taxiway, and what an F-5 couldn't stop for (31 Dec). Till then they stand by
        local function inAMoment()
            waited = true
            placeState('parked')
            timer.scheduleFunction(function()
                if sc ~= S or S.connected or S.leaveGen ~= gen or S.anchor.taxiing then return nil end
                if S.aside or Cart.givesWay() then return timer.getTime() + 1 end
                leave()
                return nil
            end, nil, timer.getTime() + 1)
        end
        leave = function()
            if sc ~= S or S.connected then return end
            local from = S.driving == 'in' and vehiclePose() or nil   -- on its way in: turn it back
            local gone
            if S.driving == 'off' and S.cartAway then                -- (leaving still: it goes on)
            elseif S.cartAway and not S.driving then                 -- (it hadn't come yet: it was waiting for an aircraft)
            elseif S.aside then inAMoment(); return
            else gone = driveOff(from) end
            if gone == 'waits' then inAMoment(); return end
            if gone then
                S.cartAway = true
                if waited then removeState('parked') end
                removeState('always')
                -- and any parked crew kept in place of a connected one the roof left out (Nellis
                -- SHADER_03: one stayed behind when the truck left - 16 Dec)
                for _, o in ipairs(objects()) do
                    if o.crew and o.state == 'parked' then removeStatic(o.name) end
                end
            elseif gone == false and S.cartAway then -- couldn't turn it back: parked in place
                removeDriving()
                S.cartAway = false
                placeState('always')
            end
            placeState('parked')                     -- without the cart (and the crew) if it drove off
        end
        swap(function() removeState('connected') end, leave)
        env.info(string.format('GroundCrewCart: %s (%s)', S.mode == 'crew' and 'crew standing by' or 'parked', msg.name))
    end
end

-- Power or air asked for somewhere new - landed and parked, taxied to another spot, or after an
-- air start: the scene is rebuilt around the jet with the truck away, and it is summoned (it
-- drives in; a cart without driveIn just appears). At the mission's start spot it is simply there.
local resetScene, trySetup
local function summonNeeded()
    local u = playerUnit()
    if not u then return false end
    local ok, p = pcall(function()
        if u:inAir() then return nil end
        local v = u:getVelocity()
        if math.sqrt(v.x * v.x + v.z * v.z) > 1 then return nil end
        return u:getPoint()
    end)
    if not ok or not p then return false end
    local a = S.anchor
    -- the truck is away and asked back to the same spot: the scene is laid out afresh, so it fits
    -- whoever is parked round the jet now (16 Dec)
    if a and not a.taxiing and S.cartAway and S.done and not S.driving and not S.connected then return true, 'fresh' end
    if a and not a.taxiing and (p.x - a.x) ^ 2 + (p.z - a.z) ^ 2 < 15 * 15 then return false end
    if not a and (S.settingUp or S.done) then return false end
    return true
end
local function summon()
    local need, how = summonNeeded()
    if not need then return false end
    local a = S.anchor
    local air, power, offEnd, outside, bad = S.airOn, S.powerOn, S.offEnd, S.outside, a and a.cartBad
    resetScene(how == 'fresh' and 'the truck is called back - laid out afresh'
        or a and 'the jet has parked somewhere new' or 'the jet has landed and parked')
    S.airOn, S.powerOn = air, power
    -- (and outside the roof again, if that's where the truck stood: asked back, it was put in its usual place, on
    -- top of the tent - Bagram 50, 24 Dec - and left from the ground below that, on the jet)
    if how == 'fresh' then S.offEnd, S.outside, S.placeBad = offEnd, outside, bad end
    S.cartAway, S.summoned = true, true
    env.info('GroundCrewCart: summoned - the scene is set up here, and the truck comes')
    trySetup(true)
    return true
end

-- Holding ground power and air requests (with the bridge's hook): they come on when the truck
-- is in place with its arm out, not as soon as they are asked for. The flags
-- CommsBridge<Power|Air>Hold say whether a request now would bring a truck driving in (or one
-- is already on its way); while one is 1 the hook holds that request and tells us
-- (CommsBridgeHeld); the truck drives in, and CommsBridge<Power|Air>Release sends it on. Anything
-- else - no truck to drive in, the drive ends without arriving, a new scene - releases it too,
-- so nothing is lost; the hook also lets it go on its own if we don't answer (5 s) or it is held
-- too long (300 s).
local KINDS = {
    power = { flag = 'Power', setting = 'holdGroundPower', state = 'powerOn', name = 'ground power',
              text = 'holdMessage' },
    air   = { flag = 'Air',   setting = 'holdGroundAir',   state = 'airOn',   name = 'ground air',
              text = 'holdAirMessage' },
}

-- a truck is on its way (or has just stopped) for something already asked for
local function truckComing()
    if S.connected and (S.driving == 'in' or S.arriving or S.awaitConnect or S.placing) then return true end
    return S.supplyHeld and S.settingUp and not S.done or false
end

local function wouldDriveIn(kind)
    local k = KINDS[kind]
    if setting(k.setting) == false then return false end
    if S[k.state] then return false end              -- already on
    if truckComing() then return true end           -- waits for the truck on its way
    if S.connected or S.powerOn or S.airOn then return false end
    if summonNeeded() then
        return Cart.sceneHere() and S.mode ~= 'crew' and (setting('drives') and true
            or (type(setting('tow')) == 'table' and not setting('driveType') and S.mode == 'full')) or false
    end
    local a = S.anchor
    if not a or not S.done or a.taxiing or a.rule == 'hangar' or a.rule == 'carrier' or a.noScene then return false end
    return S.cartAway and (towObject() ~= nil or canDrive(false, true)) or false
end

local holdFlags = {}
local function setHoldFlags()
    for kind, k in pairs(KINDS) do
        local ok, w = pcall(wouldDriveIn, kind)
        local v = (ok and w) and 1 or 0
        if v ~= holdFlags[kind] then
            holdFlags[kind] = v
            pcall(trigger.action.setUserFlag, 'CommsBridge' .. k.flag .. 'Hold', v)
        end
    end
end
if INST.main then
    timer.scheduleFunction(function()
        pcall(setHoldFlags)
        return timer.getTime() + 1
    end, nil, timer.getTime() + 1)
end

local held = {}                              -- kind -> { id, t } of the request being held

-- The crew's 'copy' subtitle goes with its 1.6 s voice clip, so what was asked for is shown
-- in the message box until the truck is in place (16 Dec)
local shown                                  -- ours is in the box (if not, what's there is the mission's: not wiped)
local function holdText(kind)
    if not kind and next(held) then kind = next(held) end   -- another request is still waiting
    local text = kind and setting(KINDS[kind].text)
    if kind and (not text or text == '') or not kind and not shown then return end
    shown = kind ~= nil
    pcall(function()
        local id = playerUnit():getID()
        if kind then trigger.action.outTextForUnit(id, text, num('driveTimeout') * 3 + 30, true)
        else trigger.action.outTextForUnit(id, ' ', 0.1, true) end
    end)
end

local function release(kind, why)
    local h = held[kind]
    if not h then return end
    held[kind] = nil
    holdText(nil)
    trigger.action.setUserFlag('CommsBridge' .. KINDS[kind].flag .. 'Release', h.id)
    env.info(string.format('GroundCrewCart: %s request %d sent on after %.1f s (%s)',
        KINDS[kind].name, h.id, timer.getTime() - h.t, why))
end

-- switched off again before the truck came: the held request goes nowhere
local function drop(kind, why)
    local h = held[kind]
    if not h then return end
    held[kind] = nil
    holdText(nil)
    trigger.action.setUserFlag('CommsBridge' .. KINDS[kind].flag .. 'Drop', h.id)
    env.info(string.format('GroundCrewCart: %s request %d dropped after %.1f s (%s)',
        KINDS[kind].name, h.id, timer.getTime() - h.t, why))
end

on('CommsBridgeHeld', function(m)
    local kind, id = m.kind, tonumber(m.hold) or 0
    local k = KINDS[kind]
    if not k then return end
    held[kind] = { id = id, t = timer.getTime() }
    trigger.action.setUserFlag('CommsBridge' .. k.flag .. 'Ack', id)
    if not wouldDriveIn(kind) then release(kind, 'no truck to drive in after all'); return end
    local coming = truckComing()
    env.info(string.format('GroundCrewCart: %s request %d held until the truck is in place%s', k.name, id,
        coming and ' (it is on its way)' or ''))
    holdText(kind)
    S[k.state], S.supplyHeld = true, true
    if not coming then
        if not summon() then update({ name = k.name .. ' asked for' }) end
        S.supplyHeld = true                      -- (a summon starts a new scene)
    end
    holdFlags = {}
    local limit = num('driveTimeout') * 3 + 30
    timer.scheduleFunction(function()
        local h = held[kind]
        if not h or h.id ~= id then return nil end
        if not S[k.state] then drop(kind, k.name .. ' switched off again before the truck came'); return nil end
        if S.driving == 'in' or S.arriving or S.placing or (S.settingUp and not S.done) then
            if timer.getTime() - h.t > limit then release(kind, 'the truck is taking too long'); return nil end
            return timer.getTime() + 0.25
        end
        release(kind, S.connected and not S.cartAway and 'the truck is in place' or 'no truck drove in')
        return nil
    end, nil, timer.getTime() + 0.25)
end)

on('CommsBridgeHeldCancelled', function(m)
    local kind = m.kind
    local k = KINDS[kind]
    if not k then return end
    if held[kind] and held[kind].id == (tonumber(m.hold) or 0) then held[kind] = nil end
    holdText(nil)
    env.info('GroundCrewCart: held ' .. k.name .. ' request cancelled (' .. k.name .. ' off asked for)')
    S[k.state] = false
    update({ name = k.name .. ' cancelled before it came on' })
end)

for _, n in ipairs({ 'CommsBridgeReleased', 'CommsBridgeDropped' }) do
    on(n, function(m)
        local h = held[m.kind]
        if h and h.id == (tonumber(m.hold) or 0) then
            env.info('GroundCrewCart: held ' .. KINDS[m.kind].name .. ' request ' .. n:sub(12):lower() ..
                ' by the hook (' .. tostring(m.text) .. ')')
            held[m.kind] = nil
            holdText(nil)
        end
    end)
end

local function supplyOn(state, what)
    return function(m)
        S[state] = true
        if S.supplyHeld then S.supplyReplied = true end
        if not summon() then update(m) end
        if S.awaitConnect and not S.arriving then connectNow(what) end
    end
end
-- Asked for in the cockpit (the F-4E's crew chief): the crew go to their places at once, some 10 s before the cable is in
-- (24 Dec). If nothing has come on 20 s later - he does one thing at a time, and what's asked meanwhile is lost - back again
on('CommsBridgeAsked', function(m)
    if not m.on or S.mode ~= 'crew' or not KINDS[m.kind] then return end
    local name, t = KINDS[m.kind].name, timer.getTime()
    if not summon() then S.asked = t; update({ name = name .. ' asked for' }) else S.asked = t end
    timer.scheduleFunction(function()
        if S.asked ~= t then return end               -- (asked again since)
        S.asked = nil
        update({ name = name .. ' was asked for and did not come on' })
    end, nil, t + 20)
end)
on('wMsgGroundCrewGroundPowerOn',  supplyOn('powerOn', 'ground power is on'))
on('wMsgGroundCrewGroundPowerOff', function(m) S.powerOn = false; update(m) end)
on('wMsgGroundCrewGroundAirOn',    supplyOn('airOn', 'ground air is connected'))
on('wMsgGroundCrewGroundAirOff',   function(m) S.airOn = false;   update(m) end)
on('wMsgGroundCrewStop',           function(m) S.airOn, S.powerOn = false, false; update(m) end)

-- Taxi: take away anything in the jet's own path out
local function clearPath(reason)
    local a = S.anchor
    if not a or a.taxiing then return end
    a.taxiing = true
    -- a truck still in place drives off ahead of the jet (with the crew) rather than vanishing
    if not S.cartAway and (StaticObject.getByName(PARKED_NAME) or StaticObject.getByName(CONNECTED_NAME))
        and driveOff() then
        S.cartAway, S.arriving, S.awaitConnect = true, false, false
        removeStatic(PARKED_NAME); removeStatic(CONNECTED_NAME)
        removeState('always'); removeState('parked'); removeState('connected')
        env.info('GroundCrewCart: taxiing - the truck leaves')
    end
    local n = 0
    for _, o in ipairs(objects()) do
        if StaticObject.getByName(o.name) and inOwnPath(o) then removeStatic(o.name); n = n + 1 end
    end
    env.info(string.format('GroundCrewCart: path cleared (%s) - %d object(s) removed', reason, n))
end

local function fromPlayer(id)
    local ok, pid = pcall(function() return playerUnit().id_ end)
    env.info(string.format('GroundCrewCart: taxi message id %s, player %s', tostring(id), tostring(ok and pid)))
    return not (ok and pid and id) or tonumber(id) == tonumber(pid)   -- if unknown, accept
end
on('wMsgLeaderRequestTaxiToRunway',  function(m) if fromPlayer(m.sender) then clearPath(m.name) end end)
on('wMsgLeaderRequestTaxiForTakeoff', function(m) if fromPlayer(m.sender) then clearPath(m.name) end end)
on('wMsgATCClearedToTaxiRunWay',     function(m) if fromPlayer(m.receiver) then clearPath(m.name) end end)

-- ... or when the jet starts rolling
timer.scheduleFunction(function()
    if INST.dead then return nil end                 -- (a finished test scene: its look went on for good, and with it all 0.8 MB of
                                                     -- the scene, 1.2 GB by the end of Germany - 24 Dec)
    local a = S.anchor
    if a and not a.taxiing then
        pcall(function()
            local u = playerUnit()
            if u and u:getName() == a.unit then
                local v = u:getVelocity()
                if math.sqrt(v.x * v.x + v.z * v.z) > num('taxiSpeed') then clearPath('jet moving') end
            end
        end)
    end
    return timer.getTime() + 0.5
end, nil, timer.getTime() + 1)

-- Re-check the layout periodically (aircraft can spawn or park next to you)
local function recheck(sc)
    if sc ~= S then return nil end                  -- a newer scene has its own re-check
    if sc.anchor and sc.anchor.taxiing then return nil end   -- on the way out: nothing to re-check
    local iv = num('recheckInterval')
    if iv <= 0 then return timer.getTime() + 5 end
    local ok, err = pcall(relayout, false)
    if not ok then env.info('GroundCrewCart: layout check failed: ' .. tostring(err)) end
    return timer.getTime() + iv
end

-- How the jet starts, as the mission has it: with its engines running (from the runway, 'from parking hot') nothing is waiting by it
-- (30 Dec). Asked for later the truck comes, as after a landing. A jet that isn't in the mission (a dynamic slot): not known
local RUNNING = { TakeOff = true, TakeOffParkingHot = true, TakeOffGroundHot = true }
local function startType(u)
    local ok, how = pcall(function()
        local name, id, byId = u:getName(), tonumber(u:getID()), nil
        for _, side in pairs(env.mission.coalition) do
            for _, c in pairs(side.country or {}) do
                for _, g in pairs((c.plane or {}).group or {}) do
                    for _, m in pairs(g.units or {}) do
                        local at = g.route and g.route.points and g.route.points[1]
                        if at and m.name == name then return at.type end
                        if at and id and m.unitId == id then byId = at.type end      -- (old missions have a key for a name)
                    end
                end
            end
        end
        return byId
    end)
    return ok and how or nil
end

-- Initial scene: once the player's jet exists (now, or when it spawns); anyway = however it started
trySetup = function(anyway)
    local sc = S
    if sc.done or sc.settingUp or sc.connected then return end
    local u = not anyway and playerUnit()
    local how = u and startType(u)
    if RUNNING[how] then
        if not sc.startLogged then env.info('GroundCrewCart: nothing waiting - the jet starts with its engines running (' .. how .. ')') end
        sc.startLogged = true
        return
    end
    sc.settingUp = true
    local started = relayout(true, function()
        if sc ~= S then return end
        sc.done = true
        local a = sc.anchor
        if a and (a.rule == 'hangar' or a.rule == 'carrier' or a.noScene) then return end   -- 'no scene' already logged
        env.info('GroundCrewCart: parked scene placed')
        Cart.keepWatch()
        if a then taxiAsk(a) end   -- the network comes in the meantime
        -- and is built as soon as it's here, on its own: not in the same frame as the planning and the
        -- vehicle's spawn, one long freeze (22 Dec)
        if a then
            local tries = 0
            timer.scheduleFunction(function()
                tries = tries + 1
                if sc ~= S or a.taxiG ~= nil or tries > 20 then return nil end
                if Cart.netSoon(a) then return nil end
                return timer.getTime() + 0.5
            end, nil, timer.getTime() + 0.5)
        end
        if a then Cart.faceAhead() end
        if sc.airOn or sc.powerOn then update({ name = 'power or air still on' }) end
        local cart = StaticObject.getByName(PARKED_NAME)
        local half, back
        if cart then half, back = size(cart) end
        if half then env.info(string.format('GroundCrewCart: cart model half-width=%.2f tail=%.2f', half, back)) end
        timer.scheduleFunction(recheck, sc, timer.getTime() + math.max(num('recheckInterval'), 5))
        if a then timer.scheduleFunction(function() if sc == S then Cart.record(a) end end, nil, timer.getTime() + 2.03) end
    end)
    if not started then
        sc.settingUp = false
        if not sc.waitLogged then sc.waitLogged = true; env.info('GroundCrewCart: waiting for the player\'s jet') end
    end
end

-- New jet (slot change, respawn): take the old scene away and build one for the new jet
resetScene = function(reason)
    removeAll()
    removeDriving()
    local high = S.highAt         -- (where the cart or vehicle at the nose inside lands on the roof)
    Cart.setScene(newScene())   -- the old scene's pending swaps, layout tries and re-checks see they're stale
    S.highAt = high
    env.info('GroundCrewCart: scene removed (' .. reason .. ')')
end

-- Live settings (liveSettings = true in CommsBridgeSettings.lua): rebuild the scene for the
-- same jet with the new settings, keeping ground power / air as they are
local function settingsChanged()
    if not S.anchor then trySetup(); return end   -- e.g. settings arrived after this script loaded
    if S.anchor.taxiing then env.info('GroundCrewCart: settings changed - not rebuilt while taxiing'); return end
    local air, power = S.airOn, S.powerOn
    resetScene('settings changed')
    S.airOn, S.powerOn = air, power
    trySetup(true)
end
if INST.main and CommsBridge.onConfig then
    CommsBridge.onConfig('GroundCrewCart', settingsChanged)
    CommsBridge.onConfig('GroundCrewCartStructures', settingsChanged)
    CommsBridge.onConfig('GroundCrewCartAircraft', settingsChanged)
end

if INST.main then world.addEventHandler({
    onEvent = function(_, e)
        if e.id ~= world.event.S_EVENT_BIRTH then return end
        local ok, name = pcall(function()
            if e.initiator:getPlayerName() ~= nil then return e.initiator:getName() end
        end)
        if ok and name then
            env.info('GroundCrewCart: player born in ' .. name)
            Cart.playerUnitName = name
            if S.anchor and S.anchor.unit ~= name then resetScene('player now in ' .. name) end
            timer.scheduleFunction(function() trySetup() end, nil, timer.getTime() + 1)
        end
    end,
}) end

-- for the other parts
Cart.resetScene, Cart.trySetup = resetScene, trySetup
end

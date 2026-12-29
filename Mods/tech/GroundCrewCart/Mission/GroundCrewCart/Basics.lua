-- Basics.lua - a part of GroundCrewCart.lua
-- What every part uses: the settings, the player's jet and its frame (ahead, right, in metres), the state of the scene (S),
-- its messages and its log lines.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Basics = function(Cart)
local INST = Cart.INST                -- { tag = '_T3' for one of the auto-test's, main = the player's, jet = the test jet, dead = finished }

local TAG = INST.tag or ''
-- this scene's log lines say which scene they are ('GroundCrewCart_T3: ...'): side by side they
-- interleave (Sinai auto-test, 20 Dec - the tracks couldn't be told apart)
local env = setmetatable({
    info = function(msg)
        if TAG ~= '' and type(msg) == 'string' then msg = (msg:gsub('^GroundCrewCart:', 'GroundCrewCart' .. TAG .. ':', 1)) end
        _G.env.info(msg)
    end,
}, { __index = _G.env })
local instHandlers = {}
local function on(key, fn)
    instHandlers[key] = instHandlers[key] or {}
    table.insert(instHandlers[key], fn)
    if INST.main then CommsBridge.on(key, fn) end
end
local function dispatchLocal(list)
    for _, m in ipairs(list) do
        for _, key in ipairs({ m.id, m.name, '*' }) do
            for _, fn in ipairs(instHandlers[key] or {}) do
                local ok, err = pcall(fn, m)
                if not ok then env.info('GroundCrewCart' .. TAG .. ': handler error ' .. tostring(err)) end
            end
        end
    end
end

local CONNECTED_NAME = 'CommsBridge_Cart' .. TAG
local PARKED_NAME    = 'CommsBridge_CartParked' .. TAG
local CREW_PREFIX    = 'CommsBridge_Crew' .. TAG .. '_'
local DRIVE_NAME     = 'CommsBridge_CartDriving' .. TAG   -- the truck as a vehicle, driving off
local TOW_NAME       = 'CommsBridge_TowVehicle' .. TAG    -- a cart's tow vehicle (NATO carts): in the object list by this
                                                   -- name, but in the world it is always the ground unit DRIVE_NAME -
                                                   -- parked or driving, never swapped for a static (16 Dec)
local OWN_PREFIX     = 'CommsBridge_'

-- What can be set: Settings\GroundCrewCart.lua has what people may want to change. Everything else is a figure of the part that uses it, at the top
-- of its file (Cart.figures). In this order: the aircraft's entry in GroundCrewCartAircraft.lua, the settings file (or a test mission's
-- CommsBridge.config.GroundCrewCart), the part's own. So any figure can be tried out by putting it in the settings file.
-- true in the settings where the part has a whole table: that table (tow, warmCrew); false: without.
local FIGURES = {}
Cart.figures = function(t) for k, v in pairs(t) do FIGURES[k] = v end end
Cart.figures({
    hideOnMap = true,          -- in the settings too
})

-- The scene: everything about the current jet's cart and crew. A new jet (slot change,
-- respawn) or a settings rebuild starts a new scene; timers belong to the scene they were set
-- for and do nothing once it has been replaced.
--   anchor     the jet the scene is laid out around (position, neighbours, structure, roofs)
--   layout     the chosen side and turn
--   spotSize   largest aircraft seen on each neighbouring spot
--   airOn / powerOn  what the ground crew last confirmed; connected = cart shown with hose
--   done / settingUp  initial scene placed / being placed
--   gen        counters cancelling superseded swaps and layout tries
--   objs, geo, search  worked out once per scene from the settings: the objects, the pivot /
--              mirror offsets, and every candidate layout's object positions
--   mode       'full' (tuned type), 'borrowed' (a similar tuned type's cart, no hose) or 'crew'
--   override   the aircraft entry whose values replace GroundCrewCart.lua's (full / borrowed)
--   box        the jet's model: nose tip, tail, half span (metres from its origin)
local function newScene()
    return { layout = { side = 'normal', angle = 0, clear = true }, spotSize = {},
             airOn = false, powerOn = false, connected = false, done = false, settingUp = false,
             gen = { swap = 0, settle = 0, arrive = 0, connect = 0, tow = 0 } }
end
local S = newScene()
-- Every part has its own S, always the scene as it is now: a new one is handed round
local parts = {}
Cart.eachScene = function(fn) parts[#parts + 1] = fn; fn(S) end
Cart.setScene = function(new)
    S = new
    for _, fn in ipairs(parts) do fn(new) end
end

-- The player's jet. Single player: world.getPlayer(). Multiplayer: the unit a player was born in
-- (S_EVENT_BIRTH), since the host picks a slot after the mission has loaded.
-- Cart.playerUnitName: that unit's name
local function playerUnit()
    if INST.dead then return nil end           -- (an auto-test scene that is finished)
    if INST.jet then return INST.jet end
    local u = Cart.playerUnitName and Unit.getByName(Cart.playerUnitName)
    if u and u:isExist() then return u end
    local ok, p = pcall(world.getPlayer)
    if ok and p then return p end
    return nil
end

local function setting(k)
    -- outside a covered stand (see outsidePose): the truck's pose and routes there win
    if S.outside and S.outside[k] ~= nil then return S.outside[k] end
    -- a type can have several set-ups (e.g. MiG-21: wing-root or nose-gear socket); the one
    -- being built or used overrides the type's own values
    local su = not S.outside and S.override and S.override.setups
    local cur = type(su) == 'table' and su[S.setup or 1]
    if cur and k ~= 'cart' and k ~= 'tuned' and cur[k] ~= nil then return cur[k] end
    if S.override and k ~= 'cart' and k ~= 'tuned' and S.override[k] ~= nil then return S.override[k] end
    local c = CommsBridge.config and CommsBridge.config.GroundCrewCart
    local v = c and c[k]
    if v == nil or v == true and type(FIGURES[k]) == 'table' then return FIGURES[k] end
    return v
end
-- Everything put in the world: off the F10 map (hideOnMap). DCS's units layer (UnitsLayer in dcs.log) seems
-- to keep what's been removed: the longer the auto-test ran, the more often putting something in was a hitch
-- of 0.2 s - 2% of them at first, 75% after 3000 stands (23 Dec: 'every 10-20 s, now every time')
Cart.addGroup = function(c, cat, t)
    if setting('hideOnMap') ~= false then t.hidden = true end
    return coalition.addGroup(c, cat, t)
end
Cart.addStaticObject = function(c, t)
    if setting('hideOnMap') ~= false then t.hidden = true end
    return coalition.addStaticObject(c, t)
end
local function num(k) return tonumber(setting(k)) or 0 end
-- The detailed log: each vehicle's route and where it went, and everything that stands round the jet. In a test mission always (Cart.testing), else
-- only with the tick box on DCS's options page (setting debugLog). It's only written down, nothing goes by it
Cart.detailed = function() return Cart.testing == true or setting('debugLog') == true end

-- true once the settings have arrived (sent with the script; a mission that loads it by hand has none: logged, once)
local missing
local function ready()
    if type(CommsBridge.config and CommsBridge.config.GroundCrewCart) == 'table' then missing = nil; return true end
    if not missing then env.info('GroundCrewCart: no scene - Settings\\GroundCrewCart.lua hasn\'t come') end
    missing = true
    return false
end

-- Structure rules: the type's own entry, then the
-- name patterns, then 'unknown'.
local function structureRules(name)
    local S = CommsBridge.config and CommsBridge.config.GroundCrewCartStructures
    if type(S) ~= 'table' then S = { unknown = 'shelter' } end
    local e = name and type(S.types) == 'table' and S.types[name] or nil
    local function field(k)
        if type(e) == 'table' then return e[k] end
        return nil   -- a value, not nothing: DCS's tonumber() rejects no argument
    end
    local rule = field('rule')
    if name and not rule then
        for _, p in ipairs(S.patterns or {}) do
            if type(p) == 'table' and p[1] and string.find(name, p[1]) then rule = p[2]; break end
        end
    end
    if name then rule = rule or S.unknown or 'shelter' else rule = 'open' end
    return rule, tonumber(field('rotate')) or 0, field('side'), field('tow')
end

-- Geometry --------------------------------------------------------------------
-- Half wingspan and distance from origin to tail, from the object's model box.
local function size(obj)
    local ok, d = pcall(function() return obj:getDesc() end)
    if ok and d and d.box and d.box.min and d.box.max then
        return math.max(math.abs(d.box.min.z), math.abs(d.box.max.z)), math.abs(d.box.min.x)
    end
end

-- A model's extent from its description: nose tip, tail and half span (metres from origin)
local function boxOf(d)
    if d and d.box and d.box.min and d.box.max then
        return { nose = d.box.max.x, tail = -d.box.min.x,
                 half = math.max(math.abs(d.box.min.z), math.abs(d.box.max.z)) }
    end
end

-- A jet's outline from above, { fwd, half width } from the nose back: straight from its nose to the front of its wingtips, and back to its
-- tail. Its box is as wide as its wings right up to the nose. (Where the wingtips are: from the hook; nil if DCS doesn't say: the box.
-- 1.5 m ahead of there: the wing's front, and what's on a rail at the tip)
Cart.outline = function(box, ty)
    local w = type(CommsBridge.wingtips) == 'table' and CommsBridge.wingtips[ty]
    if type(w) ~= 'table' or not tonumber(w[1]) or not box.nose or not box.half or not box.tail then return nil end
    local front = math.max(-box.tail + 0.5, math.min(box.nose - 1, w[1] + 1.5))
    return { { box.nose, 0.6 }, { front, box.half }, { -box.tail, box.half } }
end

-- How far a point (jet's frame) is from the jet, seen from above: its outline, or its model's box where there's none. The APA truck stands
-- ahead of the wing, inside the box: the safety net took it for touching the jet (Su-25, MiG-29, MiG-15; 23 Dec)
Cart.jetClear = function(f, r, box)
    local df = math.max(0, f - (box.nose or 7), -(box.tail or 7) - f)
    local dr = math.max(0, math.abs(r) - (box.half or 5))
    local d = math.sqrt(df * df + dr * dr)
    local sh = box.shape
    -- (its outline however far off: over 8 m it was the box again, so a truck 17 m from an F-14 was all at once 8 from it, 'coming back
    -- towards the jet', and taken away in view - Nevatim 52, 26 Dec)
    if type(sh) ~= 'table' or #sh < 2 then return d end
    r = math.abs(r)
    local best
    local function seg(f1, r1, f2, r2)
        local sf, sr = f2 - f1, r2 - r1
        local L2 = sf * sf + sr * sr
        local t = L2 > 0 and math.max(0, math.min(1, ((f - f1) * sf + (r - r1) * sr) / L2)) or 0
        local e = math.sqrt((f1 + sf * t - f) ^ 2 + (r1 + sr * t - r) ^ 2)
        if not best or e < best then best = e end
    end
    seg(sh[1][1], 0, sh[1][1], sh[1][2])
    for i = 1, #sh - 1 do
        local a1, a2 = sh[i], sh[i + 1]
        if f <= a1[1] and f >= a2[1] then                  -- alongside this part: inside it?
            local t = a1[1] > a2[1] and (a1[1] - f) / (a1[1] - a2[1]) or 0
            if r <= a1[2] + (a2[2] - a1[2]) * t then return 0 end
        end
        seg(a1[1], a1[2], a2[1], a2[2])
    end
    seg(sh[#sh][1], sh[#sh][2], sh[#sh][1], 0)
    return best
end

-- A vehicle's own size, from its middle: front, rear, half width (m). Measured from its middle only, a truck was
-- 'stopped 0.1 m from the jet' with its bonnet in the MiG-29's nose (Kandahar 232, 5 of 1970 Russian ways in; 24 Dec)
-- (the cart's own trucks as DCS gives them, so a way in or out is the same for the first one as for those after it: guessed, a Ural was 0.1 m wider
-- than measured, and it was only the guessed one that kept clear of the wall at Bagram M25 - 29 Dec)
Cart.vehBodies = {
    ['Ural-4320 APA-5D'] = { front = 3.4, rear = 4.0, half = 1.2 },
    FORD150 = { front = 3.4, rear = 2.9, half = 1.4 },
    Hummer = { front = 2.3, rear = 2.3, half = 1.1 },
}
Cart.vehBody = function(u)
    local okT, typ = pcall(function() return u:getTypeName() end)
    local b = okT and Cart.vehBodies[typ]
    if b then return b end
    local okD, d = pcall(function() return u:getDesc() end)
    local x = okD and type(d) == 'table' and d.box
    if x and x.min and x.max and x.max.x > 0.5 and x.max.x < 15 then
        b = { front = x.max.x, rear = -x.min.x, half = math.max(math.abs(x.min.z), math.abs(x.max.z)) }
    else b = { front = 3.8, rear = 3.8, half = 1.3 } end
    if okT and typ then
        Cart.vehBodies[typ] = b
        env.info(string.format('GroundCrewCart: %s is %.1f m to the front, %.1f to the rear, %.1f to the side%s', tostring(typ),
            b.front, b.rear, b.half, x and '' or ' (guessed)'))
    end
    return b
end
-- How near the jet the body of a vehicle at (f, r) facing h (radians, jet frame) comes - and if it
-- went `ahead` metres straight on
Cart.bodyGap = function(f, r, h, body, box, ahead)
    local cf, cr = math.cos(h), math.sin(h)
    local s0, s1, best = -body.rear, body.front + (ahead or 0), nil
    local n = math.max(2, math.ceil((s1 - s0) / 0.75))
    for i = 0, n do
        local s = s0 + (s1 - s0) * i / n
        for w = -1, 1 do
            local d = Cart.jetClear(f + s * cf - w * body.half * cr, r + s * cr + w * body.half * cf, box)
            if not best or d < best then best = d end
        end
    end
    return best
end

-- The type's cart is a truck that drives itself (the APA), not one that's towed
Cart.truckCart = function()
    local o = S.override
    return type(o) == 'table' and o.drives or false
end

local function nearestAirbase(x, z)
    local best, bd
    for _, ab in ipairs(world.getAirbases() or {}) do
        local ok, p = pcall(function() return ab:getPoint() end)
        if ok and p then
            local d = (p.x - x) ^ 2 + (p.z - z) ^ 2
            if not bd or d < bd then best, bd = ab, d end
        end
    end
    -- the airbase whose parking spot is nearest: a big field's reference point can be over
    -- 3 km from its outer stands (Mozdok spot 5 - 17 Dec)
    local spotAb, sd
    for _, ab in ipairs(world.getAirbases() or {}) do
        local ok, p = pcall(function() return ab:getPoint() end)
        if ok and p and (p.x - x) ^ 2 + (p.z - z) ^ 2 <= 10000 * 10000 then
            local ok2, park = pcall(function() return ab:getParking() end)
            for _, s in ipairs(ok2 and park or {}) do
                local v = s.vTerminalPos
                if v then
                    local d = (v.x - x) ^ 2 + (v.z - z) ^ 2
                    if not sd or d < sd then spotAb, sd = ab, d end
                end
            end
        end
    end
    if spotAb and sd <= 100 * 100 then return spotAb end
    if best and bd <= 3000 * 3000 then return best end
end

-- The jet the scene is laid out around (S.anchor): fixed once found, so later re-placements
-- (state swaps, re-layouts) land in the same spot even if the jet has started to move.

local function toFrame(a, x, z)
    local dx, dz = x - a.x, z - a.z
    return dx * a.fx + dz * a.fz, dx * a.rx + dz * a.rz
end

-- Carriers and other ships with decks are airbases of category SHIP
local function isShip(ab)
    local ok, d = pcall(function() return ab:getDesc() end)
    return ok and type(d) == 'table' and Airbase and Airbase.Category and d.category == Airbase.Category.SHIP
end

local function jetToWorld(f, r)
    local a = S.anchor
    return a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
end

-- for the other parts
Cart.TAG, Cart.env, Cart.on, Cart.dispatchLocal, Cart.CONNECTED_NAME, Cart.PARKED_NAME = TAG, env, on, dispatchLocal, CONNECTED_NAME, PARKED_NAME
Cart.CREW_PREFIX, Cart.DRIVE_NAME, Cart.TOW_NAME, Cart.OWN_PREFIX, Cart.newScene = CREW_PREFIX, DRIVE_NAME, TOW_NAME, OWN_PREFIX, newScene
Cart.playerUnit, Cart.setting, Cart.num, Cart.ready, Cart.structureRules = playerUnit, setting, num, ready, structureRules
Cart.size, Cart.boxOf, Cart.nearestAirbase, Cart.toFrame, Cart.isShip, Cart.jetToWorld = size, boxOf, nearestAirbase, toFrame, isShip, jetToWorld
end

-- Surroundings.lua - a part of GroundCrewCart.lua
-- What stands round the jet, and the one place that asks DCS for it: its own shelter, the other stands, walls, parked
-- aircraft, lights; what's under a roof, what a path runs into; the stand's record in the log.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Surroundings = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local DRIVE_NAME, INST, OWN_PREFIX, boxOf, env, isShip = Cart.take('DRIVE_NAME INST OWN_PREFIX boxOf env isShip')
local nearestAirbase, num, playerUnit, ready = Cart.take('nearestAirbase num playerUnit ready')
local setting, size, structureRules = Cart.take('setting size structureRules')
local toFrame = Cart.take('toFrame')   -- from Basics
local aircraftMode = Cart.take('aircraftMode')   -- from Aircraft

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    -- Every spot in the same row gets a strip running forward, kept clear for its aircraft to taxi: as wide as the one parked there
    margin = 1.5,             -- room on top, metres
    ownPathMargin = 3,        -- the same either side of your own jet's path out (what's cleared as you taxi)
    emptySpotSpan = 15, emptySpotLength = 16,     -- what an empty spot is taken to be for
    corridorLength = 40,      -- how far forward of a spot
    neighbourRadius = 50, rowTolerance = 5,       -- which spots are neighbours, and in the same row
    roofSkipRadius = 2,       -- no crew within this of a spot known to be under a roof
    debugLog = false,         -- the detailed log (Cart.detailed; the tick box on the options page), and the scenery round the jet (4 more searches a scene)
})

local function findNeighbours(a)
    local ab = nearestAirbase(a.x, a.z)
    if not ab then return {}, nil, nil, nil end
    a.onShip = isShip(ab)
    local spots, own, ownD = {}, nil, nil
    for _, s in ipairs(ab:getParking() or {}) do
        local v = s.vTerminalPos
        local f, r = toFrame(a, v.x, v.z)
        local d = math.sqrt(f * f + r * r)
        spots[#spots + 1] = { index = s.Term_Index, type = s.Term_Type, x = v.x, z = v.z, f = f, r = r, d = d }
        if not ownD or d < ownD then own, ownD = spots[#spots], d end
    end
    local list = {}
    for _, s in ipairs(spots) do
        if s ~= own and s.d <= num('neighbourRadius') and math.abs(s.f - own.f) <= num('rowTolerance') then
            list[#list + 1] = s
        end
    end
    a.spots, a.ownSpot = spots, own
    return list, ab:getName(), own and own.type, own and own.index
end

-- Roofs: DCS gives scenery no size, and puts personnel statics on top of any roof above
-- them. So the crew themselves are the test: where a figure landed above the ground is
-- remembered per half-metre cell (false = stood on the ground).
local function cell(f, r) return string.format('%d:%d', math.floor(f * 2 + 0.5), math.floor(r * 2 + 0.5)) end
local function roofKnown(a, f, r) return a.roof and a.roof[cell(f, r)] end
local function noteRoof(a, f, r, agl)
    a.roof = a.roof or {}
    a.roofPts = a.roofPts or {}
    Cart.stood(a, f, r, agl)
    local roofed = agl and agl > 0.5
    a.roof[cell(f, r)] = roofed and agl or false
    if roofed then a.roofPts[#a.roofPts + 1] = { f = f, r = r } end
end
-- A few degrees' turn won't get out from under a canopy: treat points near a known
-- roofed spot as roofed too.
local function nearRoof(a, f, r)
    local d2 = num('roofSkipRadius') ^ 2
    for _, p in ipairs(a.roofPts or {}) do
        if (p.f - f) ^ 2 + (p.r - r) ^ 2 <= d2 then return true end
    end
    return false
end

-- What stands round the jet ----------------------------------------------------
-- The one place that asks DCS for it (but for the test code): all the rest works on the things found here.
-- A thing: t = its type, id = its name (scenery: a number), p = its middle, x, z = the ways its front and its right side
-- face (DCS's own vectors, on the map), b = its box, if it has one (the Caucasus' have, most maps' don't); light = a taxi light on
-- its post, flat = one set into the ground, ours = put there by us.
-- DCS finds scenery by an outline: a box round it lined up with the map, however the thing itself stands, often much bigger than
-- it is. So every place still has to be asked about, but what's found is read only once: scenery for good, anything else
-- (it may move, or go) once a moment.
Cart.isLight = function(t)
    return type(t) == 'string' and t:find('^TAXI') ~= nil and (t:find('LIGHT') or t:find('OMNI')) ~= nil
end
do
    local C = Object.Category
    local KINDS = { scenery = C.SCENERY, solid = { C.SCENERY, C.STATIC }, units = C.UNIT, aircraft = { C.UNIT, C.STATIC } }
    local function ask(obj, what) return obj[what](obj) end
    local function read(obj, id, moves)
        local T = { id = id, ours = id and id:sub(1, #OWN_PREFIX) == OWN_PREFIX or false }
        local okT, t = pcall(ask, obj, 'getTypeName')
        T.t = okT and tostring(t) or '?'
        -- (TAXIWAY_GREEN_CENTERLINE as well: 29 of them 'hit' along the taxi line at McCarran 01, 28 Dec)
        T.light, T.flat = Cart.isLight(T.t), (T.t:find('^IN_PAVEMENT') or T.t:find('^TAXI.*CENTERLINE')) ~= nil
        local okP, pos = pcall(ask, obj, 'getPosition')
        if okP and pos and pos.p and pos.x and pos.z then T.p, T.x, T.z = pos.p, pos.x, pos.z end
        local okD, d = pcall(ask, obj, 'getDesc')
        local b = okD and type(d) == 'table' and d.box
        if b and b.min and b.max then T.b = b end
        if moves then                                                     -- (an aircraft: 0 or 1, a helicopter)
            local okV, v = pcall(ask, obj, 'getVelocity')
            local okU, up = pcall(ask, obj, 'inAir')
            T.plane, T.v, T.up = okD and type(d) == 'table' and (d.category == 0 or d.category == 1), okV and v or nil, okU and up or false
        end
        return T
    end
    -- What's been read round this jet, and the notes that go with it: kept when the scene is laid out afresh for a jet that hasn't moved
    local last
    Cart.lookOf = function(a)
        if not a.look then
            if not (last and (last.x - a.x) ^ 2 + (last.z - a.z) ^ 2 < 0.25 and math.abs(last.hdg - a.hdg) < 0.01) then
                last = { x = a.x, z = a.z, hdg = a.hdg, things = {}, ground = {}, down = {}, logged = 0 }
            end
            a.look = last
        end
        return a.look
    end
    -- What DCS finds within `radius` of a place on the map, `up` m above the ground, in its order. kind: 'scenery'; 'solid', with
    -- statics; 'units'; 'aircraft', units and statics. a: the anchor of the scene (its look keeps what's been read), or nil
    Cart.find = function(a, kind, x, z, up, radius)
        local out, known, now = {}, nil, timer.getTime()
        local still = kind == 'scenery' or kind == 'solid'
        local asked, key
        if a then
            local L = Cart.lookOf(a)
            known = L.things
            -- (planning a way out asks about the same places over and over, all in one moment: 50-95 ms at Palmachim, 26 Dec)
            if kind == 'scenery' then
                if L.askedAt ~= now then L.askedAt, L.asked = now, {} end
                asked, key = L.asked, string.format('%.2f %.2f %.1f %.1f', x, z, up, radius)
                if asked[key] then return asked[key] end
            end
        end
        pcall(function()
            local point = { x = x, y = land.getHeight({ x = x, y = z }) + up, z = z }
            world.searchObjects(KINDS[kind], { id = world.VolumeType.SPHERE, params = { point = point, radius = radius } }, function(obj)
                local ok, id = pcall(ask, obj, 'getName')
                id = ok and id ~= nil and tostring(id) or nil
                local T = id and known and known[id]
                if not (T and (T.at == now or still and not T.at)) then
                    T = read(obj, id, kind == 'units' or kind == 'aircraft')
                    if not (still and id and id:find('^%d+$')) then T.at = now end        -- (not scenery: good for this moment)
                    if id and known then known[id] = T end
                end
                if radius < 10 then T.met = true end                 -- (on a way it looked at, or a stand: goes on record first)
                out[#out + 1] = T
                return true
            end)
        end)
        if still and radius < 10 then
            for _, T in ipairs(out) do
                if T.felt == nil and T.p and not (T.b or T.light or T.flat or T.at or T.ours) then T.felt = false; T.b = Cart.realBox(T) or nil; T.felt = T.b ~= nil end
            end
        end
        if asked then asked[key] = out end
        return out
    end
end
-- The stand on record: where it is and what stands round it, in the log as a Lua table (cut into 'STAND 1/3: ...' lines), so that
-- it can be gone through again without DCS. DCS doesn't tell the outlines it finds things by, so they're felt for:
-- some 100 searches of 0.01 ms for each thing, one thing every 0.1 s, once per scene. In the jet's frame, but the outlines,
-- which are lined up with the map: m north and east of the jet, and m above the ground there. Only in the detailed log.
-- In the auto-test the record is tried against DCS's own answers as well: once they are always the same, the planner can go by it alone.
do
    local REACH, MOST = 230, 80                                      -- m from the jet (stands under a roof count up to 220); things
    local function round(v) return math.floor(v * 100 + 0.5) / 100 end
    -- does DCS find this thing within R of a place (y: its height on the map)?
    local function there(T, x, y, z, R)
        local yes = false
        pcall(function()
            world.searchObjects(T.at and Object.Category.STATIC or Object.Category.SCENERY,
                { id = world.VolumeType.SPHERE, params = { point = { x = x, y = y, z = z }, radius = R } }, function(obj)
                    local ok, id = pcall(function() return obj:getName() end)
                    if ok and tostring(id) == T.id then yes = true end
                    return not yes
                end)
        end)
        return yes
    end
    local FEEL = 0.3
    -- a place in a square (half its side: h) that's within FEEL of the thing's outline
    local function within(T, x, y, z, h)
        if h < 0.2 then return x, z end
        h = h / 2
        for k = 0, 3 do
            local qx, qz = x + (k < 2 and h or -h), z + (k % 2 == 0 and h or -h)
            if there(T, qx, y, qz, math.max(h * 1.42, FEEL)) then
                local fx, fz = within(T, qx, y, qz, h)
                if fx then return fx, fz end
            end
        end
    end
    -- how far the outline goes from a place in it, one way
    local function far(T, x, y, z, dx, dy, dz)
        local lo, hi = 0, 1
        while hi < 400 and there(T, x + dx * hi, y + dy * hi, z + dz * hi, FEEL) do lo, hi = hi, hi * 2 end
        while hi - lo > 0.04 do
            local m = (lo + hi) / 2
            if there(T, x + dx * m, y + dy * m, z + dz * m, FEEL) then lo = m else hi = m end
        end
        return (lo + hi) / 2 - FEEL
    end
    local function outline(T)
        local x, y, z = T.p.x, T.p.y + 0.5, T.p.z
        if not there(T, x, y, z, FEEL) then
            local h
            for _, R in ipairs({ 4, 15, 50, 150 }) do if there(T, x, y, z, R) then h = R; break end end
            if h then x, z = within(T, x, y, z, h) else x = nil end
            if not x then return nil end
        end
        local function middle(at, a, b) return at + (a - b) / 2 end      -- (then from the middle: at an edge it's felt a little short)
        x = middle(x, far(T, x, y, z, 1, 0, 0), far(T, x, y, z, -1, 0, 0))
        local e, w = far(T, x, y, z, 0, 0, 1), far(T, x, y, z, 0, 0, -1)
        z = middle(z, e, w); e = (e + w) / 2
        local up, down = far(T, x, y, z, 0, 1, 0), far(T, x, y, z, 0, -1, 0)
        y = middle(y, up, down); up = (up + down) / 2
        local n, s = far(T, x, y, z, 1, 0, 0), far(T, x, y, z, -1, 0, 0)
        return { x - s, x + n, z - e, z + e, y - up, y + up, ground = land.getHeight({ x = x, y = z }) }
    end
    -- Its own box, for a thing DCS gives none for (most maps' buildings): what DCS finds it by is that box's outline lined up with the
    -- map, so from how far that goes north and east, and the way the thing faces, comes the box itself.
    -- (693 stands on record, 13,697 things: the same size to 0.2 m however it's turned; and all 1,813 places where something stood on a roof
    -- are in one, or within 0.9 m of it.) Not within 1.5 degrees of halfway between: the two can't be told apart then
    Cart.realBox = function(T)
        if T.real ~= nil then return T.real end
        T.real = false
        local ok, o = pcall(outline, T)
        if not ok or not o then return false end
        local c, s = math.abs(T.x.x), math.abs(T.x.z)
        local n, e, det = o[2] - o[1], o[4] - o[3], c * c - s * s
        if math.abs(det) < 0.05 then return false end
        local L, W = (c * n - s * e) / det, (c * e - s * n) / det
        if L < 0.05 or W < 0.05 then return false end
        local mx, mz = (o[1] + o[2]) / 2 - T.p.x, (o[3] + o[4]) / 2 - T.p.z
        local lx, lz = mx * T.x.x + mz * T.x.z, mx * T.z.x + mz * T.z.z
        T.real = { min = { x = lx - L / 2, y = o[5] - T.p.y, z = lz - W / 2 }, max = { x = lx + L / 2, y = o[6] - T.p.y, z = lz + W / 2 } }
        return T.real
    end
    local function text(v)
        if type(v) == 'string' then return string.format('%q', v) end
        if type(v) ~= 'table' then return tonumber(v) and string.format('%.6g', v) or tostring(v) end
        local out = {}
        for _, x in ipairs(v) do out[#out + 1] = text(x) end
        for k, x in pairs(v) do if type(k) == 'string' then out[#out + 1] = k .. '=' .. text(x) end end
        return '{' .. table.concat(out, ',') .. '}'
    end
    local function log(what, items)                                  -- (lines of 1200 letters: 1500 came through whole)
        local lines = { '' }
        for _, it in ipairs(items) do
            if #lines[#lines] > 0 and #lines[#lines] + #it > 1200 then lines[#lines + 1] = '' end
            lines[#lines] = lines[#lines] .. it
        end
        for i, l in ipairs(lines) do env.info(string.format('GroundCrewCart: %s %d/%d: %s', what, i, #lines, l)) end
    end
    local function write(a, things)
        local h, items = a.hdg, {}
        local function facing(T) return round(math.deg(math.atan2(T.x.z, T.x.x) - h) % 360) end
        local function box(T) return { round(T.b.min.x), round(T.b.max.x), round(T.b.min.z), round(T.b.max.z), round(T.b.max.y - T.b.min.y) } end
        local function add(it) items[#items + 1] = it end
        add(string.format('{map=%q,airfield=%q,net=%s,spot=%s,x=%.2f,z=%.2f,heading=%.2f,jet=%q,country=%s,structure=%s,',
            tostring(CommsBridge.taxiTheatre or env.mission and env.mission.theatre or '?'), tostring(a.airbase or '?'), tostring(a.taxiN or 0), tostring(a.spotIndex or 0), a.x, a.z, math.deg(h) % 360, tostring(a.type), tostring(tonumber(a.country) or 2),
            a.structure and string.format('%q', a.structure) or 'nil'))
        add('spots={')
        for _, sp in ipairs(a.spots or {}) do
            if sp ~= a.ownSpot and sp.d < 260 then add(string.format('{%s,%.2f,%.2f},', tostring(sp.index), sp.f, sp.r)) end
        end
        add('},runways={')
        for _, w in ipairs(a.runways or {}) do
            local d = w.dcs or w                           -- (as DCS has it: the taxi lines make it longer)
            local f, rt = toFrame(a, d.x, d.z)
            add(string.format('{%.4f,%.0f,%.0f,%.1f,%.1f},', math.atan2(w.cz, w.cx) - h, (d.len - 10) * 2, (w.wid - 5) * 2, f, rt))
        end
        add('},parked={')
        for _, T in ipairs(Cart.find(a, 'units', a.x, a.z, 0, 410)) do        -- (they close taxiways up to 400 m)
            if T.id and T.id ~= a.unit and not T.ours and T.p and T.b then
                local f, rt = toFrame(a, T.p.x, T.p.z)
                add(text({ T.t, round(f), round(rt), facing(T), box(T) }) .. ',')
            end
        end
        add('},lights={')
        for _, T in ipairs(things.lights) do
            local f, rt = toFrame(a, T.p.x, T.p.z)
            add(string.format('{%.1f,%.1f},', f, rt))
        end
        add('},things={')
        for _, T in ipairs(things) do
            local f, rt = toFrame(a, T.p.x, T.p.z)
            local o = T.o
            add(text({ T.t, T.id, round(f), round(rt), facing(T),
                o and { round(o[1] - a.x), round(o[2] - a.x), round(o[3] - a.z), round(o[4] - a.z), round(o[5] - o.ground), round(o[6] - o.ground) } or false,
                box = T.b and not T.felt and box(T), static = T.at and true or nil, own = a.own and a.own[T.id] }) .. ',')
        end
        add('}}')
        log('STAND', items)
    end
    -- what the record says DCS would find at a place, against what it does find
    local function try(a, things, x, z)
        local got, want = {}, {}
        local y = land.getHeight({ x = x, y = z }) + 2
        for _, T in ipairs(Cart.find(a, 'solid', x, z, 2, 1)) do if not (T.light or T.flat or T.ours) and T.id then got[T.id] = T.t end end
        for _, T in ipairs(things) do
            local o = T.o
            if o then
                local dx, dy, dz = math.max(o[1] - x, x - o[2], 0), math.max(o[5] - y, y - o[6], 0), math.max(o[3] - z, z - o[4], 0)
                local d = math.sqrt(dx * dx + dy * dy + dz * dz)
                if d < 0.8 then want[T.id] = T.t elseif d < 1.2 then got[T.id] = nil end          -- (at the very edge: either)
            else got[T.id] = nil end
        end
        for id, t in pairs(got) do if not want[id] then return 'found ' .. t .. ' too' end end
        for id, t in pairs(want) do if not got[id] then return 'did not find ' .. t end end
    end
    Cart.record = function(a)
        local look = Cart.lookOf(a)
        if look.recorded or not Cart.detailed() then return end
        look.recorded = true
        local things, all, seen = { lights = {} }, {}, {}
        for _, T in ipairs(Cart.find(nil, 'solid', a.x, a.z, 0, REACH)) do          -- (hundreds, on some fields: not kept)
            if T.id and T.p and not (T.ours or T.flat or seen[T.id]) then
                seen[T.id] = true
                T.d = (T.p.x - a.x) ^ 2 + (T.p.z - a.z) ^ 2
                if not T.light then all[#all + 1] = T; T.n, T.met = #all, look.things[T.id] and look.things[T.id].met
                elseif T.d < 150 * 150 then things.lights[#things.lights + 1] = T end
            end
        end
        table.sort(all, function(p, q)
            if p.met ~= q.met then return p.met == true end
            return p.d < q.d or p.d == q.d and p.id < q.id
        end)
        for i = 1, math.min(#all, MOST) do things[i] = all[i] end
        table.sort(things, function(p, q) return p.n < q.n end)      -- (in DCS's order: of two in one place, the first counts)
        if #all > MOST then env.info(string.format('GroundCrewCart: %d things round the jet, %d on record', #all, MOST)) end
        local k, ms, tried, wrong = 0, 0, 0, {}
        local written, f = false, 60
        local function step()
            if INST.dead then return nil end
            local t0 = os.clock()
            if k < #things then
                k = k + 1
                things[k].o = outline(things[k])
            elseif not written then
                written = true
                write(a, things)
                env.info(string.format('GroundCrewCart: on record: %d things, %d lights, in %.0f ms', #things, #things.lights, ms + (os.clock() - t0) * 1000))
                if INST.main then return nil end
            else                                                     -- (the auto-test: a row of places every 5 m)
                for rt = -60, 60, 5 do
                    local x, z = a.x + a.fx * f + a.rx * rt, a.z + a.fz * f + a.rz * rt
                    tried = tried + 1
                    local w = try(a, things, x, z)
                    if w then wrong[#wrong + 1] = string.format('%s at %.0f,%.0f', w, f, rt) end
                end
                f = f - 5
            end
            ms = ms + (os.clock() - t0) * 1000
            if f < -60 then
                env.info(string.format('GroundCrewCart: STAND tried against DCS: the same at %d of %d places%s', tried - #wrong, tried,
                    #wrong > 0 and ': ' .. table.concat(wrong, '; ', 1, math.min(#wrong, 12)) or ''))
                return nil
            end
            return timer.getTime() + 0.1
        end
        timer.scheduleFunction(function()
            local ok, res = pcall(step)
            if ok then return res end
            env.info('GroundCrewCart: the stand could not be put on record: ' .. tostring(res))
        end, nil, timer.getTime() + 0.1)
    end
    -- How high things set down there stood (a roof, or the ground): for the log too, after every drive
    Cart.stood = function(a, f, r, agl)
        if not agl then return end
        local D = Cart.lookOf(a).down
        local key = string.format('%.1f,%.1f', f, r)
        if D[key] and agl < D[key] + 0.5 then return end           -- (another model there may stand higher)
        D[key] = agl
        D[#D + 1] = string.format('{%s,%.1f},', key, agl)
    end
    Cart.logStood = function(a)
        local L, new = Cart.lookOf(a), {}
        if L.logged >= #L.down or not Cart.detailed() then return end
        for i = L.logged + 1, #L.down do new[#new + 1] = L.down[i] end
        L.logged = #L.down
        log('STAND down', new)
    end
end
-- Is a place on the map in a thing's box, turned the way it stands and widened by pad? nil: it has none
Cart.inBox = function(T, x, z, pad)
    local b, p = T.b, T.p
    if not (b and p) then return nil end
    local dx, dz = x - p.x, z - p.z
    local lx, lz = dx * T.x.x + dz * T.x.z, dx * T.z.x + dz * T.z.z
    return lx >= b.min.x - pad and lx <= b.max.x + pad and lz >= b.min.z - pad and lz <= b.max.z + pad
end
-- Is a place in a thing: in its box (1 m wider where that's worked out)? One without a box counts wherever DCS finds it - the cautious answer
local function within(T, x, z) return Cart.inBox(T, x, z, T.felt and 1 or 0) ~= false end
-- Is a place on a taxi line that goes right through a building, in at one end, down the middle and out at the other, with no stand in it? Aircraft
-- taxi through there, so it's open, whatever DCS says of the roof over it: at Brand 3 the stand's own line goes through an empty hangar 20 m ahead,
-- and its truck went 'cross country rather than through' it, 130 m over the grass (27 Dec)
Cart.drivenThrough = function(a, T, x, z)
    local g, b = a.taxiG, T.b
    if not (g and b and T.felt) then return false end
    local function own(f, r)                                    -- a place in the jet's frame, in the building's
        local dx, dz = a.x + a.fx * f + a.rx * r - T.p.x, a.z + a.fz * f + a.rz * r - T.p.z
        return dx * T.x.x + dz * T.x.z, dx * T.z.x + dz * T.z.z
    end
    a.through = a.through or {}
    local way = a.through[T.id]
    if way == nil then
        way = false
        local mx, mz, hx, hz = (b.min.x + b.max.x) / 2, (b.min.z + b.max.z) / 2, (b.max.x - b.min.x) / 2, (b.max.z - b.min.z) / 2
        if math.min(hx, hz) >= 4 and b.max.y - b.min.y >= 5 then
            local on, inIt = { x = {}, z = {} }, false
            for i = 0, #(a.spots or {}) do
                local lx, lz = own(i > 0 and a.spots[i].f or 0, i > 0 and a.spots[i].r or 0)
                inIt = inIt or math.abs(lx - mx) < hx and math.abs(lz - mz) < hz
            end
            for i = 1, inIt and 0 or #g.f do
                local x1, z1 = own(g.f[i], g.r[i])
                if math.abs(x1 - mx) < hx + 60 and math.abs(z1 - mz) < hz + 60 then
                    for j in pairs(g.cost[i] or {}) do
                        local x2, z2 = own(g.f[j], g.r[j])
                        for k = -1, 1 do                         -- in at one end, the middle, out at the other
                            local u, v = mx + k * hx, mz + k * hz
                            if (x1 - u) * (x2 - u) <= 0 and x1 ~= x2 and math.abs(z1 + (z2 - z1) * (u - x1) / (x2 - x1) - mz) < 3 then on.x[k] = true end
                            if (z1 - v) * (z2 - v) <= 0 and z1 ~= z2 and math.abs(x1 + (x2 - x1) * (v - z1) / (z2 - z1) - mx) < 3 then on.z[k] = true end
                        end
                    end
                end
            end
            way = on.x[-1] and on.x[0] and on.x[1] and 'x' or on.z[-1] and on.z[0] and on.z[1] and 'z' or false
            if way then env.info(string.format('GroundCrewCart: a taxi line goes right through %s: open', T.t)) end
        end
        a.through[T.id] = way
    end
    if not way then return false end
    local lx, lz = (x - T.p.x) * T.x.x + (z - T.p.z) * T.x.z, (x - T.p.x) * T.z.x + (z - T.p.z) * T.z.z
    return math.abs(way == 'x' and lz - (b.min.z + b.max.z) / 2 or lx - (b.min.x + b.max.x) / 2) < 4
end
Cart.lineThrough = function(a, q, T) return Cart.drivenThrough(a, T, a.x + a.fx * q[1] + a.rx * q[2], a.z + a.fz * q[1] + a.rz * q[2]) end
-- The scenery a place is in: type names
local function structuresAt(a, f, r, height)
    local names, x, z = {}, a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
    for _, T in ipairs(Cart.find(a, 'scenery', x, z, height or 2, 1)) do
        if within(T, x, z) then names[#names + 1] = T.t end
    end
    return names
end
-- What the jet itself is in: its hangar, and the awning over that, or the row it stands in - not the same kind next door (by the kind alone a way
-- out went on through the next tents of the row: Kandahar 82, 215, 235, 290 - 24 Dec). a.own: by their numbers; a.structure: the first one's
-- type. (In its box, or up to 5 m from it: 12 open stands in front of the Caucasus shelters counted as in the one across the taxiway, 58 m off -
-- Senaki-Kolkhi 11, 24 Dec. No box: the nearest of its kind)
Cart.findOwn = function(a)
    a.own, a.structure = {}, nil
    local nearest = {}                                       -- (of each kind, among those without a box)
    for _, T in ipairs(Cart.find(a, 'scenery', a.x, a.z, 2, 1)) do
        local inside = Cart.inBox(T, a.x, a.z, 5)
        if inside == nil and T.p and T.id then
            local d2, n = (a.x - T.p.x) ^ 2 + (a.z - T.p.z) ^ 2, nearest[T.t]
            if not n or d2 < n.d2 then nearest[T.t] = { id = T.id, d2 = d2 } end
            a.structure = a.structure or T.t
        elseif inside and T.id then a.own[T.id] = true; a.structure = a.structure or T.t end
    end
    for _, n in pairs(nearest) do a.own[n.id] = true end
end
-- Is a point under a structure? Its type, whether it's one the jet is in (then that one, whatever else is there as well), and the thing
local function coveredAt(a, f, r)
    local x, z = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
    local first
    for _, T in ipairs(Cart.find(a, 'scenery', x, z, 2, 1)) do
        if within(T, x, z) then
            if a.own and a.own[T.id] then return a.structure, true, T end
            first = first or T
        end
    end
    if first then return first.t, false, first end
end

-- How much of a way is off the paving, with one side of the vehicle at least, metres. DCS does know: aprons and taxiways are 'runway' to it, it has the roads, the rest is land ('Chain ground',
-- 89 stands on 7 maps, 28 Dec: as in the pictures, to the strip of grass under a wall). A grass field is 'runway' all over. On the grass stand
-- the fences, cones and boxes that no search shows: straight across to be nose on, three trucks went through them (Bagram M28, Mount Pleasant 39,
-- Spangdahlem 57)
-- Nowhere paved within 40 m of the jet: then DCS doesn't have that field's paving (Leipzig Mockau, Sjobo, T2), and it tells nothing.
function Cart.offPaving(pts, half)                       -- half: how far to its sides it's to be paved, if not just its wheels
    half = half or 1.5
    local a, off, at, kind = S.anchor, 0, {}, land.getSurfaceType
    if a.pavingKnown == nil then
        a.pavingKnown = false
        for f = -40, 40, 10 do
            for r = -40, 40, 10 do
                at.x, at.y = Cart.jetToWorld(f, r)
                local t = kind(at)
                if t == 5 or t == 4 then a.pavingKnown = true end
            end
        end
    end
    if not a.pavingKnown then return 0 end
    for i = 1, #pts - 1 do
        local p, q = pts[i], pts[i + 1]
        local L = math.sqrt((q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2)
        local n = math.ceil(L / 2)
        local wf, wr = -(q[2] - p[2]) / L * half, (q[1] - p[1]) / L * half     -- (1.5 m to its right: its wheels, and a bit)
        for k = 1, n do
            local u = (k - 0.5) / n
            local f, r = p[1] + (q[1] - p[1]) * u, p[2] + (q[2] - p[2]) * u
            for side = -1, 1, 2 do
                at.x, at.y = Cart.jetToWorld(f + wf * side, r + wr * side)
                local t = kind(at)
                if t ~= 5 and t ~= 4 then off = off + L / n; break end
            end
        end
    end
    return off > 1 and off or 0
end

-- Is a place on the grass: not paved there, nor 3 m round it (a line runs along an edge here and there)
Cart.onGrass = function(f, r)
    Cart.offPaving({})                                     -- (is the paving known here?)
    if not S.anchor.pavingKnown then return false end
    local at = {}
    for _, q in ipairs({ { 0, 0 }, { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } }) do
        at.x, at.y = Cart.jetToWorld(f + q[1], r + q[2])
        local t = land.getSurfaceType(at)
        if t == 5 or t == 4 then return false end
    end
    return true
end

-- What a vehicle would run into along a path (points in the jet's frame): scenery and statics
-- (tents, huts, fences) whose own box, turned the way the object is and widened by `pad`, a point
-- every 4 m along the path falls in - the Funtington tents (16 Dec). Our own statics
-- don't count. Returns how many, and the first one's type.
-- (The blue lights along the taxiways don't count: small posts a vehicle drives over - 162 drives over or close by one,
-- none stuck, none broken. They have no box, so anything within 4 m was 'in the way': taxiways shut and vehicles
-- taken away for lights beside them; 24 Dec. How many it goes over is returned last, for choosing between ways)
-- Both are counted at each point they're found from, so one light counts some 4 times: LIGHT_COST was tried out in DCS like that
local function pathHits(a, path, pad, diag, notOwn)
    pad = pad or 2
    local n, first, firstAt, lights = 0, nil, nil, 0
    local function hit(t, f, r)
        n = n + 1
        if not first then first, firstAt = t, { f, r } end
    end
    for i = 1, #path - 1 do
        local f1, r1, f2, r2 = path[i][1], path[i][2], path[i + 1][1], path[i + 1][2]
        local df, dr = f2 - f1, r2 - r1
        local L2 = df * df + dr * dr
        local steps = math.max(1, math.ceil(math.sqrt(L2) / 4))
        for k = 0, steps do
            local f, r = f1 + df * k / steps, r1 + dr * k / steps
            local x, z = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
            for _, T in ipairs(Cart.find(a, 'solid', x, z, 1, pad + 1)) do
                if T.ours or T.flat then                       -- (ours, or set in the ground)
                elseif T.light then                            -- under its wheels: within 1.4 m of the middle of its way
                    if T.p then
                        local lf, lr = toFrame(a, T.p.x, T.p.z)
                        local u = L2 > 0 and math.max(0, math.min(1, ((lf - f1) * df + (lr - r1) * dr) / L2)) or 0
                        if (f1 + df * u - lf) ^ 2 + (r1 + dr * u - lr) ^ 2 < 1.4 * 1.4 then lights = lights + 1 end
                    end
                elseif not (notOwn and a.own and a.own[T.id]) then
                    local inside = false
                    if T.b then inside = Cart.inBox(T, x, z, pad) and T.b.max.y - T.b.min.y > 0.3 end
                    -- (a building's box has open ground in it as well, looked at in worldBlocked: here only right through the middle of it. And so
                    -- where its box isn't known; and a row of barrels, under 1 m high: 604 trucks drove through the 22 m of one, 26 Dec)
                    if T.p and (not T.b or inside and T.felt and not (Cart.thin(T) and T.b.max.y > 1)) then
                        inside = (x - T.p.x) ^ 2 + (z - T.p.z) ^ 2 < (pad + 3) ^ 2 and not Cart.drivenThrough(a, T, x, z)
                            -- (the middle of a whole group of shelters is as likely open ground: at Nevatim 62 it lay on the taxiway, which was closed
                            -- for it, and its truck went out ahead and doubled back past the jet - 27 Dec)
                            and not (T.b and Cart.openThere(a, { f, r }, T))
                    end
                    if diag and not diag[T.t] then
                        diag[T.t] = true
                        diag[#diag + 1] = T.t .. '(' .. (T.b and string.format('%.0fx%.0fx%.0f', T.b.max.x - T.b.min.x, T.b.max.z - T.b.min.z,
                            T.b.max.y - T.b.min.y) or 'no box') .. (inside and ', in the way' or '') .. ')'
                    end
                    if inside then hit(T.t, f, r) end
                end
            end
        end
    end
    return n, first, firstAt, lights
end

-- What the vehicle's own sides would come within 1.5 m of along a path driven forwards, and `on` metres past its end: its type's size, at five places
-- along each side. The path itself keeps 1.5 m from things, but its truck swung round over the foot of a blast wall, 2 m beside it (Bagram M25,
-- coming in - 29 Dec). Nil, or what
Cart.sidesTouch = function(a, pts, typ, on)
    local v = Cart.vehBodies[typ] or { front = 3.8, rear = 3.8, half = 1.3 }
    local lines = { {}, {}, {}, {}, {}, {}, {}, {}, {}, {} }
    local h
    local function at(f, r)
        local c, s = math.cos(h), math.sin(h)
        for k = 1, 10 do
            local side, along = (k % 2 * 2 - 1) * v.half, v.front - math.floor((k - 1) / 2) / 4 * (v.front + v.rear)
            lines[k][#lines[k] + 1] = { f + along * c - side * s, r + along * s + side * c }
        end
    end
    for i = 2, #pts do
        local df, dr = pts[i][1] - pts[i - 1][1], pts[i][2] - pts[i - 1][2]
        if df * df + dr * dr > 0.04 then h = math.atan2(dr, df); at(pts[i][1], pts[i][2]) end
    end
    if not h then return nil end
    local e = pts[#pts]
    if on and on > 0 then at(e[1] + on * math.cos(h), e[2] + on * math.sin(h)) end
    for _, l in ipairs(lines) do
        -- (DCS keeps to its way to within about 1 m, there: by 1 m, M25's was 0.1 m too far off to count, and 0.3 m from the wall when it was driven)
        local n, w = pathHits(a, l, 1.5, nil, true)
        if n > 0 then return tostring(w) end
    end
    return nil
end

local function runwaysOf(airbase)
    local list = {}
    pcall(function()
        local ab = airbase and Airbase.getByName(airbase)
        for _, rw in ipairs(ab and ab:getRunways() or {}) do
            local h = -(tonumber(rw.course) or 0)          -- DCS gives the course negated
            list[#list + 1] = { x = rw.position.x, z = rw.position.z, cx = math.cos(h), cz = math.sin(h),
                                len = (tonumber(rw.length) or 0) / 2 + 10, wid = (tonumber(rw.width) or 45) / 2 + 5,
                                name = tostring(rw.Name) }
        end
    end)
    return list
end
-- How many of the airfield's runways a path (points in the jet's frame) crosses: a vehicle
-- leaving straight out at Hawkinge drove across the runway onto the grass (16 Dec).
-- Each runway is its length x width (+10 m / +5 m) about its middle, along its heading; beside: other than those 5 m.
local function runwayCrossings(a, path, beside)
    if a.runways == nil then
        a.runways = runwaysOf(a.airbase)
        local d = {}
        pcall(function()
            local ab = Airbase.getByName(a.airbase)
            for _, rw in ipairs(ab:getRunways() or {}) do
                local dx, dz = rw.position.x - a.x, rw.position.z - a.z
                d[#d + 1] = string.format('%s course=%s len=%s wid=%s centre fwd=%.0f right=%.0f', tostring(rw.Name),
                    tostring(rw.course), tostring(rw.length), tostring(rw.width), dx * a.fx + dz * a.fz, dx * a.rx + dz * a.rz)
            end
        end)
        env.info(string.format('GroundCrewCart: %d runway(s) at %s (jet heading %.1f): %s', #a.runways, tostring(a.airbase),
            math.deg(a.hdg) % 360, table.concat(d, '; ')))
    end
    local crossed, names = {}, {}
    for i = 1, #path - 1 do
        local f1, r1, f2, r2 = path[i][1], path[i][2], path[i + 1][1], path[i + 1][2]
        local steps = math.max(1, math.ceil(math.sqrt((f2 - f1) ^ 2 + (r2 - r1) ^ 2) / 4))
        for k = 0, steps do
            local f, r = f1 + (f2 - f1) * k / steps, r1 + (r2 - r1) * k / steps
            local x, z = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
            for n, rw in ipairs(a.runways) do
                local dx, dz = x - rw.x, z - rw.z
                if not crossed[n] and math.abs(dx * rw.cx + dz * rw.cz) < rw.len and math.abs(-dx * rw.cz + dz * rw.cx) < rw.wid - 5 + (beside or 5) then
                    crossed[n] = true
                    names[#names + 1] = rw.name
                end
            end
        end
    end
    return #names, names[1]
end

-- The jet is on a runway: looked at once where it stands, by the length DCS gives (nobody's stand is on one: none of 13,437 scenes on record)
function Cart.onRunway(a)
    if a.onRunway == nil then
        runwayCrossings(a, {})                             -- (fills a.runways: 10 m longer, 5 m wider at each side)
        a.onRunway = false
        for _, rw in ipairs(a.runways) do
            local dx, dz = a.x - rw.x, a.z - rw.z
            if math.abs(dx * rw.cx + dz * rw.cz) <= rw.len and math.abs(dz * rw.cx - dx * rw.cz) <= rw.wid - 5 then a.onRunway = true end
        end
    end
    return a.onRunway
end

-- Diagnostic (debugLog = true): what else is around the jet
local function logStructures(a, atJet)
    local function fmt(t) return #t > 0 and table.concat(t, ',') or 'none' end
    env.info(string.format('GroundCrewCart: structures - at jet (2 m): %s; at jet (6 m): %s; 8 m right: %s; 8 m left: %s; cart spot: %s',
        fmt(atJet), fmt(structuresAt(a, 0, 0, 6)), fmt(structuresAt(a, 0, 8, 2)),
        fmt(structuresAt(a, 0, -8, 2)), fmt(structuresAt(a, num('fwd') + num('shiftFwd'), num('right'), 2))))
end

local function getAnchor()
    if S.anchor then return S.anchor end
    if not ready() then return nil end
    local u = playerUnit()
    if not u then return nil end
    -- only on the ground and stopped (an air start gets its scene once it has landed and parked
    -- and asks for power or air)
    local okA, inAir = pcall(function() return u:inAir() end)
    if okA and inAir then return nil end
    local okV, v = pcall(function() return u:getVelocity() end)
    if okV and v and math.sqrt(v.x * v.x + v.z * v.z) > 1 then return nil end
    local p, o = u:getPoint(), u:getPosition()
    local a = { x = p.x, z = p.z, fx = o.x.x, fz = o.x.z, rx = o.z.x, rz = o.z.z,
                hdg = math.atan2(o.x.z, o.x.x), country = u:getCountry(), type = u:getTypeName(), unit = u:getName() }
    a.half = size(u) or 5
    a.neighbours, a.airbase, a.spotType, a.spotIndex = findNeighbours(a)
    local okD, desc = pcall(function() return u:getDesc() end)
    S.box = okD and boxOf(desc) or nil
    local note
    S.mode, S.override, note = aircraftMode(a.type, S.box)
    if S.box then S.box.shape = Cart.outline(S.box, a.type) end
    S.objsBy, S.geoBy, S.search, S.setup = nil, nil, nil, nil   -- built from this aircraft's values from here on
    env.info(string.format('GroundCrewCart: %s - %s%s', tostring(a.type), note,
        S.box and string.format(' (span %.1f m, length %.1f m)', S.box.half * 2, S.box.nose + S.box.tail) or ''))
    S.anchor = a
    Cart.findOwn(a)
    if setting('debugLog') then logStructures(a, structuresAt(a, 0, 0, 2)) end
    a.rule, a.extraRotate, a.forceSide, a.towOk = structureRules(a.structure)
    -- a structure's turn is for a cart on its hose: a truck that is the cart stands close beside the jet and
    -- turns only as far as its type says (Kabul 147, -47: it was on the MiG-29's nose; 24 Dec)
    if Cart.truckCart() then
        a.extraRotate = math.max(-num('maxForward'), math.min(num('maxRotate'), a.extraRotate or 0))
    end
    if a.onShip then a.rule = 'carrier' end
    -- a hangar, a shelter, hardened or not: the scene in front of it, whatever cart or truck it is - at the nose, its hose into the
    -- hangar, or outside; no room there: crew only (21 Dec, and one rule for all of them 26 Dec: 'that simplifies the code base')
    if a.rule == 'shelter' and a.structure and a.towOk ~= false then a.towOk, a.shelterTry = true, true end
    env.info(string.format('GroundCrewCart: parked in %s -> %s (spot %s type %s)', tostring(a.structure or 'the open'),
        a.rule, tostring(a.spotIndex), tostring(a.spotType)))
    return a
end

-- The jet stands somewhere it has no scene yet: could it have one there? Not on a ship or a runway. And what aircraft it is, for S.mode and its
-- settings: that was only known from its first scene on, so the first request after a hot start or a landing went straight to DCS, and the power was
-- on before the truck was there (30 Dec)
local stoodAt
Cart.sceneHere = function()
    local u = playerUnit()
    local p, typ = u:getPoint(), u:getTypeName()
    if not S.anchor and S.modeOf ~= typ then
        local okD, desc = pcall(function() return u:getDesc() end)
        S.box, S.modeOf = okD and boxOf(desc) or nil, typ
        S.mode, S.override = aircraftMode(typ, S.box)
    end
    if not (stoodAt and (p.x - stoodAt.x) ^ 2 + (p.z - stoodAt.z) ^ 2 < 4) then      -- (asked once a second: looked up once where it stands)
        local ab = nearestAirbase(p.x, p.z)
        stoodAt = { x = p.x, z = p.z, runways = runwaysOf(ab and ab:getName()) }
        stoodAt.ok = not (ab and isShip(ab)) and not Cart.onRunway(stoodAt)
    end
    return stoodAt.ok
end

-- Largest aircraft seen on each neighbouring spot (S.spotSize). Kept once seen, so the layout
-- doesn't change while that aircraft taxis away through its own strip.

local function aircraftAt(s)
    local best
    for _, T in ipairs(Cart.find(S.anchor, 'aircraft', s.x, s.z, 0, 8)) do
        if T.id and not T.ours and T.b then
            local half, back = math.max(math.abs(T.b.min.z), math.abs(T.b.max.z)), math.abs(T.b.min.x)
            if half > 1.5 and (not best or half > best.half) then
                best = { half = half, back = back, type = T.t, thing = T.p and T }       -- (thing: for the taxi network)
            end
        end
    end
    return best
end

local function corridors(a)
    local margin, len = num('margin'), num('corridorLength')
    local list = {}
    for _, n in ipairs(a.neighbours) do
        local seen = aircraftAt(n)
        local prev = S.spotSize[n.index]
        if seen and (not prev or seen.half > prev.half) then S.spotSize[n.index] = seen end
        local s = S.spotSize[n.index]
        local half = s and s.half or num('emptySpotSpan') / 2
        local back = s and s.back or num('emptySpotLength') / 2
        list[#list + 1] = { f0 = n.f - back - margin, f1 = n.f + len, r = n.r, half = half + margin,
                            label = string.format('%s %s span=%.1f', tostring(n.index), s and s.type or 'empty', half * 2) }
    end
    return list
end

-- Other units (parked AI aircraft, vehicles) a path runs into: a point every 4 m inside a unit's
-- own box, turned the way it stands and widened by pad. pathHits sees scenery and statics only.
-- Not the jet itself or our own. Returns how many, and the first one's type.
local unitHits = function(a, path, pad)
    pad = pad or 2
    local seen, n, first = {}, 0, nil
    for i = 1, #path - 1 do
        local f1, r1, f2, r2 = path[i][1], path[i][2], path[i + 1][1], path[i + 1][2]
        local steps = math.max(1, math.ceil(math.sqrt((f2 - f1) ^ 2 + (r2 - r1) ^ 2) / 4))
        for k = 0, steps do
            local f, r = f1 + (f2 - f1) * k / steps, r1 + (r2 - r1) * k / steps
            local x, z = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
            for _, T in ipairs(Cart.find(a, 'units', x, z, 1, 20)) do
                if T.id and T.id ~= a.unit and not T.ours and not seen[T.id] and Cart.inBox(T, x, z, pad) then
                    seen[T.id] = true
                    n = n + 1
                    first = first or T.t
                end
            end
        end
    end
    return n, first
end

-- The other aircraft on the ground within reach m of the jet: { T, f, r, v = m/s, w = its turn, rad/s, top = the fastest it's been seen, onWay }. On its way: moving, or it has moved since the scene was begun
-- and stands on no stand (it waits for another one, or for our truck). One that has only ever stood there isn't: the layout was made round it
-- (30 Dec, Nellis F60: two F-14s taxied out across the front as the truck came, and the cart appeared under one)
Cart.rolled, Cart.turning = {}, {}                              -- (from one scene to the next: one that stands in a queue is still on its way)
Cart.traffic = function(reach)
    local a, list = S.anchor, {}
    if not a then return list end
    local rolled, turning = Cart.rolled, Cart.turning
    local now = timer.getTime()
    for _, T in ipairs(Cart.find(a, 'units', a.x, a.z, 1, reach)) do
        if T.plane and not T.up and T.p and T.id and T.id ~= a.unit and not T.ours then
            local v = T.v and math.sqrt(T.v.x * T.v.x + T.v.z * T.v.z) or 0
            local f, r = toFrame(a, T.p.x, T.p.z)
            local on = v > 0.5
            if on then rolled[T.id] = true
            elseif rolled[T.id] then
                on = true
                for _, sp in ipairs(a.spots or {}) do if (sp.f - f) ^ 2 + (sp.r - r) ^ 2 < 8 * 8 then on = false; break end end
            end
            local h = T.x and math.atan2(T.x.z, T.x.x) or 0
            local k = turning[T.id] or { h = h, t = now, w = 0, top = 0 }
            turning[T.id] = k
            if now - k.t > 0.2 then
                k.w = math.max(-0.7, math.min(0.7, ((h - k.h + math.pi) % (2 * math.pi) - math.pi) / (now - k.t)))
                k.h, k.t = h, now
            end
            k.top = math.max(k.top, v)
            -- (braking: how much slower than at any time in the last 2 s)
            k.was = k.was or {}
            local slower = 0
            for i = #k.was, 1, -1 do
                if now - k.was[i][1] > 2 then table.remove(k.was, i) else slower = math.max(slower, k.was[i][2] - v) end
            end
            if not k.was[#k.was] or now > k.was[#k.was][1] then k.was[#k.was + 1] = { now, v } end
            k.since = v < 0.5 and (k.since or now) or nil                       -- (standing since)
            list[#list + 1] = { T = T, f = f, r = r, v = v, onWay = on, h = h, w = k.w, top = k.top, slower = slower, still = k.since and now - k.since or 0 }
        end
    end
    return list
end
-- Will one of them (o, as above) be over a place on the map (rad m round it) within secs, going on and turning as it does now? vx, vz: how that place moves (our truck)
Cart.sweeps = function(o, x, z, rad, secs, vx, vz)
    local b, h, px, pz = o.T.b, o.h, o.T.p.x, o.T.p.z
    if not b then return false end
    for i = 0, o.v > 0.5 and math.ceil(secs / 0.25) or 0 do
        local c, s = math.cos(h), math.sin(h)
        local dx, dz = x + (vx or 0) * 0.25 * i - px, z + (vz or 0) * 0.25 * i - pz
        local f, r = dx * c + dz * s, -dx * s + dz * c
        if f > b.min.x - rad and f < b.max.x + rad and r > b.min.z - rad and r < b.max.z + rad then return true end
        h = h + o.w * 0.25
        px, pz = px + math.cos(h) * o.v * 0.25, pz + math.sin(h) * o.v * 0.25
    end
    return false
end
-- Is a place straight ahead of it, or beside it, within its wings (pad m wider) and less than far m off?
Cart.inItsLane = function(o, x, z, pad, far)
    local b = o.T.b
    if not b then return false end
    local dx, dz, c, s = x - o.T.p.x, z - o.T.p.z, math.cos(o.h), math.sin(o.h)
    local f, r = dx * c + dz * s, -dx * s + dz * c
    return f > b.min.x - pad and f < b.max.x + far and r > b.min.z - pad and r < b.max.z + pad
end
-- How far a place is off the way of one of them: off the taxi line it's following, up to 110 m on, or with no line there off its way straight on. Not by where it points alone:
-- an F-5 steering back to its line after a corner, 47 m off, seemed to be coming over the cart too ('on this last test with an F-5 everything vanishes', 31 Dec)
-- And true if it's by the line
Cart.offItsWay = function(o, x, z)
    local a, c, s = S.anchor, math.cos(o.h), math.sin(o.h)
    local dx, dz = x - o.T.p.x, z - o.T.p.z
    local ahead, off = dx * c + dz * s, math.abs(-dx * s + dz * c)
    local g = a.taxiG
    if not g then return off end
    if o.pts == nil then                                        -- (once for each look round: Cart.traffic)
        local h = o.h - a.hdg
        local cf, cr = math.cos(h), math.sin(h)
        local start, sd
        for id = 1, #g.f do
            local df, dr = g.f[id] - o.f, g.r[id] - o.r
            local on, side = df * cf + dr * cr, math.abs(dr * cf - df * cr)
            if on > -5 and on < 40 and side < 6 and not g.closed[id] and next(g.cost[id]) then
                local d = math.abs(on) + 5 * side
                if not sd or d < sd then start, sd = id, d end
            end
        end
        o.pts = start and Cart.lineOn(g.f, g.r, g.cost, g.line, start, h, 110) or false
    end
    local pts = o.pts
    if not pts or pts.len < ahead - 10 then return off end
    local f, r = toFrame(a, x, z)
    local best = math.huge
    for i = 2, #pts do
        local p, q = pts[i - 1], pts[i]
        local df, dr = q[1] - p[1], q[2] - p[2]
        local l2 = df * df + dr * dr
        local t = l2 > 0 and math.max(0, math.min(1, ((f - p[1]) * df + (r - p[2]) * dr) / l2)) or 0
        best = math.min(best, math.sqrt((p[1] + df * t - f) ^ 2 + (p[2] + dr * t - r) ^ 2))
    end
    return best, true
end
-- Is one of them going to be over a place (rad m round it), straight ahead up to far m off or on round the bend along its taxi line? That line is what DCS goes by: an F-5 stood 50 m
-- short of the truck for good, wide of its line after the corner and facing off it, so by its nose the truck wasn't in its way (the picture, 31 Dec)
Cart.comesOver = function(o, x, z, rad, far)
    if Cart.inItsLane(o, x, z, rad, far) then return true end
    if o.top < 2 then return false end
    local off, byLine = Cart.offItsWay(o, x, z)
    return byLine and off < math.max(o.T.b.max.z, -o.T.b.min.z) + rad or false
end
-- One of them on its way within near m of a way (points { f, r }), or there in 4 or 8 s if it goes straight on? Its type and where it is
Cart.taxiingBy = function(pts, near)
    local far = 0
    for _, q in ipairs(pts) do far = math.max(far, math.sqrt(q[1] * q[1] + q[2] * q[2])) end
    for _, o in ipairs(Cart.traffic(far + near + 60)) do
        local vf, vr = 0, 0
        if o.onWay and o.v > 0.5 then local a = S.anchor; vf, vr = o.T.v.x * a.fx + o.T.v.z * a.fz, o.T.v.x * a.rx + o.T.v.z * a.rz end
        for s = 0, o.onWay and (o.v > 0.5 and 8 or 0) or -1, 4 do
            local f, r = o.f + vf * s, o.r + vr * s
            for i = 1, #pts do
                local p, q = pts[i], pts[i + 1] or pts[i]
                local df, dr = q[1] - p[1], q[2] - p[2]
                local l2 = df * df + dr * dr
                local t = l2 > 0 and math.max(0, math.min(1, ((f - p[1]) * df + (r - p[2]) * dr) / l2)) or 0
                if (p[1] + df * t - f) ^ 2 + (p[2] + dr * t - r) ^ 2 < near * near then return o.T.t, o.f, o.r end
            end
        end
    end
end

-- Is there something right in front of a vehicle (up to 9 m)? jf, jr: where it is, in the jet's frame. sure: under an outline only
-- if a vehicle set down there stands on a roof
Cart.runsInto = function(u, jf, jr, sure)
    local a, o = S.anchor, u:getPosition()
    local ph = math.atan2(o.x.z, o.x.x) - a.hdg
    local cf, cr = math.cos(ph), math.sin(ph)
    local q = { jf + 9 * cf, jr + 9 * cr }
    -- (Tabuk 65 and 177: open ground all along, but it had tried 40 places and took the next for a roof - 25 Dec)
    local cov, _, T = coveredAt(a, q[1], q[2])
    if cov and not Cart.lineThrough(a, q, T) then return not sure or Cart.onGround(a, q[1], q[2]) == false end
    local way = { { jf + 3 * cf, jr + 3 * cr }, q }
    return (pathHits(a, way, 1)) > 0 or sure and (unitHits(a, { { jf + 6 * cf, jr + 6 * cr }, q }, 1)) > 0
end
-- what's in the world along a planned path (points { f, r }): structures over it (the jet's own
-- only within ownNear m of ownAt), scenery/statics, other units. nil if clear, else why (and, clear, how many
-- taxi lights it goes over)
local function worldBlocked(a, pts, ownAt, ownNear)
    -- under the jet's own hangar or shelter: fine near ownAt, and on the stretch from either end of
    -- the path that stays under it - driving out of it, or in - but not going under it again in the
    -- middle (once the straights were checked all along, the way out of a deep hangar was 'under'
    -- its own roof past the 12 m: Bagram 52, 92, 107, Kabul 33, 116 - 22 Dec)
    local covs = {}
    for i = 1, #pts, 2 do
        local q = pts[i]
        local cov, mine, T = coveredAt(a, q[1], q[2])
        -- (under something that isn't its own: no need to look any further along)
        if cov and not mine and Cart.lineThrough(a, q, T) then cov = nil end
        if cov and not mine and not Cart.openThere(a, q, T, ownAt) then
            return string.format('under %s at %.0f,%.0f', tostring(cov), q[1], q[2])
        end
        covs[#covs + 1] = { q = q, cov = cov, own = mine, T = T }
    end
    local own = a.structure and ownAt
    local lead, tail = 0, #covs + 1
    if own then
        while lead < #covs and covs[lead + 1].own do lead = lead + 1 end
        while tail > lead + 1 and covs[tail - 1].own do tail = tail - 1 end
    end
    for k, c in ipairs(covs) do
        if c.cov then
            local q = c.q
            local nearOwn = own and c.own
                and (k <= lead or k >= tail or (q[1] - ownAt[1]) ^ 2 + (q[2] - ownAt[2]) ^ 2 <= (ownNear or 12) ^ 2)
            if not nearOwn and not Cart.openThere(a, q, c.T, ownAt) then
                return string.format('under %s at %.0f,%.0f', tostring(c.cov), q[1], q[2])
            end
        end
    end
    local n, w, _, lights = pathHits(a, pts, 1.5, nil, true)
    if n > 0 then return tostring(w) .. ' in the way' end
    local nu, wu = unitHits(a, pts, 1)
    if nu > 0 then return tostring(wu) .. ' in the way' end
    return nil, lights
end
-- Does the stretch between the jet and the taxiway go through another stand under a roof? The taxi
-- lines through them count as further, but this part isn't on the lines: Nellis 79 went 53 m across
-- through stand 74, and into the jet that had just come up there (22 Dec).
-- a.allowRoofed: nothing else goes, so through it after all
local function throughRoofed(a, pts)
    if a.allowRoofed then return nil end
    for _, sp in ipairs(a.roofedStands or {}) do
        for i = 1, #pts do
            local p, q = pts[math.max(1, i - 1)], pts[i]
            local df, dr = q[1] - p[1], q[2] - p[2]
            local L2 = df * df + dr * dr
            local u = L2 > 0 and math.max(0, math.min(1, ((sp.f - p[1]) * df + (sp.r - p[2]) * dr) / L2)) or 0
            if (p[1] + df * u - sp.f) ^ 2 + (p[2] + dr * u - sp.r) ^ 2 < 81 then
                a.saidRoofed = true                                -- (something was turned down for it: worth trying again without)
                return string.format('through the covered stand %s at %.0f,%.0f', tostring(sp.index), sp.f, sp.r)
            end
        end
    end
    return nil
end

-- How high DCS would put the tow vehicle at (f, r) in the jet's frame: spawned there for a
-- moment and taken away again. Under a hangar's roof it can stand on the roof (Bagram 14, Kabul
-- 116), and the structure's box can't say where the roof ends - its apron is in the box too
-- (Bagram 52: the vehicle 35 m out on the apron; 21 Dec). nil if it couldn't be spawned.
local function towAglAt(a, vtype, f, r, h)
    local x, y = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
    local name = DRIVE_NAME .. '_probe'
    local agl, t0 = nil, os.clock()
    pcall(function()
        Cart.addGroup(a.country, Group.Category.GROUND, {
            name = name, task = 'Ground Nothing', visible = false,
            route = { points = { { x = x, y = y, type = 'Turning Point', action = 'Off Road', speed = 0,
                                   ETA = 0, ETA_locked = true, task = { id = 'ComboTask', params = { tasks = {} } } } } },
            units = { { name = name .. '_1', type = vtype, x = x, y = y, heading = a.hdg + (h or 0),
                        skill = 'Average', playerCanDrive = false } } })
        local g = Group.getByName(name)
        if g then
            local p = g:getUnit(1):getPoint()
            agl = p.y - land.getHeight({ x = p.x, y = p.z })
            g:destroy()
        end
    end)
    S.probeN, S.probeMs = (S.probeN or 0) + 1, (S.probeMs or 0) + (os.clock() - t0) * 1000
    Cart.stood(a, f, r, agl)
    return agl
end

-- Does a vehicle set down there stand on the ground? In a building's box there's open ground too: its mouth, the apron in front of it, a
-- whole row's yard (of 3,091 places in one tried in DCS 1,278 were), and DCS doesn't say where. So one is set down there for a moment: under a
-- roof it stands on it. Each place (1.6 m) once for as long as the jet stands there, at most 240 to a scene (0.3 ms each); nil once they've run
-- out: not known
Cart.onGround = function(a, f, r)
    local known, L = Cart.lookOf(a).ground, a.looks or { left = 240 }
    a.looks = L
    local cf, cr = math.floor(f / 1.6 + 0.5), math.floor(r / 1.6 + 0.5)
    local key = cf .. ':' .. cr
    if known[key] ~= nil then return known[key] end
    if L[key] == nil then
        if L.left <= 0 then L.out = true; return nil end
        L.left = L.left - 1
        -- (the truck that is the cart, where nothing's towed: asked with no type, DCS set nothing down, and it was a roof everywhere - Tabuk 165, MiG-29)
        local agl = towAglAt(a, (Cart.towObject() or {}).type or setting('driveType') or setting('parkedType'), cf * 1.6, cr * 1.6, 0)
        L[key] = agl ~= nil and agl < 0.5
        if agl and (agl < 0.5 or agl > 2.5) then known[key] = L[key] end          -- (in between it may stand on something that goes again)
    end
    return L[key]
end
-- A wall, a fence, a post: too thin for a vehicle set down there to find it, and its box is all there is of it. (Its box not known: by its name)
Cart.thin = function(T)
    local b = T.b
    if not b then return (T.t:find('FENCE') or T.t:find('WALL')) ~= nil end
    return math.min(b.max.x - b.min.x, b.max.z - b.min.z) < 3
end
-- Is a place in the box of a thing (T) open all the same, for a vehicle to go over: in the middle and to both sides of its way? from: where the
-- vehicle stands already
Cart.openThere = function(a, q, T, from)
    if not T or Cart.thin(T) then return false end
    if from and (q[1] - from[1]) ^ 2 + (q[2] - from[2]) ^ 2 < 3.5 * 3.5 then return true end
    for _, d in ipairs({ { 0, 0 }, { 1.6, 0 }, { -1.6, 0 }, { 0, 1.6 }, { 0, -1.6 } }) do
        if not Cart.onGround(a, q[1] + d[1], q[2] + d[2]) then return false end
    end
    return true
end

-- for the other parts
Cart.roofKnown, Cart.noteRoof, Cart.nearRoof, Cart.structuresAt, Cart.coveredAt = roofKnown, noteRoof, nearRoof, structuresAt, coveredAt
Cart.pathHits, Cart.runwayCrossings, Cart.getAnchor, Cart.aircraftAt, Cart.corridors = pathHits, runwayCrossings, getAnchor, aircraftAt, corridors
Cart.unitHits, Cart.worldBlocked, Cart.throughRoofed, Cart.towAglAt = unitHits, worldBlocked, throughRoofed, towAglAt
end

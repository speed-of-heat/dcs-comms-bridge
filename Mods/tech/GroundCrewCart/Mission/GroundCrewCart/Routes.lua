-- Routes.lua - a part of GroundCrewCart.lua
-- The way out as a line on the ground: curves a vehicle can drive, onto a taxiway and along it; the easiest of those that
-- are clear.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Routes = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local env, jetToWorld, num, setting = Cart.take('env jetToWorld num setting')   -- from Basics
local pathHits, runwayCrossings, throughRoofed = Cart.take('pathHits runwayCrossings throughRoofed')
local worldBlocked = Cart.take('worldBlocked')   -- from Surroundings
local closeForOthers, nearestTaxiM, taxiBlocked = Cart.take('closeForOthers nearestTaxiM taxiBlocked')
local taxiEdgesNear, taxiFrom, taxiGraph, taxiNear = Cart.take('taxiEdgesNear taxiFrom taxiGraph taxiNear')
local taxiWayOut, unzig = Cart.take('taxiWayOut unzig')   -- from Taxiways

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    -- the tightest turn each vehicle drives, metres (MeasureTurning, Nevada, 20 Dec)
    turnRadius = { default = 9, Hummer = 8, FORD150 = 8, Land_Rover_109_S3 = 7.5, Land_Rover_101_FC = 7.5,
                   M92_M151A2 = 7.5, ['Ural-4320 APA-5D'] = 11 },
    awayNet = 85,             -- how far along them it goes where it can't get out of the pilot's view, metres (was 150 - Kabul 150, 21 Dec); it comes back from there
    -- what a way out costs on top of its length, metres
    offLineCost = 3,          -- a metre off the painted lines counts as this many on them
    offPavingCost = 10,       -- and over grass or earth as this many more, in as well as out
    crossLineCost = 30,       -- each painted line it would cut across before joining one
    badEndCost = 160,         -- it could only end by another shelter, or pointing at one
    shelterTurnCost = 20,     -- out of a shelter or hangar: it turns off near the jet, to the side the vehicle stands on
    shelterAcrossCost = 20,   -- and to the other side (80 at first: it made no difference - 24 Dec)
})

-- Planner (20 Dec) ------------------------------------------------
-- Dubins paths: the shortest forward-only path between two poses for a minimum turning radius R
-- (arcs and straights). Jet frame: f forward, r right, heading h with (cos h, sin h) = (df, dr).
-- Worked in a standard frame (x = f, y = -r, theta = -h: anticlockwise positive).
local TWO_PI = 2 * math.pi
local function mod2pi(a) return a - TWO_PI * math.floor(a / TWO_PI) end

-- the six words: each returns t, p, q (in units of R) or nil
local words = {
    LSL = function(a, b, d, sa, sb, ca, cb, cab)
        local p2 = 2 + d * d - 2 * cab + 2 * d * (sa - sb)
        if p2 < -1e-9 then return nil end; p2 = math.max(p2, 0)
        local tmp = math.atan2(cb - ca, d + sa - sb)
        return mod2pi(-a + tmp), math.sqrt(p2), mod2pi(b - tmp)
    end,
    RSR = function(a, b, d, sa, sb, ca, cb, cab)
        local p2 = 2 + d * d - 2 * cab + 2 * d * (sb - sa)
        if p2 < -1e-9 then return nil end; p2 = math.max(p2, 0)
        local tmp = math.atan2(ca - cb, d - sa + sb)
        return mod2pi(a - tmp), math.sqrt(p2), mod2pi(-b + tmp)
    end,
    LSR = function(a, b, d, sa, sb, ca, cb, cab)
        local p2 = -2 + d * d + 2 * cab + 2 * d * (sa + sb)
        if p2 < -1e-9 then return nil end; p2 = math.max(p2, 0)
        local p = math.sqrt(p2)
        local tmp = math.atan2(-ca - cb, d + sa + sb) - math.atan2(-2, p)
        return mod2pi(-a + tmp), p, mod2pi(-b + tmp)
    end,
    RSL = function(a, b, d, sa, sb, ca, cb, cab)
        local p2 = d * d - 2 + 2 * cab - 2 * d * (sa + sb)
        if p2 < -1e-9 then return nil end; p2 = math.max(p2, 0)
        local p = math.sqrt(p2)
        local tmp = math.atan2(ca + cb, d - sa - sb) - math.atan2(2, p)
        return mod2pi(a - tmp), p, mod2pi(b - tmp)
    end,
    RLR = function(a, b, d, sa, sb, ca, cb, cab)
        local tmp = (6 - d * d + 2 * cab + 2 * d * (sa - sb)) / 8
        if math.abs(tmp) > 1 + 1e-9 then return nil end; tmp = math.max(-1, math.min(1, tmp))
        local p = mod2pi(TWO_PI - math.acos(tmp))
        local t = mod2pi(a - math.atan2(ca - cb, d - sa + sb) + p / 2)
        return t, p, mod2pi(a - b - t + p)
    end,
    LRL = function(a, b, d, sa, sb, ca, cb, cab)
        local tmp = (6 - d * d + 2 * cab + 2 * d * (sb - sa)) / 8
        if math.abs(tmp) > 1 + 1e-9 then return nil end; tmp = math.max(-1, math.min(1, tmp))
        local p = mod2pi(TWO_PI - math.acos(tmp))
        local t = mod2pi(-a - math.atan2(ca - cb, d + sa - sb) + p / 2)
        return t, p, mod2pi(mod2pi(b) - a - t + p)
    end,
}
local ORDER = { 'LSL', 'RSR', 'LSR', 'RSL', 'RLR', 'LRL' }

-- every Dubins path from (f0, r0, h0) to (f1, r1, h1), shortest first: { word, t, p, q, len }
local function dubinsAll(f0, r0, h0, f1, r1, h1, R)
    local x0, y0, th0 = f0, -r0, -h0
    local dx, dy = f1 - f0, -r1 + r0
    local D = math.sqrt(dx * dx + dy * dy)
    local d = D / R
    local phi = math.atan2(dy, dx)
    local a, b = mod2pi(th0 - phi), mod2pi(-h1 - phi)
    local sa, sb, ca, cb, cab = math.sin(a), math.sin(b), math.cos(a), math.cos(b), math.cos(a - b)
    local out = {}
    for _, w in ipairs(ORDER) do
        local t, p, q = words[w](a, b, d, sa, sb, ca, cb, cab)
        if t then out[#out + 1] = { word = w, t = t, p = p, q = q, len = (t + p + q) * R, R = R,
                                    f0 = f0, r0 = r0, h0 = h0 } end
    end
    table.sort(out, function(u, v) return u.len < v.len end)
    return out
end

-- points along a path every `step` m (and at each segment's end): { f, r, h }
-- (fine: the straight too, every `step` m - for checking it; the route itself keeps a straight
-- as its two ends, for DCS to drive)
local function dubinsPoints(path, step, fine)
    local R = path.R
    local x, y, th = path.f0, -path.r0, -path.h0
    local pts = { { x, -y, -th } }
    local segs = { { path.word:sub(1, 1), path.t * R }, { path.word:sub(2, 2), path.p * R }, { path.word:sub(3, 3), path.q * R } }
    for _, sg in ipairs(segs) do
        local kind, L = sg[1], sg[2]
        local n = math.max(1, math.ceil(L / step))
        if kind == 'S' and not fine then n = 1 end
        local ds = L / n
        for _ = 1, n do
            if kind == 'S' then
                x, y = x + ds * math.cos(th), y + ds * math.sin(th)
            elseif kind == 'L' then
                local dth = ds / R
                x, y = x - R * math.sin(th) + R * math.sin(th + dth), y + R * math.cos(th) - R * math.cos(th + dth)
                th = th + dth
            else
                local dth = ds / R
                x, y = x + R * math.sin(th) - R * math.sin(th - dth), y - R * math.cos(th) + R * math.cos(th - dth)
                th = th - dth
            end
            if L > 1e-6 then pts[#pts + 1] = { x, -y, -th } end
        end
    end
    return pts
end


-- The routes it plans are driven slow (driveSlowSpeed: DCS follows an arc at 7 km/h - MeasureTurning
-- round 3) on the vehicle's measured turning radius (turnRadius) plus a little, and are only used
-- if they keep PLAN_CLEAR from the vehicle's centre to the jet's box, miss scenery, statics and
-- other units, and aren't under a structure (the jet's own only near where it stands).
Cart.PLAN_CLEAR = 3.0
local function planRadius(typ)
    local t = setting('turnRadius')
    local R = type(t) == 'table' and (t[typ] or t.default) or nil
    return (tonumber(R) or 9) + 0.5
end
local boxClear = Cart.jetClear
-- the shortest Dubins path between two poses that keeps clear of the jet (and of `others`:
-- { f, r, radius }); the first `nearStart` metres need only keep the clearance it starts with
-- (it is already there), likewise the last `nearEnd` the clearance of where it ends
local TURN_COST = 0.4                                          -- metres a degree
Cart.LIGHT_COST = 12                                    -- metres for each taxi light it would go over
-- Would a vehicle run into the jet if it went straight on from somewhere on this way in? DCS leaves out a last
-- short curve and does just that (Kandahar 232, Tarinkot 14, Kobuleti 28: down the centreline at the nose; 24 Dec).
-- pts: { f, r, heading }; looked at from its front to 9 m ahead of its middle
Cart.aimsAtJet = function(pts, box)
    for _, q in ipairs(pts) do
        if q[1] * q[1] + q[2] * q[2] < 40 * 40 then
            local cf, cr = math.cos(q[3]), math.sin(q[3])
            for s = 3, 9 do
                if Cart.jetClear(q[1] + s * cf, q[2] + s * cr, box) < 1.8 then return true end
            end
        end
    end
    return false
end
-- what a path costs: its length, and turning over 60 deg - the shortest looped round where a longer
-- one just drove off (Kandahar 302, Bagram 13), and DCS left the loops (the runs, 22 Dec)
local function pathCost(w)
    local turn = math.deg(w.t + w.q + ((w.word == 'LRL' or w.word == 'RLR') and w.p or 0))
    return w.len + math.max(0, turn - 60) * TURN_COST
end
local function dubinsClear(f0, r0, h0, f1, r1, h1, R, box, others, nearStart, nearEnd, easy)
    local c0, c1 = boxClear(f0, r0, box), boxClear(f1, r1, box)
    local all = dubinsAll(f0, r0, h0, f1, r1, h1, R)
    if easy then table.sort(all, function(p, q) return pathCost(p) < pathCost(q) end) end
    for _, path in ipairs(all) do
        -- (the straight checked all along: only its ends were, and a straight past the nose came
        -- within 2 m of the jet - Kandahar 304, 21 Dec)
        local pts = dubinsPoints(path, 1, true)
        local ok, why, run = true, nil, 0
        for i, q in ipairs(pts) do
            if i > 1 then run = run + math.sqrt((q[1] - pts[i - 1][1]) ^ 2 + (q[2] - pts[i - 1][2]) ^ 2) end
            local need = Cart.PLAN_CLEAR
            if nearStart and run <= nearStart then need = math.min(need, math.max(1.6, c0 - 0.3)) end
            if nearEnd and path.len - run <= nearEnd then need = math.min(need, math.max(1.6, c1 - 0.3)) end
            local c = boxClear(q[1], q[2], box)
            if c < need then ok, why = false, string.format('too near the jet at %.0f,%.0f', q[1], q[2]); break end
            for _, o in ipairs(others or {}) do
                if (q[1] - o[1]) ^ 2 + (q[2] - o[2]) ^ 2 < o[3] * o[3] then
                    ok, why = false, string.format('through the scene at %.0f,%.0f', q[1], q[2]); break
                end
            end
            if not ok then break end
        end
        if ok then return path end
    end
    return nil
end

local planOffAt
-- No way onto the taxi line: over a runway - the lines are cut short of one, but a stand by a runway has some on the
-- other side of it (San Carlos FOB 4: 19 m along it - 25 Dec) - or round in a circle: with a tent on the stand's only line it went round one of
-- 92 m to join what was left of it, 4 m away, in front of the jet (Bagram 13 - 26 Dec; the next worst of 229 is 6 m further than straight)
Cart.badJoin = function(path)
    if path.t + path.q + ((path.word == 'LRL' or path.word == 'RLR') and path.p or 0) > math.rad(270) then return true end
    local pts = {}
    for _, q in ipairs(dubinsPoints(path, 4)) do pts[#pts + 1] = { q[1], q[2] } end
    return runwayCrossings(S.anchor, pts) > 0
end
-- No way at all that it can plan: straight on, the way that gets it out of view, else as far as it's clear, and never nearer than 20 m to a runway:
-- it's gone there, on the move (26 Dec: 'we dont want it blocking access to the runway'). Ein Shamer 2: the stand's line goes
-- straight onto the runway, 58 m ahead of the hangar
Cart.lastWay = function(f, r, h)
    local a, best = S.anchor, nil
    -- (20 m to its edge, whichever way that is: a.runways has 5 m of it already)
    runwayCrossings(a, {})                                 -- (fills a.runways)
    local function nearRunway(q)
        local x, z = a.x + a.fx * q[1] + a.rx * q[2], a.z + a.fz * q[1] + a.rz * q[2]
        for _, rw in ipairs(a.runways or {}) do
            local dx, dz = x - rw.x, z - rw.z
            local along, across = math.max(0, math.abs(dx * rw.cx + dz * rw.cz) - rw.len), math.max(0, math.abs(-dx * rw.cz + dz * rw.cx) - rw.wid)
            if along * along + across * across < 15 * 15 then return true end
        end
        return false
    end
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local gap = math.min(2.5, boxClear(f, r, box) - 0.3)
    -- (every 15 deg as the jet stands: along the row as well. As the truck stood, Palmachim 95 had only 8 m straight ahead, and was gone
    -- 18 m in front of the nose - 26 Dec)
    if a.looks then a.looks.left = math.max(a.looks.left, 60) end
    -- (the one that would do best with nothing in the way first, and no further once none of the rest can do better: 52 ms at Palmachim 98)
    local ways = {}
    for _, k in ipairs({ 0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7 }) do
        local b = math.rad(15 * k)
        local turn = math.abs(math.deg((b - h + math.pi) % (2 * math.pi) - math.pi))
        if turn <= 130 then
            local least = turn * 0.3 + 300 - 2 * 132
            for s = 4, 132, 4 do
                local qf, qr = f + s * math.cos(b), r + s * math.sin(b)
                if qf * qf + qr * qr > 45 * 45 and not Cart.inView(qf, qr, 12) then least = turn * 0.3 + s * 0.2; break end
            end
            ways[#ways + 1] = { b = b, turn = turn, least = least, n = #ways }
        end
    end
    table.sort(ways, function(p, q) if p.least ~= q.least then return p.least < q.least end return p.n < q.n end)
    for _, w in ipairs(ways) do
        if best and best.score <= w.least then break end
        local b, turn = w.b, w.turn
        do
            local ux, uy, L, out = math.cos(b), math.sin(b), 0, false
            for s = 4, 132, 4 do
                local p, q = { f + (s - 4) * ux, r + (s - 4) * uy }, { f + s * ux, r + s * uy }
                if boxClear(q[1], q[2], box) < gap or nearRunway(q)
                   or throughRoofed(a, { p, q }) or worldBlocked(a, { p, q, { q[1] + 7 * ux, q[2] + 7 * uy } }, { f, r }, 12) then break end      -- (its nose is 3.4 m ahead of it)
                L = s
                if q[1] ^ 2 + q[2] ^ 2 > 45 * 45 and not Cart.inView(q[1], q[2], 12) then out = true; break end
            end
            local score = turn * 0.3 + (out and L * 0.2 or 300 - 2 * L)
            if L >= 8 and (not best or score < best.score) then best = { score = score, b = b, L = L, out = out } end
        end
    end
    if not best then return nil end
    local pts = {}
    for s = 8, best.L, 12 do pts[#pts + 1] = { f + s * math.cos(best.b), r + s * math.sin(best.b), slow = s < 20 } end
    pts[#pts + 1] = { f + best.L * math.cos(best.b), r + best.L * math.sin(best.b) }
    env.info(string.format('GroundCrewCart: no way out that can be planned: straight on to %.0f deg, %.0f m, %s', math.deg(best.b), best.L, best.out and 'out of view' or 'as far as it goes'))
    return { pts = pts, len = 0, word = 'S', along = best.L, join = { f, r }, toView = true, last = true }
end
-- Where a way out may end. DCS won't drive to a point by a shelter or hangar, nor at one: it goes round, from the
-- start. Krymsk 10's way ended 6 m from the middle of the next shelter ('Krymsk10 is going the wrong way' - 
-- 24 Dec). 1010 ways out of the Caucasus shelters: over 6 m off their route at 64-89% of those ending within 25 m of
-- another shelter, 30-90% pointing at one (within 22 m to the side) up to 80 m ahead; else 0-15%
Cart.goodEnd = function(f, r, ux, uy)
    for _, sp in ipairs(S.anchor.roofedStands or {}) do
        local df, dr = sp.f - f, sp.r - r
        local ahead = df * ux + dr * uy
        if df * df + dr * dr < 25 * 25 or ahead > 0 and ahead < 80 and math.abs(dr * ux - df * uy) < 22 then return false end
    end
    return true
end
-- the furthest such end along a way out (pts from the join, at most `limit` m along; not within 45 m of the jet):
-- { i = the point it comes before, f, r, run }, or nil
Cart.endAt = function(pts, join, limit)
    local run, last, best = 0, join, nil
    for i, q in ipairs(pts) do
        if not q.slow then
            local L = math.sqrt((q[1] - last[1]) ^ 2 + (q[2] - last[2]) ^ 2)
            if L > 0.5 then
                local ux, uy = (q[1] - last[1]) / L, (q[2] - last[2]) / L
                for k = 1, math.max(1, math.ceil(L / 4)) do
                    local s = math.min(L, k * 4)
                    if run + s > limit then return best end
                    local f, r = last[1] + ux * s, last[2] + uy * s
                    if f * f + r * r >= 45 * 45 and Cart.goodEnd(f, r, ux, uy) then best = { i = i, f = f, r = r, run = run + s } end
                end
            end
            run, last = run + L, q
        end
    end
    return best
end
-- Out of a shelter or hangar DCS goes its own way round to a point further on, not along the route: over 5 m
-- off by the jet at 43% of the ways out of the Caucasus shelters that turn across in front of the jet to the
-- other side from where the vehicle stands, 36% (and never far) of those that turn off to its own side, none of
-- those straight on (9 maps, 23 Dec; in the open under 1%). So: straight on, else to its own side, where it can.
-- pts: the way out from (f, r), jet frame. Returns metres to add to its cost
function Cart.shelterTurn(r, pts)
    if not S.anchor.structure then return 0 end
    for _, q in ipairs(pts) do
        if q[1] * q[1] + q[2] * q[2] > 62 * 62 then return 0 end
        if math.abs(q[2]) > 12 then
            if q[2] * r > 0 or math.abs(r) < 1.5 then return num('shelterTurnCost') end
            return num('shelterAcrossCost')
        end
    end
    return 0
end
-- the way out as a whole, the mirror of the way in: a place to go, about `want` along the taxiways and
-- well away from the jet; the taxiway route there; and the easiest way onto it from where it stands -
-- the turning all along counted, on the taxiways too. (planOffAt takes the first way onto a taxiway
-- that will do, the shortest first: it looped, and DCS left the loops - Kandahar 302, 49, Bagram 13,
-- 22 Dec.) nil, why if nothing will do: then planOffAt
local function planOffWhole(typ, f, r, h)
    local a = S.anchor
    local g = taxiGraph(a)
    if not g then return nil, 'no taxi network' end
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local R = planRadius(typ)
    local want = num('awayNet')
    local src = taxiNear(g, f + 10, r, 70, nil)
    if not src then return nil, 'no taxiway near' end
    local far, reach = {}, want * 1.4
    -- (not to where it stands on the grass, if the line by the jet is paved: a stand's line went on 26 m past the back of the apron, and that was the
    -- only place out of sight - through the wire of a fence there, Porvenir F03: 29 Dec)
    local paved = not Cart.onGrass(g.f[src], g.r[src])
    local function grassy(id) return paved and Cart.onGrass(g.f[id], g.r[id]) end
    -- where it's out of view and not at a stand or a hangar, the first such place each way (25 Dec: 85 m and gone, in
    -- the middle of what the pilot sees; to another stand's line for want of a place on the straight; into the dead end of the row)
    local function outOfView()
        local d0, prev = taxiFrom(g, src, 330)
        local good, here = {}, Cart.toRunway(f, r)
        local _, from = Cart.toRunway(g.f[src], g.r[src])
        for id in pairs(d0) do
            local gf, gr = g.f[id], g.r[id]
            if gf * gf + gr * gr >= 45 * 45 and not (g.atStand or {})[id] and not Cart.inView(gf, gr, 15) then
                local ok = true
                for _, sp in ipairs(a.roofedStands or {}) do
                    if (sp.f - gf) ^ 2 + (sp.r - gr) ^ 2 < 28 * 28 then ok = false; break end
                end
                for _, sp in ipairs(ok and a.spots or {}) do
                    if sp ~= a.ownSpot and (sp.f - gf) ^ 2 + (sp.r - gr) ^ 2 < 20 * 20 then ok = false; break end
                end
                if ok and grassy(id) then ok = false end
                good[id] = ok or nil
            end
        end
        for id in pairs(good) do
            if not good[prev[id]] then
                local s = math.sqrt(g.f[id] ^ 2 + g.r[id] ^ 2)
                far[#far + 1] = { id = id, s = s, d = d0[id], tip = Cart.deadEnd(g, id), more = Cart.byRunway(here, g.f[id], g.r[id], from) }
            end
        end
        table.sort(far, function(p, q)
            if p.d + p.more ~= q.d + q.more then return p.d + p.more < q.d + q.more end
            return p.id < q.id
        end)
    end
    local function findFar()
        local d0, prev = taxiFrom(g, src, reach)
        local real = { [src] = 0 }                         -- (metres driven: d counts some stretches as longer)
        local function metres(id)
            local chain = {}
            while id and not real[id] do chain[#chain + 1] = id; id = prev[id] end
            local m = real[id] or 0
            for k = #chain, 1, -1 do
                local n = chain[k]
                m = m + math.sqrt((g.f[n] - g.f[id]) ^ 2 + (g.r[n] - g.r[id]) ^ 2)
                real[n], id = m, n
            end
            return m
        end
        for id, d in pairs(d0) do
            local s = math.sqrt(g.f[id] ^ 2 + g.r[id] ^ 2)
            if d >= want * 0.8 and s >= 40 and metres(id) >= want * 0.8 - 0.5 then far[#far + 1] = { id = id, s = s, d = d, tip = Cart.deadEnd(g, id) or grassy(id) } end
        end
    end
    outOfView()
    local hidden = #far > 0
    if not hidden then findFar() end
    -- only out through a covered stand, which counts as much further (taxiGraph): look past it (Nellis 78)
    if #far == 0 then reach = want * 1.4 + 200; findFar() end
    -- (along a taxiway before the end of a line)
    if not hidden then table.sort(far, function(p, q)
        if p.tip ~= q.tip then return not p.tip end
        if p.s ~= q.s then return p.s > q.s end
        return p.id < q.id
    end) end
    local dests = {}
    for _, q in ipairs(far) do                             -- the farthest, and up to 3 more in other directions
        local new = true
        for _, d in ipairs(dests) do
            if (g.f[q.id] - g.f[d.id]) ^ 2 + (g.r[q.id] - g.r[d.id]) ^ 2 < 50 * 50 then new = false; break end
        end
        if new then dests[#dests + 1] = q end
        if #dests >= 4 then break end
    end
    if #dests == 0 then return nil, 'nowhere to go along the taxiways' end
    local edges = taxiEdgesNear(g, f, r, 60)
    local cands, by = {}, {}
    for _, e in ipairs(edges) do by[e[1]], by[e[2]] = true, true end
    for _, D in ipairs(dests) do
        -- (at the end of a long stretch without a point on it, it's further than `reach`: no way back from there was found, and
        -- no way out at all - Hatzerim 84, 300 m of taxiway, 24 Dec)
        local dist, nxt = taxiFrom(g, D.id, hidden and D.d + 60 or math.max(reach, D.d) + 150, by)
        local real = { [D.id] = 0 }                        -- (metres on to D: dist counts some stretches as longer)
        local function metresOn(id)
            local chain = {}
            while id and not real[id] do chain[#chain + 1] = id; id = nxt[id] end
            local m = real[id] or 0
            for k = #chain, 1, -1 do
                local n = chain[k]
                m = m + math.sqrt((g.f[n] - g.f[id]) ^ 2 + (g.r[n] - g.r[id]) ^ 2)
                real[n], id = m, n
            end
            return m
        end
        for _, e in ipairs(edges) do
            local n0, n1 = e[1], e[2]
            if nxt[n0] == n1 then                          -- along the way to D
                -- joining at the line's point, or part way along to the next: only at its points, 15 m apart,
                -- it went across the corner to the one after it instead of out to the taxiway and round
                -- (Krymsk 7, a shelter with the taxiway across its front - 23 Dec)
                if not e.joins then
                    e.joins = {}
                    local L = math.sqrt((g.f[n1] - g.f[n0]) ^ 2 + (g.r[n1] - g.r[n0]) ^ 2)
                    for s = 0, math.min(L - 2, 24), 3 do
                        local jf, jr = g.f[n0] + s * math.cos(e[3]), g.r[n0] + s * math.sin(e[3])
                        e.joins[#e.joins + 1] = { s = s, f = jf, r = jr, h = e[3], least = math.sqrt((jf - f) ^ 2 + (jr - r) ^ 2) }
                    end
                end
                for _, j in ipairs(e.joins) do
                    -- (how much further from the jet D is counts a little: all else equal, well away)
                    -- the metres along the taxiways it has to drive anyway are free: they made a short cut
                    -- across the neighbours' lines look cheaper than its own line and round (Gelendzhik 4)
                    cands[#cands + 1] = { n0 = n0, f = j.f, r = j.r, h = e[3], D = D, nxt = nxt, j = j,
                        rest = dist[n0] - j.s - math.min(metresOn(n0) - j.s, want) - D.s * 0.3 + (D.tip and 100 or 0) + (D.more or 0) }
                end
            end
        end
    end
    -- the cheapest first; what its path to the line costs is only worked out once the straight line there
    -- would make it the next (there are thousands at a big apron)
    local offLine = num('offLineCost')
    local least, wait, at0 = {}, {}, 1
    for i, c in ipairs(cands) do least[i] = c.j.least * offLine + c.rest end
    local order = Cart.lowest(least, #cands, #cands)
    local function nextCand()
        while true do
            local w = wait[#wait]                          -- (worked out: the lowest last)
            local i = order[at0]
            if not i or (w and w.cost <= least[i]) then return table.remove(wait) end
            at0 = at0 + 1
            local c, j = cands[i], cands[i].j
            if not j.best then
                for _, p in ipairs(dubinsAll(f, r, h, j.f, j.r, j.h, R)) do
                    local pc = pathCost(p); if not j.best or pc < j.best then j.best = pc end
                end
            end
            c.cost = (j.best or 1e6) * offLine + c.rest
            local lo, hi = 1, #wait + 1                    -- (its place among them)
            while lo < hi do
                local m = math.floor((lo + hi) / 2)
                if wait[m].cost < c.cost then hi = m else lo = m + 1 end
            end
            table.insert(wait, lo, c)
        end
    end
    local bestPlan, bestCost, tried, at = nil, nil, 0, {}
    for c in nextCand do
        if tried >= 36 or (bestCost and c.cost > bestCost) then break end      -- (the turning on the taxiways only adds to it)
        local key = string.format('%d %.0f,%.0f,%.0f', c.D.id, c.f / 3, c.r / 3, math.deg(c.h) % 360 / 20)
        if not at[key] then
            at[key], tried = true, tried + 1
            local path = dubinsClear(f, r, h, c.f, c.r, c.h, R, box, nil, 8, nil, true)
            if path and Cart.badJoin(path) then path = nil end
            if path then
                local pts = {}
                -- (points along its straights too: with a long gap before a sharp turn DCS started the turn
                -- early - 32% of those over 3 m off, 3% with points under 4 m apart; Caucasus, 23 Dec)
                for _, q in ipairs(dubinsPoints(path, 3)) do
                    local p0 = pts[#pts]
                    local n = p0 and math.floor(math.sqrt((q[1] - p0[1]) ^ 2 + (q[2] - p0[2]) ^ 2) / 4) or 0
                    for k = 1, n - 1 do
                        pts[#pts + 1] = { p0[1] + (q[1] - p0[1]) * k / n, p0[2] + (q[2] - p0[2]) * k / n, slow = true }
                    end
                    pts[#pts + 1] = { q[1], q[2], slow = true }
                end
                local id, last, run = c.nxt[c.n0], { c.f, c.r }, 0
                while id do
                    local q = { g.f[id], g.r[id] }
                    local L = math.sqrt((q[1] - last[1]) ^ 2 + (q[2] - last[2]) ^ 2)
                    if L >= 4 or not c.nxt[id] then pts[#pts + 1] = q; run = run + L; last = q end
                    id = c.nxt[id]
                end
                unzig(pts)
                -- (nor a step of a few metres back at a corner: a stand's line runs 2 m past the taxiway's,
                -- and 100 degrees became 235 - Gelendzhik 4)
                for k = #pts - 2, 2, -1 do
                    local p, q, n = pts[k - 1], pts[k], pts[k + 1]
                    if not n.slow and (n[1] - q[1]) ^ 2 + (n[2] - q[2]) ^ 2 < 64
                        and (q[1] - p[1]) * (n[1] - q[1]) + (q[2] - p[2]) * (n[2] - q[2]) < 0 then table.remove(pts, k + 1) end
                end
                -- its turning on the taxiways, a sharp corner more so (DCS cuts them), and most of all one
                -- just where it joins them: no room to line up for it (Groom Lake 7, 100 degrees - 23 Dec)
                -- (not in its last 20 m, where it's about to go: a hook at the far end of a taxiway cost
                -- more than cutting across two stands' lines - Gelendzhik 4, 23 Dec)
                local turn, ph, gone = 0, c.h, 0
                local x0, y0 = c.f, c.r
                local i0 = 1
                for i, q in ipairs(pts) do if not q.slow then i0 = i; break end end
                for i = i0, #pts do
                    local q = pts[i]
                    if (q[1] - x0) ^ 2 + (q[2] - y0) ^ 2 > 1 then
                        local hh = math.atan2(q[2] - y0, q[1] - x0)
                        local d = math.abs(math.deg((hh - ph + math.pi) % (2 * math.pi) - math.pi))
                        if gone < math.min(run, want) - 20 or gone < 10 then
                            turn = turn + d + math.max(0, d - 45) * (gone < 10 and 6 or 1)
                        end
                        gone = gone + math.sqrt((q[1] - x0) ^ 2 + (q[2] - y0) ^ 2)
                        ph, x0, y0 = hh, q[1], q[2]
                    end
                end
                local cost = c.cost + turn * TURN_COST + Cart.shelterTurn(r, pts)
                if not hidden and #(a.roofedStands or {}) > 0 and not Cart.endAt(pts, { c.f, c.r }, want * 1.2) then
                    cost = cost + num('badEndCost')
                end
                local check, blocked, grass
                if not bestCost or cost < bestCost then
                    check = {}
                    for _, q in ipairs(dubinsPoints(path, 3, true)) do check[#check + 1] = { q[1], q[2] } end
                    local lights
                    blocked = throughRoofed(a, check)
                    if not blocked then blocked, lights = worldBlocked(a, check, { f, r }, 12) end
                    -- across another stand's line, not along its own and round (Gelendzhik 4)
                    if not blocked then
                        grass = Cart.offPaving(check)
                        -- and along the line itself: some of DCS's go on over the grass, past the taxiway they meet (Nordholz 02: 16 m of it, with a
                        -- painted way out of the apron beside it - 29 Dec)
                        local on = { { c.f, c.r } }
                        for i = i0, #pts do
                            on[#on + 1] = pts[i]
                            if pts[i][1] ^ 2 + pts[i][2] ^ 2 > 150 * 150 then break end
                        end
                        cost = cost + Cart.offPaving(on) * num('offPavingCost')
                        cost = cost + Cart.linesCrossed(g, edges, check, c) * num('crossLineCost') + (lights or 0) * Cart.LIGHT_COST
                            + grass * num('offPavingCost')
                    end
                end
                if not blocked then
                    if check and (not bestCost or cost < bestCost) then
                        table.remove(pts, 1)                                   -- (where it stands)
                        bestCost = cost
                        bestPlan = { pts = pts, len = path.len, word = path.word, along = run, join = { c.f, c.r }, grass = grass }
                    end
                end
            end
        end
    end
    if bestPlan and #bestPlan.pts >= 2 then
        -- gone about `want` along: the next point can be 100 m on (Bagram 52: it ran on to 184 m, to a
        -- wall DCS drove round, one side and then the other - 22 Dec)
        if hidden then bestPlan.toView = true; return bestPlan end             -- (all of it: its end is out of view)
        local pts, run, last = bestPlan.pts, 0, bestPlan.join
        local e = #(a.roofedStands or {}) > 0 and Cart.endAt(pts, last, want * 1.2)
        if e then                                          -- short of the next shelter, and not at one
            pts[e.i] = { e.f, e.r }
            for k = #pts, e.i + 1, -1 do pts[k] = nil end
            bestPlan.along = e.run
            return bestPlan
        end
        bestPlan.badEnd = #(a.roofedStands or {}) > 0 or nil            -- (by a shelter, or pointing at one, all along)
        for i, q in ipairs(pts) do
            if not q.slow then
                local L = math.sqrt((q[1] - last[1]) ^ 2 + (q[2] - last[2]) ^ 2)
                if run + L > want * 1.2 then
                    local u = L > 0 and (want * 1.2 - run) / L or 0
                    pts[i] = { last[1] + (q[1] - last[1]) * u, last[2] + (q[2] - last[2]) * u }
                    for k = #pts, i + 1, -1 do pts[k] = nil end
                    run = want * 1.2
                    break
                end
                run, last = run + L, q
            end
        end
        bestPlan.along = run
        return bestPlan
    end
    return nil, 'no way onto the taxiway routes (' .. tried .. ' tried)'
end
-- No route along the taxiways (Gardez 0's lines join nothing): straight across the open, ahead of the
-- jet - towards another stand or a bit of taxiway where there is one (that's apron), else where it's
-- clear; never round the jet. (It guessed, from the first version: off past the jet's side 3.4 m away,
-- in across the apron and round the nose - 22 Dec.) From near (f, r), the vehicle's place:
-- { A = the point by it, E = the far end, b = the bearing out, L }, both kept clear of the jet; or nil
local OFF_RUNWAY = 2
-- Straight on first, down the lane its stand is at the end of, and then along the apron: where the way straight across goes over the grass (Megiddo 05:
-- 35 m of it, to the lorries parked beside the apron, in and out - 29 Dec). All of it paved, and along the apron 12 m in from the edge if it can
-- be, else 7, 4: that's where things stand, and most of them DCS doesn't show (Megiddo's trailers: 2 m in from it, and it came in from between them). The same as openWay's; `via`: where it turns, from: its place
local function laneWay(f, r)
    local a, box = S.anchor, S.box or { nose = 7, tail = 7, half = S.anchor.half or 5 }
    if not a.pavingKnown then return nil end
    while boxClear(f, r, box) < 4.5 and f < 40 do f = f + 2 end
    local function free(p, q)                              -- all paved, not on a runway, nothing in the way
        local way = { p, q }
        return Cart.offPaving(way) == 0 and runwayCrossings(a, way, OFF_RUNWAY) == 0 and not throughRoofed(a, way) and not worldBlocked(a, way, { f, r }, 12)
    end
    local best
    for _, edge in ipairs({ 12, 7, 4, 1.5 }) do
    for mid = 0, math.abs(r) > 1 and 1 or 0 do               -- down the lane as it stands; or by the middle of it, if that's too near its edge (4 m to the left, coming in to Megiddo 05)
    local y = mid == 0 and r or 0
    for s = 10, 70, 5 do
        local B = { f + s, y }
        if s == 10 and mid == 1 then                       -- (where it stands is where it stands, paved or not)
            local way = { { f, r }, B }
            if runwayCrossings(a, way, OFF_RUNWAY) > 0 or worldBlocked(a, way, { f, r }, 12) then break end
        elseif not free({ f + s - (s == 10 and 10 or 5), y }, B) then break end
        for k = -7, 7 do
            local b = math.rad(15 * k)
            local ux, uy, L, last = math.cos(b), math.sin(b), 0, B
            while L < 120 do
                local q = { B[1] + (L + 5) * ux, B[2] + (L + 5) * uy }
                -- (and as far short of where the paving ends)
                if q[1] ^ 2 + q[2] ^ 2 > 150 * 150 or not free(last, q) or Cart.offPaving({ last, { q[1] + (edge + 1) * ux, q[2] + (edge + 1) * uy } }, edge) > 0 then break end
                L, last = L + 5, q
            end
            local away, seen = math.sqrt(last[1] ^ 2 + last[2] ^ 2), Cart.inView(last[1], last[2])
            if L >= 30 and away >= 45 then
                local cost = mid * 3 + math.abs(15 * k) * 0.3 + s * 0.3 + math.max(0, 100 - s - L) * 0.5
                    + (runwayCrossings(a, { B, last }) > 0 and 15 or 0)
                    + (seen and 40 + math.max(0, 70 - away) or 0)                              -- (gone out of the pilot's sight, for choice, or well off; and not heading for a runway)
                    + (runwayCrossings(a, { last, { last[1] + 15 * ux, last[2] + 15 * uy } }) > 0 and 30 or 0)
                if not best or cost < best.cost then best = { A = B, E = last, b = b, L = L, cost = cost, via = B, from = { f, r } } end
            end
        end
    end
    end
    if best then break end
    end
    -- (and on the same way to 4 m from the edge: further from the jet)
    while best and best.L < 120 do
        local ux, uy, E = math.cos(best.b), math.sin(best.b), best.E
        local q = { E[1] + 5 * ux, E[2] + 5 * uy }
        if q[1] ^ 2 + q[2] ^ 2 > 150 * 150 or not free(E, q) or Cart.offPaving({ E, { q[1] + 7 * ux, q[2] + 7 * uy } }, 5) > 0 then break end
        best.E, best.L = q, best.L + 5
    end
    return best
end
-- Its points, from its place out: up the middle of the lane, round the corner, and on to its end
Cart.laneLine = function(o)
    local B, C, u = o.via, o.from, { math.cos(o.b), math.sin(o.b) }
    local m, pts = math.min(12, B[1] - C[1]), { { C[1], C[2], slow = true } }
    if math.abs(B[2] - C[2]) > 1 and B[1] - m > C[1] + 14 then pts[2] = { C[1] + 10, B[2], slow = true } end
    if B[1] - m <= C[1] + 4 then pts = {} end
    for i = 4, 0, -1 do
        local t = i / 4
        local x, y = (1 - t) ^ 2 * m, t ^ 2 * m
        pts[#pts + 1] = { B[1] + x * u[1] - y, B[2] + x * u[2], slow = true }
    end
    pts[#pts + 1] = { o.E[1], o.E[2] }
    return pts
end
local function openWay(f, r, h)                            -- h: which way it faces, if it's to set off from there: nothing far round from that for choice
    local a = S.anchor
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local g = taxiGraph(a)
    local dirs, seen = {}, {}
    local function add(b, L, known)
        b = (b + math.pi) % (2 * math.pi) - math.pi
        if math.abs(b) > math.rad(100) then return end
        local key = math.floor(math.deg(b) / 5 + 0.5)
        local cost = math.abs(math.deg(b)) * 0.3 + (known and 0 or 25) + math.max(0, 70 - L) * 0.5
        if seen[key] and seen[key].cost <= cost then return end
        if seen[key] then seen[key].b, seen[key].L, seen[key].cost = b, L, cost
        else seen[key] = { b = b, L = L, cost = cost }; dirs[#dirs + 1] = seen[key] end
    end
    local function known(kf, kr)
        local d = math.sqrt((kf - f) ^ 2 + (kr - r) ^ 2)
        if d >= 45 and d <= 150 then add(math.atan2(kr - r, kf - f), math.min(d, 90), true) end
    end
    for _, sp in ipairs(a.spots or {}) do if sp ~= a.ownSpot then known(sp.f, sp.r) end end
    if g then for id = 1, #g.f do if not g.closed[id] then known(g.f[id], g.r[id]) end end end
    for k = -6, 6 do add(math.rad(15 * k), 80); add(math.rad(15 * k), 50) end
    if h then
        for _, d in ipairs(dirs) do d.cost = d.cost + math.abs(math.deg((d.b - h + math.pi) % (2 * math.pi) - math.pi)) * 0.3 end
    end
    table.sort(dirs, function(p, q) return p.cost < q.cost end)
    local best                                             -- (over the least grass: a metre of it counts as 10 degrees more to the side)
    for i = 1, #dirs do
        local d = dirs[i]
        if best and d.cost >= best.cost then break end
        local ux, uy = math.cos(d.b), math.sin(d.b)
        -- the near end: from its place outwards, the first point with room to run on 4 m to the jet
        local s0
        for s = 0, 20, 2 do
            if boxClear(f + s * ux, r + s * uy, box) >= 4.5 and boxClear(f + (s - 4) * ux, r + (s - 4) * uy, box) >= 4.5 then s0 = s; break end
        end
        if s0 and d.L - s0 >= 30 then
            local pts, ok = {}, true
            for s = s0, d.L, 3 do
                local pf, pr = f + s * ux, r + s * uy
                if boxClear(pf, pr, box) < 4.5 then ok = false; break end
                local x, y = jetToWorld(pf, pr)
                local okS, st = pcall(land.getSurfaceType, { x = x, y = y })
                if okS and (st == 2 or st == 3) then ok = false; break end         -- (water)
                pts[#pts + 1] = { pf, pr }
            end
            -- (an apron that opens onto the runway: the truck stands 5 m from its edge already, and along the apron was no way at all - it went
            -- round over the edge. Along it then, 2 m off, if there's nothing better; Neuruppin 87 - 29 Dec. On the apron, that is: not
            -- over the grass beside a landing strip, San Carlos FOB 4)
            local beside = ok and #pts >= 2 and runwayCrossings(a, pts) > 0
            if beside and (runwayCrossings(a, pts, OFF_RUNWAY) > 0 or Cart.offPaving(pts) > 2 or not a.pavingKnown) then ok = false end
            if ok and #pts >= 2 and not throughRoofed(a, pts) and not worldBlocked(a, pts, { f, r }, 12) then
                local grass = Cart.offPaving(pts)
                local cost = d.cost + grass * 3 + (beside and 15 or 0)
                if not best or cost < best.cost then
                    best = { grass = grass, A = pts[1], E = pts[#pts], b = d.b, L = math.sqrt((pts[#pts][1] - pts[1][1]) ^ 2 + (pts[#pts][2] - pts[1][2]) ^ 2), cost = cost }
                end
            end
        end
    end
    local lane = (not best or best.grass > 2) and laneWay(f, r)
    return lane and (not best or lane.cost < best.cost) and lane or best
end
-- off by the open way: round onto it from where it stands, then straight away
local function planOffOpen(typ, f, r, h)
    local o = openWay(f, r, h)
    if not o then return nil end
    local box = S.box or { nose = 7, tail = 7, half = S.anchor.half or 5 }
    local ux, uy = math.cos(o.b), math.sin(o.b)
    if o.via and math.abs(math.sin(h)) < 0.5 and math.cos(h) > 0 then                   -- (facing down the lane already, or near enough)
        local pts = Cart.laneLine(o)
        while #pts > 2 and (pts[1][1] - f) ^ 2 + (pts[1][2] - r) ^ 2 < 9 do table.remove(pts, 1) end
        return { pts = pts, len = o.via[1] - f, word = 'lane', along = o.L, join = { o.via[1], o.via[2] }, open = true }
    end
    -- (the shortest and least turning: 12 m out it went 70 m round, 0.5 m past the nose - McCarran 4)
    local best, bestS, bestC
    for _, s in ipairs({ 12, 18, 25, 32, 40 }) do
        if s < o.L - 5 then
            local path = dubinsClear(f, r, h, o.A[1] + s * ux, o.A[2] + s * uy, o.b, planRadius(typ), box, nil, 8, nil, true)
            if path and (not best or pathCost(path) + s < bestC) then
                -- (the turn onto it as well: 78 m round through the next tents - Kandahar 82, 24 Dec)
                local check = {}
                for _, q in ipairs(dubinsPoints(path, 3, true)) do check[#check + 1] = { q[1], q[2] } end
                local cost = pathCost(path) + s + (o.via and Cart.offPaving(check) * 3 or 0)
                if (not best or cost < bestC) and not throughRoofed(S.anchor, check) and not worldBlocked(S.anchor, check, { f, r }, 12)
                   and runwayCrossings(S.anchor, check, OFF_RUNWAY) == 0 then best, bestS, bestC = path, s, cost end
            end
        end
    end
    if not best then return nil end
    local pts = {}
    for i, q in ipairs(dubinsPoints(best, 3)) do if i > 1 then pts[#pts + 1] = { q[1], q[2], slow = true } end end
    -- (and on to where the apron ends: 'run along the edge of the apron to the grass and then despawn' - 29 Dec)
    local E, L = o.E, o.L
    while not o.via and Cart.offPaving({ o.A, o.E }) == 0 and S.anchor.pavingKnown do
        local N = { E[1] + 3 * ux, E[2] + 3 * uy }
        local on = { E, N }
        if N[1] ^ 2 + N[2] ^ 2 > 150 * 150 or Cart.offPaving(on) > 0 or runwayCrossings(S.anchor, on, OFF_RUNWAY) > 0
           or throughRoofed(S.anchor, on) or worldBlocked(S.anchor, on, { f, r }, 12) then break end
        E, L = N, L + 3
    end
    pts[#pts + 1] = { E[1], E[2] }
    return { pts = pts, len = best.len, word = best.word, along = L - bestS, join = { o.A[1] + bestS * ux, o.A[2] + bestS * uy }, open = true }
end
-- first onto a taxiway within 70 m; if none will do, one within 150 m, across the apron (
-- 21 Dec: Camp Bastion 54, nearest taxiway 87 m - it fell back to the older ways)
local planOffOnce = function(typ, f, r, h)
    local whole = planOffWhole(typ, f, r, h)
    if whole then return whole end
    -- (only onto the nearest taxiway and on from there, wherever that goes: bestFacing looks for better)
    local plan, why = planOffAt(typ, f, r, h, 70)
    if plan then plan.badEnd = true; return plan end
    local p2 = planOffAt(typ, f, r, h, 150)
    if p2 then
        p2.badEnd = true
        env.info('GroundCrewCart: the way out crosses the apron to a taxiway further off (' .. tostring(why) .. ')')
        p2.wide = true
        -- slow only the first 30 m (by the jet), not the whole long leg across the apron
        for _, q in ipairs(p2.pts) do
            if q.slow and (q[1] - f) ^ 2 + (q[2] - r) ^ 2 > 30 * 30 then q.slow = nil end
        end
        return p2
    end
    local open = planOffOpen(typ, f, r, h)
    if open then
        env.info('GroundCrewCart: no way out along the taxiways (' .. tostring(why):sub(1, 90) .. ') - straight across the open')
        return open
    end
    return nil, why
end
-- Leaving: from where it stands, the way it faces, onto a taxiway near the jet lined up along it,
-- then on along the taxiways away. Returns { pts (jet frame, slow ones marked), len } or nil, why
planOffAt = function(typ, f, r, h, reach)
    local a = S.anchor
    local g = taxiGraph(a)
    if not g then return nil, 'no taxi network' end
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local R = planRadius(typ)
    local want = num('awayNet')
    local ranked = {}
    for _, e in ipairs(taxiEdgesNear(g, f, r, reach or 70)) do
        local all = dubinsAll(f, r, h, g.f[e[1]], g.r[e[1]], e[3], R)
        local best
        for _, w in ipairs(all) do local c = pathCost(w); if not best or c < best then best = c end end
        if best then ranked[#ranked + 1] = { e = e, len = best } end
    end
    table.sort(ranked, function(p, q) return p.len < q.len end)
    -- (at most two at any one place and heading: overlapping lines have several points together, and
    -- the eight tried were all the one spot - Kandahar 182, Jalalabad 21, 22 Dec)
    local apart, at = {}, {}
    for _, c in ipairs(ranked) do
        local e = c.e
        local key = string.format('%.0f,%.0f,%.0f', g.f[e[1]] / 3, g.r[e[1]] / 3, math.deg(e[3]) % 360 / 20)
        at[key] = (at[key] or 0) + 1
        if at[key] <= 2 then apart[#apart + 1] = c end
        if #apart >= 40 then break end
    end
    ranked = apart
    local cands = {}
    for i = 1, math.min(#ranked, 40) do                -- the shortest 40, then clear of the jet
        local e = ranked[i].e
        local path = dubinsClear(f, r, h, g.f[e[1]], g.r[e[1]], e[3], R, box, nil, 8, nil, true)
        if path and Cart.badJoin(path) then path = nil end
        if path then cands[#cands + 1] = { e = e, path = path, cost = pathCost(path) } end
        if #cands >= 8 then break end
    end
    table.sort(cands, function(p, q) return p.cost < q.cost end)
    local tried, into = {}, nil
    for i = 1, math.min(#cands, 8) do
        local c = cands[i]
        local n0, n1 = c.e[1], c.e[2]
        -- on along the taxiways from the next node, not back through the one it joins at
        local saved = g.cost[n1][n0]
        g.cost[n1][n0] = nil
        local way, wlen = taxiWayOut(g, n1, want)
        g.cost[n1][n0] = saved
        local why
        if not way then why = 'no way on along the taxiway' end
        -- aligned for departure: the taxiways on must carry on the way it joins, not turn back
        -- (overlapping lines let it back past the join - Hatzerim 05, 20 Dec)
        -- (a turn onto another taxiway is fine; coming back behind where it joined is not)
        local hf, hr = math.cos(c.e[3]), math.sin(c.e[3])
        local function turnsBack(w)
            local run = 0
            for k = 1, #w do
                if k > 1 then run = run + math.sqrt((w[k][1] - w[k - 1][1]) ^ 2 + (w[k][2] - w[k - 1][2]) ^ 2) end
                if run > 60 then break end
                local df, dr = w[k][1] - g.f[n0], w[k][2] - g.r[n0]
                local L = math.sqrt(df * df + dr * dr)
                if L >= 6 and (df * hf + dr * hr) / L < -0.2 then return true end
            end
            return false
        end
        if not why and turnsBack(way) then
            -- again with the taxiways behind the join shut: on the way it faces, if that goes anywhere
            local shut = {}
            local function cut(i, j)
                if g.cost[i][j] then shut[#shut + 1] = { i, j, g.cost[i][j] }; g.cost[i][j] = nil end
            end
            cut(n1, n0)
            for id = 1, #g.f do
                local df, dr = g.f[id] - g.f[n0], g.r[id] - g.r[n0]
                local L2 = df * df + dr * dr
                if L2 > 1 and L2 < 80 * 80 and df * hf + dr * hr < -0.2 * math.sqrt(L2) then
                    for m in pairs(g.cost[id]) do cut(id, m); cut(m, id) end
                end
            end
            way, wlen = taxiWayOut(g, n1, want)
            for k = #shut, 1, -1 do local x = shut[k]; g.cost[x[1]][x[2]] = x[3] end
            if not way or turnsBack(way) then why = 'the taxiway on turns back from the way it joins' end
        end
        local pts = {}
        if not why then
            for _, q in ipairs(dubinsPoints(c.path, 3)) do pts[#pts + 1] = { q[1], q[2], slow = true } end
            pts[#pts + 1] = { way[1][1], way[1][2], slow = true }
            local check = {}
            for _, q in ipairs(dubinsPoints(c.path, 3, true)) do check[#check + 1] = { q[1], q[2] } end
            check[#check + 1] = { way[1][1], way[1][2] }
            why = throughRoofed(a, check) or worldBlocked(a, check, { f, r }, 12)
        end
        if not why then
            local run = 0
            for k = 2, #way do
                local L = math.sqrt((way[k][1] - way[k - 1][1]) ^ 2 + (way[k][2] - way[k - 1][2]) ^ 2)
                if run + L >= want * 1.2 then                      -- about `want` along, then gone
                    local u = L > 0 and (want * 1.2 - run) / L or 0
                    pts[#pts + 1] = { way[k - 1][1] + (way[k][1] - way[k - 1][1]) * u, way[k - 1][2] + (way[k][2] - way[k - 1][2]) * u }
                    run = want * 1.2
                    break
                end
                run = run + L
                pts[#pts + 1] = { way[k][1], way[k][2] }
            end
            wlen = math.min(wlen or run, run)
            unzig(pts)                                             -- (where an overlapping edge ran on past the way on)
            table.remove(pts, 1)                                   -- (where it stands)
            local plan = { pts = pts, len = c.path.len, word = c.path.word, along = wlen,
                           join = { g.f[n0], g.r[n0] } }
            -- not into the next hangar: Hatzerim 84, its row a dead end to the right, turned in at the one beside it
            -- (24 Dec); only if there's nothing else
            local e = pts[#pts]
            for _, sp in ipairs(e and a.roofedStands or {}) do
                if (sp.f - e[1]) ^ 2 + (sp.r - e[2]) ^ 2 < 14 * 14 then why = 'ends in the covered stand ' .. tostring(sp.index); break end
            end
            if not why then return plan end
            into = into or plan
        end
        tried[#tried + 1] = string.format('%.0f,%.0f (%s %.0f m): %s', g.f[n0], g.r[n0], c.path.word, c.path.len, why)
    end
    if into then into.into = true; return into end
    return nil, (#cands == 0 and string.format('no path onto a taxiway clear of the jet; nearest taxiway %.0f m', nearestTaxiM(g, f, r))
        or table.concat(tried, '; '))
end

-- the taxiway part of a plan (not the slow path onto/off it, which is checked already)
local function netPart(pts)
    local out = {}
    for i, q in ipairs(pts) do
        if not q.slow or (pts[i + 1] and not pts[i + 1].slow) or (pts[i - 1] and not pts[i - 1].slow) then out[#out + 1] = q end
    end
    return out
end
-- A way out doesn't end in a bend. It ends at the first place out of the pilot's sight, and round a corner there DCS left out the last points, cut
-- across and stood beside the very last, too near to turn to it (Oldenburg 42 - 29 Dec: 'goes off taxiway here and stops just parallel to
-- the t-junction'; 10 of the night's 1,200 with such an end, none of the 10,800 others but for reasons of their own). So on along the line, 25 m or
-- so straight on, away from the jet: it's gone before it gets there. Without such a line it's left as it is
local END, BEND = 35, 45                                       -- metres; degrees
local function endBend(pts)                                    -- how far it turns, one way or the other, in its last END m
    local L, t, k = 0, 0, #pts
    while k > 2 do
        local a, b, c = pts[k], pts[k - 1], pts[k - 2]
        L = L + math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2)
        if L >= END then break end
        t = t + (math.atan2(a[2] - b[2], a[1] - b[1]) - math.atan2(b[2] - c[2], b[1] - c[1]) + math.pi) % (2 * math.pi) - math.pi
        k = k - 1
    end
    return math.abs(math.deg(t))
end
local function straightEnd(plan)
    local a, pts = S.anchor, plan.pts
    local g = taxiGraph(a)
    if plan.open or not g or #pts < 4 then return end
    local bend, e = endBend(pts), pts[#pts]
    if bend < BEND then return end
    local at, best
    for id = 1, #g.f do
        local d = (g.f[id] - e[1]) ^ 2 + (g.r[id] - e[2]) ^ 2
        if d < 1 and (not best or d < best) then at, best = id, d end
    end
    local h, on, L, seen, last = math.atan2(e[2] - pts[#pts - 1][2], e[1] - pts[#pts - 1][1]), {}, 0, {}, e
    while at and L < 25 do
        seen[at] = true
        local nx, turn
        for j, c in pairs(g.cost[at]) do
            if c and not seen[j] and not (g.closed or {})[j] and not (g.atStand or {})[j] then
                local x, y = g.f[j] - g.f[at], g.r[j] - g.r[at]
                local t = math.abs((math.atan2(y, x) - h + math.pi) % (2 * math.pi) - math.pi)
                if x * x + y * y > 0.01 and t < math.rad(35) and (not turn or t < turn or t == turn and j < nx) then nx, turn = j, t end
            end
        end
        if not nx then return end
        local q = { g.f[nx], g.r[nx] }
        local d = math.sqrt((q[1] - last[1]) ^ 2 + (q[2] - last[2]) ^ 2)
        if d >= 4 then
            h = math.atan2(q[2] - last[2], q[1] - last[1])
            if L + d > 35 then
                local part = (30 - L) / d
                q, d = { last[1] + (q[1] - last[1]) * part, last[2] + (q[2] - last[2]) * part }, 30 - L
            end
            on[#on + 1], last, L = q, q, L + d
        end
        at = nx
    end
    if L < 25 or last[1] ^ 2 + last[2] ^ 2 < e[1] ^ 2 + e[2] ^ 2 then return end        -- (back towards the jet: no)
    for _, sp in ipairs(a.roofedStands or {}) do if (sp.f - last[1]) ^ 2 + (sp.r - last[2]) ^ 2 < 28 * 28 then return end end
    local more, all = { e }, {}
    for _, q in ipairs(pts) do all[#all + 1] = q end
    for _, q in ipairs(on) do more[#more + 1], all[#all + 1] = q, q end
    if endBend(all) >= BEND or runwayCrossings(a, more) > 0 then return end
    for _, q in ipairs(on) do pts[#pts + 1] = q end
    plan.along = (plan.along or 0) + L
    env.info(string.format('GroundCrewCart: its way out ended in a bend of %.0f deg, at %.0f,%.0f: on %.0f m along the line, to %.0f,%.0f', bend, e[1], e[2], L, last[1], last[2]))
end
local function planOff(typ, f, r, h)
    local notes = {}
    -- the network may have been built a while ago (the way in, or a scene at the nose when it was
    -- placed): the other aircraft as they are now
    local g0 = taxiGraph(S.anchor)
    if g0 then
        local t0 = os.clock()
        local n, changed = closeForOthers(S.anchor, g0)
        if changed then
            env.info(string.format('GroundCrewCart: other aircraft near have changed since the taxi network was built (%d now) - closed again; %.0f ms',
                n, (os.clock() - t0) * 1000))
        end
    end
    for _ = 1, 5 do
        S.anchor.saidRoofed = nil
        local plan, why = planOffOnce(typ, f, r, h)
        if not plan and S.anchor.saidRoofed then
            S.anchor.allowRoofed = true
            plan, why = planOffOnce(typ, f, r, h)
            S.anchor.allowRoofed = nil
        end
        if not plan then
            return nil, tostring(why) .. (#notes > 0 and (' (after: ' .. table.concat(notes, '; ') .. ')') or '')
        end
        straightEnd(plan)
        local blk = taxiBlocked(S.anchor, taxiGraph(S.anchor), netPart(plan.pts))
        if not blk then
            if Cart.testLabel then                              -- (the auto-test: what DCS shows along it - Boulder City 3 drove
                local d, line = {}, { { f, r } }           -- over a row of cars the check didn't count)
                for _, q in ipairs(plan.pts) do if q[1] ^ 2 + q[2] ^ 2 < 80 * 80 then line[#line + 1] = q end end
                if #line >= 2 then pcall(pathHits, S.anchor, line, 3, d) end
                if #d > 0 then env.info('GroundCrewCart: along the way out: ' .. table.concat(d, ', ')) end
            end
            return plan
        end
        notes[#notes + 1] = blk
        env.info('GroundCrewCart: way out: ' .. blk .. ' - planning again')
    end
    return nil, 'the taxiways out are blocked (' .. table.concat(notes, '; ') .. ')'
end

-- for the other parts
Cart.planOffOnce, Cart.dubinsAll, Cart.dubinsPoints, Cart.planRadius, Cart.boxClear = planOffOnce, dubinsAll, dubinsPoints, planRadius, boxClear
Cart.dubinsClear, Cart.openWay, Cart.netPart, Cart.planOff = dubinsClear, openWay, netPart, planOff
end

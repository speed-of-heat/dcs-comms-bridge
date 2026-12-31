-- Taxiways.lua - a part of GroundCrewCart.lua
-- The airfield's taxi lines as a network: which are closed (runways, parked aircraft, buildings), the way along them, the
-- stand's own line.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Taxiways = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local env, num, toFrame = Cart.take('env num toFrame')   -- from Basics
local aircraftAt, pathHits, runwayCrossings, structuresAt = Cart.take('aircraftAt pathHits runwayCrossings structuresAt')   -- from Surroundings

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    taxiRange = 600,          -- metres round the jet of the airfield's taxi network that's used (the same routes as with 1500 at 55 stands of Afghanistan,
                              -- built in a third of the time - 22 Dec)
    networkStepMs = 4,        -- it's built in parts, this many milliseconds at a time (no freeze)
    throughStandCost = 8,     -- a metre along a line through another stand counts as this many more (0: as any line)
})

-- Taxi network ----------------------------------------------------------------
-- The airfield's taxi network (the one AI aircraft taxi on), from the terrain files
-- (MapFiles.lua; the hook sends CommsBridge.taxiIndex for the map, and an
-- airfield's lines once asked for with user flag CommsBridgeTaxiWant). The tow vehicle drives
-- off and comes back along it: the ground off it can hold things DCS doesn't let a script see
-- (Funtington tents, Evreux clutter - 17 Dec).
local TAXI_BLOCK = 3            -- metres round the jet's box the network is closed

local function taxiAsk(a)
    if a.taxiN ~= nil then return a.taxiN or nil end
    local idx = CommsBridge and CommsBridge.taxiIndex
    if type(idx) ~= 'table' then return nil end          -- not sent (yet): no network
    local best = Cart.netAt(idx, a.x, a.z)
    a.taxiN = best
    if best then
        pcall(trigger.action.setUserFlag, 'CommsBridgeTaxiWant', best)
        env.info('GroundCrewCart: taxi network ' .. tostring(idx[best].name) .. ' (' .. tostring(CommsBridge.taxiTheatre) .. ' ' .. best .. ') asked for')
    else
        env.info('GroundCrewCart: no taxi network for this spot')
    end
    return best or nil
end
-- Which of the map's airfields a place on it belongs to: its number in the index, or false
Cart.netAt = function(idx, x, z)
    -- the smallest airfield whose box holds the jet; only if none does, the smallest within 300 m
    -- of it (Kandahar 96, 193 in fixed-wing hangars got the heliport next door, 200 m off - its
    -- network 420 m away; 21 Dec)
    local best, area = false, nil
    for _, pad in ipairs({ 0, 300 }) do
        for n, e in ipairs(idx) do
            local b = e.box
            if b and x >= b[1] - pad and x <= b[3] + pad and z >= b[2] - pad and z <= b[4] + pad then
                local ar = (b[3] - b[1]) * (b[4] - b[2])
                if not area or ar < area then best, area = n, ar end
            end
        end
        if best then break end
    end
    return best
end
-- The number the game and the mission editor show for the stand at a place: not the one DCS's scripts give (87 at Nevatim is 52). It comes
-- with the airfield's taxi lines, from DCS (Hook.lua). nil: they aren't here yet; false: it has none
Cart.shownAt = function(n, x, z)
    local lines = n and CommsBridge.taxiLines and CommsBridge.taxiLines[n]
    if type(lines) ~= 'table' then return nil end
    local best, bd = false, 16
    for sx, sz, s in tostring(lines.stands or ''):gmatch('(-?%d+),(-?%d+),(%S+)') do
        local d = (sx - x) ^ 2 + (sz - z) ^ 2
        if d < bd then best, bd = s, d end
    end
    return best
end
local function nameStand(a)
    if a.shown ~= nil or not a.ownSpot then return end
    a.shown = Cart.shownAt(a.taxiN, a.ownSpot.x, a.ownSpot.z)
    if a.shown then env.info(string.format('GroundCrewCart: spot %s is stand %s in the game', tostring(a.ownSpot.index), a.shown)) end
end

-- The taxi network's stretches that run through other parked aircraft (within 400 m), closed: looked
-- at again before every way out - one may have parked there since the network was built, and one
-- that has gone opens its stretch again (22 Dec). Nothing done if they're all as before.
-- Returns how many aircraft, and whether anything changed.
local function closeForOthers(a, g)
    local others = {}
    for _, sp in ipairs(a.spots or {}) do
        if sp ~= a.ownSpot and sp.d <= 400 then
            local ac = aircraftAt(sp)
            if ac then
                local o = { f = sp.f, r = sp.r, rad = ac.half + 2, reach = ac.half + 2 }
                if ac.thing then
                    -- its box in this frame: centre, nose direction, and how far it goes each way
                    local ps, bx = ac.thing, ac.thing.b
                    local dx, dz = ps.p.x - a.x, ps.p.z - a.z
                    o.bf, o.br = dx * a.fx + dz * a.fz, dx * a.rx + dz * a.rz
                    o.nf, o.nr = ps.x.x * a.fx + ps.x.z * a.fz, ps.x.x * a.rx + ps.x.z * a.rz
                    o.box = bx
                    o.reach = math.max(math.abs(bx.min.x), math.abs(bx.max.x)) + math.max(math.abs(bx.min.z), math.abs(bx.max.z)) + 3
                end
                others[#others + 1] = o
            end
        end
    end
    -- the tow vehicle's centre at (f, r) would be on this aircraft (2 m round its box)
    local function onOther(o, f, r)
        if not o.box then return (f - o.f) ^ 2 + (r - o.r) ^ 2 < o.rad ^ 2 end
        local df, dr = f - o.bf, r - o.br
        local lx, lz = df * o.nf + dr * o.nr, -df * o.nr + dr * o.nf
        return lx > o.box.min.x - 2 and lx < o.box.max.x + 2 and lz > o.box.min.z - 2 and lz < o.box.max.z + 2
    end
    -- a stretch of taxiway that runs through one, however far apart its ends are: only the points
    -- were tested, and a 36 m stretch went straight through a parked F-5 (Kandahar 94 through the
    -- jet on 106 - 22 Dec)
    local function throughOther(f1, r1, f2, r2)
        local df, dr = f2 - f1, r2 - r1
        local L2 = df * df + dr * dr
        for _, o in ipairs(others) do
            local cf, cr = o.bf or o.f, o.br or o.r
            local t = L2 > 0 and math.max(0, math.min(1, ((cf - f1) * df + (cr - r1) * dr) / L2)) or 0
            if (f1 + df * t - cf) ^ 2 + (r1 + dr * t - cr) ^ 2 < o.reach ^ 2 then
                local steps = math.max(1, math.ceil(math.sqrt(L2)))
                for k = 0, steps do
                    if onOther(o, f1 + df * k / steps, r1 + dr * k / steps) then return true end
                end
            end
        end
        return false
    end
    local key = {}
    for _, o in ipairs(others) do
        key[#key + 1] = string.format('%.0f,%.0f,%.1f,%.1f', o.bf or o.f, o.br or o.r, o.nf or 0, o.reach)
    end
    table.sort(key)
    key = table.concat(key, ';')
    if g.othersKey == key then return #others, false end
    g.othersKey = key
    for _, e in ipairs(g.othersCut or {}) do g.cost[e[1]][e[2]], g.cost[e[2]][e[1]] = e[3], e[3] end
    for id in pairs(g.othersShut or {}) do g.closed[id] = nil end
    g.othersCut, g.othersShut = {}, {}
    if #others == 0 then return 0, true end
    for i = 1, #g.f do
        for _, o in ipairs(others) do
            if not g.closed[i] and onOther(o, g.f[i], g.r[i]) then g.closed[i], g.othersShut[i] = true, true end
        end
        for j, c in pairs(g.cost[i]) do
            if c and i < j and throughOther(g.f[i], g.r[i], g.f[j], g.r[j]) then
                g.othersCut[#g.othersCut + 1] = { i, j, c }
            end
        end
    end
    for _, e in ipairs(g.othersCut) do g.cost[e[1]][e[2]], g.cost[e[2]][e[1]] = nil, nil end
    return #others, true
end

-- The stand's own painted line, from the jet ahead: from the node nearest the jet, on along its line,
-- the least turn at each junction, about 45 m. (All of it, also what's closed for the jet itself.)
Cart.standLine = function(nf, nr, adj, lineOf)
    local start, sd
    for id = 1, #nf do
        local f, r = nf[id], nr[id]
        if f > -8 and f < 12 and math.abs(r) < 3 then
            local d = f * f + r * r * 4
            if not sd or d < sd then start, sd = id, d end
        end
    end
    if not start then return nil end
    return Cart.lineOn(nf, nr, adj, lineOf, start, 0, 45)
end
-- On along the lines from a node, heading hd, the least turn at each junction, far m or as far as it goes: { { f, r }, ..., len }
Cart.lineOn = function(nf, nr, adj, lineOf, start, hd, far)
    local function turn(x, y) return math.abs((x - y + math.pi) % (2 * math.pi) - math.pi) end
    local pts, seen, cur, len, curLine = { { nf[start], nr[start] } }, { [start] = true }, start, 0, nil
    while len < far do
        local cl, stack = { [cur] = true }, { cur }
        while #stack > 0 do
            local u = table.remove(stack)
            for m in pairs(adj[u]) do
                if not cl[m] and (nf[m] - nf[u]) ^ 2 + (nr[m] - nr[u]) ^ 2 <= 0.09 then cl[m] = true; stack[#stack + 1] = m end
            end
        end
        for u in pairs(cl) do seen[u] = true end
        local best, bt, bh, bl, bOwn, bFrom
        for u in pairs(cl) do
            for m in pairs(adj[u]) do
                if not seen[m] and not cl[m] then
                    local df, dr = nf[m] - nf[u], nr[m] - nr[u]
                    local L = math.sqrt(df * df + dr * dr)
                    local h = math.atan2(dr, df)
                    local w = turn(h, hd)
                    local own = curLine ~= nil and lineOf[u] == curLine and lineOf[m] == curLine and math.abs(m - u) == 1
                    -- (ties by the longer, then the lower number: the same way every time)
                    if not best or (own and not bOwn) or (own == bOwn and (w < bt - 1e-6
                        or (w < bt + 1e-6 and (L > bl + 1e-6 or (L > bl - 1e-6 and m < best))))) then
                        best, bt, bh, bl, bOwn, bFrom = m, w, h, L, own, u
                    end
                end
            end
        end
        if not best or bt > math.rad(75) then break end
        seen[best] = true
        pts[#pts + 1] = { nf[best], nr[best] }; hd = bh; len = len + bl
        curLine = (lineOf[best] == lineOf[bFrom] and math.abs(best - bFrom) == 1) and lineOf[best] or nil
        cur = best
    end
    pts.len = len
    return #pts >= 2 and pts or nil
end

-- The network round this jet as a graph, in the jet's frame: nodes (f, r), edges with their
-- lengths; closed where they pass the jet or another aircraft, and dear along a runway.
-- (kept from one scene to the next while the jet stands in the same place: called back, the truck's
-- scene is laid out afresh, and building it again was half of the hitch - 22 Dec)
-- Built in parts, a few milliseconds at a time while nobody's waiting for it (Cart.netSoon): in
-- one go it froze DCS for up to 0.75 s at Al Dhafra (the spikes, 23 Dec). `ms` is how long this
-- call may take of it (nil: all that's left, now); nil back while there's more to do.
local lastNet
local function taxiGraph(a, ms)
    if a.taxiG ~= nil then return a.taxiG or nil end
    local bx = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local netKey = string.format('%s %.1f %.1f %.4f %.1f %.1f %.1f', tostring(a.airbase), a.x, a.z, a.hdg, bx.nose or 7, bx.tail or 7, bx.half or 5)
    if lastNet and lastNet.key == netKey then
        local g = lastNet.g
        -- (what was found in the way last time is looked at again)
        for _, e in ipairs(g.blockCut or {}) do if g.cost[e[1]] then g.cost[e[1]][e[2]] = e[3] end end
        g.blockCut = nil
        g.othersKey = nil
        a.runways = lastNet.runways or a.runways           -- (those are as long as they are: longRunways)
        a.roofedStands = lastNet.roofed
        a.shown = lastNet.shown
        closeForOthers(a, g)
        a.taxiG = g
        return g
    end
    local n = taxiAsk(a)
    if not n then a.taxiG = false; return nil end
    local lines = CommsBridge.taxiLines and CommsBridge.taxiLines[n]
    if type(lines) ~= 'table' then return nil end        -- asked for, not here yet
    nameStand(a)
    if not a.taxiB then a.taxiB = Cart.netParts(a, lines) end
    local b, t0 = a.taxiB, os.clock()
    while b[b.part] do
        local p = b[b.part]
        b.n = b.n or p.n()
        while b.i < b.n do
            b.i = b.i + 1
            p.f(b.i)
            if ms and b.i % (p.every or 16) == 0 and (os.clock() - t0) * 1000 >= ms then break end
        end
        if b.i >= b.n then b.part, b.i, b.n = b.part + 1, 0, nil end
        if ms and b[b.part] and (os.clock() - t0) * 1000 >= ms then break end
    end
    local took = (os.clock() - t0) * 1000
    b.ms, b.steps, b.most = b.ms + took, b.steps + 1, math.max(b.most, took)
    if b[b.part] then return nil end
    a.taxiB = nil
    local g = b.g
    env.info(string.format('GroundCrewCart: taxi network: %d points, %d closed (the jet, %d aircraft near), %d stand(s) under a roof, %d runway(s); %.0f ms%s',
        #g.f, b.closedN, b.othersN, #(a.roofedStands or {}), #(a.runways or {}), b.ms,
        b.steps > 1 and string.format(' in %d parts, the longest %.0f ms', b.steps, b.most) or ''))
    lastNet = { shown = a.shown, key = netKey, g = g, runways = a.runways, roofed = a.roofedStands }
    a.taxiG = g                                            -- (only once it's all there)
    return g
end

-- The network built in small parts from now on, if its lines are here: true once it's there (or
-- there's to be none)
Cart.netSoon = function(a)
    if a.taxiG ~= nil then return true end
    if a.netTimer then return false end
    local step = num('networkStepMs')
    local function some()                                   -- true: there, or it can't be
        local ok, err = pcall(taxiGraph, a, step)
        if not ok then a.taxiG, a.taxiB = false, nil; env.info('GroundCrewCart: the taxi network failed: ' .. tostring(err)) end
        return a.taxiG ~= nil
    end
    if some() then return true end
    if not a.taxiB then return false end                   -- (the lines aren't here yet)
    local sc = S
    a.netTimer = true
    timer.scheduleFunction(function()
        if sc ~= S or a.taxiG ~= nil or some() then a.netTimer = nil; return nil end
        return timer.getTime() + 0.02
    end, nil, timer.getTime() + 0.02)
    return false
end

-- A runway goes on as far as its own middle line does among the taxi lines: what DCS gives as its length often stops short of the strip's end, by
-- over 100 m at half of them, and the truck drove along what's left, or came in from there (Le Molay 21, Picauville 20 - 26 Dec)
local function longRunways(a, lines)
    local said = {}
    for _, rw in ipairs(a.runways or {}) do
        if not rw.dcs then
            rw.dcs = { x = rw.x, z = rw.z, len = rw.len }
            local on = {}                                  -- (the pieces on its middle line: from, to, m along it)
            for _, l in ipairs(lines) do
                local a0, c0
                for i = 1, #l - 1, 2 do
                    local dx, dz = l[i] - rw.x, l[i + 1] - rw.z
                    local al, ac = dx * rw.cx + dz * rw.cz, math.abs(-dx * rw.cz + dz * rw.cx)
                    if a0 and ac < 6 and c0 < 6 and math.abs(al - a0) > 1 then on[#on + 1] = { math.min(a0, al), math.max(a0, al) } end
                    a0, c0 = al, ac
                end
            end
            local lo, hi, more = -rw.len, rw.len, true
            while more do
                more = false
                for _, p in ipairs(on) do
                    if p[1] <= hi + 15 and p[2] > hi then hi, more = p[2], true end
                    if p[2] >= lo - 15 and p[1] < lo then lo, more = p[1], true end
                end
            end
            local d0, d1 = -rw.len - lo, hi - rw.len
            if d0 > 0 or d1 > 0 then
                rw.x, rw.z, rw.len = rw.x + rw.cx * (lo + hi) / 2, rw.z + rw.cz * (lo + hi) / 2, (hi - lo) / 2
                said[#said + 1] = string.format('%s +%.0f +%.0f m', rw.name, d0, d1)
            end
        end
    end
    if #said > 0 then env.info('GroundCrewCart: longer than DCS says, by the taxi lines: runway ' .. table.concat(said, ', ')) end
end

-- the parts it's built in: { n = how many, f = do the i-th }, one after the other
Cart.netParts = function(a, lines)
    local parts = { part = 1, i = 0, ms = 0, steps = 0, most = 0 }
    local nf, nr, adj, grid = {}, {}, {}, {}
    local G = 4
    local function cell(f, r) return math.floor(f / G) * 100000 + math.floor(r / G) end
    local function link(i, j, w)
        if i ~= j and not adj[i][j] then adj[i][j], adj[j][i] = w, w end
    end
    runwayCrossings(a, {})                                 -- (fills a.runways)
    longRunways(a, lines)
    local function onRunway(f, r)
        local x, z = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
        for _, rw in ipairs(a.runways or {}) do
            local dx, dz = x - rw.x, z - rw.z
            if math.abs(dx * rw.cx + dz * rw.cz) < rw.len and math.abs(-dx * rw.cz + dz * rw.cx) < rw.wid then return true end
        end
        return false
    end
    -- Never on or over a runway: a stretch that comes to one is cut short of it, at a hold node each
    -- side - the way out can end there and the way in start there. (They were only made dear, by a
    -- stretch's middle: Chaghcharan 3's one 135 m stretch went over the runway - 22 Dec)
    local hold, HOLD = {}, 20
    local isEnd, lineOf = {}, {}
    local function node(f, r, li)
        local id = #nf + 1
        nf[id], nr[id], adj[id], lineOf[id] = f, r, {}, li
        local c = cell(f, r)
        grid[c] = grid[c] or {}
        table.insert(grid[c], id)
        return id
    end
    -- p to q, with a node every 12 m where it's within 90 m of the jet: the vehicle leaves and joins
    -- the taxiways at nodes, and with none on a long stretch it drove on to its end by the cart and
    -- went round and round to come back (Chaghcharan 3, Jalalabad 21 - 22 Dec)
    -- (the way out ends out of view: that far then - Tabqa 12 has a straight of 215 m without a place on it, and it turned off to the
    -- next stand, where there was one; 25 Dec)
    local by = 190
    local function run(p, q, li)
        local df, dr = nf[q] - nf[p], nr[q] - nr[p]
        local L = math.sqrt(df * df + dr * dr)
        local n = math.floor(L / 12)
        if n < 2 then link(p, q, L); return end
        local t = math.max(0, math.min(1, -(nf[p] * df + nr[p] * dr) / (L * L)))
        if (nf[p] + df * t) ^ 2 + (nr[p] + dr * t) ^ 2 > by * by then link(p, q, L); return end
        local at, f0, r0, d0 = p, nf[p], nr[p], 0
        for k = 1, n - 1 do
            local f, r = f0 + df * k / n, r0 + dr * k / n
            if f * f + r * r <= by * by then
                local id = node(f, r, li)
                link(at, id, L * k / n - d0)
                at, d0 = id, L * k / n
            end
        end
        link(at, q, L - d0)
    end
    local function stretch(p, q, li)
        local df, dr = nf[q] - nf[p], nr[q] - nr[p]
        local L = math.sqrt(df * df + dr * dr)
        local first, last
        if #(a.runways or {}) > 0 then
            local n = math.max(1, math.ceil(L / 4))
            for k = 0, n do
                if onRunway(nf[p] + df * k / n, nr[p] + dr * k / n) then first, last = first or L * k / n, L * k / n end
            end
        end
        if not first then run(p, q, li); return end
        if first - HOLD > 2 then
            local h = node(nf[p] + df * (first - HOLD) / L, nr[p] + dr * (first - HOLD) / L, li)
            hold[h] = true
            run(p, h, li)
        end
        if L - last - HOLD > 2 then
            local h = node(nf[p] + df * (last + HOLD) / L, nr[p] + dr * (last + HOLD) / L, li)
            hold[h] = true
            run(h, q, li)
        end
    end
    -- only the lines within taxiRange m of the jet (its ways out and in go a few hundred metres;
    -- Al Dhafra's whole network, with the junction joins, took ~470 ms to build)
    local R = num('taxiRange')
    local R2 = R * R
    local ax, az = a.x, a.z
    parts[1] = { n = function() return #lines end, every = 4, f = function(li)
        local l = lines[li]
        local near = false
        for i = 1, #l - 1, 2 do
            local dx, dz = l[i] - ax, l[i + 1] - az
            if dx * dx + dz * dz <= R2 then near = true; break end
        end
        if near then
        -- (and of a line that's in reach, only its stretches that are: one can be kilometres long)
        local prev, pf, pr, first                          -- the last point: its node, if it has one
        for i = 1, #l - 1, 2 do
            local f, r = toFrame(a, l[i], l[i + 1])
            local id
            if pf then
                local df, dr = f - pf, r - pr
                local L2 = df * df + dr * dr
                local t = L2 > 0 and math.max(0, math.min(1, -(pf * df + pr * dr) / L2)) or 0
                local nf0, nr0 = pf + df * t, pr + dr * t
                if nf0 * nf0 + nr0 * nr0 <= R2 then
                    if not prev then prev = node(pf, pr, li); if first then isEnd[prev] = true end end
                    id = node(f, r, li)
                    if i >= #l - 1 then isEnd[id] = true end
                    stretch(prev, id, li)
                end
            end
            prev, pf, pr, first = id, f, r, i == 1
        end
        end
    end }
    -- the ends of lines that meet (within 2 m) are joined
    parts[2] = { n = function() return #nf end, f = function(id)
        local cf, cr = math.floor(nf[id] / G), math.floor(nr[id] / G)
        for df = -1, 1 do
            for dr = -1, 1 do
                for _, j in ipairs(grid[(cf + df) * 100000 + cr + dr] or {}) do
                    local d = math.sqrt((nf[j] - nf[id]) ^ 2 + (nr[j] - nr[id]) ^ 2)
                    if j ~= id and d <= 2 then link(id, j, d) end
                end
            end
        end
    end }
    -- a line that ends on another one part way along a stretch (a T-junction) is joined to that
    -- stretch's ends
    local segs = {}
    parts[3] = { n = function() return #nf end, f = function(i)
        for j in pairs(adj[i]) do
            if j > i then
                local c0 = cell(math.min(nf[i], nf[j]), math.min(nr[i], nr[j]))
                local f0, f1 = math.floor(math.min(nf[i], nf[j]) / G), math.floor(math.max(nf[i], nf[j]) / G)
                local r0, r1 = math.floor(math.min(nr[i], nr[j]) / G), math.floor(math.max(nr[i], nr[j]) / G)
                if (f1 - f0 + 1) * (r1 - r0 + 1) <= 4000 then
                    for cf = f0, f1 do
                        for cr = r0, r1 do
                            local k = cf * 100000 + cr
                            segs[k] = segs[k] or {}
                            table.insert(segs[k], { i, j })
                        end
                    end
                end
            end
        end
    end }
    parts[4] = { n = function() return #nf end, f = function(id)
        if isEnd[id] then                                  -- a line's end
            local f, r = nf[id], nr[id]
            local seen = {}
            for df = -1, 1 do
                for dr = -1, 1 do
                    for _, e in ipairs(segs[(math.floor(f / G) + df) * 100000 + math.floor(r / G) + dr] or {}) do
                        local i, j = e[1], e[2]
                        local key = i * 1000000 + j
                        if i ~= id and j ~= id and not seen[key] then
                            seen[key] = true
                            local af, ar, bf, br = nf[i], nr[i], nf[j], nr[j]
                            local sf, sr = bf - af, br - ar
                            local L2 = sf * sf + sr * sr
                            local tt = L2 > 0 and ((f - af) * sf + (r - ar) * sr) / L2 or 0
                            if tt > 0 and tt < 1 then
                                local d = math.sqrt((af + sf * tt - f) ^ 2 + (ar + sr * tt - r) ^ 2)
                                if d <= 2 then
                                    local L = math.sqrt(L2)
                                    link(id, i, d + L * tt)
                                    link(id, j, d + L * (1 - tt))
                                end
                            end
                        end
                    end
                end
            end
        end
    end }
    -- closed: the jet's box (and a margin) and other aircraft parked within 400 m; dear: runways
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local function inJet(f, r)
        return f < box.nose + TAXI_BLOCK and f > -box.tail - TAXI_BLOCK and math.abs(r) < box.half + TAXI_BLOCK
    end
    local closed = {}
    parts[5] = { n = function() return #nf end, every = 64, f = function(id)
        if inJet(nf[id], nr[id]) then closed[id] = true end
    end }
    -- also dear: through another stand under a roof. The lines run right through Nellis's drive-through
    -- shades, DCS doesn't give the shade as in the way there, and a vehicle a few metres off its route
    -- went through the posts (spot 65 through 59 - 22 Dec). Not closed: it may be the only way
    -- Dear too, less so: through another stand in the open. Its lead-in line is a line like any other:
    -- Groom Lake 28 went out through stand 40 opposite, and into what stood behind it (23 Dec)
    local roofed, standing = {}, {}
    parts[6] = { n = function() return #(a.spots or {}) end, every = 1, f = function(i)
        local sp = a.spots[i]
        if sp ~= a.ownSpot and sp.d <= 220 then
            local t = #structuresAt(a, sp.f, sp.r, 2) > 0 and roofed or standing
            t[#t + 1] = sp
        end
    end }
    local throughCost = num('throughStandCost')
    local function metresIn(list, rad, f1, r1, f2, r2)     -- metres of a stretch within rad of such a stand
        local df, dr = f2 - f1, r2 - r1
        local L2, m = df * df + dr * dr, 0
        if L2 == 0 then return 0 end
        local L = math.sqrt(L2)
        -- (none of them near it: most of a big airfield's lines. A fifth of all the planning - 23 Dec)
        local mf, mr, far = (f1 + f2) / 2, (r1 + r2) / 2, L / 2 + rad
        if mf * mf + mr * mr > (220 + far) * (220 + far) then return 0 end
        far = far * far
        for k = 1, #list do
            local sp = list[k]
            local sf, sr = sp.f, sp.r
            local xf, xr = sf - mf, sr - mr
            if xf * xf + xr * xr < far then
                local along = ((sf - f1) * df + (sr - r1) * dr) / L
                local xo, yo = f1 + df * along / L - sf, r1 + dr * along / L - sr
                local off2 = xo * xo + yo * yo
                if off2 < rad * rad then
                    local half = math.sqrt(rad * rad - off2)
                    m = m + math.max(0, math.min(L, along + half) - math.max(0, along - half))
                end
            end
        end
        return m
    end
    local cost = {}
    parts[7] = { n = function() return #nf end, f = function(i)
        cost[i] = {}
        for j, w in pairs(adj[i]) do
            local c = w
            if closed[i] or closed[j] then
                c = nil
            elseif math.abs(nf[i]) < 120 and math.abs(nr[i]) < 120 then
                -- an edge near the jet that passes through its box
                local steps = math.max(1, math.ceil(w / 2))
                for k = 1, steps - 1 do
                    if inJet(nf[i] + (nf[j] - nf[i]) * k / steps, nr[i] + (nr[j] - nr[i]) * k / steps) then c = nil; break end
                end
            end
            if c and onRunway((nf[i] + nf[j]) / 2, (nr[i] + nr[j]) / 2) then c = c * 20 end
            if c and #roofed > 0 then c = c + 8 * metresIn(roofed, 9, nf[i], nr[i], nf[j], nr[j]) end
            if c and throughCost > 0 and #standing > 0 then c = c + throughCost * metresIn(standing, 6, nf[i], nr[i], nf[j], nr[j]) end
            cost[i][j] = c
        end
    end }
    parts[8] = { n = function() return 1 end, f = function()
        a.roofedStands = roofed
        parts.g = { f = nf, r = nr, cost = cost, closed = closed, line = lineOf, hold = hold }
        parts.g.stand = Cart.standLine(nf, nr, adj, lineOf)
    end }
    parts[9] = { n = function() return 1 end, f = function()
        parts.othersN, parts.closedN = closeForOthers(a, parts.g), 0
        for _ in pairs(closed) do parts.closedN = parts.closedN + 1 end
    end }
    -- the other stands' own lines, each from the stand to where it meets another: no place for a truck to end up, there's a jet or
    -- one may be coming (25 Dec: 'an earlier assumption, that ending at a stand was a desired goal?')
    parts[10] = { every = 4, n = function() parts.g.atStand = {}; return #(a.spots or {}) end, f = function(i)
        local sp, mark = a.spots[i], parts.g.atStand
        if sp == a.ownSpot or sp.d > 300 then return end
        local first, fd
        for df = -2, 2 do
            for dr = -2, 2 do
                for _, j in ipairs(grid[(math.floor(sp.f / G) + df) * 100000 + math.floor(sp.r / G) + dr] or {}) do
                    local d = (nf[j] - sp.f) ^ 2 + (nr[j] - sp.r) ^ 2
                    if d <= 36 and (not fd or d < fd) then first, fd = j, d end
                end
            end
        end
        if not first then return end
        local seen = {}
        local function on(from)                            -- a place, with those right by it; the ways on from there
            local at, ways, list = { [from] = true }, {}, { from }
            while #list > 0 do
                local u = table.remove(list)
                for m in pairs(adj[u]) do
                    if not at[m] and not seen[m] then
                        if (nf[m] - nf[from]) ^ 2 + (nr[m] - nr[from]) ^ 2 <= 4 then at[m] = true; list[#list + 1] = m
                        else ways[m] = true end
                    end
                end
            end
            for u in pairs(at) do seen[u], ways[u] = true, nil end
            return at, ways
        end
        local at, ways = on(first)
        for u in pairs(at) do mark[u] = true end
        for w in pairs(ways) do                            -- (ahead of it, and what there is behind)
            local cur, len = w, 0
            while cur and len < 90 do
                local here, next_ = on(cur)
                local n, one = 0, nil
                for m in pairs(next_) do n, one = n + 1, m end
                if n > 1 then break end
                for u in pairs(here) do mark[u] = true end
                len = len + (one and math.sqrt((nf[one] - nf[cur]) ^ 2 + (nr[one] - nr[cur]) ^ 2) or 0)
                cur = one
            end
        end
    end }
    return parts
end

-- The `most` lowest of cost[1..n], lowest first, of those ok(i) says yes to (asked in that order, so
-- only as often as it takes). In place of sorting ten thousand of them for the first hundred
Cart.lowest = function(cost, n, most, ok)
    local bins, b0, b1 = {}, math.huge, -math.huge
    for i = 1, n do
        local b = math.floor(cost[i])
        local t = bins[b]
        if t then t[#t + 1] = i else
            bins[b] = { i }
            if b < b0 then b0 = b end
            if b > b1 then b1 = b end
        end
    end
    local out = {}
    if n == 0 then return out end
    for b = b0, b1 do
        local t = bins[b]
        if t then
            table.sort(t, function(i, j) if cost[i] ~= cost[j] then return cost[i] < cost[j] end; return i < j end)
            for k = 1, #t do
                if not ok or ok(t[k]) then
                    out[#out + 1] = t[k]
                    if #out >= most then return out end
                end
            end
        end
    end
    return out
end

-- Shortest ways from a node (Dijkstra, as far as maxD): distances and the way back. With `want`
-- ({ [node] = true }) it stops once it has the final distance to all of those: only they (and what's
-- on the way to them) are to be used then.
local function taxiFrom(g, src, maxD, want)
    local dist, prev = { [src] = 0 }, {}
    local hd, hn, n = { 0 }, { src }, 1                    -- a heap: distances, and their nodes
    local left, done = nil, nil
    if want then
        left, done = 0, {}
        for _ in pairs(want) do left = left + 1 end
    end
    local costs = g.cost
    while n > 0 do
        local d, u = hd[1], hn[1]
        local ld, ln = hd[n], hn[n]
        hd[n], hn[n] = nil, nil
        n = n - 1
        if n > 0 then
            local i = 1
            while true do
                local c = i * 2
                if c > n then break end
                -- (which of the two below goes up: the right one only if it's less than the left)
                if hd[c] < ld then
                    if c < n and hd[c + 1] < hd[c] then c = c + 1 end
                elseif c < n and hd[c + 1] < ld then c = c + 1
                else break end
                hd[i], hn[i] = hd[c], hn[c]
                i = c
            end
            hd[i], hn[i] = ld, ln
        end
        if d <= (dist[u] or math.huge) and d <= maxD then
            if want and want[u] and not done[u] then
                done[u], left = true, left - 1
                if left == 0 then break end
            end
            for v, c in pairs(costs[u]) do
                if c then
                    local nd = d + c
                    local dv = dist[v]
                    if not dv or nd < dv then
                        dist[v], prev[v] = nd, u
                        n = n + 1
                        local i = n
                        while i > 1 do
                            local p = math.floor(i / 2)
                            if hd[p] <= nd then break end
                            hd[i], hn[i] = hd[p], hn[p]
                            i = p
                        end
                        hd[i], hn[i] = nd, v
                    end
                end
            end
        end
    end
    return dist, prev
end

-- The node to join the network at: the nearest open one to (f, r), within maxD, not behind minF
local function taxiNear(g, f, r, maxD, minF, ok)
    local best, bd
    for id = 1, #g.f do
        if not g.closed[id] and next(g.cost[id]) and (not minF or g.f[id] >= minF) and (not ok or ok(g.f[id], g.r[id])) then
            local d = (g.f[id] - f) ^ 2 + (g.r[id] - r) ^ 2
            if d <= maxD * maxD and (not bd or d < bd) then best, bd = id, d end
        end
    end
    return best, bd and math.sqrt(bd)
end

-- A route along the taxiways with no point it doubles back at: lines that overlap (Hatzerim's
-- apron line is several, each overlapping the next) gave 18,-54 > 18,-49 > 18,-112, and DCS
-- turns round for a step back like that. The ends stay.
local function unzig(pts)
    local k = 2
    while k < #pts do
        local a, b, c = pts[k - 1], pts[k], pts[k + 1]
        local f1, r1, f2, r2 = b[1] - a[1], b[2] - a[2], c[1] - b[1], c[2] - b[2]
        local L = math.sqrt((f1 * f1 + r1 * r1) * (f2 * f2 + r2 * r2))
        if L > 0 and (f1 * f2 + r1 * r2) / L < -0.7 then
            table.remove(pts, k)
            if k > 2 then k = k - 1 end
        else
            k = k + 1
        end
    end
    return pts
end

-- A way out along the network from node src: to the node about `want` metres on (and as far
-- from the jet as it gets there), as points in the jet's frame from src on
local function taxiWayOut(g, src, want)
    local dist, prev = taxiFrom(g, src, want + 200)
    local best, bs
    for id, d in pairs(dist) do                            -- about `want` on: the farthest from the jet
        if d >= want and d <= want * 1.4 then
            local s = math.sqrt(g.f[id] ^ 2 + g.r[id] ^ 2)
            if not bs or s > bs then best, bs = id, s end
        end
    end
    if not best then                                       -- else the nearest beyond it
        for id, d in pairs(dist) do
            if d >= want and (not bs or d < bs) then best, bs = id, d end
        end
        bs = nil
    end
    if not best then                                       -- a small network: its farthest point
        for id, d in pairs(dist) do
            local s = math.sqrt(g.f[id] ^ 2 + g.r[id] ^ 2)
            if not bs or s > bs then best, bs = id, s end
        end
    end
    if not best or best == src then return nil end
    -- a piece of network that goes nowhere (a stand line not joined to the rest - Nevatim, Syria 03,
    -- 17 Dec: 11 m, then gone): no way out along the taxiways - the guessed ways instead
    if dist[best] < math.min(40, want) then
        S.runNotes = S.runNotes or {}; S.runNotes['short taxiway piece - guessed route'] = true
        if Cart.detailed() then env.info(string.format('GroundCrewCart: taxi network piece here only %.0f m long - not used', dist[best])) end
        return nil
    end
    local list = {}
    local id = best
    while id do table.insert(list, 1, id); id = prev[id] end
    local pts, last = {}, nil
    for i, nid in ipairs(list) do
        local f, r = g.f[nid], g.r[nid]
        if i == 1 or i == #list or not last or (f - last[1]) ^ 2 + (r - last[2]) ^ 2 > 16 then
            pts[#pts + 1] = { f, r }
            last = pts[#pts]
        end
    end
    return unzig(pts), dist[best]
end

-- The taxiway part of a route, near the jet (within 150 m): anything on it? If so, the stretch of
-- taxiway there is closed (for this scene) and the route planned again - a road block on the
-- taxiway at Al Ismailiyah, a shelter the stand lines run into at Hatzerim (Sinai, 20 Dec)
local function taxiBlocked(a, g, pts)
    local near = {}
    for _, q in ipairs(pts) do
        if q[1] * q[1] + q[2] * q[2] < 150 * 150 then near[#near + 1] = { q[1], q[2] } end
    end
    if #near < 2 then return nil end
    local n, w, at = pathHits(a, near, 1.2, nil, true)
    if n == 0 or not at then return nil end
    -- close every stretch passing within 4 m of where it was hit (the lines overlap: closing just
    -- the nearest left another one through the same place)
    local closedN = 0
    for i = 1, #g.f do
        local fi, ri = g.f[i], g.r[i]
        if (fi - at[1]) ^ 2 + (ri - at[2]) ^ 2 < 200 * 200 then
            for j, c in pairs(g.cost[i]) do
                if c then
                    local df, dr = g.f[j] - fi, g.r[j] - ri
                    local L2 = df * df + dr * dr
                    local t = L2 > 0 and math.max(0, math.min(1, ((at[1] - fi) * df + (at[2] - ri) * dr) / L2)) or 0
                    if (fi + df * t - at[1]) ^ 2 + (ri + dr * t - at[2]) ^ 2 < 4 * 4 then
                        g.blockCut = g.blockCut or {}
                        g.blockCut[#g.blockCut + 1] = { i, j, c }
                        if g.cost[j] and g.cost[j][i] then g.blockCut[#g.blockCut + 1] = { j, i, g.cost[j][i] } end
                        g.cost[i][j] = nil
                        if g.cost[j] then g.cost[j][i] = nil end
                        closedN = closedN + 1
                    end
                end
            end
        end
    end
    if closedN == 0 then return nil end
    return string.format('%s on the taxiway at %.0f,%.0f - %d stretch(es) there closed', tostring(w), at[1], at[2], closedN)
end
-- the taxiway edges near (f, r): { node, next, heading along it }, open both ends
local function taxiEdgesNear(g, f, r, maxD)
    local out = {}
    for id = 1, #g.f do
        if not g.closed[id] and (g.f[id] - f) ^ 2 + (g.r[id] - r) ^ 2 <= maxD * maxD then
            for m, c in pairs(g.cost[id]) do
                if c and not g.closed[m] then
                    out[#out + 1] = { id, m, math.atan2(g.r[m] - g.r[id], g.f[m] - g.f[id]) }
                end
            end
        end
    end
    return out
end
-- how far the nearest open taxiway node is from (f, r), m (for the log, when a plan fails)
local function nearestTaxiM(g, f, r)
    local best
    for id = 1, #g.f do
        if not g.closed[id] and next(g.cost[id]) then
            local d = (g.f[id] - f) ^ 2 + (g.r[id] - r) ^ 2
            if not best or d < best then best = d end
        end
    end
    return best and math.sqrt(best) or -1
end
-- Is this node the end of a line, with all that's there on one side of it? A stand's line runs on over the
-- taxiway to its far edge: out along it the truck went straight across the taxiway and was gone just short
-- of the grass, without turning (Bardufoss 62 - 23 Dec). (Short of a runway isn't: g.hold.)
function Cart.deadEnd(g, id)
    local seen, stack, hs = { [id] = true }, { id }, {}
    while #stack > 0 do
        local u = table.remove(stack)
        if g.hold and g.hold[u] then return false end
        for m, c in pairs(g.cost[u] or {}) do
            if not seen[m] then
                local df, dr = g.f[m] - g.f[id], g.r[m] - g.r[id]
                if df * df + dr * dr <= 9 then seen[m] = true; stack[#stack + 1] = m   -- (points on top of it: the same place)
                else hs[#hs + 1] = math.atan2(dr, df) end
            end
        end
    end
    if #hs == 0 then return true end
    for _, h in ipairs(hs) do
        local d = math.abs((h - hs[1] + math.pi) % (2 * math.pi) - math.pi)
        if d > math.rad(75) then return false end
    end
    return true
end
-- how many painted lines a way out goes across before it joins one: `pts` from where it stands to the
-- join `c` ({ n0, f, r, h }). Lines meeting where it joins don't count, nor those it's nearly along
function Cart.linesCrossed(g, edges, pts, c)
    local n = #pts
    if n < 3 then return 0 end
    local f0, f1, r0, r1 = math.huge, -math.huge, math.huge, -math.huge
    for _, p in ipairs(pts) do
        f0, f1, r0, r1 = math.min(f0, p[1]), math.max(f1, p[1]), math.min(r0, p[2]), math.max(r1, p[2])
    end
    local at = {}
    for _, e in ipairs(edges) do
        local a, b = e[1], e[2]
        if a < b then
            local af, ar, bf, br = g.f[a], g.r[a], g.f[b], g.r[b]
            if math.max(af, bf) >= f0 and math.min(af, bf) <= f1 and math.max(ar, br) >= r0 and math.min(ar, br) <= r1 then
                local ef, er = bf - af, br - ar
                local s0 = ef * (pts[1][2] - ar) - er * (pts[1][1] - af)
                for i = 2, n do
                    local p, q = pts[i - 1], pts[i]
                    local s1 = ef * (q[2] - ar) - er * (q[1] - af)
                    if (s0 > 0) ~= (s1 > 0) then
                        local df, dr = q[1] - p[1], q[2] - p[2]
                        local t0, t1 = df * (ar - p[2]) - dr * (af - p[1]), df * (br - p[2]) - dr * (bf - p[1])
                        if (t0 > 0) ~= (t1 > 0) and (q[1] - c.f) ^ 2 + (q[2] - c.r) ^ 2 > 64 then
                            local sin = math.abs(df * er - dr * ef) / math.max(0.01, math.sqrt((df * df + dr * dr) * (ef * ef + er * er)))
                            if sin > 0.35 then at[#at + 1] = p end
                        end
                    end
                    s0 = s1
                end
            end
        end
    end
    -- (a junction's little triangle is one crossing, not three)
    local count = 0
    for i, p in ipairs(at) do
        local new = true
        for k = 1, i - 1 do if (at[k][1] - p[1]) ^ 2 + (at[k][2] - p[2]) ^ 2 < 64 then new = false; break end end
        if new then count = count + 1 end
    end
    return count
end

-- for the other parts
Cart.TAXI_BLOCK, Cart.taxiAsk, Cart.closeForOthers, Cart.taxiGraph, Cart.taxiFrom = TAXI_BLOCK, taxiAsk, closeForOthers, taxiGraph, taxiFrom
Cart.taxiNear, Cart.unzig, Cart.taxiWayOut, Cart.taxiBlocked, Cart.taxiEdgesNear = taxiNear, unzig, taxiWayOut, taxiBlocked, taxiEdgesNear
Cart.nearestTaxiM = nearestTaxiM
end

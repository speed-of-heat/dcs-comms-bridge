-- Leaving.lua - a part of GroundCrewCart.lua
-- The vehicle drives off with the cart and crew.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Leaving = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local env, jetToWorld, num, setting, toFrame = Cart.take('env jetToWorld num setting toFrame')   -- from Basics
local throughRoofed, unitHits, worldBlocked = Cart.take('throughRoofed unitHits worldBlocked')   -- from Surroundings
local towObject = Cart.take('towObject')   -- from Placing
local taxiGraph = Cart.take('taxiGraph')   -- from Taxiways
local planOff = Cart.take('planOff')   -- from Routes
local canDrive, cartPose, drive, removeDriving = Cart.take('canDrive cartPose drive removeDriving')
local vehiclePose = Cart.take('vehiclePose')   -- from Driving

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    shelterSlowTo = 55,       -- out of a shelter or hangar: slow (driveOutSlow) until this far from the jet, metres
    viewFar = 150,            -- further than this from the pilot it can go, in view or not, metres
    viewOpen = 110, viewRoof = 45,                -- how far round he sees, degrees off the nose: in the open; in a shelter
})

-- A planned way out as waypoints for drive(), logged
Cart.offWay = function(plan, pf, pr, ph, again)
    local wp, legs = {}, {}
    -- (its end is chosen, out of view: as it is)
    -- a corner just before the end is left out, it's gone there: at 20 km/h it ran on past it, into something
    -- 15 m beyond (Bagram 50, every time - 24 Dec)
    while not plan.toView and #plan.pts > 3 do
        local p1, p2, p3 = plan.pts[#plan.pts - 2], plan.pts[#plan.pts - 1], plan.pts[#plan.pts]
        local ax, ay, bx, by = p2[1] - p1[1], p2[2] - p1[2], p3[1] - p2[1], p3[2] - p2[2]
        local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
        if lb > 25 or p2[1] ^ 2 + p2[2] ^ 2 < 50 * 50 or la > 0 and lb > 0 and (ax * bx + ay * by) / (la * lb) > math.cos(math.rad(50)) then break end
        table.remove(plan.pts)
        plan.along = math.max(0, (plan.along or 0) - lb)
    end
    -- out of a shelter or hangar, slow until it's well out: at 20 km/h along the taxiway DCS cut the corner
    -- there (Krymsk 7, Punta Arenas 48 - 23 Dec). At the Caucasus shelters 86 of 295 ways out were
    -- over 6 m off, 3 of 295 ways in, which are slow all the way
    local slowTo = S.anchor.structure and num('shelterSlowTo') or 0
    for _, q in ipairs(plan.pts) do
        local x, y = jetToWorld(q[1], q[2])
        wp[#wp + 1] = { x = x, y = y, slow = q.slow or q[1] * q[1] + q[2] * q[2] < slowTo * slowTo or nil }
        if q.out then
            local ox, oy = jetToWorld(q[1] + q.out, q[2])
            wp[#wp].out = { f = q[1], x = ox, y = oy }
        end
        legs[#legs + 1] = string.format('%.0f,%.0f%s', q[1], q[2], q.slow and 's' or '')
    end
    S.runNotes = S.runNotes or {}; S.runNotes['planned out'] = true
    if plan.into then S.runNotes['INTO A COVERED STAND'] = true end
    env.info(string.format('GroundCrewCart: planned %s from %.0f,%.0f facing %.0f: %s %.0f m onto the taxiway at %.0f,%.0f, then %.0f m along: %s',
        again and 'again' or 'way out', pf, pr, math.deg(ph) % 360, plan.word, plan.len, plan.join[1], plan.join[2], plan.along or 0, table.concat(legs, ' > ')))
    return wp
end

-- Can the pilot see it there? A truck that goes while he does is noticed, one off to the side or behind isn't (25 Dec). Where he
-- looks nobody can tell, only which way the jet faces: within 45 deg of the nose from inside a hangar, 110 in the open; and not from
-- 150 m on. more: that many degrees further round
Cart.inView = function(f, r, more)
    local far = num('viewFar')
    if f * f + r * r >= far * far then return false end
    local wide = S.anchor.structure and num('viewRoof') or num('viewOpen')
    return math.abs(math.deg(math.atan2(r, f))) <= wide + (more or 0)
end
-- m from there to the nearest runway's middle line; and for each runway, how far across from its line and how far from the runway
Cart.toRunway = function(f, r)
    local a = S.anchor
    local x, z, best, across = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r, 1e9, {}
    for i, rw in ipairs(a.runways or {}) do
        local dx, dz = x - rw.x, z - rw.z
        local ac = math.abs(-dx * rw.cz + dz * rw.cx)
        local d = math.sqrt(math.max(0, math.abs(dx * rw.cx + dz * rw.cz) - rw.len) ^ 2 + ac ^ 2)
        across[i], best = { ac = ac, d = d }, math.min(best, d)
    end
    return best, across
end
-- Rather away from the runway: how much dearer a way is that ends (or starts) there. `here`: how far the jet's side of it is from the runway, `from`: how
-- far across each runway's line the taxi line in front of the stand is. 40 m if it's nearer at all, and a metre for each metre nearer across, within
-- 150 m of a runway: a stand that faces the strip has the lane left and right nearer, too, and the truck went straight on, as that turns least
-- (Beny-sur-Mer 60, 26 Dec); and along the row beside a runway isn't towards it (Sas Al Nakheel 12). The second: without the 40
Cart.byRunway = function(here, f, r, from)
    local d, across = Cart.toRunway(f, r)
    local more = 0
    for i, q in ipairs(across) do
        if q.d < 150 then more = math.max(more, math.min(from[i].ac, 150) - q.ac) end
    end
    return (d < here - 15 and 40 or 0) + more, more
end
-- Leaving, and about to be given up on in view of the pilot (at the end of its way, stuck, a hangar ahead, gone its own way): onto the taxi
-- line near it and along that till it's out of view or well away - 'if the taxiway is ahead, following the taxiway is likely the safer route'
-- (25 Dec: 34 of 38 such had one 6-22 m ahead). f, r, h: where it is and faces, in the jet's frame. Its way from there, or nil, why.
-- Looked at like the planned part: not onto a runway, and across to the line not under another stand's roof or through a building (Laage 110 went 45 m
-- across, through the covers of the row beside; Ramon 09's end was on the runway - the night of 28 Dec)
local function lineOnward(a, g, f, r, h)
    local box, reach, near = S.box or { nose = 7, tail = 7, half = a.half or 5 }, 45, 260
    -- (not back past the jet: it keeps off it, and about as far as it's got. On its way along the row again it went by the nose, 25 m off - Kandahar 303)
    local keep = math.min(50, 0.8 * math.sqrt(f * f + r * r))
    local function clear(f1, r1, f2, r2)
        local n = math.max(1, math.ceil(math.sqrt((f2 - f1) ^ 2 + (r2 - r1) ^ 2) / 6))
        for k = 0, n do
            local x, y = f1 + (f2 - f1) * k / n, r1 + (r2 - r1) * k / n
            if x * x + y * y < keep * keep or Cart.jetClear(x, y, box) < 12 then return false end
        end
        return true
    end
    -- (the runway itself, without the 5 m beside it that a planned way keeps off: Rovaniemi Q1's goes to its edge, and is out of sight there)
    local function dry(f1, r1, f2, r2)
        local n = math.max(1, math.ceil(math.sqrt((f2 - f1) ^ 2 + (r2 - r1) ^ 2) / 4))
        for k = 0, n do
            local _, across = Cart.toRunway(f1 + (f2 - f1) * k / n, r1 + (r2 - r1) * k / n)
            for i, q in ipairs(across) do
                if q.ac < a.runways[i].wid - 5 and q.d <= q.ac + 0.01 then return false end
            end
        end
        return true
    end
    -- across to the line: from where it's clear of itself (a truck is a thing in the way too)
    local wet = not dry(f, r, f, r)                     -- (on a runway already: off it, any way)
    local function across(jf, jr, d)
        if not wet and not dry(f, r, jf, jr) then return false end
        if unitHits(a, { { f + (jf - f) * 0.3, r + (jr - r) * 0.3 }, { jf, jr } }, 1) > 0 then return false end
        local n, check = math.ceil((d - 7) / 3), {}
        if n < 1 then return true end
        for k = 0, n do
            local u = (7 + (d - 7) * k / n) / d
            check[k + 1] = { f + (jf - f) * u, r + (jr - r) * u }
        end
        -- (in among the shelters already: out from under the one it's at, whichever way - Nevatim 132)
        local function under(x, y) local _, _, T = Cart.coveredAt(a, x, y); return T end
        local over = under(f, r)
        while over and check[1] and under(check[1][1], check[1][2]) == over do table.remove(check, 1) end
        if #check < 2 then return true end
        return not throughRoofed(a, check) and not worldBlocked(a, check, { f, r }, 12)
    end
    -- from every place it may go at (out of view, not at a hangar), back along the lines
    local cost, nxt = {}, {}
    local here, from = Cart.toRunway(f, r)
    local heap, n = {}, 0                                  -- { cost, node }, the lowest on top (the lowest of a list: 60 ms at Nellis)
    local function push(c, i)
        n = n + 1
        local k = n
        while k > 1 do
            local up = math.floor(k / 2)
            if heap[up][1] <= c then break end
            heap[k], k = heap[up], up
        end
        heap[k] = { c, i }
    end
    local function pop()
        local top, last = heap[1], heap[n]
        heap[n] = nil
        n = n - 1
        local k = 1
        while n > 0 do
            local s = 2 * k
            if s > n then break end
            if s < n and heap[s + 1][1] < heap[s][1] then s = s + 1 end
            if last[1] <= heap[s][1] then break end
            heap[k], k = heap[s], s
        end
        if n > 0 then heap[k] = last end
        return top[1], top[2]
    end
    local roofs = {}
    for _, sp in ipairs(a.roofedStands or {}) do
        if sp.f * sp.f + sp.r * sp.r < (near + 30) ^ 2 then roofs[#roofs + 1] = sp end
    end
    local function atRoof(gf, gr)                          -- (or a stand of the others)
        for _, sp in ipairs(a.spots or {}) do
            if sp ~= a.ownSpot and (sp.f - gf) ^ 2 + (sp.r - gr) ^ 2 < 20 * 20 then return true end
        end
        for _, sp in ipairs(roofs) do
            if (sp.f - gf) ^ 2 + (sp.r - gr) ^ 2 < 28 * 28 then return true end
        end
        return false
    end
    local function may(i, gf, gr, beyond)
        if not cost[i] and not g.closed[i] and not (g.atStand or {})[i] and next(g.cost[i]) and gf * gf + gr * gr > 45 * 45 and not Cart.inView(gf, gr, 15) and not atRoof(gf, gr)
           and dry(gf, gr, gf, gr) then
            cost[i] = Cart.byRunway(here, gf, gr, from) - beyond
            push(cost[i], i)
        end
    end
    for i = 1, #g.f do
        local gf, gr = g.f[i], g.r[i]
        if gf * gf + gr * gr < near * near then
            may(i, gf, gr, 0)
            -- (a long straight has no place on it for hundreds of metres: its far end, then. 'No line', it said, for trucks standing on
            -- one - Rio Grande 5, McCarran 4, 25 Dec)
            for j, c in pairs(g.cost[i]) do
                local d = c and math.sqrt(g.f[j] ^ 2 + g.r[j] ^ 2) or 0
                if d >= near then may(j, g.f[j], g.r[j], d - near) end
            end
        end
    end
    if n == 0 then return nil, 'no line out of view' end
    while n > 0 do
        local ci, i = pop()
        if ci == cost[i] then
            for j, c in pairs(g.cost[i]) do
                if c and (not cost[j] or ci + c < cost[j]) and g.f[j] ^ 2 + g.r[j] ^ 2 < near * near
                   and clear(g.f[i], g.r[i], g.f[j], g.r[j]) and dry(g.f[i], g.r[i], g.f[j], g.r[j]) then
                    cost[j], nxt[j] = ci + c, i
                    push(cost[j], j)
                end
            end
        end
    end
    -- onto which line, where: across to it, or a little on; the less it has to turn the better
    local function turned(x, y) return math.abs(math.deg((x - y + math.pi) % (2 * math.pi) - math.pi)) end
    local best, found = nil, {}
    for i = 1, #g.f do
        if (g.f[i] - f) ^ 2 + (g.r[i] - r) ^ 2 < 200 * 200 then
            for j in pairs(g.cost[i]) do
                if cost[j] and nxt[j] ~= i then
                    local df, dr = g.f[j] - g.f[i], g.r[j] - g.r[i]
                    local L = math.sqrt(df * df + dr * dr)
                    if L > 0.5 and math.abs((f - g.f[i]) * dr - (r - g.r[i]) * df) <= reach * L then
                        local at = ((f - g.f[i]) * df + (r - g.r[i]) * dr) / L
                        for on = 0, 24, 8 do
                            local s = math.max(0, math.min(L, at + on))
                            local jf, jr = g.f[i] + df * s / L, g.r[i] + dr * s / L
                            local d = math.sqrt((jf - f) ^ 2 + (jr - r) ^ 2)
                            if d <= reach then
                                local to = d > 1 and math.atan2(jr - r, jf - f) or h
                                local t1, t2 = turned(to, h), turned(math.atan2(dr, df), to)
                                local c = d * 1.5 + 0.3 * (t1 + t2) + (t1 > 100 and 40 or 0) + (t2 > 100 and 40 or 0) + (L - s) + cost[j]
                                found[#found + 1] = { c = c, f = jf, r = jr, j = j, d = d }
                            end
                        end
                    end
                end
            end
        end
    end
    -- the cheapest that's clear (what's under an outline is tried out by setting something down there: ten places, no more)
    table.sort(found, function(p, q) return p.c < q.c end)
    local tried = 0
    for _, q in ipairs(found) do
        if clear(f, r, q.f, q.r) and dry(q.f, q.r, g.f[q.j], g.r[q.j]) then
            tried = tried + 1
            if across(q.f, q.r, q.d) then best = q; break end
            if tried >= 10 then break end
        end
    end
    if not best then return nil, tried > 0 and 'something in the way to every line near' or 'no line within ' .. reach .. ' m' end
    -- as far as it's out of view, and 20 m on: it's taken away before it brakes for the end
    local pts, i = { { best.f, best.r } }, best.j
    while i do
        local q = pts[#pts]
        local df, dr = g.f[i] - q[1], g.r[i] - q[2]
        local L, ends = math.sqrt(df * df + dr * dr), nil
        for m = 10, L, 10 do
            local x, y = q[1] + df * m / L, q[2] + dr * m / L
            if x * x + y * y > 45 * 45 and not Cart.inView(x, y, 15) and not atRoof(x, y) then
                local on = math.min(L, m + 20)
                ends = { q[1] + df * on / L, q[2] + dr * on / L }
                break
            end
        end
        pts[#pts + 1] = ends or { g.f[i], g.r[i] }
        if ends then break end
        i = nxt[i]
    end
    return pts, best.d
end
Cart.onward = function(f, r, h)
    local a = S.anchor
    local g = taxiGraph(a)
    if not g then return nil, 'no taxi lines' end
    local pts, d = lineOnward(a, g, f, r, h)
    if not pts then return nil, d end
    local wp, legs, last = {}, {}, { f, r }
    for k, q in ipairs(pts) do
        if k == #pts or (q[1] - last[1]) ^ 2 + (q[2] - last[2]) ^ 2 >= 9 then
            local x, y = jetToWorld(q[1], q[2])
            wp[#wp + 1] = { x = x, y = y }
            legs[#legs + 1] = string.format('%.0f,%.0f', q[1], q[2])
            last = q
        end
    end
    env.info(string.format('GroundCrewCart: on along the taxi line from %.0f,%.0f facing %.0f, %.0f m to it: %s', f, r, math.deg(h) % 360, d, table.concat(legs, ' > ')))
    return wp
end

-- What drives off, if it can: the model that drives, and where it sets off from and faces (radians, the jet's frame). A vehicle hitched ahead of the
-- nose: from the nose itself; one that stands apart from its cart, or beside it, from where it is (nil: it's there already). Else the truck that is the cart
Cart.truckOut = function()
    local tow, tf, tr = towObject()
    if tow then
        local nose = (S.box or {}).nose or 7
        if S.rigid and (S.rigid.apart or S.rigid.towApart) or math.abs(tr) > (S.rigid and S.rigid.nose and 10 or 6) or tf < nose + 4 then return nil end
        return tow.type, math.max(tf, nose + 6.5), 0, 0                -- (its back some 3 m clear of the nose, F-14: 2.6 m from it there)
    end
    local cart, f, r, h = cartPose()
    if not cart or not canDrive(true) then return nil end
    local typ, nose, h0 = setting('driveType') or cart.type, (S.box or {}).nose or 7, math.rad(h)
    -- The truck that is the cart is lined up as well before it sets off (another model drives anyway). Across the front of the jet: from the nose,
    -- pointing away, as the ones that tow a cart. Beside the jet: 'parallel to the aircraft along its heading' (28 Dec): turned in towards the
    -- nose, as it stands, DCS took it across in front of it, 0.5 to 2 m off. Moved on, or out, by as little as gives it room there
    if f > nose + 2 then
        if math.abs(math.sin(h0)) > 0.5 and math.abs(r) < 8 then return typ, math.max(f, nose + 6.5), 0, 0 end
        return typ, f, r, h0
    end
    local body, box = Cart.vehBodies[typ] or { front = 3.4, rear = 4.0, half = 1.2 }, S.box
    if not box or math.abs(r) < 2 then return typ, f, r, h0 end
    local side, best, bg, bc = r < 0 and -1 or 1, nil, nil, nil
    for df = 0, 2.5, 0.5 do
        for dr = 0, 1.5, 0.5 do
            local g, c = Cart.bodyGap(f + df, r + side * dr, 0, body, box), df + 2 * dr
            local good = g >= 2.3
            if not best or good and (bg < 2.3 or c < bc) or bg < 2.3 and not good and g > bg + 0.1 then best, bg, bc = { f + df, r + side * dr }, g, c end
        end
    end
    if bg < 1.2 then return typ, f, r, h0 end
    return typ, best[1], best[2], 0
end
-- The vehicle drives off with the cart and crew: the parked unit itself, from where it actually stands, the way it faces, on its
-- measured turning circle onto the taxiways and on to where the pilot doesn't see it. No way along them: straight on, as far as it's clear.
-- Not even that: it's just gone. from: on its way in and not wanted any more - off again from where it is, planned like any way out
-- Off it goes: the vehicle that tows the cart, or the truck that is the cart. from: { x, y, hdg } (world), on its way in and not wanted
-- any more. Returns false if there's nothing that drives
local function driveOff(from)
    local a = S.anchor
    if not a then return false end
    local tow, f, r, h = towObject()
    local with = tow and ' with the cart' or ''
    local typ, f0, r0, ph = Cart.truckOut()
    local put = typ and not from                                -- put where it sets off from, facing its way out
    if typ then f, r = f0, r0
    elseif tow then typ, ph = tow.type, math.rad(h)
    else return false end
    local there = from or not put and vehiclePose()             -- a vehicle that's there already
    if there then
        f, r = toFrame(a, there.x, there.y)
        ph = there.hdg - a.hdg
    end
    local pf, pr, t0 = f, r, os.clock()
    if put then
        -- (straight ahead first until it's clear of the jet)
        local okF, face, f1, r1 = pcall(Cart.facingOut, typ, f, r, ph)
        if okF then ph, pf, pr = face, f1, r1 else env.info('GroundCrewCart: which way to face could not be worked out: ' .. tostring(face)) end
    end
    local plan, why = planOff(typ, pf, pr, ph)
    if not plan then plan = Cart.lastWay(pf, pr, ph) end
    env.info(string.format('GroundCrewCart: planning the way out took %.0f ms', (os.clock() - t0) * 1000))
    if plan then
        local wp = Cart.offWay(plan, pf, pr, ph)
        if pf ~= f or pr ~= r then
            local x1, y1 = jetToWorld(pf, pr)
            table.insert(wp, 1, { x = x1, y = y1, slow = true })
        end
        local x, y = jetToWorld(f, r)
        if not from then                                            -- (an aircraft taxiing by the first of its way: that one first)
            local pts, far = {}, 0
            for _, q in ipairs(wp) do
                local qf, qr = toFrame(a, q.x, q.y)
                if #pts > 0 then far = far + math.sqrt((qf - pts[#pts][1]) ^ 2 + (qr - pts[#pts][2]) ^ 2) end
                pts[#pts + 1] = { qf, qr }
                if far > 90 then break end
            end
            if Cart.givesWay(pts, num('giveWay')) then return 'waits' end
        end
        S.offEnd = wp[#wp]
        if drive('off', typ, x, y, a.hdg + ph, wp, function(why2)
            env.info('GroundCrewCart: ' .. tostring(typ) .. ' gone' .. with .. ' (' .. why2 .. ')')
        end, nil, { reuse = not put }) then
            env.info('GroundCrewCart: ' .. tostring(typ) .. (from and ' turned back (planned)' or ' drives off' .. (tow and ' with the cart and crew' or '') .. ' (planned)'))
            return true
        end
        why = 'could not drive'
    else                                                   -- (San Carlos FOB 4: the shelters open onto the landing strip itself)
        S.runNotes = S.runNotes or {}; S.runNotes['no planned way out'] = true
        why = 'nowhere to drive to but a runway or into something; ' .. tostring(why):sub(1, 90)
    end
    env.info('GroundCrewCart: ' .. tostring(typ) .. ' gone' .. with .. ' (' .. why .. ')')
    removeDriving()
    return true
end

-- for the other parts
Cart.driveOff = driveOff
end

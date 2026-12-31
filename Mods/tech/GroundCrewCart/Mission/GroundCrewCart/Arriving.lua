-- Arriving.lua - a part of GroundCrewCart.lua
-- It comes back: where from, the way in, stopped in its place, the crew out, connected.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Arriving = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local PARKED_NAME, env, jetToWorld, num, setting, toFrame = Cart.take('PARKED_NAME env jetToWorld num setting toFrame')   -- from Basics
local coveredAt, runwayCrossings, throughRoofed, worldBlocked = Cart.take('coveredAt runwayCrossings throughRoofed worldBlocked')   -- from Surroundings
local fallbacksOf, later, objects, placeState, removeState = Cart.take('fallbacksOf later objects placeState removeState')
local swap, towObject, transform = Cart.take('swap towObject transform')   -- from Placing
local nearestTaxiM, taxiBlocked, taxiEdgesNear = Cart.take('nearestTaxiM taxiBlocked taxiEdgesNear')
local taxiFrom, taxiGraph, taxiNear, unzig = Cart.take('taxiFrom taxiGraph taxiNear unzig')   -- from Taxiways
local boxClear, dubinsAll, dubinsClear, dubinsPoints = Cart.take('boxClear dubinsAll dubinsClear dubinsPoints')
local netPart, openWay, planRadius = Cart.take('netPart openWay planRadius')   -- from Routes
local fallbackPose = Cart.take('fallbackPose')   -- from LineUp
local canDrive, cartPose, drive, removeDriving = Cart.take('canDrive cartPose drive removeDriving')   -- from Driving

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    shortCost = 3,            -- a metre short of its place counts as this many on the way
    nextStandCost = 25,       -- metres added for stopping nearer another stand than the jet's own
    asideSecs = 3,            -- what stands there: gone this long before an aircraft would touch it
    asideGap = 0.8,           -- or come this near, m
    giveWay = 35,             -- metres: an aircraft taxiing this near its way in, and it doesn't set off yet
    giveWayFor = 60,          -- seconds at most; and as long again once it's there, for one over its place
    arrivePause = 5,          -- in the settings too
})

local arrived

-- It gives way: true while an aircraft taxies by its way in (pts, as planned; near, m), for giveWayFor s in all. Asked again without pts: still?
Cart.givesWay = function(pts, near)
    local P, now = S.passing, timer.getTime()
    if not P then P = { till = now + num('giveWayFor') }; S.passing = P end
    if pts then P.pts, P.near = pts, near end
    if not P.pts then return false end
    local who, f, r = Cart.taxiingBy(P.pts, P.near)
    if who and now < P.till then
        if not P.told then P.told = true; env.info(string.format('GroundCrewCart: %s taxiing by at %.0f,%.0f - the truck waits for it', who, f, r)) end
        return true
    end
    P.late = who                                                -- (still one there: coming in, the truck isn't sent)
    if P.told then env.info('GroundCrewCart: ' .. (who and who .. ' still there after ' .. num('giveWayFor') .. ' s' or 'it has gone by - the truck sets off')); P.told = nil end
    P.pts = nil
    return false
end
-- Nothing is put down under an aircraft: fn once none is over the place or about to be. Still one there after giveWayFor s: no scene, the request goes on.
-- (For timer.scheduleFunction. placing: a held request waits for it)
Cart.onceClear = function(fn)
    local sc, t0, told = S, timer.getTime(), nil
    S.placing, S.comeGen = true, (S.comeGen or 0) + 1
    local gen = S.comeGen
    return function()
        if sc ~= S or gen ~= S.comeGen then return nil end
        if told and (not S.connected or S.anchor.taxiing) then S.placing = nil; return nil end      -- (not wanted any more)
        -- (one that's only coming, too, or it'd be gone again at once; it may stand just then, for the truck)
        local since = timer.getTime() - t0
        local who = Cart.overPlace(since < 5 and 'any' or since < num('giveWayFor') and 'moving' or nil)
        if who and since < num('giveWayFor') then
            if not told then told = true; env.info('GroundCrewCart: ' .. who .. ' over its place, or nearly - the scene waits until it has gone') end
            return timer.getTime() + 1
        end
        S.placing = nil
        if who then
            S.connected, S.cartAway = false, true
            env.info('GroundCrewCart: no scene - ' .. who .. ' stands in its place')
            return nil
        end
        fn()
        return nil
    end
end

-- The stand's own line often bends off one way only, the way the jets go. Coming from the other side it went on past, and hooked back in along that
-- (F-14, Nevatim 52: 'trying to follow its departure path on the way in, but it is coming in from the opposite direction' - 27 Dec). So where its
-- last 45 m go over 4 m past the nose and back: from the taxiway straight to its place, if that's clear, turns 45 deg less and faces the nose within 45 deg.
-- (Not for how much it turns: along the taxiway and round onto the nose counted 180 deg with its corners, and it came in across the nose instead -
-- 'instead of pointing nose in it went at 90 degrees to the jet', Tabuk 133)
local function turning(pts, from)
    local t, h, p = 0, nil, pts[from]
    for i = from + 1, #pts do
        local q = pts[i]
        if (q[1] - p[1]) ^ 2 + (q[2] - p[2]) ^ 2 >= 2.5 * 2.5 then
            local h1 = math.atan2(q[2] - p[2], q[1] - p[1])
            if h then t = t + math.abs((h1 - h + math.pi) % (2 * math.pi) - math.pi) end
            h, p = h1, q
        end
    end
    return math.deg(t)
end
-- (the first of its points in its last m metres)
local function lastOf(pts, m)
    local run, first = 0, nil
    for i = #pts - 1, 2, -1 do
        run = run + math.sqrt((pts[i + 1][1] - pts[i][1]) ^ 2 + (pts[i + 1][2] - pts[i][2]) ^ 2)
        first = i
        if run > m then break end
    end
    return first or #pts
end
Cart.unhook = function(typ, plan)
    local a, pts, A, first = S.anchor, plan.pts, plan.A, lastOf(plan.pts, 45)
    if first >= #pts then return end
    local was, side, past = turning(pts, first), pts[first][2] > A[2] and 1 or -1, 0
    for i = first, #pts do past = math.max(past, (A[2] - pts[i][2]) * side) end
    if past < 4 then return end
    for i = first, #pts - 2 do
        local p, q = pts[i], pts[i - 1]
        local away = math.sqrt((A[1] - p[1]) ^ 2 + (A[2] - p[2]) ^ 2)
        if away < 20 then return end
        local x, y = jetToWorld(p[1], p[2])
        local ex, ey = jetToWorld(A[1], A[2])
        local h = math.atan2(A[2] - p[2], A[1] - p[1])
        local new, w = nil, nil
        if math.cos(h) < -math.cos(math.rad(45)) then
            new, w = Cart.lastLeg(typ, x, y, math.atan2(p[2] - q[2], p[1] - q[1]) + a.hdg, { x = ex, y = ey, hdg = h + a.hdg })
        end
        if new and math.deg(w.path.t + w.path.q) < was - 45 and Cart.offPaving({ p, A }) <= (plan.grass or 0) + 2 then      -- (nor over the grass for it)
            for k = #pts, i + 1, -1 do pts[k] = nil end
            for _, e in ipairs(new) do
                local f, r = toFrame(a, e.x, e.y)
                pts[#pts + 1] = { f, r, slow = true }
            end
            plan.h = h
            env.info(string.format('GroundCrewCart: way in: its last part turned %.0f deg, %.0f m past its place and back - straight in from %.0f,%.0f: %.0f deg', was, past, p[1], p[2],
                math.deg(w.path.t + w.path.q)))
            return
        end
    end
end
-- Straight in on the nose: along the taxiway to where the line straight ahead of the jet meets it, round onto that and in ('can't you draw a straight
-- line from the angle of the jet to the main taxiway path?' - 27 Dec). The taxiways in DCS's data lie where they're painted, but the stands' own lines
-- are a rough guess at the paint, hooked where that's all but straight (his pictures of Nevatim 50 and 62, Hatzerim 156). The places to turn off at, as
-- nodes added to the network: { id, m (the one before), h, d (from the start), len (on from there to (Tf, 0)) }
-- mids: the middles of the buildings the jet stands in, by the outlines DCS has for them. DCS drives in only where it turns in before that; past it, it goes on past the front (rows of six
-- shelters in one building at Hatzerim and Nevatim: at all 19, from either end of the row, Drive tests 10 to 12, 27 Dec - 'i think its the direction that
-- the truck comes from', 'maybe its just those two shelters at the end'). en.past: how far past it that is. From the end it's nearer to it's often a
-- turn of some 135 deg there: a Hummer began it and drove on, but swung out 4 m first it came in (en.wide: to where it's straight in from, and its place)
local WIDE_R, WIDE_OUT, WIDE_AT = 7, 4, 27               -- (past 27 m it turned off again)
Cart.middlesHere = function(a)
    local out = {}
    for _, T in ipairs(Cart.find(a, 'scenery', a.x, a.z, 2, 1)) do
        -- (not next door's, where DCS gives its own box and the jet's outside it: the Caucasus' shelters stand each by itself, and it came from the
        -- other end for the next one's sake, across the front and away - Krymsk, Gudauta, Anapa, 'had a big jump too' - 27 Dec)
        local nextDoor = T.b and not T.felt and Cart.inBox(T, a.x, a.z, 5) == false
        if T.p and not (T.light or T.flat or nextDoor) then
            local f, r = toFrame(a, T.p.x, T.p.z)
            if f * f + r * r < 150 * 150 then out[#out + 1] = { f, r } end
        end
    end
    return out
end
-- (in more than one, by DCS's outlines: the one it's furthest off the middle of. Nevatim 62 stands in a small hangar, and in the outline of the row next to it)
local function pastMiddle(mids, X, h)
    local most = 0
    for _, m in ipairs(mids) do
        local d = (X - m[1]) * math.cos(h) - m[2] * math.sin(h)
        if math.abs(d) > math.abs(most) then most = d end
    end
    return most
end
Cart.noseLine = function(g, dist, prev, Tf, R, mids, hand)
    local out, was = {}, {}
    for id = 1, #g.f do
        local f1, r1 = g.f[id], g.r[id]
        if not g.closed[id] and f1 * f1 + r1 * r1 < 130 * 130 then
            for m, c in pairs(g.cost[id]) do
                local f0, r0 = g.f[m], g.r[m]
                if c and not g.closed[m] and dist[m] and (r0 < 0) ~= (r1 < 0) and not (hand and dist[id] and dist[id] < dist[m]) then
                    local X = f0 + (f1 - f0) * r0 / (r0 - r1)
                    local h = math.atan2(r1 - r0, f1 - f0)
                    local turn = math.pi - math.abs(h)
                    local on = R * math.tan(turn / 2)                 -- where it has to start turning, before the crossing
                    local past = pastMiddle(mids, X, h)
                    local wide = hand and past < -5 and turn >= math.rad(120) and turn < math.rad(150) and { at = math.max(Tf, WIDE_AT) }
                    if wide then
                        wide.from = X - WIDE_R * math.tan(turn / 2) + WIDE_OUT / math.sin(turn)
                        if wide.from < wide.at - 2 then wide = nil else
                            wide.from = math.max(wide.from, wide.at)
                            -- (the turn starts beside the taxiway: 26 m on it before that to swing out in)
                            local side = r0 < 0 and -1 or 1
                            local bf, br = wide.from + side * WIDE_R * -math.sin(h), side * WIDE_R * (1 + math.cos(h))
                            on = (X - bf) * math.cos(h) - br * math.sin(h) + 26
                        end
                    end
                    if X < Tf + 75 and turn > math.rad(20) and (wide or turn < math.rad(120) and X - Tf > on + 3) and not was[math.floor(X) .. (r0 < 0 and '-' or '+')] then
                        -- back along the way it comes, as far as that: straight, or it isn't on the line it's to turn from (hand, from the other end: and 12 m
                        -- more: not off a short link between two taxiways)
                        local function back(k, left)
                            local af, ar = X, 0
                            while k do
                                local L = math.sqrt((g.f[k] - af) ^ 2 + (g.r[k] - ar) ^ 2)
                                if L >= left then
                                    af, ar = af + (g.f[k] - af) * left / L, ar + (g.r[k] - ar) * left / L
                                    return (not hand or ar * r0 > 0) and math.abs((af - X) * math.sin(h) - ar * math.cos(h)) < (wide and 3 or 1) and k, af, ar
                                end
                                af, ar, left, k = g.f[k], g.r[k], left - L, prev[k]
                            end
                        end
                        local k, af, ar = back(m, on)
                        if k and (not hand or wide or back(m, on + 12)) then
                            was[math.floor(X) .. (r0 < 0 and '-' or '+')] = true
                            local nid = 'nose' .. #out + 1
                            g.f[nid], g.r[nid] = af, ar
                            out[#out + 1] = { id = nid, m = k, h = math.atan2(-ar, X - af), d = dist[k] + math.sqrt((g.f[k] - af) ^ 2 + (g.r[k] - ar) ^ 2),
                                              len = wide and on + X - wide.at or R * turn + X - on - Tf, X = X, past = past, wide = wide }
                        end
                    end
                end
            end
        end
    end
    return out
end
-- Not starting with a bend: coming out of one DCS runs wide and only gets back to the line over the next 40 m (Hatzerim
-- 84, 6 m off at first: 'aligns to the edge of the taxiway on its run in' - 24 Dec). Where the way in turns over
-- 60 deg within its first 45 m, it starts after that, if 60 m are left
Cart.pastTheBend = function(pts)
    local run, turn, cut, ph = 0, 0, nil, nil
    for k = 2, #pts do
        if pts[k].slow then break end
        local df, dr = pts[k][1] - pts[k - 1][1], pts[k][2] - pts[k - 1][2]
        local L = math.sqrt(df * df + dr * dr)
        if L > 0.5 then
            local h = math.atan2(dr, df)
            local d = ph and math.abs(math.deg((h - ph + math.pi) % (2 * math.pi) - math.pi)) or 0
            if run > 45 then break end
            turn, ph = turn + d, h
            if d > 8 then cut = k - 1 end                      -- (the last corner so far)
            run = run + L
        end
    end
    if turn < 60 or not cut or cut < 2 then return end
    local left = 0
    for k = cut + 1, #pts do left = left + math.sqrt((pts[k][1] - pts[k - 1][1]) ^ 2 + (pts[k][2] - pts[k - 1][2]) ^ 2) end
    if left < 60 then return end
    env.info(string.format('GroundCrewCart: way in: starts past the bend, at %.0f,%.0f (%.0f deg in its first %.0f m)', pts[cut][1], pts[cut][2], turn, run))
    for _ = 1, cut - 1 do table.remove(pts, 1) end
end
-- The vehicle comes back: along the airfield's taxi lines, then off them to by its place, where it stops and is put into it, hitched
-- (truck: a truck that is the cart itself, { type, f, r } its place). false: no way in, it's just there - not guessed: that went between the
-- jet and the next hide and into the power cart that stands there (San Carlos FOB 5 - 23 Dec)
local function towDriveIn(truck)
    local o, f0, r0 = towObject()
    if not (truck or o) or not S.anchor then return false end
    local saved = S.towPose
    S.towPose = nil
    if truck then o, f0, r0 = truck, truck.f, truck.r
    else _, f0, r0 = towObject() end                         -- its parked pose, in line with the cart
    S.towPose = saved
    local P = { f = f0, r = r0 }
    local t = setting('tow')
    local a = S.anchor
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local g = taxiGraph(a)
    if truck and not g then return false end
    -- no taxi lines at all there: straight across the open if there's a way (Zerbst, no lines in the map: guessed, from 100 m to its
    -- side, 16 of 47 ways in hit something, stuck or vanished - 23 Dec)
    g = g or { f = {}, r = {}, cost = {}, closed = {}, line = {}, hold = {} }
    -- along the taxiways from about 150 m out, leaving them where a Dubins path on its measured turning circle brings it near its place: where
    -- it stops, the way in and where it leaves the taxiways chosen together (20 Dec)
    local tp0 = os.clock()
    local ways = {}                                   -- (the same network for all the tries)
    local mids = Cart.middlesHere(a)
    local function planInAt(beside, within, onNose, hand)      -- (onNose: only along the line straight ahead of the jet; hand: from its left, -1, or its right, 1)
        within = within or 15                       -- (straight in: stops this near its place)
        local reach, leg = 60, 45
        local src = taxiNear(g, P.f + 10, P.r, reach, nil)
        if not src then return nil, string.format('no taxiway within %d m; nearest %.0f m', reach, nearestTaxiM(g, P.f + 10, P.r)) end
        local w0 = ways[src]
        if not w0 then w0 = { taxiFrom(g, src, 400) }; ways[src] = w0 end
        local d0, p0 = w0[1], w0[2]
        local want = num('awayNet')
        -- where it starts: on a through taxiway (not a dead end), not by a parking spot or under
        -- cover, and with no hairpin on the way in - a start on a side branch made it double back
        -- and stick (Al Ismailiyah, Sinai 01: 20 Dec - 'start on a taxiway')
        local function degree(id) local n = 0; for _, c in pairs(g.cost[id]) do if c then n = n + 1 end end; return n end
        local whyNot = {}
        local function no(w) whyNot[w] = (whyNot[w] or 0) + 1; return false end
        local spotGap = 25
        local function goodStart(id)
            -- (short of a runway will do; and from the other end of a row of shelters, where the taxiway often ends)
            if degree(id) < 2 and not hand and not (g.hold and g.hold[id]) then return no('dead end') end
            for _, sp in ipairs(a.spots or {}) do
                if (sp.f - g.f[id]) ^ 2 + (sp.r - g.r[id]) ^ 2 < spotGap * spotGap then return no('by a parking spot') end
            end
            -- the way in from here (back along the tree from src): no turn sharper than 120 deg
            local pts, last = {}, nil
            local k = id
            while k do
                if hand and g.r[k] * hand < -12 then return no('round by the other end') end
                if not last or (g.f[k] - last[1]) ^ 2 + (g.r[k] - last[2]) ^ 2 >= 16 then
                    pts[#pts + 1] = { g.f[k], g.r[k] }
                    last = pts[#pts]
                end
                k = p0[k]
            end
            unzig(pts)        -- (overlapping lines' small steps back aren't hairpins - Hatzerim 05)
            for i = 2, #pts - 1 do
                local ax, ay = pts[i][1] - pts[i - 1][1], pts[i][2] - pts[i - 1][2]
                local bx, by = pts[i + 1][1] - pts[i][1], pts[i + 1][2] - pts[i][2]
                local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
                -- (in front of the jet it won't go that way, from the other end)
                local near = hand and pts[i][1] ^ 2 + pts[i][2] ^ 2 < 60 * 60
                if la > 0 and lb > 0 and not near and (ax * bx + ay * by) / (la * lb) < math.cos(math.rad(120)) then return no('hairpin on the way in') end
            end
            if coveredAt(a, g.f[id], g.r[id]) and not Cart.onGround(a, g.f[id], g.r[id]) then return no('under cover') end
            return true
        end
        local cand = {}
        -- (rather away from the runway, as on the way out: the truck was there at the strip's edge - 26 Dec)
        local here = Cart.toRunway(0, 0)
        local _, from = Cart.toRunway(g.f[src], g.r[src])
        for id, d in pairs(d0) do
            if d >= 40 and (not hand or g.r[id] * hand > 40) then
                local _, by = Cart.byRunway(here, g.f[id], g.r[id], from)
                cand[#cand + 1] = { id = id, d = d, inRange = d >= want * 0.8 and d <= want * 1.4, by = by,
                                    s = math.sqrt(g.f[id] ^ 2 + g.r[id] ^ 2) - by }
            end
        end
        -- about `want` out first, as far from the jet as it gets; then anything 40 m or more out,
        -- nearest `want` first (not the furthest: with want 85 it came from 684 m - 22 Dec)
        table.sort(cand, function(p1, p2)
            if p1.inRange ~= p2.inRange then return p1.inRange end
            if p1.inRange then return p1.s > p2.s end
            return math.abs(p1.d - want) + p1.by < math.abs(p2.d - want) + p2.by
        end)
        local Sn
        -- (then nearer the parking spots: a row of shelters has them all along its apron line)
        for _, gap in ipairs(hand and { 25, 12, 6 } or { 25, 12 }) do
            spotGap = gap
            for i = 1, math.min(#cand, 200) do
                if goodStart(cand[i].id) then Sn = cand[i].id; break end
            end
            if Sn then
                if gap < 25 then env.info('GroundCrewCart: way in: starting within 25 m of a parking spot (none further)') end
                break
            end
        end
        if not Sn then
            local w = {}
            for k, n in pairs(whyNot) do w[#w + 1] = k .. ' ' .. n end
            table.sort(w)
            return nil, 'no start 40 m or more out on a through taxiway (' .. #cand .. ' nodes; ' .. table.concat(w, ', ') .. ')'
        end
        local _, cf, cr = cartPose()
        cf, cr = cf or P.f, cr or P.r
        -- (as far as the taxiways within `reach` of the cart: all that's used of it)
        local w1 = ways[-Sn]
        if not w1 or w1.reach < reach then
            local near = {}
            for id = 1, #g.f do
                if not g.closed[id] and (g.f[id] - cf) ^ 2 + (g.r[id] - cr) ^ 2 <= reach * reach then
                    near[id] = true
                    for m, c in pairs(g.cost[id]) do if c and not g.closed[m] then near[m] = true end end
                end
            end
            w1 = { taxiFrom(g, Sn, 1200, near) }
            w1.reach = reach
            ways[-Sn] = w1
        end
        local dist, prev = w1[1], w1[2]
        local others = {}
        for _, ob in ipairs(objects()) do
            if not ob.tow then
                local of, orr = transform(ob, S.layout.side, S.layout.angle)
                others[#others + 1] = { of, orr, (ob.name == PARKED_NAME and 1.8 or 0.4) + 1.5 }
            end
        end
        local R = planRadius(o.type)
        -- the spots: round the cart, 5 / 6.5 / 8 m out, every 30 deg; facing 8 ways
        -- put in its place (hitched) when it stops, so how it stands then doesn't matter: it rolls off
        -- the taxiway straight on or round one turn, to within 15 m of its place, and stops there.
        -- (It had to end beside the cart facing out, from when it stayed as it stopped: a hook by
        -- the jet, off the taxiway a stand early - 22 Dec, Kandahar 312)
        local direct = not beside
        local Tf, Tr = P.f, P.r                      -- where it's to be put (the backup scene: below)
        local spots = {}
        for _, gp in ipairs(direct and {} or { 5, 6.5, 8 }) do
            for k = 0, 11 do
                local an = math.rad(k * 30)
                local Af, Ar = cf + gp * math.cos(an), cr + gp * math.sin(an)
                -- (4.5 m from the jet's box to its centre, not PLAN_CLEAR: arriving there it ran on
                -- to 0.4-1.1 m from the jet - 17 of Afghanistan's drives in, 21 Dec)
                if boxClear(Af, Ar, box) >= 4.5 then
                    local cov = coveredAt(a, Af, Ar)
                    if not cov or (cov == a.structure and Af > box.nose + 3) then
                        for j = 0, 7 do
                            local hh = math.rad(j * 45)
                            local uf, ur = math.cos(hh), math.sin(hh)
                            local pf, pr = -ur, uf
                            local ok = true
                            for _, ob in ipairs(others) do         -- its box (2.6 along, 1.2 across) clear of the scene
                                local df, dr = ob[1] - Af, ob[2] - Ar
                                local rad = ob[3] - 1.5 + 0.3
                                if math.abs(df * uf + dr * ur) < 2.6 + rad and math.abs(df * pf + dr * pr) < 1.2 + rad then ok = false; break end
                            end
                            if ok then
                                -- facing away from the jet is best (its way out ahead of it)
                                local L = math.sqrt(Af * Af + Ar * Ar)
                                local out = L > 0 and (Af * uf + Ar * ur) / L or 0
                                spots[#spots + 1] = { Af, Ar, hh, pen = 10 * (1 - out) / 2 + (gp - 5) }
                            end
                        end
                    end
                end
            end
        end
        if S.rigid then
            -- the fallback scene: in to 4 m beyond where it will stand, facing the jet; then
            -- turned round there (the cart and crew aren't out yet, so nothing else to miss). Hitched, it will stand beside the nose, but it comes
            -- straight in on that ('it can drive in straight on the nose, it doesnt have to be precise anymore' - 27 Dec)
            if not S.rigid.net and taxiGraph(a) then S.rigid = fallbackPose() or S.rigid end   -- (lines here now)
            local H = S.rigid.h or 0
            local sf, sr = S.rigid.tf + 4 * math.cos(H), S.rigid.tr + 4 * math.sin(H)
            if S.rigid.nose and not S.rigid.towApart then H, sf, sr = 0, S.rigid.tf + 4, 0 end
            if S.rigid.underRoof and not S.rigid.towApart then
                -- the cart at the nose inside the hangar: DCS's own driving won't go in under the
                -- roof (Bagram 2: 44 of 79 stopped by the safety net) - in to just outside its
                -- mouth, then put in place (21 Dec)
                for d = 4, 40 do
                    local f, r = S.rigid.tf + d * math.cos(H), S.rigid.tr + d * math.sin(H)
                    local cov = coveredAt(a, f, r)
                    -- (its outline can reach well out over the taxiway: the vehicle set down there tells. At Ovda 2 it
                    -- stopped 35 m short and jumped the rest - 24 Dec)
                    if not cov or cov == a.structure and Cart.onGround(a, f, r) then
                        env.info(string.format('GroundCrewCart: the cart is inside %s - in to its mouth at %.0f,%.0f, then put in place',
                            tostring(a.structure), sf, sr))
                        break
                    end
                end
            end
            -- (any heading there: it is turned round, or put in place, when it stops - so the one
            -- it can come in on with least turning; 21 Dec: DCS cuts tight hooks)
            spots, others = {}, {}
            Tf, Tr = sf, sr
            for j = 0, 7 do
                local hh = H + math.pi + math.rad(j * 45)
                spots[#spots + 1] = { sf, sr, hh, pen = (j == 0) and 0 or 1 }
            end
        end
        if #spots == 0 and not direct then return nil, 'no spot by the cart clear of the jet and the scene' end
        -- the ways in: each taxiway edge near the cart, arriving along it
        local entries = {}
        for _, e in ipairs(taxiEdgesNear(g, cf, cr, reach)) do
            local id, m = e[1], e[2]                 -- arriving at id from m
            if dist[m] and g.cost[m][id] then
                entries[#entries + 1] = { id = id, m = m, h = e[3] + math.pi, d = dist[m] + g.cost[m][id] }
            end
        end
        if #entries == 0 then return nil, string.format('no taxiway edge within %d m reachable from the start', reach) end
        -- off the taxiways a metre costs 2.5: it keeps to them as far as the stand's own way off
        -- (it cut across from the stand before - 22 Dec)
        local offCost = 2.5
        -- and a metre short of its place more: it stopped as soon as it was within 15 m, and jumped the rest (Ovda 2, Hatzerim 25: 24 Dec;
        -- 79 of 692 stands 12 m or more short, now 5: 26 Dec). With no way to within 15 m less: then as near as it gets
        local shortCost = within > 15 and 1.6 or num('shortCost')
        local most = direct and 100 or 300
        -- and stopping nearer another stand than the jet's own: it came up the line of the stand next to it and jumped across from
        -- there (Ramat David 12, 25 Dec)
        local nextStand, away2 = {}, num('nextStandCost')
        for _, sp in ipairs(a.spots or {}) do
            if sp ~= a.ownSpot and sp.f * sp.f + sp.r * sp.r > 8 * 8 and sp.f * sp.f + sp.r * sp.r < 80 * 80 then nextStand[#nextStand + 1] = sp end
        end
        local function elsewhere(f, r2)
            local d2 = f * f + r2 * r2
            for _, sp in ipairs(nextStand) do if (sp.f - f) ^ 2 + (sp.r - r2) ^ 2 < d2 then return away2 end end
            return 0
        end
        local combos, qn, qs, qe, qc = {}, 0, {}, {}, {}
        for _, sp in ipairs(spots) do
            for _, en in ipairs(entries) do
                local df, dr = g.f[en.id] - sp[1], g.r[en.id] - sp[2]
                if df * df + dr * dr <= leg * leg then
                    -- (a lower bound first: the straight line; only then the Dubins length)
                    qn = qn + 1
                    qs[qn], qe[qn], qc[qn] = sp, en, en.d + math.sqrt(df * df + dr * dr) * offCost + sp.pen
                end
            end
        end
        if qn > 0 then
            for _, i in ipairs(Cart.lowest(qc, qn, most)) do
                combos[#combos + 1] = { sp = qs[i], en = qe[i], cost = qc[i] }
            end
        end
        if direct then
            local qf, qr, qh, qp = {}, {}, {}, {}
            qn = 0
            -- the least each could cost, and the likely ones first: a big apron has thousands
            -- (Al Dhafra 61: 8720, for the best 100 ways)
            local lb, eb = {}, {}
            for _, en in ipairs(entries) do
                local away = math.sqrt((g.f[en.id] - Tf) ^ 2 + (g.r[en.id] - Tr) ^ 2)
                if away <= leg + within then
                    eb[#eb + 1] = en
                    lb[#eb] = en.d + away + math.max(0, away - within) * (offCost - 1)
                end
            end
            local order = Cart.lowest(lb, #eb, #eb)
            local function clearThere(i)
                local f, r2, hh = qf[i], qr[i], qh[i]
                return boxClear(f, r2, box) >= 4.5 and boxClear(f + 4 * math.cos(hh), r2 + 4 * math.sin(hh), box) >= 4.5
            end
            local best, upto = {}, 200
            for k, ei in ipairs(order) do
                if k > upto then
                    best = Cart.lowest(qc, qn, most, clearThere)
                    if #best >= most and qc[best[most]] < lb[ei] then break end
                    best, upto = {}, upto * 3
                end
                local en = eb[ei]
                local ef, er = g.f[en.id], g.r[en.id]
                do
                    for tk = -4, 4 do                       -- the turn: 0, 30, 60, 90, 120 deg either way
                        local sgn, hh = tk < 0 and -1 or 1, en.h + math.rad(30 * tk)
                        local af = ef + sgn * R * (math.sin(hh) - math.sin(en.h))
                        local ar = er - sgn * R * (math.cos(hh) - math.cos(en.h))
                        local ux, uy = math.cos(hh), math.sin(hh)
                        -- then straight on, by 3 m - only the steps that come within `within` of its
                        -- place (trying them all was a quarter of the planning - 23 Dec)
                        local s0, s1 = (tk == 0 and within <= 15 and 3 or 0), leg
                        local mid, side = (Tf - af) * ux + (Tr - ar) * uy, (Tr - ar) * ux - (Tf - af) * uy
                        local half = within * within - side * side
                        if half < 0 then s1 = -1
                        else
                            half = math.sqrt(half) + 0.01
                            s0 = s0 + math.max(0, math.ceil((mid - half - s0) / 3)) * 3
                            s1 = math.min(s1, mid + half)
                        end
                        for s = s0, s1, 3 do
                            local f, r2 = af + s * ux, ar + s * uy
                            local off = math.sqrt((f - Tf) ^ 2 + (r2 - Tr) ^ 2)
                            if off <= within then
                                local len = R * math.rad(30 * math.abs(tk)) + s
                                qn = qn + 1
                                qf[qn], qr[qn], qh[qn], qe[qn] = f, r2, hh, en
                                qp[qn] = off * shortCost + elsewhere(f, r2)
                                qc[qn] = en.d + len * offCost + qp[qn] + math.max(0, 30 * math.abs(tk) - 90) * 0.4
                            end
                        end
                    end
                end
            end
            if #best < most then best = Cart.lowest(qc, qn, most, clearThere) end
            for _, i in ipairs(best) do
                combos[#combos + 1] = { sp = { qf[i], qr[i], qh[i], pen = qp[i] }, en = qe[i], cost = qc[i] }
            end
            if onNose then
                combos = {}
                local nf = math.max(Tf, box.nose + 11.5)
                for _, en in ipairs(Cart.noseLine(g, dist, prev, nf, R, mids, hand)) do
                    if not hand or en.past < 0 then
                        combos[#combos + 1] = { sp = { en.wide and en.wide.from or nf, 0, math.pi, pen = 0 }, en = en, cost = en.d + en.len * offCost, R = en.wide and WIDE_R }
                    end
                end
            end
            if #combos == 0 then return nil, 'no way straight in' end
        end
        -- the real cost for the best few hundred by that bound
        local top = {}
        for i = 1, #combos do
            local cb = combos[i]
            local all = dubinsAll(g.f[cb.en.id], g.r[cb.en.id], cb.en.h, cb.sp[1], cb.sp[2], cb.sp[3], cb.R or R)
            if all[1] then
                -- turning more than 90 deg in all on the way in costs: DCS cuts tight hooks short
                -- and runs off the route (Afghanistan rerun, 21 Dec: the drives stopped by the
                -- safety net turned a median 149 deg in their last 45 m, the good ones 99)
                local w = all[1]
                local turn = math.deg(w.t + w.q + ((w.word == 'LRL' or w.word == 'RLR') and w.p or 0))
                cb.cost = cb.en.d + all[1].len * offCost + cb.sp.pen + math.max(0, turn - 90) * 0.4
                cb.len = all[1].len
                top[#top + 1] = cb
            end
        end
        combos = top
        table.sort(combos, function(p1, p2) return p1.cost < p2.cost end)
        -- (nor along a runway, or from one: Neuruppin 87's came in off it, 24 m ahead of the jet - 29 Dec)
        local wet = {}
        local function overRunway(id)
            if wet[id] == nil then
                local on = prev[id]
                wet[id] = false
                wet[id] = runwayCrossings(a, { { g.f[id], g.r[id] }, { g.f[on or id], g.r[on or id] } }, 2) > 0 or on ~= nil and overRunway(on)
            end
            return wet[id]
        end
        local tried, checked, spare = {}, 0, nil         -- spare: a way over a taxi light or grass, if there's none much longer that isn't
        for _, cb in ipairs(combos) do
            if checked >= 60 or spare and cb.cost > spare.cost then break end
            checked = checked + 1
            local sp, en = cb.sp, cb.en
            -- (not stopping under a roof: it's put in its place from there, and what spawns under
            -- a roof lands on top of it)
            local cov = direct and coveredAt(a, sp[1], sp[2])
            -- (whosever outline it's in: next door's reached right across in front of Tabuk 165, so it stopped 36 m out and jumped 19 m. A
            -- taxi line is open ground, but for the jet itself - 26 Dec)
            if cov and Cart.onGround(a, sp[1], sp[2]) then cov = nil end
            local path = not cov and dubinsClear(g.f[en.id], g.r[en.id], en.h, sp[1], sp[2], sp[3], cb.R or R, box, not direct and others or nil, nil, nil)
            -- (the shortest isn't clear, the next is right round in front of the jet, 88 m of it at Abu Musa 8: it stops short sooner)
            if path and direct and path.len > cb.len + 25 then path = nil end
            if path and Cart.aimsAtJet(dubinsPoints(path, 2, true), box) then
                path, checked = nil, checked - 1
            end
            -- (the cart and crew come out when it stops: nothing there to miss - with them in the way
            -- half of Nellis's bad ways in still went round by the old hook, 22 Dec)
            if path then
                local dp = dubinsPoints(path, 3)
                local check = {}
                for _, q in ipairs(dubinsPoints(path, 3, true)) do check[#check + 1] = { q[1], q[2] } end
                local why, lights = throughRoofed(a, check), 0
                if not why then why, lights = worldBlocked(a, check, { sp[1], sp[2] }, 12) end
                if not why and (overRunway(en.m) or runwayCrossings(a, check, 2) > 0) then why = 'over a runway' end
                local grass = why and 0 or Cart.offPaving(check)
                local more = (lights or 0) * Cart.LIGHT_COST + grass * num('offPavingCost')
                if not why and Cart.sidesTouch(a, dubinsPoints(path, 3, true), o.type, 2) then more = more + 40 end        -- (by another way, if there's one)
                if not why and spare and cb.cost + more >= spare.cost then
                elseif not why then
                    -- along the taxiways from the start to the edge, then the path in
                    local list, id = {}, en.m
                    while id do table.insert(list, 1, id); id = prev[id] end
                    local pts, last = {}, nil
                    for i, nid in ipairs(list) do
                        local qf, qr = g.f[nid], g.r[nid]
                        if i == 1 or i == #list or not last or (qf - last[1]) ^ 2 + (qr - last[2]) ^ 2 > 16 then
                            pts[#pts + 1] = { qf, qr }
                            last = pts[#pts]
                        end
                    end
                    for k = 1, #dp do pts[#pts + 1] = { dp[k][1], dp[k][2], slow = true } end
                    unzig(pts)
                    -- not starting just before a sharp corner: DCS missed it (Nellis 109, Tonopah TR 32)
                    for _ = 1, 3 do
                        local p1, p2, p3 = pts[1], pts[2], pts[3]
                        if #pts < 5 or p2.slow then break end
                        local ax, ay, bx, by = p2[1] - p1[1], p2[2] - p1[2], p3[1] - p2[1], p3[2] - p2[2]
                        local la, lb = math.sqrt(ax * ax + ay * ay), math.sqrt(bx * bx + by * by)
                        if la < 15 and la > 0 and lb > 0 and (ax * bx + ay * by) / (la * lb) < math.cos(math.rad(35)) then
                            table.remove(pts, 1)
                        else break end
                    end
                    Cart.pastTheBend(pts)
                    local plan = { pts = pts, A = { sp[1], sp[2] }, h = sp[3], len = path.len, word = path.word, direct = direct,
                                   along = dist[en.m] or 0, past = en.past, grass = grass }
                    if en.wide then
                        plan.A, plan.wide = { en.wide.at, 0 }, true
                        if sp[1] - en.wide.at > 1.5 then pts[#pts + 1] = { en.wide.at, 0 } end
                    end
                    if more == 0 then return plan end
                    spare = { plan = plan, cost = cb.cost + more }
                end
                if why and #tried < 6 then tried[#tried + 1] = string.format('%.0f,%.0f facing %.0f: %s', sp[1], sp[2], math.deg(sp[3]), why) end
            end
        end
        if spare then return spare.plan end
        return nil, 'none clear (' .. checked .. ' tried' .. (#tried > 0 and ('; ' .. table.concat(tried, '; ')) or '') .. ')'
    end
    -- the way in keeps 3.5 m (not PLAN_CLEAR) from the jet's box: DCS cuts the corners of
    -- the path in towards it - 0.4-1.1 m from the jet at Kandahar 241, 304, 17, 159, most
    -- of it the straights that weren't checked (21 Dec); at 4.5 m Kabul 150 had no way in
    local function planAt(beside, within, onNose, hand)
        local saved = Cart.PLAN_CLEAR
        Cart.PLAN_CLEAR = 3.5
        local ok, p, w = pcall(planInAt, beside, within, onNose, hand)
        Cart.PLAN_CLEAR = saved
        if not ok then error(p) end
        return p, w
    end
    -- A way that turns in past the middle of the building (or before it, but by a sharp turn): from the other end of it instead, if there's one
    local function betterEnd(p)
        if not p or #mids == 0 or setting('otherEnd') == false then return p end        -- (false: for the tests, the way it came before)
        local pts = p.pts
        for i = #pts - 1, 1, -1 do
            local q, e = pts[i], pts[i + 1]
            local df, dr = e[1] - q[1], e[2] - q[2]
            if math.abs(q[2]) > 6 and df * df + dr * dr >= 6 * 6 then           -- (the last it is along a taxiway)
                local h = math.atan2(dr, df)
                if math.abs(math.sin(h)) < 0.2 then return p end
                local past = pastMiddle(mids, q[1] - q[2] * df / dr, h)
                if past > 5 or past < -5 and math.pi - math.abs(h) >= math.rad(120) then
                    for hand = -1, 1, 2 do
                        local p2 = planAt(false, nil, true, hand)
                        if p2 and p2.past < -5 and p2.along + p2.len <= 240 and p2.grass <= p.grass + 2 then
                            env.info(string.format('GroundCrewCart: way in: turning in %.0f m past the middle of the building - from its other end now, %.0f m before it%s', past, -p2.past,
                                p2.wide and ', swinging out first' or ''))
                            return p2
                        end
                    end
                end
                return p
            end
        end
        return p
    end
    local function planInTry()
        ways = {}                                      -- (a stretch may have been closed since)
        -- straight in on the nose, if that turns no more than a corner (95 deg) in its last 45 m and isn't far round: with nothing else looked for, as
        -- that's what takes the time (9 ms at 11 stands, 22 with both, in DCS - 27 Dec)
        local p0 = planAt(false, nil, true)
        local t0 = p0 and turning(p0.pts, lastOf(p0.pts, 45))
        if p0 and t0 <= 95 and p0.along + p0.len <= 140 and p0.grass == 0 then return betterEnd(p0) end
        local p1, w1 = planAt()
        if p1 then Cart.unhook(o.type, p1) end
        -- otherwise unless it turns more than the other way (up to 120 deg if that ends across the nose), or is 40 m longer: at 7 km/h that's 20 s more;
        -- or goes over more grass than that
        if p0 and p1 then
            local t1 = turning(p1.pts, lastOf(p1.pts, 45))
            local across = math.cos(p1.h) > -math.cos(math.rad(45))
            if t0 > (across and 120 or t1 + 15) or p0.along + p0.len > p1.along + p1.len + 40 or p0.grass > p1.grass + 2 then p0 = nil end
        end
        if p0 or p1 then return betterEnd(p0 or p1) end
        -- a bigger last step rather than round the old hook: Nellis 39, under a wide shade, went
        -- a 97 m double loop for the last 20 m, and off it to a fire extinguisher (22 Dec)
        p1 = planAt(false, 25)
        if p1 then
            env.info('GroundCrewCart: way in: stops up to 25 m short of its place (' .. tostring(w1):sub(1, 200) .. ')')
            return p1
        end
        p1 = planAt(true)                     -- no way straight in: to its spot, as before
        if p1 then
            env.info('GroundCrewCart: way in: beside the cart (straight in: ' .. tostring(w1):sub(1, 300) .. ')')
            return p1
        end
        local H = S.rigid and S.rigid.h or 0
        local o = openWay(S.rigid and S.rigid.tf + 4 * math.cos(H) or P.f, S.rigid and S.rigid.tr + 4 * math.sin(H) or P.r)
        if o and not coveredAt(a, o.A[1], o.A[2]) then
            env.info('GroundCrewCart: no way in along the taxiways (' .. tostring(w1):sub(1, 90) .. ') - straight across the open')
            local ux, uy = math.cos(o.b), math.sin(o.b)
            if o.via then                                  -- along the apron, round into the lane, and up that
                local B, C, out, pts = o.via, o.from, Cart.laneLine(o), {}
                for k = #out, 1, -1 do pts[#pts + 1] = out[k] end
                return { pts = pts, A = { pts[#pts][1], pts[#pts][2] }, h = math.pi, len = B[1] - C[1], word = 'straight', along = o.L, direct = true }
            end
            return { pts = { { o.E[1], o.E[2] }, { o.A[1] + 28 * ux, o.A[2] + 28 * uy }, { o.A[1], o.A[2], slow = true } },
                     A = { o.A[1], o.A[2] }, h = o.b + math.pi, len = 28, word = 'straight', along = o.L - 28, direct = true }
        end
        return nil, w1
    end
    local function planInOnce()
        local p, w = planInTry()
        if not p and #(a.roofedStands or {}) > 0 then
            a.allowRoofed = true
            p, w = planInTry()
            a.allowRoofed = nil
        end
        return p, w
    end
    local plan, pwhy
    local rigid0 = S.rigid
    local notes = {}
    for attempt = 1, 6 do
        if attempt == 6 then break end
        plan, pwhy = planInOnce()
        if not plan and not truck and not S.rigid and setting('fallbackScene') ~= 'never' then
            -- nothing beside the cart: the fallback scene ahead of the nose instead
            local why0 = pwhy
            S.rigid = fallbackPose()
            if S.rigid then
                env.info('GroundCrewCart: no planned way in beside the cart (' .. tostring(why0) .. ') - the fallback scene')
                plan, pwhy = planInOnce()
            end
        end
        if not plan then
            if #notes > 0 then pwhy = tostring(pwhy) .. ' (after: ' .. table.concat(notes, '; ') .. ')' end
            break
        end
        local blk = taxiBlocked(a, g, netPart(plan.pts))
        if not blk then break end
        notes[#notes + 1] = blk
        env.info('GroundCrewCart: way in: ' .. blk .. ' - planning again')
        plan, pwhy = nil, 'the taxiways in are blocked (' .. table.concat(notes, '; ') .. ')'
    end
    env.info(string.format('GroundCrewCart: planning the way in took %.0f ms', (os.clock() - tp0) * 1000))
    -- (it's planned again once they've gone by)
    if Cart.givesWay(plan and plan.pts or { { 0, 0 } }, plan and num('giveWay') or 60) then S.rigid = rigid0; return 'waits' end
    -- A queue on its way in that doesn't move, or an aircraft where it would start: no drive, it's in its place as soon as that's clear. (Sent off after its 60 s it was put down on
    -- the F-5 that stood there: HIT; the flight, Nellis F20, 31 Dec, 16:48:49)
    local who = S.passing and S.passing.late
    if plan and not who then
        local x, z = jetToWorld(plan.pts[1][1], plan.pts[1][2])
        for _, T in ipairs(Cart.find(a, 'units', x, z, 1, 25)) do if T.plane and not T.up and not T.ours and Cart.inBox(T, x, z, 5) then who = T.t; break end end
    end
    if plan and who then
        env.info('GroundCrewCart: ' .. who .. ' in the way of the truck - it is put in its place instead')
        S.rigid = rigid0
        return nil
    end
    if plan then
        local start = plan.pts[1]
        local wpts = {}
        for i = 2, #plan.pts - 1 do
            local q = plan.pts[i]
            local x, y = jetToWorld(q[1], q[2])
            -- (the wide turn at 20 km/h, from 75 m out, as it was tried)
            if plan.wide then wpts[#wpts + 1] = { x = x, y = y, fast = (q[1] - plan.A[1]) ^ 2 + (q[2] - plan.A[2]) ^ 2 < 75 * 75 or nil }
            else wpts[#wpts + 1] = { x = x, y = y, slow = q.slow or (q[1] - plan.A[1]) ^ 2 + (q[2] - plan.A[2]) ^ 2 < 30 * 30 or nil } end
        end
        local fx, fy = jetToWorld(plan.A[1], plan.A[2])
        if not plan.wide then wpts[#wpts + 1] = { x = fx, y = fy, slow = true } end
        local sx, sy = jetToWorld(start[1], start[2])
        local first = wpts[1]
        local shdg = math.atan2(first.y - sy, first.x - sx)
        local hdeg = math.deg(plan.h) % 360
        local A = plan.A
        -- the fallback scene: stopped facing the jet, it is turned round where it stands; otherwise, stopped beside the cart, it is
        -- hitched to it as the cart and crew appear (20 Dec: Abu Suwayr 06 'still unhitched') - and leaves from there
        local function onArrive(why)
            if S.trackFinish then S.trackFinish('stopped'); S.trackFinish = nil end   -- (it stopped; then swapped)
            S.towPose = nil
            removeDriving()
            local how = truck and ', put in its place' or S.rigid and ', turned round' or ', hitched'
            timer.scheduleFunction(Cart.onceClear(function() arrived(why .. how) end), nil, timer.getTime() + 0.5)
        end
        if drive('in', o.type, sx, sy, shdg, wpts, onArrive, { x = fx, y = fy, hdg = a.hdg + plan.h },
                 plan.wide and { over = 0, stray = 5 } or { over = (S.rigid or plan.direct) and 2 or (type(t) == 'table' and t.stopShort) }) then
            local legs = {}
            for _, q in ipairs(plan.pts) do legs[#legs + 1] = string.format('%.0f,%.0f%s', q[1], q[2], q.slow and 's' or '') end
            S.runNotes = S.runNotes or {}; S.runNotes[S.rigid and 'fallback scene' or 'planned in'] = true
            env.info(string.format('GroundCrewCart: %s drives in, planned: %.0f m along the taxiways, then %s %.0f m to %.0f,%.0f facing %.0f: %s',
                o.type, plan.along, plan.word, plan.len, A[1], A[2], hdeg, table.concat(legs, ' > ')))
            return true
        end
    else
        S.runNotes = S.runNotes or {}; S.runNotes['no planned way in'] = true
        env.info('GroundCrewCart: no planned way in (' .. tostring(pwhy) .. ') - it\'s put in its place')
    end
    return false
end

local function driveIn()
    if towObject() then return towDriveIn() end
    local cart, f, r = cartPose()
    return cart and canDrive(true) and towDriveIn({ type = setting('driveType') or cart.type, f = f, r = r }) or false
end

-- From the stowed truck with its crew (the parked state) to connected: arm out, crew in place
local function connectNow(why)
    if not S.awaitConnect then return end
    S.awaitConnect, S.supplyHeld, S.supplyReplied = false, nil, nil
    if not S.connected or S.cartAway then return end
    local keep = fallbacksOf('connected')
    swap(function() removeState('parked', keep) end, function()
        placeState('connected')
        placeState('always')
    end)
    env.info('GroundCrewCart: connected (' .. why .. ')')
end

-- The truck has stopped in its place: the crew get down at once, beside the truck with its arm
-- stowed (the parked state). After arrivePause s a held ground power request goes on, and it
-- connects when the crew say ground power / air is on (or 20 s on, if they don't); with nothing held
-- it connects after the pause (16 Dec).
arrived = function(why)
    if S.trackFinish then S.trackFinish('stopped'); S.trackFinish = nil end
    if not S.connected then return end
    S.cartAway = false
    local pause = num('arrivePause')
    if pause <= 0 and not S.supplyHeld then
        placeState('connected')
        placeState('always')
        env.info('GroundCrewCart: the truck is in place (' .. why .. ') - connected')
        return
    end
    S.arriving, S.awaitConnect = true, true
    placeState('parked')
    Cart.faceAhead()
    placeState('always')
    env.info(string.format('GroundCrewCart: the truck is in place (%s) - crew out; %s', why,
        S.supplyHeld and string.format('the request goes on in %.0f s', pause) or string.format('connecting in %.0f s', pause)))
    -- the request goes on only once the cart stands there too (and the pause is over): at Evreux
    -- the cart was left out (jet moving) and the request went on regardless - 17 Dec
    local waited = 0
    local function cartThere()
        if not towObject() then return true end          -- no tow vehicle: the truck is the cart
        if S.aside and S.aside[PARKED_NAME] then return true end          -- (out of a taxiing aircraft's way for the moment)
        local ok, c = pcall(StaticObject.getByName, PARKED_NAME)
        return ok and c ~= nil
    end
    local function afterPause()
        if not cartThere() and waited < 10 then
            waited = waited + 1
            if waited == 1 then env.info('GroundCrewCart: waiting for the cart before the request goes on') end
            later('arrive', 1, afterPause)
            return
        end
        S.arriving = false
        if not S.supplyHeld or S.supplyReplied then connectNow(S.supplyReplied and 'the crew have already said it is on' or 'after the pause'); return end
        -- the held request goes on now (the hold's watcher sees the pause is over)
        env.info('GroundCrewCart: waiting for the ground crew to say it is on')
        later('connect', 20, function() connectNow('no word from the ground crew in 20 s') end)
    end
    later('arrive', math.max(pause, 0.01), afterPause)
end

-- for the other parts
Cart.driveIn, Cart.connectNow = driveIn, connectNow
end

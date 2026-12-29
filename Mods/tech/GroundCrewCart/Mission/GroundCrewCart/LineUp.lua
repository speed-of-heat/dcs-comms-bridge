-- LineUp.lua - a part of GroundCrewCart.lua
-- The scene on the stand's line, the vehicle ahead of the jet and facing away from it ('the fallback scene' in the log):
-- for a jet in a shelter, or without room beside it.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.LineUp = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local CONNECTED_NAME, PARKED_NAME, env, num = Cart.take('CONNECTED_NAME PARKED_NAME env num')
local setting = Cart.take('setting')   -- from Basics
local corridors, coveredAt, towAglAt, worldBlocked = Cart.take('corridors coveredAt towAglAt worldBlocked')   -- from Surroundings
local geometry, intrusion, objects, towObject, transform = Cart.take('geometry intrusion objects towObject transform')   -- from Placing
local taxiAsk, taxiFrom, taxiGraph = Cart.take('taxiAsk taxiFrom taxiGraph')   -- from Taxiways
local boxClear, planOffOnce = Cart.take('boxClear planOffOnce')   -- from Routes
local fallbackPoseInner

-- Its own figures (a value in the settings goes before them)
Cart.figures({
    -- when the vehicle goes on the stand's line, ahead of the nose: 'structures' - from the start for a jet in a shelter or walled stand (DCS drives round
    -- their walls, which we can't see), 'always' or 'never'; and whenever there's no way in to beside the cart (20 Dec)
    fallbackScene = 'structures',
    fallbackClock = 15,       -- the cart then: degrees off the jet's centreline (11:30 or 12:30, on the side the way out goes; at random if straight on)
})

-- The fallback scene (20 Dec): the vehicle drives in along the taxiways to straight ahead
-- of the nose, a safe distance out, facing the jet; it is turned round (DCS can't do a three-point
-- turn) so it points away, the cart appears hitched behind it with the crew, is connected (the
-- jet's own crew at the jet), disconnected, and it drives straight off. The whole cart group is
-- moved rigidly (S.rigid, in transform) so the tow vehicle stands on the centreline facing out, as
-- near the nose as leaves everything 2 m clear of the jet, not under cover. nil if there's no room.
-- The stand's lead-out (20 Dec: aligned along the taxiway for departure - Hatzerim 05's
-- lead-in hooks left onto the apron line): from the first open taxi node ahead of the nose,
-- the line that turns least at each node, about 60 m. The places along it where the next 10 m
-- run straight: { f, r, heading, s = metres along }, nearest the nose first; nil if none.
local leadOut = function(g, box)
    local nose = box.nose or 7
    local start, sf
    for id = 1, #g.f do
        local f, r = g.f[id], g.r[id]
        if not g.closed[id] and next(g.cost[id]) and f > nose and f < nose + 25 and math.abs(r) < 4
            and (not sf or f + 2 * math.abs(r) < sf) then start, sf = id, f + 2 * math.abs(r) end
    end
    if not start then return nil end
    local function turn(x, y) local d = (x - y + math.pi) % (2 * math.pi) - math.pi; return math.abs(d) end
    local pts, seen, cur, hd, len = { { g.f[start], g.r[start] } }, { [start] = true }, start, 0, 0
    local curLine                                   -- the line it arrived along
    while len < 60 do
        -- the nodes at this point (within 0.3 m: line ends, junction joins) are one junction
        local cl, stack = { [cur] = true }, { cur }
        while #stack > 0 do
            local u = table.remove(stack)
            for m, c in pairs(g.cost[u]) do
                if c and not cl[m] and not g.closed[m] and (g.f[m] - g.f[u]) ^ 2 + (g.r[m] - g.r[u]) ^ 2 <= 0.09 then
                    cl[m] = true; stack[#stack + 1] = m
                end
            end
        end
        for u in pairs(cl) do seen[u] = true end
        -- on along the line it is on, to its end; only there onto another, the least turn (a line
        -- ending 2 m off the stand line's bend was a smaller turn than its own hook - Hatzerim 07)
        local best, bt, bh, bl, bOwn, bFrom
        for u in pairs(cl) do
            for m, c in pairs(g.cost[u]) do
                if c and not seen[m] and not g.closed[m] and not cl[m] then
                    local df, dr = g.f[m] - g.f[u], g.r[m] - g.r[u]
                    local L = math.sqrt(df * df + dr * dr)
                    local h = math.atan2(dr, df)
                    local t = turn(h, hd)
                    local own = curLine ~= nil and g.line and g.line[u] == curLine and g.line[m] == curLine and math.abs(m - u) == 1
                    if not best or (own and not bOwn) or (own == bOwn and t < bt) then
                        best, bt, bh, bl, bOwn, bFrom = m, t, h, L, own, u
                    end
                end
            end
        end
        if not best or bt > math.rad(100) then break end
        seen[best] = true
        pts[#pts + 1] = { g.f[best], g.r[best] }; hd = bh; len = len + bl
        curLine = (g.line and g.line[best] == g.line[bFrom] and math.abs(best - bFrom) == 1) and g.line[best] or nil
        cur = best
    end
    if #pts < 2 then return nil end
    -- a stand line not joined to the rest (Hatzerim 07: 20 m, hooking the wrong way) says nothing
    -- about the way out
    local reach = 0
    for _, d in pairs(taxiFrom(g, start, 45)) do if d > reach then reach = d end end
    if reach < 40 then
        env.info(string.format('GroundCrewCart: the stand\'s taxi line here goes only %.0f m - not joined; not used', reach))
        return nil
    end
    -- segments with their headings and where they start along the line
    local segs, s0 = {}, 0
    for k = 2, #pts do
        local df, dr = pts[k][1] - pts[k - 1][1], pts[k][2] - pts[k - 1][2]
        local L = math.sqrt(df * df + dr * dr)
        segs[#segs + 1] = { pts[k - 1], math.atan2(dr, df), s0, L }
        s0 = s0 + L
    end
    local out = {}
    for s = 0, s0 - 10, 0.5 do
        local k = 1
        while segs[k + 1] and segs[k + 1][3] <= s do k = k + 1 end
        local sg = segs[k]
        local straight = true
        for j = k, #segs do
            if segs[j][3] > s + 10 then break end
            if turn(segs[j][2], sg[2]) > math.rad(10) then straight = false; break end
        end
        if straight then
            local u = s - sg[3]
            out[#out + 1] = { sg[1][1] + u * math.cos(sg[2]), sg[1][2] + u * math.sin(sg[2]), sg[2], s = s }
        end
    end
    return out[1] and out or nil, pts
end

-- the fallback scene waits for the hook's taxi lines (up to 8 s) before it's placed
local fallbackNetWait = function(a)
    if not a then return false end
    if not taxiAsk(a) or Cart.netSoon(a) then return false end
    a.fbWait = (a.fbWait or 0) + 1
    if a.fbWait > 8 then return false end
    if a.fbWait == 1 then env.info('GroundCrewCart: the scene waits for the taxi lines') end
    return true
end

-- The first of `pts` ({ f, r, h }) where the tow vehicle stands on the ground, clear of the jet
-- and of everything but the jet's own structure; at most `max` spawns. nil if none.
local function towOutside(a, vtype, box, pts, max)
    local n = 0
    for _, q in ipairs(pts) do
        local f, r = q[1], q[2]
        if boxClear(f, r, box) >= 5 then
            local cov, own, T = coveredAt(a, f, r)
            if cov and not own and Cart.openThere(a, q, T) then cov = nil end
            if not (cov and not own)
               and not worldBlocked(a, { { f, r }, { f, r } }, { 0, 0 }, 80) then
                local agl = towAglAt(a, vtype, f, r, q[3])
                n = n + 1
                if agl and agl < 0.5 then return q end
                if n >= (max or 20) then return nil end
            end
        end
    end
    return nil
end

local fallbackPose = function()
    S.probeN, S.probeMs = 0, 0
    local a = S.anchor
    local rig = fallbackPoseInner()
    if rig and rig.net and not a.turnOff then
        if not a.fbDone then rig = Cart.bestFacing(a, rig)
        elseif a.fbAim and (rig.apart or rig.towApart) then rig.h = a.fbAim end
    end
    if S.probeN > 0 then
        env.info(string.format('GroundCrewCart: vehicle probes: %d spawned, %.0f ms', S.probeN, S.probeMs))
    end
    return rig
end
-- The side the cart isn't to stand, under a roof: where that's over 1 m lower than on the other side, the jet isn't in the middle of its bay and the
-- wall is near. Hatzerim 131: 6.3 m up on the right, about 9 on the left, some 3 m off the middle, and the cart's back corner in the wall ('clipped
-- through the wall' - 27 Dec). -1 left, 1 right, or nil. Two looks, just ahead of the nose, kept while the jet stands there
Cart.tightSide = function(a)
    local L = Cart.lookOf(a)
    if L.tight == nil and a.structure then
        L.tight = false
        local f, typ = ((S.box or {}).nose or 7) + 2, (towObject() or {}).type or setting('driveType') or setting('parkedType')
        local l, r = towAglAt(a, typ, f, -5.2, 0), towAglAt(a, typ, f, 5.2, 0)
        if l and r and l > 2.5 and r > 2.5 and math.abs(l - r) > 1 then
            L.tight = l < r and -1 or 1
            env.info(string.format('GroundCrewCart: its roof is %.1f m up left of the nose and %.1f m right of it: the wall is near on the %s, the cart goes on the other side',
                l, r, l < r and 'left' or 'right'))
        end
    end
    return L.tight or nil
end
-- From a pose { tf, tr, h }: how much a way out turns before it's on the taxiway, how long that is, how far it goes over past the line it
-- joins, and which way it goes from there
Cart.howOut = function(typ, q)
    local ok, p, why = pcall(planOffOnce, typ, q.tf, q.tr, q.h)
    if not (ok and p and p.pts) then return { why = tostring(why) } end
    local w = { turn = 0, len = p.len or 0, over = 0 }
    local hd, f, r, at, past = q.h, q.tf, q.tr, #p.pts, nil
    for i, e in ipairs(p.pts) do                           -- (it may cross the place on its way round to it - Bodo 18)
        if e.slow and p.join and (e[1] - p.join[1]) ^ 2 + (e[2] - p.join[2]) ^ 2 < 0.25 then at = i end
    end
    for i, e in ipairs(p.pts) do
        local df, dr = e[1] - f, e[2] - r
        if df * df + dr * dr > 1 then
            local h = math.atan2(dr, df)
            w.all = (w.all or 0) + math.deg(math.abs((h - hd + math.pi) % (2 * math.pi) - math.pi))
            if not past then w.turn = w.all end
            hd, f, r = h, e[1], e[2]
            if past then past = past + math.sqrt(df * df + dr * dr) end
        end
        if i == at then past = 0 end
        if past and past > 60 then break end                 -- (all: with the first 60 m along it)
    end
    local J, run, k = p.pts[at], 0, at
    while p.pts[k + 1] and run < 25 do
        run = run + math.sqrt((p.pts[k + 1][1] - p.pts[k][1]) ^ 2 + (p.pts[k + 1][2] - p.pts[k][2]) ^ 2); k = k + 1
    end
    if k > at and run > 1 then
        local n = p.pts[at + 1]
        local cf, cr = n[1] - J[1], n[2] - J[2]
        local L = math.max(0.01, math.sqrt(cf * cf + cr * cr))
        local function off(f1, r1) return ((f1 - J[1]) * -cr + (r1 - J[2]) * cf) / L end
        local o0 = off(q.tf, q.tr)
        for i = 1, at do
            local o = off(p.pts[i][1], p.pts[i][2])
            w.over = math.max(w.over, math.abs(o0) < 1.5 and math.abs(o) or o0 > 0 and -o or o0 < 0 and o or 0)
        end
        w.to = math.atan2(p.pts[k][2] - q.tr, p.pts[k][1] - q.tf)
    end
    for _, e in ipairs(p.pts) do                           -- (the first place on it 14 m or more from there: which way it's off to)
        if (e[1] - q.tf) ^ 2 + (e[2] - q.tr) ^ 2 >= 14 * 14 then w.off = { e[1], e[2] }; break end
    end
    -- (straight across the open is for where there's no way along the taxiways, never the better of the two for being short: the scene
    -- at Tabuk 177 turned round for one, and its truck drove off the end of the row of hangars and stuck there - 25 Dec)
    w.bad = p.badEnd or p.open
    w.grass = p.grass or 0                                  -- (facing the other way it may keep off it: Laage 96 - 28 Dec)
    w.score = w.turn + w.len + 10 * w.over + (w.bad and 100 or 0) + 5 * w.grass
    return w
end
Cart.outFine = function(w) return w.score and w.turn < 110 and w.over < 3 and not w.bad and w.grass < 2 end
-- The vehicle faces along the stand's line, a few metres on, and that may not be the way it goes: at a T right ahead
-- of the hangar the line went left and the way out right, so it swung round 11 m past the taxiway, over the grass
-- (Hatzerim 4); or it stood nearly straight ahead and had to go right (Hatzerim 25: 'if it was angled towards its point
-- of departure it would have likely made it' - 24 Dec); or there was no way out from there at all, with a hangar
-- 6 m in front of it (Grosse Wiese 11). So where its way out turns a lot or runs over past the taxiway, it's turned
-- towards where that goes, on either side of the nose, and the best one kept
Cart.bestFacing = function(a, rig)
    a.fbDone = true
    local typ = (towObject() or {}).type
    local function way(q) return Cart.howOut(typ, q) end
    local kind = (rig.apart or rig.towApart) and 'apart' or 'line'
    if rig.nose and kind ~= 'apart' then return rig end            -- (it sets off from the nose itself, whichever way: facingOut)
    local w = way(rig)
    if Cart.outFine(w) then return rig end
    local side, best, bw, n = a.fbSide, nil, nil, 0
    local function try(q, sd, aim, turned)
        if not q then return end
        n = n + 1
        local v = way(q)
        if v.score and (not w.score or v.score < w.score - 30) and (not bw or v.score < bw.score - 5) then
            best, bw = q, v
            bw.side, bw.aim, bw.turned = sd, aim, turned
        end
    end
    local function lay(sd, aim, turned)
        a.fbSide, a.fbAim, a.fbTurned = sd, aim, turned
        S.fbQuiet = true
        local q = fallbackPoseInner()
        S.fbQuiet = nil
        a.fbSide, a.fbAim, a.fbTurned = side, nil, nil
        return q
    end
    if kind == 'apart' then
        for _, d in ipairs({ 0, 45, -45, 90, -90, 180 }) do
            local q = {}
            for k, v in pairs(rig) do q[k] = v end
            q.h = ((w.to or rig.h) + math.rad(d) + math.pi) % (2 * math.pi) - math.pi
            try(q, side, q.h)
            if bw and bw.score < 60 then break end
        end
    else
        local q = lay(side, nil, true)
        if q and not q.nose and not q.apart then try(q, side, nil, true) end
    end
    -- (out of a shelter or hangar, a long slant across the apron passes close by the walls beside it: along the stand's own line and
    -- round at its end then, as long as that doesn't go over past the taxiway. Tabuk 90 stood turned 53 deg towards the wall, for a
    -- line that turned 112 - 24 Dec. DCS was over 8 m off at 1-2% of 225 ways out that turn 120-160 deg, 5% of those that turn 20-60)
    if best and a.structure and w.score and not w.bad and w.turn < 150 and w.over < 1.5 and bw.len > 28 then best, bw = nil, nil end
    env.info(string.format('GroundCrewCart: %s; %s (%d tried)',
        w.score and string.format('its way out turns %.0f deg, %.0f m to the taxiway and %.0f m over past it%s', w.turn, w.len, w.over, w.bad and ', to a bad end' or '') or 'no planned way out from there',
        best and string.format('turned to face %.0f at %.0f,%.0f: %.0f deg, %.0f m, %.0f m past it%s', math.deg(best.h) % 360, best.tf, best.tr, bw.turn, bw.len, bw.over, bw.bad and ', to a bad end' or '')
            or 'no better way to stand', n))
    if not best then return rig end
    a.fbSide, a.fbAim, a.fbTurned = bw.side or side, bw.aim, bw.turned
    return best
end
-- A truck that is the cart itself (the APA) stands as its arm needs it, whichever way it has to leave: across the front of a shelter it always
-- faced right, and at Hatzerim 108, where the way out is left, it had to go right round, 83 m, and stuck by the building there. It's another
-- model that drives off, so that one is put there facing its way out ('as we swap the model to driveable switch direction', 'just
-- teleport it aligned for departure' - 26 Dec), turned no more than it takes. From where it stands, facing h (radians): the way to face
-- Up to 8 ways are planned for it, 200 to 370 ms in one go as it set off (Tabuk 165, Ramat David 20; Chain ways 05, 26 Dec): so it's worked out
-- ahead, one way at a time (faceAhead), as soon as the truck stands there. What's left when it sets off is done then
-- And a vehicle that tows a cart: hitched it stands beside the nose, 3 m off the stand's line and facing across it, and from there DCS often turned on
-- round the way it faced (Hatzerim 157, into a generator). It sets off from the nose itself, on its 'departure angle, that may be straight ahead or
-- not depending on the vehicle or stand/taxi line' (27 Dec)
local TURNS = { 0, 45, -45, 90, -90, 135, -135, 180 }
local function outStart(f, r, h)                                  -- straight ahead first until it's clear of the jet
    local box, s = S.box or { nose = 7, tail = 7, half = S.anchor.half or 5 }, 2
    while s < 12 and Cart.boxClear(f + s * math.cos(h), r + s * math.sin(h), box) < Cart.PLAN_CLEAR do s = s + 1 end
    return f + s * math.cos(h), r + s * math.sin(h)
end
local function facingFrom(typ, f, r, h)                            -- what's worked out so far for a truck there: a new start if it stood elsewhere
    local F = S.facing
    if not (F and F.typ == typ and math.abs(F.f - f) < 0.1 and math.abs(F.r - r) < 0.1 and math.abs(F.h - h) < 0.01) then
        F = { typ = typ, f = f, r = r, h = h, n = 1 }
        S.facing = F
    end
    return F
end
local function gapThere(F, h) return Cart.bodyGap(F.f, F.r, h, { front = 3.4, rear = 4.0, half = 1.2 }, S.box or { nose = 7, tail = 7, half = 5 }) end
local function facingStep(F, looks)                                -- one way more; F.face once it's known
    local a = S.anchor
    a.looks = { left = looks }
    if F.pick then                                                 -- its departure angle: straight at its way, 14 m on, if it's as good from there
        local h, v = F.pick, F.pickW
        F.face = h
        local h1 = v.off and math.atan2(v.off[2] - F.r, v.off[1] - F.f)
        local d = h1 and math.abs(math.deg((h1 - h + math.pi) % (2 * math.pi) - math.pi)) or 0
        if d > 4 and d < 60 and gapThere(F, h1) >= 2 then
            local f1, r1 = outStart(F.f, F.r, h1)
            local v1 = Cart.howOut(F.typ, { tf = f1, tr = r1, h = h1 })
            if v1.score and not v1.bad and v1.score < v.score + 15 then F.face = h1 end
        end
        return
    end
    local function fine(v) return Cart.outFine(v) and v.turn < 60 and v.all < 150 end
    local d = TURNS[F.n]
    if d then
        local h1 = F.h + math.rad(d)
        -- (never off backwards, unless there's no other way at all: 'pointing the wrong way', 'facing the wrong way' - 28 Dec. Abu al-Duhur 23
        -- back along the jet; King Feisal 14 round the corner of its shelter, into the bombs beside it, and its own line goes out ahead)
        local back = math.abs(d) > 90 and (F.w.score or F.best)
        if d == 0 or not back and gapThere(F, h1) >= 2 then
            local f1, r1 = outStart(F.f, F.r, h1)                  -- (where its way starts, facing that way)
            local v = Cart.howOut(F.typ, { tf = f1, tr = r1, h = h1 })
            -- (used up its looks on the ground: the same way again next time, from what it knows by then)
            F.again = (F.again or 0) + 1
            if a.looks.out and looks < 240 and F.again < 8 then return end
            F.again = 0
            if d == 0 then
                F.w = v
                if fine(v) then F.pick, F.pickW = F.h, v end
            elseif v.score then
                v.cost = v.score + math.max(0, (v.all or 0) - v.turn) / 2 + math.abs(d) / 3
                if not F.bw or v.cost < F.bw.cost then F.best, F.bw, F.bd = h1, v, d end
            end
        end
        F.n = F.n + 1
        return
    end
    local w, bw, best = F.w, F.bw, F.best
    if best and w.score and (bw.bad or w.score + math.max(0, (w.all or 0) - w.turn) / 2 < bw.cost + 30) then best = nil end   -- (not for next to nothing)
    env.info(string.format('GroundCrewCart: %s; %s',
        w.score and string.format('its way out turns %.0f deg, %.0f m to the taxiway and %.0f m over past it%s', w.turn, w.len, w.over, w.bad and ', to a bad end' or '') or 'no planned way out facing that way',
        best and string.format('turned %.0f deg as it sets off: %.0f deg, %.0f m, %.0f m past it%s', F.bd, bw.turn, bw.len, bw.over, bw.bad and ', to a bad end' or '') or 'no better way to face'))
    if best or w.score then F.pick, F.pickW = best or F.h, best and bw or w else F.face = F.h end
end
-- the way to face, and where its way out starts (f, r)
Cart.facingOut = function(typ, f, r, h)
    local F = facingFrom(typ, f, r, h)
    while not F.face do facingStep(F, 240) end
    return F.face, outStart(f, r, F.face)
end
Cart.faceAhead = function()
    local sc = S
    if sc.faceTimer then return end
    sc.faceTimer = true
    timer.scheduleFunction(function()
        local a = sc.anchor
        if sc ~= S or not a or a.taxiing or sc.cartAway or sc.driving then sc.faceTimer = nil; return nil end
        if a.taxiG == nil then return timer.getTime() + 0.5 end       -- (the network comes first)
        local ok, more = pcall(function()
            local typ, f, r, h = Cart.truckOut()
            if not typ then return false end
            local F = facingFrom(typ, f, r, h)
            if not F.face then facingStep(F, 40) end
            return not F.face
        end)
        if ok and more then return timer.getTime() + 0.2 end
        if not ok then env.info('GroundCrewCart: which way to face could not be worked out ahead: ' .. tostring(more)) end
        sc.faceTimer = nil
        return nil
    end, nil, timer.getTime() + 0.5)
end
fallbackPoseInner = function()
    local a = S.anchor
    local env = S.fbQuiet and { info = function() end } or env
    if not a or not S.layout then return nil end
    local box = S.box or { nose = 7, tail = 7, half = a.half or 5 }
    local saved, savedRigid = S.towPose, S.rigid
    S.towPose, S.rigid = nil, nil
    local o, tf, tr, th = towObject()
    S.towPose = saved
    if not o then S.rigid = savedRigid; return nil end
    local objs = objects()
    -- the places tried: along the stand's lead-out taxiway, facing along it, then (no network, or
    -- no room along it) straight ahead on the centreline
    local tries = {}
    local g = taxiGraph(a)
    local lead, line
    if a.turnOff then line = a.turnOff
    elseif g then lead, line = leadOut(g, box) end
    if g and not line and not a.fbAim then
        -- no stand line of its own joined to the rest: the way out the planner would take from
        -- just ahead of the nose, facing out, says which way the cart and vehicle should face
        local nf = (box.nose or 7) + 8
        local ok, p = pcall(planOffOnce, o.type, nf, 0, 0)
        if ok and p and p.pts and #p.pts >= 2 then
            line = { { nf, 0 } }
            for _, q in ipairs(p.pts) do line[#line + 1] = { q[1], q[2] } end
            env.info(string.format('GroundCrewCart: the fallback scene faces the planned way out (joins the taxiway at %.0f,%.0f)', p.join[1], p.join[2]))
        end
    end
    if lead then
        for _, p in ipairs(lead) do tries[#tries + 1] = p end
    end
    for T = math.floor((box.nose or 7) + 6), math.floor((box.nose or 7) + 45) do
        tries[#tries + 1] = { T, 0, 0 }
    end
    -- first: the cart at the nose, its vehicle hitched pointing along the way out (20 Dec:
    -- 'deploy the cart on the nose ... the vehicle pointing along the arc of departure from its hitch')
    if line then
        local t = {}
        for k = 1, math.min(#line, 8) do t[#t + 1] = string.format('%.0f,%.0f', line[k][1], line[k][2]) end
        env.info('GroundCrewCart: the fallback scene lines up on: ' .. table.concat(t, ' > '))
    end
    local co
    for _, ob in ipairs(objs) do if ob.name == CONNECTED_NAME then co = ob end end
    local function sq(x) return x * x end
    if co and S.mode == 'full' then
        local gg = geometry(co.setup)
        local pf, pr = gg.pf, gg.pr
        local cf, cr = transform(co, S.layout.side, S.layout.angle)
        -- at 11 or 1 o'clock (fallbackClock deg off the centreline), on the side the way out goes;
        -- straight ahead the hose ran through the nose (20 Dec). Either side at random if the
        -- way out goes straight on; kept for this jet, also when the truck is called back
        local clock = num('fallbackClock')
        local side = a.fbSide
        if not side then
            if line and #line >= 2 then
                local run = 0
                for k = 2, #line do
                    run = run + math.sqrt(sq(line[k][1] - line[k - 1][1]) + sq(line[k][2] - line[k - 1][2]))
                    if run >= 12 or k == #line then
                        local dr = line[k][2] - line[1][2]
                        if math.abs(dr) >= 3 then side = dr < 0 and -1 or 1 end
                        break
                    end
                end
            end
            if not side then
                side = -1
            end
            if side == Cart.tightSide(a) then side = -side end
            a.fbSide = side
        end
        local function clockAt(sd)          -- (15 deg left: '11:30')
            local hrs = (12 + sd * clock / 30 - 1) % 12 + 1
            local hh = math.floor(hrs)
            return string.format('%d:%02d', hh, math.floor((hrs - hh) * 60 + 0.5))
        end
        local spotsTried = { { side, clock }, { -side, clock } }
        -- (the other side first where the hose would go through a wheel on this one and not on that: the Sabre's left main at 11:30)
        local function onWheel(sd)
            local b = math.rad(sd * clock)
            local near = num('hoseFwd') < -10 and Cart.hoseToWheel(pf, pr, math.cos(b) * 16, math.sin(b) * 16)
            return near and near < 0.4 or false
        end
        if onWheel(side) and not onWheel(-side) then spotsTried[1], spotsTried[2] = spotsTried[2], spotsTried[1]
        elseif not onWheel(-side) and Cart.tightSide(a) ~= -side then
            -- (nor beside the paving with some on the other side: on the grass by the lane of Megiddo 05, in the bomb trolleys parked there - 'if we had
            -- a choice I would place it in the box', 29 Dec)
            local nf = box.nose or 7
            local function off(sd) return Cart.offPaving({ { nf + 3, sd * 5 }, { nf + 10, sd * 5 } }) end
            if off(side) - off(-side) >= 3 then
                spotsTried[1], spotsTried[2] = spotsTried[2], spotsTried[1]
                env.info(string.format('GroundCrewCart: %s of the nose it would stand beside the paving: the other side first', side < 0 and 'left' or 'right'))
            end
        end
        if a.turnOff then
            -- round to the line: the turn that puts the vehicle nearest it, pointing along it
            spotsTried = {}
            for c = 15, 75, 5 do
                local b = side * c - math.deg(math.atan2(cr - pr, cf - pf))
                local cb, sb = math.cos(math.rad(b)), math.sin(math.rad(b))
                local f, r = pf + (tf - pf) * cb - (tr - pr) * sb, pr + (tf - pf) * sb + (tr - pr) * cb
                local d, h
                for k = 2, #line do
                    local af, ar, df, dr = line[k - 1][1], line[k - 1][2], line[k][1] - line[k - 1][1], line[k][2] - line[k - 1][2]
                    local L2 = df * df + dr * dr
                    local u = L2 > 0 and math.max(0, math.min(1, ((f - af) * df + (r - ar) * dr) / L2)) or 0
                    local q = math.sqrt(sq(af + df * u - f) + sq(ar + dr * u - r))
                    if L2 > 0.01 and (not d or q < d) then d, h = q, math.atan2(dr, df) end
                end
                -- (the vehicle turns up to 45 deg on its hitch)
                local off = math.abs((math.rad(th + b) - h + math.pi) % (2 * math.pi) - math.pi)
                -- not with the hose against a wheel (Boulder City 3 at 10:10: through the left main - 23 Dec)
                -- in front of it rather than behind, under the wing
                local near, behind = Cart.hoseToWheel(pf, pr, cb * (cf - pf) - sb * (cr - pr), sb * (cf - pf) + cb * (cr - pr))
                spotsTried[#spotsTried + 1] = { side, c, d + math.max(0, math.deg(off) - 40) * 0.3 + (near and near < 0.4 and 50 or 0) + (behind and 20 or 0), near, behind }
            end
            table.sort(spotsTried, function(p, q) if p[3] ~= q[3] then return p[3] < q[3] end; return p[2] < q[2] end)
            local w = spotsTried[1][4]
            env.info(string.format('GroundCrewCart: the cart swings to %d deg; its hose %s', spotsTried[1][2],
                w and string.format('%.2f m from the nearest wheel, %s', w, spotsTried[1][5] and 'behind the main' or 'ahead of the main') or 'may cross a wheel (where they are is not known)'))
            for k = #spotsTried, 5, -1 do spotsTried[k] = nil end
        end
        local cors = a.turnOff and corridors(a) or {}
        for _, sc in ipairs(spotsTried) do
            local sd = sc[1]
            clock = sc[2]
            local b = sd * clock - math.deg(math.atan2(cr - pr, cf - pf))
            local cb, sb = math.cos(math.rad(b)), math.sin(math.rad(b))
            local back = o.back or 2.5
            local h0f, h0r = tf - back * math.cos(math.rad(th)), tr - back * math.sin(math.rad(th))   -- the hitch, in line
            local hf, hr = pf + (h0f - pf) * cb - (h0r - pr) * sb, pr + (h0f - pf) * sb + (h0r - pr) * cb
            local cartH = math.rad(th + b)
            local H = cartH
            if line and #line >= 2 then
                -- the point on the way out nearest the hitch, then 8 m on along it: it points there
                local best, bs, acc = nil, nil, 0
                local segs = {}
                for k = 2, #line do
                    local af, ar, bf, br = line[k - 1][1], line[k - 1][2], line[k][1], line[k][2]
                    local L = math.sqrt(sq(bf - af) + sq(br - ar))
                    local u = L > 0 and math.max(0, math.min(1, ((hf - af) * (bf - af) + (hr - ar) * (br - ar)) / (L * L))) or 0
                    local d = sq(af + (bf - af) * u - hf) + sq(ar + (br - ar) * u - hr)
                    if not best or d < best then best, bs = d, acc + u * L end
                    segs[#segs + 1] = { af, ar, bf, br, acc, L }
                    acc = acc + L
                end
                local want = math.min(bs + 8, acc)
                local pf2, pr2 = line[#line][1], line[#line][2]
                for _, sg in ipairs(segs) do
                    if want <= sg[5] + sg[6] then
                        local u = sg[6] > 0 and (want - sg[5]) / sg[6] or 0
                        pf2, pr2 = sg[1] + (sg[3] - sg[1]) * u, sg[2] + (sg[4] - sg[2]) * u
                        break
                    end
                end
                if sq(pf2 - hf) + sq(pr2 - hr) > 1 then H = math.atan2(pr2 - hr, pf2 - hf) end
            end
            if a.fbAim then H = a.fbAim end                -- (bestFacing: towards where its way out goes)
            -- within the angles it can stand at, hitched
            local arc = o.arc or { -45, 45 }
            local lo, hi = arc[1] or -45, arc[2] or 45
            if S.layout.side == 'mirror' then lo, hi = -hi, -lo end
            local rel = math.deg((H - cartH + math.pi) % (2 * math.pi) - math.pi)
            rel = math.max(lo, math.min(hi, rel))
            H = cartH + math.rad(rel)
            local rig = { nose = true, pf = pf, pr = pr, b = b, h = H,
                          tf = hf + back * math.cos(H), tr = hr + back * math.sin(H), net = g and true or false, skip = {} }
            S.rigid = rig
            local ok, why = true, nil
            -- under the roof: the vehicle there may stand on it - then out along its heading to
            -- where it's on the ground, unhitched (the cart stays at the nose; 21 Dec: Kabul 116)
            if a.shelterTry and coveredAt(a, rig.tf, rig.tr) == a.structure then
                local agl = towAglAt(a, o.type, rig.tf, rig.tr, H)
                if agl and agl >= 0.5 then
                    local pts = {}
                    for d = 2, 50, 2 do pts[#pts + 1] = { rig.tf + d * math.cos(H), rig.tr + d * math.sin(H), H } end
                    local q = towOutside(a, o.type, box, pts, 20)
                    if q then
                        env.info(string.format('GroundCrewCart: the vehicle would stand %.1f m up by the cart - it waits outside, unhitched, at %.0f,%.0f',
                            agl, q[1], q[2]))
                        rig.tf, rig.tr, rig.towApart, rig.underRoof = q[1], q[2], true, true
                    else
                        ok, why = false, 'the vehicle stands on the roof there, and no ground for it ahead'
                    end
                end
            end
            local placedAt = {}
            for _, ob in ipairs(objs) do
                if ob.tow or not ob.crew then
                    local f, r, h = transform(ob, S.layout.side, S.layout.angle)
                    local need = ob.tow and 5 or ((ob.rad or 1) + 1)
                    if boxClear(f, r, box) < need then ok, why = false, ob.name .. ' too near the jet'; break end
                    local cov, own, T = coveredAt(a, f, r)
                    if cov and not own and Cart.openThere(a, { f, r }, T) then cov = nil end
                    -- (the cart, as it was seen to stand there)
                    local seen = not ob.tow and Cart.highAt(a, ob, f, r) or 0
                    if not cov and seen > 0.5 then ok, why = false, string.format('%s %.1f m up there', ob.name, seen); break end
                    if cov then
                        -- under the jet's own hangar or shelter roof: the floor there will do if it's
                        -- clear (Kandahar 293: room inside; 21 Dec) - checked again once the
                        -- cart is down (it can land on the roof: then the vehicle goes outside, apart)
                        if a.shelterTry and own and (a.noseTries or 0) < 6 then
                            rig.underRoof = true
                            -- the cart: as it was seen to stand there. With the truck away nothing is put there now to see that
                            -- (Wittstock 40: on the roof at 12:30, on the ground at 11:30 - 25 Dec)
                            local up = Cart.highAt(a, ob, f, r)
                            if not up and not ob.tow and S.cartAway then up = Cart.highAt(a, ob, f, r, Cart.landsAt(a, ob, f, r, h)) end
                            up = up or 0
                            if not ob.tow then rig.cartF, rig.cartR = f, r end
                            if up > 0.5 then ok, why = false, string.format('%s %.1f m up, not under %s but on it', ob.name, up, cov); break end
                        else ok, why = false, ob.name .. ' under ' .. cov; break end
                    end
                    -- (nor on anything else: a jet at the next shelter, a static, a vehicle)
                    local wb = worldBlocked(a, { { f, r }, { f, r } }, { 0, 0 }, 30)
                    if wb then ok, why = false, ob.name .. ': ' .. wb; break end
                    for _, c in ipairs(cors) do            -- (nor in a neighbour's way out)
                        if intrusion(f, r, ob.tow and 2.5 or (ob.rad or 1), c) > 0 then
                            ok, why = false, ob.name .. ' in the taxi path of ' .. tostring(c.label); break
                        end
                    end
                    if not ok then break end
                    placedAt[#placedAt + 1] = { f, r, ob.tow and 2.5 or (ob.rad or 1.5), tow = ob.tow }
                end
            end
            if ok then
                -- crew the cart or the vehicle would stand on (the marshaller ahead of the nose) stay out
                local n = 0
                for _, ob in ipairs(objs) do
                    if ob.crew then
                        local f, r = transform(ob, S.layout.side, S.layout.angle)
                        -- (those round the cart stand where they always do beside it; the vehicle is new
                        -- there, and the cart is new to those who stay put)
                        local hit = false
                        for _, q in ipairs(placedAt) do
                            if (q.tow or ob.fixed) and sq(f - q[1]) + sq(r - q[2]) < sq(q[3] + 0.6) then hit = true end
                        end
                        if hit then rig.skip[ob.name] = true; n = n + 1 end
                    end
                end
                S.rigid = savedRigid
                env.info(string.format('GroundCrewCart: the fallback scene: the cart at %s (%.0f,%.0f), its vehicle %s at %.0f,%.0f facing %.0f%s%s',
                    clockAt(sd), hf - 1.25 * math.cos(cartH), hr - 1.25 * math.sin(cartH), rig.towApart and 'waiting outside, unhitched,' or 'hitched', rig.tf, rig.tr, math.deg(H) % 360,
                    line and ' (along the way out)' or ' (no lead-out taxiway: straight on)', n > 0 and (' - ' .. n .. ' crew left out') or ''))
                return rig
            end
            env.info(string.format('GroundCrewCart: no room for the cart at %s (%s)', clockAt(sd), tostring(why)))
        end
    end
    if a.turnOff then                                      -- no room on its line: the usual scene
        S.rigid = savedRigid
        env.info('GroundCrewCart: no room on the stand\'s line - the usual scene')
        return nil
    end
    if a.shelterTry then
        -- a hangar or shelter too deep for the cart outside it: the cart and crew inside where they
        -- always are, the vehicle apart, outside on the way out (the group moved together left the
        -- hose out of reach or sideways - Kandahar 235, Kabul 16, 75, 83; 21 Dec)
        local pts = {}
        for _, at in ipairs(tries) do
            if (at.s and at.s % 2 < 1) or (not at.s and at[1] % 2 < 1) then pts[#pts + 1] = { at[1], at[2], at[3], s = at.s } end   -- (every 2 m)
        end
        local q = towOutside(a, o.type, box, pts, 25)
        for _, at in ipairs(q and { q } or {}) do
            local f, r = at[1], at[2]
            do
                S.rigid = savedRigid
                env.info(string.format('GroundCrewCart: the fallback scene: the cart inside where its hose reaches, the vehicle apart at %.0f,%.0f facing %.0f%s',
                    f, r, math.deg(at[3]) % 360, at.s and string.format(' (on the lead-out taxiway, %.0f m along it)', at.s) or ' (on the centreline)'))
                return { apart = true, tf = f, tr = r, h = at[3], net = g and true or false }
            end
        end
        S.rigid = savedRigid
        env.info('GroundCrewCart: no room outside for the vehicle')
        return nil
    end
    -- (with a hose it has to reach the jet: all of it moved out ahead together, it lay on the apron, 48 m from the jet at Megiddo 16, 12 m
    -- short at Evreux 22 - 26 Dec)
    if S.mode == 'full' then
        S.rigid = savedRigid
        env.info('GroundCrewCart: no room at the nose - the usual scene')
        return nil
    end
    for _, at in ipairs(tries) do
        if a.fbTurned and at.s then at = { at[1], at[2], at[3] + math.pi, s = at.s } end      -- (bestFacing: the other way along it)
        local rig = { cf = tf, cr = tr, a = math.deg(at[3]) - th, tf = at[1], tr = at[2], h = at[3], net = g and true or false }
        S.rigid = rig
        local ok = true
        local fixed = {}                     -- crew who stay at the jet (the marshaller ahead of the nose)
        for _, ob in ipairs(objs) do
            if ob.fixed then
                local f, r = transform(ob, S.layout.side, S.layout.angle)
                fixed[#fixed + 1] = { f, r, ob.rad or 0.5 }
            end
        end
        for _, ob in ipairs(objs) do
            if not ob.fixed then
                local f, r = transform(ob, S.layout.side, S.layout.angle)
                local rad = ob.tow and 3 or (ob.rad or 1)
                if boxClear(f, r, box) < rad + 2 then ok = false; break end
                for _, fx in ipairs(fixed) do
                    if (f - fx[1]) ^ 2 + (r - fx[2]) ^ 2 < (rad + fx[3] + 0.5) ^ 2 then ok = false; break end
                end
                if not ok then break end
                if ob.tow or ob.name == PARKED_NAME then
                    local cov, _, T = coveredAt(a, f, r)
                    if cov and not Cart.openThere(a, { f, r }, T) then ok = false; break end
                end
            end
        end
        if ok then
            S.rigid = savedRigid
            if at.s then
                env.info(string.format('GroundCrewCart: the fallback scene: the vehicle on the lead-out taxiway at %.0f,%.0f facing %.0f (%.0f m along it)',
                    at[1], at[2], math.deg(at[3]) % 360, at.s))
            else
                env.info(string.format('GroundCrewCart: the fallback scene: the vehicle %.0f m ahead of the jet on its centreline, facing away%s',
                    at[1], lead and ' (no room along the lead-out taxiway)' or (g and ' (no lead-out taxiway)' or ' (no taxi network)')))
            end
            return rig
        end
    end
    S.rigid = savedRigid
    env.info('GroundCrewCart: no room for the fallback scene ahead of the jet')
    return nil
end

-- The cart is stood level on the ground under it, its hose part of it: where the ground rises towards the jet
-- the hose goes into it (Boulder City 3: the apron falls about 1 deg to the south, the cart 10 m down it -
-- 23 Dec). DCS has no height or tilt for a static, so: only noted
Cart.slopeNote = function(a)
    for _, o in ipairs(objects()) do
        if o.name == CONNECTED_NAME then
            local gg = geometry(o.setup)
            local f, r = transform(o, S.layout.side, S.layout.angle)
            local function h(ff, rr) return land.getHeight({ x = a.x + a.fx * ff + a.rx * rr, y = a.z + a.fz * ff + a.rz * rr }) end
            local up = h(gg.pf, gg.pr) - h(f, r)
            if math.abs(up) >= 0.08 then
                env.info(string.format('GroundCrewCart: the ground at the jet\'s socket is %.2f m %s than at the cart%s', math.abs(up),
                    up > 0 and 'higher' or 'lower', up > 0 and ' - its hose goes into it there' or ''))
            end
            return
        end
    end
end

-- How near the hose, from the jet's socket (pf, pr) towards the cart (df, dr from it), comes to a wheel
-- (CommsBridge.gears, from the hook, by type), and whether it goes behind a main wheel; nil if DCS hasn't told us where
-- they are. By the jet the M32-10C's hose runs along the line to its cart, 0.22 m to the left of it (measured
-- on the screenshot from above, 23 Dec: at 40 deg it touched the front of the F-5's wheel); a wheel is as
-- long as its diameter
Cart.hoseToWheel = function(pf, pr, df, dr)
    local ok, ty = pcall(function() return S.anchor.type or world.getPlayer():getTypeName() end)
    local g = ok and type(CommsBridge.gears) == 'table' and CommsBridge.gears[ty] or CommsBridge.gear
    if type(g) ~= 'table' or not g.mainF or not g.mainR or not ok or g.type ~= ty then return nil end
    local L2 = df * df + dr * dr
    if L2 == 0 then return nil end
    if num('hoseFwd') < -10 then
        local L = math.sqrt(L2)
        pf, pr = pf + 0.22 * dr / L, pr - 0.22 * df / L
    end
    local best, behind
    for _, w in ipairs({ { g.mainF, g.mainR }, { g.mainF, -g.mainR }, g.noseF and { g.noseF, 0 } or nil }) do
        if (w[1] - pf) ^ 2 + (w[2] - pr) ^ 2 > 0.8 then    -- (a socket right by a wheel: no help for it)
            for _, e in ipairs({ -0.5, 0, 0.5 }) do
                local wf, wr = w[1] + e * (g.wheel or 0.6) - pf, w[2] - pr
                local u = math.max(0, math.min(1, (wf * df + wr * dr) / L2))
                local d = math.sqrt((df * u - wf) ^ 2 + (dr * u - wr) ^ 2)
                if not best or d < best then best = d end
            end
            -- where it passes the main wheel on its side
            if w[2] ~= 0 and w[2] * dr > 0 and math.abs(dr) > 0.01 then
                behind = pf + df * (w[2] - pr) / dr < w[1]
            end
        end
    end
    return best, behind
end

-- The stand's painted line turns off before it gets to where the vehicle would stand, ahead of the
-- cart at the nose (Boulder City 3: hard left 9 m ahead; the vehicle stood at 17 m, across the line,
-- with a row of cars - which DCS doesn't show us - right in front of it, and drove through them).
-- The jet's own way out needs no room ahead there, so there may be none: the vehicle goes on the line,
-- pointing along it, the cart swung round to it (23 Dec). Worked out once a scene; the line, or false
Cart.turnOff = function(a)
    if a.turnOff ~= nil then return a.turnOff or nil end
    a.turnOff = false
    local g = taxiGraph(a)
    local line = g and g.stand
    if not line or (line.len or 0) < 25 or not S.layout then return nil end
    local o, tf = towObject()
    if not o or not tf then return nil end
    local far, run, h30 = line[1][1], 0, nil
    for k = 2, #line do
        local df, dr = line[k][1] - line[k - 1][1], line[k][2] - line[k - 1][2]
        run = run + math.sqrt(df * df + dr * dr)
        far = math.max(far, line[k][1])
        if run <= 35 or not h30 then h30 = math.atan2(dr, df) end
    end
    if math.abs(h30) < math.rad(60) or far > tf + 2 then return nil end
    env.info(string.format('GroundCrewCart: the stand\'s taxi line turns off %.0f m ahead (to %.0f deg), before the vehicle\'s place at %.0f m',
        far, math.deg(h30), tf))
    a.turnOff = line
    return line
end

-- where the fallback scene is used from the start: setting fallbackScene = 'structures' (a jet in
-- a shelter or walled stand - DCS drives round their walls, which we can't see), 'always', 'never'
local useFallback = function()
    local mode = setting('fallbackScene') or 'structures'
    if mode == 'never' or not towObject() then return false end
    if mode == 'always' then return true end
    local a = S.anchor
    if a and a.turnOff then return true end
    return a and a.structure ~= nil and a.rule == 'shelter'
end

-- for the other parts
Cart.fallbackPose, Cart.fallbackPoseInner, Cart.useFallback, Cart.fallbackNetWait = fallbackPose, fallbackPoseInner, useFallback, fallbackNetWait
Cart.leadOut = leadOut
end

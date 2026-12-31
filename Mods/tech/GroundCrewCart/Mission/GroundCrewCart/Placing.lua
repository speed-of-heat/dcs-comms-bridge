-- Placing.lua - a part of GroundCrewCart.lua
-- The cart, the crew and the vehicle as objects: where each one goes, the layouts tried until one is clear, putting them
-- there and taking them away.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Placing = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local CONNECTED_NAME, CREW_PREFIX, DRIVE_NAME, OWN_PREFIX = Cart.take('CONNECTED_NAME CREW_PREFIX DRIVE_NAME OWN_PREFIX')
local PARKED_NAME, TAG, TOW_NAME, env, num = Cart.take('PARKED_NAME TAG TOW_NAME env num')
local setting = Cart.take('setting')   -- from Basics
local buildCrewOnly, crewShapeOf, figureFor, resolveTypes = Cart.take('buildCrewOnly crewShapeOf figureFor resolveTypes')
local towVehicle = Cart.take('towVehicle')   -- from Aircraft
local corridors, coveredAt, getAnchor, nearRoof, noteRoof = Cart.take('corridors coveredAt getAnchor nearRoof noteRoof')
local roofKnown = Cart.take('roofKnown')   -- from Surroundings

-- Its own figures (a value in the settings, or in an aircraft's entry, goes before them). Where the cart and crew are is the F-5E's: a type that needs it
-- otherwise says so in GroundCrewCartAircraft.lua. Metres in the jet's own frame, + ahead and + right; headings in degrees from its nose, + clockwise.
-- (Mission\MeasureOffsets.lua measures new ones)
Cart.figures({
    fwd = 9.0, right = 13.70, heading = 60,       -- the cart
    baseRotate = -5,          -- turns the cart and its crew about the hose end (- towards the nose): clear of revetment walls
    shiftFwd = -3,            -- moves where the hose plugs in, with the carts, the crew round them and 'jetSide' crew
    type = 'M32-10C_01', shape = 'M92_M32-10C_01',              -- with the hose: while power or air is on
    category = 'Fortifications',                                -- (of both)
    parkedType = 'M32-10C_04', parkedShape = 'M92_M32-10C_04',  -- without: at first, and whenever both are off
    -- (parkedFwd, parkedRight, parkedHeading: only if it's to stand elsewhere then)
    swapDelay = 0.01,         -- seconds between taking the one away and putting the other
    hoseFwd = -16.0, hoseRight = 0.25,            -- where the hose ends, in the cart's own frame (measured): what the whole group turns about
    -- (pivotFwd, pivotRight: only if it's to turn about another point, in the jet's frame)
    -- when = 'always' | 'parked' | 'connected'
    -- anchor = 'jet' keeps a figure where it is relative to the jet; 'jetSide' does too but swaps to the cart's side (facing mirrored) when the
    -- layout is mirrored; otherwise it moves with the cart when the layout is turned or mirrored.
    -- fallback = n: if this figure can't be placed (roof), crew n stays out instead
    crew = {
        { when = 'always',    fwd = 8.23,  right = 11.61, heading = 122.0, livery = 'green' },
        { when = 'connected', fwd = -0.29, right = 1.98,  heading = 255.0, livery = 'green', anchor = 'jetSide', fallback = 4 },
        { when = 'connected', fwd = 11.81, right = 0.03,  heading = 185.0, livery = 'brown', anchor = 'jet', fallback = 5 },
        { when = 'parked',    fwd = 6.98,  right = 13.27, heading = 343.0, livery = 'green' },
        { when = 'parked',    fwd = 9.78,  right = 12.34, heading = 247.0, livery = 'brown' },
    },

    -- Clear of what's round it: turned about the hose end until nothing is in the way, a step at a time
    allowMirror = true,       -- also as a mirror image, on the left
    angleStep = 5, maxRotate = 100,               -- degrees, towards the tail
    maxForward = 50,          -- and towards the nose (what's then in front of the jet is cleared as you taxi)
    frontFirst = { angle = -45, max = 100 },      -- with a tow vehicle (it all drives away before you taxi): from this turn outwards, in front first,
                              -- then the side, behind last; max: how far towards the nose. false = side first
    cartRadius = 2.0, crewRadius = 0.5,

    -- DCS puts personnel on top of any structure above them, and their height can't be set
    maxRoofTries = 6,         -- layouts to try (each can flash the crew or the cart on a roof). A cart on a roof in all of them: no room, no scene
    roofRetryDelay = 0.01,    -- seconds between
    maxRoofSwing = 20,        -- under a 'canopy': up to this many degrees further, on the same side, to get the crew out from under it
    -- Shelters, shades and canopies: statics land on the roof, so a truck that is the cart (drives) waits outside, across the front of the
    -- jet facing its right, boom along the centreline; the cable doesn't reach (the placement of the MiG-15's at Nellis, 15 Dec 2026):
    -- ahead = metres past the nose; crew fwd/right relative to the truck (its fwd = the way it faces), heading relative to the truck's.
    outsideDefault = { ahead = 8.2, right = 3.11, heading = 90,
        crew = {
            { when = 'always', fwd = -3.57, right = 1.50,  heading = 323, type = 'VP-MAN_1_Idle',  category = 'Fortifications',
              otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
            { when = 'always', fwd = 0.99,  right = 1.70,  heading = 90,  type = 'VP-MAN_2_Idle',  category = 'Fortifications',
              otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
            { when = 'always', fwd = 1.99,  right = 1.50,  heading = 90,  type = 'VP-MAN_2_Check', category = 'Fortifications',
              otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
        },
    },
    crewOnlyScenes = false,   -- in the settings too
})

-- Objects ---------------------------------------------------------------------
-- Built once per scene (the list is only read, never changed)
-- Set-ups: S.override.setups = { { name = ..., <settings> , crewChanges = { [i] = { fwd, right, heading } } }, ... }
local function setupCount()
    local su = not S.outside and S.override and S.override.setups
    return (type(su) == 'table' and #su > 0) and #su or 1
end
local function setupName(i)
    local su = not S.outside and S.override and S.override.setups
    return type(su) == 'table' and su[i] and su[i].name or nil
end
local function withSetup(i, fn)
    local prev = S.setup
    S.setup = i
    local ok, res = pcall(fn)
    S.setup = prev
    if not ok then error(res, 0) end
    return res
end

local function buildObjects()
    if S.mode == 'crew' then return buildCrewOnly() end
    local list = {}
    local cartR, crewR, shift = num('cartRadius'), num('crewRadius'), num('shiftFwd')
    -- borrowed: no hose, so the parked cart stays throughout and the crew still move
    if S.mode ~= 'borrowed' then
        list[#list + 1] = { name = CONNECTED_NAME, state = 'connected', type = setting('type'), shape = setting('shape'),
            category = setting('category'), f = num('fwd') + shift, r = setting('right'), h = setting('heading'), rad = cartR,
            otherwise = setting('otherwise') }
    end
    list[#list + 1] = { name = PARKED_NAME, state = S.mode == 'borrowed' and 'always' or 'parked',
        type = setting('parkedType'), shape = setting('parkedShape'),
        category = setting('parkedCategory') or setting('category'), otherwise = setting('parkedOtherwise'), f = (tonumber(setting('parkedFwd')) or num('fwd')) + shift,
        r = setting('parkedRight') or setting('right'), h = setting('parkedHeading') or setting('heading'), rad = cartR }
    -- (outside a covered stand parkedFwd/Right/Heading are false: the truck's own pose)
    local tow = towVehicle()
    if tow then
        local ch, d = math.rad(num('heading')), tow.hitch + tow.back
        list[#list + 1] = { name = TOW_NAME, state = 'always', type = tow.type, category = 'Unarmed', tow = true,
            back = tow.back, arc = tow.arc, f = num('fwd') + shift + d * math.cos(ch), r = num('right') + d * math.sin(ch),
            h = num('heading'), rad = tow.rad }
    end
    local changes = setting('crewChanges')
    -- anchor = 'cart': the figure was placed (in the jet's frame) by the first set-up's cart, and
    -- keeps the same place relative to the cart in the other set-ups
    local out = S.outside
    S.outside = nil                          -- the cart-anchored crew were placed by the type's own cart
    local base = withSetup(1, function() return { f = num('fwd'), r = num('right'), h = math.rad(num('heading')) } end)
    S.outside = out
    local cf, cr, cHd = num('fwd'), num('right'), math.rad(num('heading'))
    local function byCart(f, r, h)
        local dF, dR = f - base.f, r - base.r
        local tf = dF * math.cos(base.h) + dR * math.sin(base.h)
        local tr = -dF * math.sin(base.h) + dR * math.cos(base.h)
        return cf + tf * math.cos(cHd) - tr * math.sin(cHd), cr + tf * math.sin(cHd) + tr * math.cos(cHd),
               ((h or 0) + math.deg(cHd - base.h)) % 360
    end
    for i, c in ipairs(setting('crew') or {}) do
        local ch = type(changes) == 'table' and changes[i]
        if ch then
            local c2 = {}
            for k, v in pairs(c) do c2[k] = v end
            for k, v in pairs(ch) do c2[k] = v end
            c = c2
        end
        local given = out and out.crew                   -- measured outside: used as given
        if out and not given and c.anchor ~= 'cart' then c = nil end   -- by the jet: under the roof
        if c and out and c.when == 'parked' then        -- by the truck, in their parked places
            local c2 = {}
            for k, v in pairs(c) do c2[k] = v end
            c2.when = 'always'
            c = c2
        end
        if c and c.anchor == 'cart' and not ch and not given then   -- crewChanges wins
            local c2 = {}
            for k, v in pairs(c) do c2[k] = v end
            c2.fwd, c2.right, c2.heading = byCart(c.fwd or 0, c.right or 0, c.heading)
            c = c2
        end
        if c then c = figureFor(c) end
        if c then list[#list + 1] = { name = CREW_PREFIX .. i, state = c.when, type = c.type or setting('crewType'),
            shape = crewShapeOf(c), category = c.category or 'Personnel',
            crew = true, otherwise = c.otherwise,
            f = (c.fwd or 0) + (c.anchor == 'jet' and 0 or shift), r = c.right, h = c.heading,
            livery = c.livery, rad = crewR, fixed = (c.anchor == 'jet' or c.anchor == 'jetSide'),
            sideFixed = (c.anchor == 'jetSide'), fallback = tonumber(c.fallback) } end
    end
    return list
end

local function objectsFor(i)
    i = i or 1
    if not S.anchor then return withSetup(i, buildObjects) end   -- the aircraft isn't known yet: don't keep
    S.objsBy = S.objsBy or {}
    if not S.objsBy[i] then
        S.objsBy[i] = withSetup(i, function()
            local list = resolveTypes(buildObjects(), S.anchor)
            for _, o in ipairs(list) do o.setup = i end
            return list
        end)
    end
    return S.objsBy[i]
end
local function objects() return objectsFor(S.setup or 1) end

-- Rotation centre: pivotFwd/pivotRight if set, else where the connected cart's hose meets
-- the jet (cart pose + hose end in the cart's frame), so it follows any cart re-tuning.
local function pivot()
    local pf, pr = tonumber(setting('pivotFwd')), tonumber(setting('pivotRight'))
    if pf and pr then return pf, pr end
    local h = math.rad(num('heading'))
    local hf, hr = num('hoseFwd'), num('hoseRight')
    return num('fwd') + num('shiftFwd') + hf * math.cos(h) - hr * math.sin(h),
           num('right') + hf * math.sin(h) + hr * math.cos(h)
end

-- Offset that puts the mirrored cart's hose end on the mirrored pivot.
local function mirrorCorrection(pf, pr)
    local h = -math.rad(num('heading'))
    local hf, hr = num('hoseFwd'), num('hoseRight')
    local ef = num('fwd') + num('shiftFwd') + hf * math.cos(h) - hr * math.sin(h)
    local er = -num('right') + hf * math.sin(h) + hr * math.cos(h)
    return pf - ef, pr - er      -- the hose still meets the jet's real connection point
end

-- Rotate an object about the pivot (clockwise, degrees), optionally mirrored to the left.
local function geometry(i)
    i = i or S.setup or 1
    S.geoBy = S.geoBy or {}
    if not S.geoBy[i] then S.geoBy[i] = withSetup(i, function()
        local pf, pr = pivot()
        local mf, mr = mirrorCorrection(pf, pr)
        -- Which side of the connection point the cart group is on: turns are given as + towards
        -- the tail / - towards the nose, which for a group on the left is the other way round.
        local sign = (num('right') < pr) and -1 or 1
        return { pf = pf, pr = pr, mf = mf, mr = mr, base = num('baseRotate'), sign = sign }
    end) end
    return S.geoBy[i]
end

local function transform(o, side, angle)
    -- the fallback scene (S.rigid, fallbackPose): the hitched cart stands where the connected one
    -- does - in line behind the tow vehicle (the parked cart's own pose is off to one side)
    if S.rigid and not S.rigid.apart and not o.fixed and o.name == PARKED_NAME then
        for _, co in ipairs(objectsFor(o.setup)) do
            if co.name == CONNECTED_NAME then o = co; break end
        end
    end
    local f, r, h = o.f or 0, o.r or 0, o.h or 0
    if o.fixed then
        if o.sideFixed and side == 'mirror' then return f, -r, -h end
        return f, r, h
    end
    local g = geometry(o.setup)
    local pf, pr = g.pf, g.pr
    -- (a truck outside the roof is where it was worked out to be: not turned for the structure as well)
    local a = (g.sign or 1) * (angle + g.base + (not S.outside and S.anchor and S.anchor.extraRotate or 0))
    if side == 'mirror' then
        -- Mirrored: the group is laid out on the other side, then shifted so the hose still
        -- meets the jet at its connection point (pf, pr) - which needn't be on the centreline
        -- (F-14: 1.4 m left) - and turned about that point. The shift also absorbs the ~0.5 m
        -- error of a mirrored pose (the model itself can't be mirrored).
        local mf, mr = g.mf, g.mr
        f, r, h, a = f + mf, -r + mr, -h, -a
    end
    local df, dr = f - pf, r - pr
    local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
    f, r, h = pf + df * c - dr * s, pr + df * s + dr * c, h + a
    local R = S.rigid
    if R and R.apart then
        -- apart: the cart and crew where they always are (the hose reaches the jet), the vehicle on
        -- its own outside, on the way out (21 Dec: in a hangar or shelter too deep for the
        -- cart to stand outside it)
        if o.tow then return R.tf, R.tr, math.deg(R.h) end
        return f, r, h
    end
    -- (crew who work at the jet's connection point stay there: on the moved group they stood on the cart)
    if R and o.crew and (f - pf) ^ 2 + (r - pr) ^ 2 < 3 * 3 then R = nil end
    if R and R.nose then
        -- the fallback scene at the nose: the cart group turned about where the hose meets the jet
        -- (so the hose still reaches it) until the cart is straight ahead; the tow vehicle on the
        -- cart's hitch, at its own heading (along the way out)
        if o.tow then return R.tf, R.tr, math.deg(R.h) end
        local c2, s2 = math.cos(math.rad(R.b)), math.sin(math.rad(R.b))
        local ef, er = f - R.pf, r - R.pr
        return R.pf + ef * c2 - er * s2, R.pr + ef * s2 + er * c2, h + R.b
    end
    if R then
        -- turned (R.a deg) about where the tow vehicle would stand, and moved to R.tf, R.tr
        local c2, s2 = math.cos(math.rad(R.a)), math.sin(math.rad(R.a))
        local ef, er = f - R.cf, r - R.cr
        f, r, h = R.tf + ef * c2 - er * s2, R.tr + ef * s2 + er * c2, h + R.a
    end
    return f, r, h
end

-- How far the hose's end is from where it goes into the jet, as the scene stands, m
Cart.hoseShort = function()
    if S.mode ~= 'full' or not S.layout then return 0 end
    for _, o in ipairs(objects()) do
        if o.name == CONNECTED_NAME and not o.fixed then
            local g = geometry(o.setup)
            local f, r = transform({ f = g.pf, r = g.pr, h = 0, setup = o.setup }, S.layout.side, S.layout.angle)
            return math.sqrt((f - g.pf) ^ 2 + (r - g.pr) ^ 2)
        end
    end
    return 0
end

local function intrusion(f, r, rad, c)
    if f + rad < c.f0 or f - rad > c.f1 then return 0 end
    local d = c.half + rad - math.abs(r - c.r)
    return d > 0 and d or 0
end

-- How far a candidate's objects reach into the taxi paths (0 = clear)
local function score(cand, cors)
    local total = 0
    for _, p in ipairs(cand.pts) do
        for _, c in ipairs(cors) do
            total = total + intrusion(p.f, p.r, p.rad, c)
        end
    end
    return total
end


-- All layouts clear of taxi paths, in search order (smallest change first). If none is
-- clear, the least-overlapping one.
-- Every candidate layout in search order, with its objects' positions: worked out once per
-- scene (they depend only on the settings and the structure, not on the neighbours)
local function searchSpace(a)
    if S.search then return S.search end
    -- per set-up: its objects, sides and turn limits
    local per, maxK = {}, 0
    for i = 1, setupCount() do
        per[i] = withSetup(i, function()
            local sides = setting('allowMirror') and { 'normal', 'mirror' } or { 'normal' }
            -- (a structure's side is for a cart that can be mirrored: not the APA truck, with its one arm. Mirrored, outside the roof it
            -- stood 29 m to the left of the jet: Kabul 24 and 123 - 24 Dec)
            if #sides > 1 and (a.forceSide == 'mirror' or a.forceSide == 'normal') then sides = { a.forceSide } end
            return { objs = objectsFor(i), sides = sides, step = math.max(num('angleStep'), 1),
                     maxA = num('maxRotate'), maxF = num('maxForward') }
        end)
        maxK = math.max(maxK, per[i].maxA, per[i].maxF)
    end
    -- angles by size of turn: 0, +5 (towards the tail), -5 (towards the nose), +10, -10 ...;
    -- at each angle every set-up is tried (in order), so the smallest change wins
    local step = per[1].step
    local angles, k = { 0 }, step
    -- a scene that drives away before you taxi (the tow vehicle): in front first, then the side,
    -- behind (the exhaust at engine start) last - 17 Dec
    local front = setting('frontFirst')
    local pref = type(front) == 'table' and front.angle and towVehicle() and tonumber(front.angle)
    if pref then
        local fmax = tonumber(front.max) or 100
        -- aimed at that turn in all: a structure's own turn (rotate) already counts towards it
        -- (Saint Omer AFB_HANGAR_05 -65: no further; Shayrat -20: 25 more)
        local extra = (S.anchor and S.anchor.extraRotate) or 0
        pref = math.max(-fmax, math.min(0, pref - extra))
        pref = step * math.floor(pref / step + 0.5)
        for _, P in ipairs(per) do P.maxF = math.max(P.maxF, fmax) end
        maxK = math.max(maxK, fmax)
    end
    while k <= maxK + 1e-6 do angles[#angles + 1] = k; angles[#angles + 1] = -k; k = k + step end
    if pref then
        table.sort(angles, function(x, y)
            local dx, dy = math.abs(x - pref), math.abs(y - pref)
            if math.abs(dx - dy) > 1e-6 then return dx < dy end
            return x < y
        end)
        env.info(string.format('GroundCrewCart: layout search from %d deg (towards the nose; %d in all with the structure\'s turn) - it drives away',
            pref, pref + ((S.anchor and S.anchor.extraRotate) or 0)))
    end
    local list = {}
    for _, ang in ipairs(angles) do
        for i, P in ipairs(per) do
            if (ang >= 0 and ang <= P.maxA + 1e-6) or (ang < 0 and -ang <= P.maxF + 1e-6) then
                for _, side in ipairs(P.sides) do
                    local pts = {}
                    for _, o in ipairs(P.objs) do
                        local f, r = transform(o, side, ang)
                        pts[#pts + 1] = { f = f, r = r, rad = o.rad }
                    end
                    list[#list + 1] = { side = side, angle = ang, setup = i, pts = pts }
                end
            end
        end
    end
    S.search = list
    return list
end

-- Whether a layout's hose would go through one of the jet's wheels; no where it has no hose, or DCS hasn't said where they are
Cart.hoseOnWheel = function(cand)
    if S.mode ~= 'full' then return false end
    return withSetup(cand.setup, function()
        if num('hoseFwd') > -10 then return false end          -- (a truck's own arm, not a hose along the ground)
        for i, o in ipairs(objectsFor(cand.setup)) do
            if o.name == CONNECTED_NAME and cand.pts[i] then
                local g = geometry(cand.setup)
                local near = Cart.hoseToWheel(g.pf, g.pr, cand.pts[i].f - g.pf, cand.pts[i].r - g.pr)
                return near ~= nil and near < 0.4
            end
        end
        return false
    end)
end

-- All layouts clear of taxi paths, in search order (smallest change first). If none is
-- clear, the least-overlapping one.
local function candidates(a, cors)
    cors = cors or corridors(a)
    if S.mode == 'crew' then
        return { { side = 'normal', angle = 0, clear = true, off = true } }, cors
    end
    local list, best, over = {}, nil, {}
    for _, cand in ipairs(searchSpace(a)) do
        local s = score(cand, cors)
        if s == 0 then
            -- those with the hose through a wheel last (the Sabre's: 45 deg to the nose, straight through the nose wheel - 28 Dec, Vaziani 74)
            local l = Cart.hoseOnWheel(cand) and over or list
            l[#l + 1] = { side = cand.side, angle = cand.angle, setup = cand.setup, clear = true }
            if l == list and #list == 1 and #over > 0 and not S.wheelSaid then
                S.wheelSaid = true
                env.info(string.format('GroundCrewCart: at %d deg its hose would go through a wheel: %d deg, %s side', over[1].angle, cand.angle, cand.side))
            end
        elseif not best or s < best.score then best = { side = cand.side, angle = cand.angle, setup = cand.setup, score = s, clear = false } end
    end
    for _, c in ipairs(over) do list[#list + 1] = c end
    if #list == 0 then list[1] = best end
    return list, cors
end

-- The taxi-path picture as text, to tell whether a re-check has anything new
local function corridorsKey(cors)
    local t = {}
    for _, c in ipairs(cors) do t[#t + 1] = string.format('%.2f/%.2f/%.2f/%.2f', c.f0, c.f1, c.r, c.half) end
    return table.concat(t, ';')
end

-- Crew who move with the cart and are (or will be) out in the current state
local function movableCrew(state)
    local list = {}
    for _, o in ipairs(objects()) do
        if o.crew and not o.fixed and (o.state == state or o.state == 'always') then
            list[#list + 1] = o
        end
    end
    return list
end

-- True if a candidate is known to put any of these crew on a roof
local function knownBad(a, cand, crew)
    for _, o in ipairs(crew) do
        local f, r = transform(o, cand.side, cand.angle)
        if roofKnown(a, f, r) or nearRoof(a, f, r) then return true end
    end
    return false
end

-- Placing ---------------------------------------------------------------------
-- A man whose place is by the jet, whatever the layout, where the cart's vehicle has come to stand: beside it instead, on the side he's nearest. (The
-- F-14's, ahead of its nose with the power on: the scene that drives away has the pickup there, and he stood in its door - 28 Dec, Nellis F78)
Cart.besideVehicle = function(o, f, r)
    if not o.crew or not o.fixed or S.noTow or S.cartAway or Cart.truckCart() then return f, r end
    for _, t in ipairs(objects()) do
        if t.tow then
            local tf, tr, th = transform(t, S.layout.side, S.layout.angle)
            if S.towPose then tf, tr, th = S.towPose.f, S.towPose.r, S.towPose.h end
            local b = Cart.vehBodies[t.type] or { front = 3.4, rear = 4.0, half = 1.2 }
            local c, sn = math.cos(math.rad(th)), math.sin(math.rad(th))
            local along, across = (f - tf) * c + (r - tr) * sn, -(f - tf) * sn + (r - tr) * c
            if along < b.front + 0.4 and along > -b.rear - 0.4 and math.abs(across) < b.half + 0.4 then
                local to = (across < 0 and -1 or 1) * (b.half + 0.7)
                local nf, nr = tf + along * c - to * sn, tr + along * sn + to * c
                env.info(string.format('GroundCrewCart: %s would stand in the %s (%.1f,%.1f) - beside it, %.1f,%.1f', o.name, t.type, f, r, nf, nr))
                return nf, nr
            end
        end
    end
    return f, r
end

-- Returns the static's height above ground (crew), or 0. Skips crew on a known roof.
local function place(o)
    if S.cartAway and (o.name == PARKED_NAME or o.name == CONNECTED_NAME or o.tow
                       or o.crew) then
        return 0                    -- the truck is away or on its way (and the crew with it)
    end
    if S.aside and (S.asideAll or o.tow) then S.aside[o.name] = o; return 0 end      -- (out of a taxiing aircraft's way: it comes back with the rest)
    if o.tow then
        if S.noTow or Group.getByName(DRIVE_NAME) then return 0 end   -- left out, or there already
    elseif StaticObject.getByName(o.name) then return 0 end
    local a = getAnchor()
    if not a then return nil end
    local f, r, h = transform(o, S.layout.side, S.layout.angle)
    if o.tow and S.towPose then f, r, h = S.towPose.f, S.towPose.r, S.towPose.h end   -- where it drove in to
    if o.tow then
        local x, y = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
        local ok = pcall(Cart.addGroup, a.country, Group.Category.GROUND, {
            name = DRIVE_NAME, task = 'Ground Nothing', visible = false,
            route = { points = { { x = x, y = y, type = 'Turning Point', action = 'Off Road', speed = 0,
                                   ETA = 0, ETA_locked = true, task = { id = 'ComboTask', params = { tasks = {} } } } } },
            units = { { name = DRIVE_NAME .. '_1', type = o.type, x = x, y = y, heading = a.hdg + math.rad(h),
                        skill = 'Average', playerCanDrive = false } } })
        local g = ok and Group.getByName(DRIVE_NAME)
        if not g then env.info('GroundCrewCart: tow vehicle ' .. o.type .. ' could not be placed'); return nil end
        pcall(trigger.action.groupStopMoving, g)
        local agl = 0
        pcall(function()
            local p = g:getUnit(1):getPoint()
            agl = p.y - land.getHeight({ x = p.x, y = p.z })
        end)
        if agl > 0.5 then
            -- on a roof: the scene goes ahead without it (the cart stays put, as in a shelter)
            pcall(function() g:destroy() end)
            S.noTow = true
            -- at the nose inside a hangar: not there, then - the vehicle outside, apart (Bagram 14:
            -- the floor under an S_HANGAR_05 isn't the ground for a vehicle; 21 Dec)
            if S.rigid and S.rigid.underRoof and S.anchor then
                Cart.highAt(S.anchor, o, f, r, agl)
                S.towRoofRetry = true
            end
            env.info(string.format('GroundCrewCart: tow vehicle %s would stand %.1f m up (on a structure) - left out; the cart stays', o.type, agl))
            return 0
        end
        return agl
    end
    local crew = o.crew
    if crew then f, r = Cart.besideVehicle(o, f, r) end
    if crew and roofKnown(a, f, r) then return nil end
    if (o.name == PARKED_NAME or o.name == CONNECTED_NAME) and S.box and Cart.truckCart() then
        -- never on the jet, wherever a layout would have it
        local near = Cart.bodyGap(f, r, math.rad(h), { front = 3.4, rear = 4.0, half = 1.2 }, S.box)
        if near < 0.4 then
            env.info(string.format('GroundCrewCart: %s would stand %.1f m from the jet (fwd=%.2f right=%.2f) - not there', o.name, near, f, r))
            return 9
        end
    end
    Cart.addStaticObject(a.country, {
        name = o.name, type = o.type, shape_name = o.shape or nil, category = o.category, livery_id = o.livery,
        x = a.x + a.fx * f + a.rx * r,
        y = a.z + a.fz * f + a.rz * r,
        heading = a.hdg + math.rad(h),
        dead = false,
    })
    local agl = 0
    local st = StaticObject.getByName(o.name)
    if st then
        local ok, p = pcall(function() return st:getPoint() end)
        if ok and p then agl = p.y - land.getHeight({ x = p.x, y = p.z }) end
    end
    if not crew then
        if o.name == PARKED_NAME or o.name == CONNECTED_NAME then S.cartHigh = agl > 0.5 and agl or nil end
        Cart.stood(a, f, r, agl)
        if agl > 0.5 then
            env.info(string.format('GroundCrewCart: %s placed %.1f m above ground (fwd=%.2f right=%.2f) - on a structure?',
                o.name, agl, f, r))
        end
        return agl
    end
    noteRoof(a, f, r, agl)
    return agl
end

local function removeStatic(name)
    if S.aside then S.aside[name] = nil end
    if name == TOW_NAME then                    -- the parked tow vehicle (not one that is driving)
        local g = not S.driving and Group.getByName(DRIVE_NAME)
        if g then pcall(function() g:destroy() end) end
        return
    end
    local s = StaticObject.getByName(name)
    if s then s:destroy() end
end

local function inOwnPath(o)
    local a = S.anchor
    if not a then return false end
    local f, r = transform(o, S.layout.side, S.layout.angle)
    local c = { f0 = 0, f1 = num('corridorLength'), r = 0, half = a.half + num('ownPathMargin') }
    return intrusion(f, r, o.rad or 0, c) > 0
end

-- Place one object; crew that land on a roof are removed. Returns true if it is out.
local function placeChecked(o)
    if S.rigid and S.rigid.skip and S.rigid.skip[o.name] then
        removeStatic(o.name)
        env.info('GroundCrewCart: ' .. o.name .. ' left out - the cart or its vehicle stands there (fallback scene)')
        return false
    end
    if S.anchor and S.anchor.taxiing and inOwnPath(o) then
        env.info('GroundCrewCart: ' .. o.name .. ' left out - in your path (taxiing)')
        return false
    end
    local agl = place(o)
    if agl == nil then
        if o.crew then env.info('GroundCrewCart: ' .. o.name .. ' left out - under a roof') end
        return false
    end
    if o.crew and agl > 0.5 then
        removeStatic(o.name)
        env.info(string.format('GroundCrewCart: %s left out - landed %.1f m up (roof)', o.name, agl))
        return false
    end
    return true
end

-- Place every object of a state. A crew figure with fallback = n that can't be placed
-- keeps crew n (which is then not removed by the swap).
local function placeState(state)
    local objs = objects()
    for _, o in ipairs(objs) do
        if o.state == state then
            local ok = placeChecked(o)
            if o.fallback then
                local fbName = CREW_PREFIX .. o.fallback
                if ok then
                    removeStatic(fbName)
                else
                    env.info(string.format('GroundCrewCart: keeping %s instead of %s', fbName, o.name))
                    for _, fb in ipairs(objs) do
                        if fb.name == fbName then placeChecked(fb) end   -- no-op if still out
                    end
                end
            end
        end
    end
end

-- An aircraft on its way over the scene's place, or there within 8 s if it goes straight on? Its type. ahead: or with that place in its lane, up to 100 m off ('moving'; 'any': one that stands, too)
Cart.overPlace = function(ahead)
    local a = S.anchor
    if not a or not S.layout then return nil end
    for _, t in ipairs(Cart.traffic(ahead and 115 or 80)) do
        for _, o in ipairs(t.onWay and t.T.b and objects() or {}) do
            local f, r = transform(o, S.layout.side, S.layout.angle)
            local x, z = a.x + a.fx * f + a.rx * r, a.z + a.fz * f + a.rz * r
            if ahead and t.top > 2 and (ahead == 'any' or t.v > 0.5) and Cart.comesOver(t, x, z, (o.rad or 0.5) + 1.5, 100) then return t.T.t end
            for s = 0, t.v > 0.5 and 8 or 0 do
                if Cart.inBox(t.T, x - (s > 0 and t.T.v.x * s or 0), z - (s > 0 and t.T.v.z * s or 0), (o.rad or 0.5) + 1.5) then return t.T.t end
            end
        end
    end
end

-- Out of a taxiing aircraft's way, and back when it's gone by. DCS's own (Nellis, 31 Dec, HISTORY: Our truck and a taxiing AI aircraft) doesn't see the cart at all, and of
-- the truck only its middle: an F-5 ran into either where they stood 4 m off its line, and both were lost; for a truck nearer its line an F-14 stops, some 50 m short, till it's gone.
-- So what an aircraft on its way would touch within asideSecs is taken away. The truck before that, as soon as one brakes with it in its lane: it's stopping for it (once it had
-- stopped, 50 m off, it was the F-14 that looked wrong). All in one go if it's going to be over the cart or one of the crew too, not one after the other: 'there was quite a
-- gap before the cart and crew vanished' (31 Dec, Nellis F20: 5.5 s). 'having it vanish and reappear' (his, 31 Dec). Nothing is laid out any differently for it.
-- While they're gone what's placed and removed goes on in S.aside (place, removeStatic), so the scene is what it should be when they're back
local function isThere(o)
    if o.tow then return not S.driving and Group.getByName(DRIVE_NAME) ~= nil end
    return StaticObject.getByName(o.name) ~= nil
end
local function standsAt(o)                                      -- its middle, and for the truck its ends: { x, z } ..., and how far round them
    local a = S.anchor
    local f, r, h = transform(o, S.layout.side, S.layout.angle)
    if o.tow and S.towPose then f, r, h = S.towPose.f, S.towPose.r, S.towPose.h end
    local list = {}
    for _, e in ipairs(o.tow and { 0, 2.7, -2.7 } or { 0 }) do
        local f1, r1 = f + e * math.cos(math.rad(h or 0)), r + e * math.sin(math.rad(h or 0))
        list[#list + 1] = { a.x + a.fx * f1 + a.rx * r1, a.z + a.fz * f1 + a.rz * r1 }
    end
    return list, o.tow and 1.2 or o.rad or 0.5
end
local function onItsWay(o, t)                                   -- (going by the taxi line it follows, is it going to be over this?)
    local at, rad = standsAt(o)
    for _, q in ipairs(at) do if Cart.offItsWay(t, q[1], q[2]) < math.max(t.T.b.max.z, -t.T.b.min.z) + rad + num('asideGap') then return true end end
    return false
end
local function inItsWay(o, t)                                   -- o, one of ours; t, an aircraft on its way
    local at, rad = standsAt(o)
    if S.aside and S.aside[o.name] then                         -- (gone: not back in front of it either, nor between two of them: 'a pair of jets', 31 Dec)
        return Cart.comesOver(t, at[1][1], at[1][2], rad + 1.5, 105) or Cart.sweeps(t, at[1][1], at[1][2], rad + 1.5, 5)
    end
    for _, q in ipairs(at) do
        local function soon(secs) return Cart.sweeps(t, q[1], q[2], rad + num('asideGap'), secs) end
        if soon(num('asideSecs')) and (soon(num('asideSecs') / 2) or onItsWay(o, t)) then return true end
    end
    if not o.tow or t.top < 2 then return false end
    local x, z = at[1][1], at[1][2]
    -- (2 m wider than its wings: an F-5 stopped for a truck whose middle was 5.7 m off its line, not for one at 7.7, an F-14 at 10.7, not at 12.7)
    if (t.slower > 0.8 or t.v < 1) and Cart.comesOver(t, x, z, 2, 100) then return true end
    -- (stood there for 8 s, and it's within 80 m and 45 deg of where it points: whatever DCS makes of it, that's worth a try)
    if t.still < 8 then return false end
    local dx, dz = x - t.T.p.x, z - t.T.p.z
    return dx * dx + dz * dz < 80 * 80 and dx * math.cos(t.h) + dz * math.sin(t.h) > 0.7 * math.sqrt(dx * dx + dz * dz)
end
Cart.keepWatch = function()
    local sc, clear, patience = S, nil, {}
    if sc.watching then return end
    sc.watching = true
    timer.scheduleFunction(function()
        local a, now = sc.anchor, timer.getTime()
        if sc ~= S or not a or a.taxiing then sc.watching = nil; return nil end
        if S.cartAway then Cart.traffic(150) end                    -- (who's on his way, for when it's asked back)
        if S.driving or S.placing or S.cartAway or not S.layout then return now + 1 end
        local truck, all, who, near = false, false, nil, false
        for _, t in ipairs(Cart.traffic(115)) do
            if t.onWay and t.T.b then
                near = true
                local his = false
                -- (one that still stands there 20 s after they were gone waits for something else)
                local k = patience[t.T.id]
                if t.v > 0.5 then k = nil elseif S.aside then k = k or now end
                patience[t.T.id] = k
                for _, o in ipairs(k and now - k > 20 and {} or objects()) do
                    if (S.aside and S.aside[o.name] or isThere(o)) and inItsWay(o, t) then
                        who = t
                        if o.tow then truck, his = true, true else all = true end
                    end
                end
                if his and not S.aside then for _, o in ipairs(objects()) do if not o.tow and isThere(o) and onItsWay(o, t) then all = true end end end
            end
        end
        if who then
            clear = nil
            if not S.aside or all and not S.asideAll then
                env.info(string.format('GroundCrewCart: %s taxiing at %.0f,%.0f - %s out of its way', who.T.t, who.f, who.r, all and 'the truck, cart and crew' or 'the truck'))
                local list = {}
                for _, o in ipairs(objects()) do if (all or o.tow) and isThere(o) then removeStatic(o.name); list[o.name] = o end end
                for name, o in pairs(S.aside or {}) do list[name] = o end
                S.aside, S.asideAll = list, all
            end
        elseif S.aside then
            clear = clear or now
            if now - clear >= 1 then
                local list = S.aside
                S.aside, S.asideAll, clear = nil, nil, nil
                for _, o in ipairs(objects()) do if list[o.name] then placeChecked(o) end end
                env.info('GroundCrewCart: it has gone by - they are back')
            end
        end
        return now + (near and 0.5 or 1.5)
    end, nil, timer.getTime() + 1)
end

-- Names kept through a swap: fallback figures of the state being placed
local function fallbacksOf(state)
    local keep = {}
    for _, o in ipairs(objects()) do
        if o.state == state and o.fallback then keep[CREW_PREFIX .. o.fallback] = true end
    end
    return keep
end

local function removeState(state, keep)
    for _, o in ipairs(objects()) do
        if o.state == state and not (keep and keep[o.name]) then removeStatic(o.name) end
    end
end

local function removeAll()
    removeState('parked'); removeState('connected'); removeState('always')
end

-- Swap: remove the old state now, place the new one after a delay (a removed static lingers
-- for a moment; a figure placed on the same spot would stand on it). A newer swap or
-- layout attempt cancels an older pending one.
local function later(key, delay, fn)
    local sc = S
    sc.gen[key] = sc.gen[key] + 1
    local myGen = sc.gen[key]
    timer.scheduleFunction(function() if sc == S and myGen == sc.gen[key] then fn() end end, nil, timer.getTime() + delay)
end
local function swap(removeFn, placeFn)
    removeFn()
    later('swap', num('swapDelay'), placeFn)
end

-- Layout ----------------------------------------------------------------------
local function logLayout(a, cors, note)
    local pf, pr = pivot()
    local n = {}
    for _, c in ipairs(cors) do if c.label then n[#n + 1] = c.label end end
    local su = setupName(S.setup or 1)
    env.info(string.format('GroundCrewCart: layout %sside=%s angle=%d pivot=%.2f,%.2f %s%s at %s (neighbours: %s)',
        su and ('setup=' .. su .. ' ') or '', S.layout.side, S.layout.angle, pf, pr,
        S.layout.off and '(crew only)' or (S.layout.clear and 'clear' or string.format('NOT CLEAR (overlap %.1f m)', S.layout.score or 0)),
        note or '', tostring(a.airbase), #n > 0 and table.concat(n, '; ') or 'none'))
end

-- Try candidates in order. Each try places the cart and the movable crew for the current
-- state and checks where they landed:
--   cart above ground (on a roof: no room for it here) - try any other layout;
--   crew on a roof - try a layout turned a little further on the same side (maxRoofSwing,
--   canopies only), else keep the first layout where the cart fitted, roofed crew left out.
-- Tries are roofRetryDelay apart (a removed static lingers for a moment). If the cart fits
-- nowhere, there is no scene.
local function candKey(c) return c.side .. ':' .. c.angle .. ':' .. (c.setup or 1) end

local function cartsOf(state)
    local list = {}
    for _, o in ipairs(objects()) do
        if not o.crew and not o.tow and (o.state == state or o.state == 'always') then list[#list + 1] = o end
    end
    return list
end

-- true if this candidate puts a cart near a spot where a cart already landed on a structure
local function cartNearBad(a, c, carts)
    local d2 = num('roofSkipRadius') ^ 2
    for _, o in ipairs(carts) do
        local f, r = transform(o, c.side, c.angle)
        for _, p in ipairs(a.cartBadPts or {}) do
            if (p.f - f) ^ 2 + (p.r - r) ^ 2 <= d2 then return true end
        end
    end
    return false
end

local function nextCandidate(a, cands, i, mode, base, crew, carts)
    local swing = (a.rule == 'canopy' or a.rule == 'open') and num('maxRoofSwing') or 0
    local state = S.connected and 'connected' or 'parked'
    for j = i + 1, #cands do
        local c = cands[j]
        local cCrew, cCarts = crew, carts
        if (c.setup or 1) ~= (S.setup or 1) then
            cCrew = withSetup(c.setup or 1, function() return movableCrew(state) end)
            cCarts = withSetup(c.setup or 1, function() return cartsOf(state) end)
        end
        if not a.cartBad[candKey(c)] and not cartNearBad(a, c, cCarts) then
            if mode == 'any' then return j end
            if c.side == base.side and (c.setup or 1) == (base.setup or 1)
                and math.abs(c.angle - base.angle) <= swing + 1e-6
                and not knownBad(a, c, cCrew) then return j end
        end
    end
end

-- Under a covered stand everything spawned lands on the roof (a driving vehicle stays on the ground, but a static doesn't). A truck that is
-- the cart then goes outside: across the front of the jet, facing its right (the boom, on the truck's right, towards the jet), further
-- ahead where the roof reaches out (clearOfRoof). The crew by the truck stand in their parked places; the cable doesn't reach (15
-- Dec: better than nothing). As it was placed for the MiG-15 at Nellis, from the nose, the crew relative to the truck: outsideDefault
local function outsidePose(a)
    local d = setting('outsideDefault')
    if S.outside or not setting('drives') or S.mode == 'crew' or S.mode == 'borrowed' or type(d) ~= 'table' then return nil end
    local nose = (S.box and S.box.nose) or a.half or 6
    local F, R, Hd = nose + (d.ahead or 8), d.right or 0, d.heading or 90
    local hr = math.rad(Hd)
    local crew = {}
    for i, c in ipairs(d.crew or {}) do                         -- c.fwd / c.right in the truck's frame
        local c2 = {}
        for k, v in pairs(c) do c2[k] = v end
        c2.fwd = F + (c.fwd or 0) * math.cos(hr) - (c.right or 0) * math.sin(hr)
        c2.right = R + (c.fwd or 0) * math.sin(hr) + (c.right or 0) * math.cos(hr)
        c2.heading = ((c.heading or 0) + Hd) % 360
        crew[i] = c2
    end
    return { fwd = F, right = R, heading = Hd, parkedFwd = false, parkedRight = false, parkedHeading = false,
             maxRotate = 0, maxForward = 0, allowMirror = false, setups = false, crew = #crew > 0 and crew or nil }
end

-- How high DCS puts one of our statics at (f, r) in the jet's frame: put there and taken away again in the same
-- moment. Where there's a roof it stands on top.
Cart.landsAt = function(a, o, f, r, h)
    local name, agl = OWN_PREFIX .. 'RoofTest' .. TAG, 0
    pcall(function()
        Cart.addStaticObject(a.country, { name = name, type = o.type, shape_name = o.shape or nil, category = o.category,
            livery_id = o.livery, x = a.x + a.fx * f + a.rx * r, y = a.z + a.fz * f + a.rz * r, heading = a.hdg + math.rad(h or 0), dead = false })
        local st = StaticObject.getByName(name)
        if st then
            local p = st:getPoint()
            agl = p.y - land.getHeight({ x = p.x, y = p.z })
            st:destroy()
        end
    end)
    Cart.stood(a, f, r, agl)
    return agl
end

-- How high the cart (or its vehicle) stands at a place inside this hangar, once it has been put there: nil if it hasn't, or with `agl`
-- that's how high. Kept from scene to scene. Each place by itself: at Wittstock 40 it's on the roof at 12:30 and on the ground at 11:30.
-- (Its start is always hitched, at the nose; elsewhere only where it's seen to stand on something - 26 Dec. It was tried out with a cart
-- put there and taken away again: that one is still there for a moment, and the next stood on it, 1.8 m up: 139 of 179 trucks outside)
Cart.highAt = function(a, o, f, r, agl)
    S.highAt = S.highAt or {}
    local key = string.format('%.0f,%.0f %s %.1f:%.1f', a.x, a.z, o.tow and 'vehicle' or 'cart', f, r)
    if agl then S.highAt[key] = agl end
    return S.highAt[key]
end

-- The truck outside the roof (S.outside, just made): where the roof reaches further than its place was measured
-- for, further ahead until it is clear, with its arm in and out, and its crew. (Kabul 45 and 120: the tent ends
-- some 19 m ahead of the jet, and the truck stood on it, 6.6 m up, with its arm out - Chain out 02, 24 Dec)
Cart.clearOfRoof = function(a)
    local pose, at, best = S.outside, 0, nil
    local function move(d)                              -- it and its crew, to d m further ahead
        d, at = d - at, d
        pose.fwd = pose.fwd + d
        local moved = pose.crew and {}
        for i, c in ipairs(pose.crew or {}) do
            moved[i] = {}
            for n, v in pairs(c) do moved[i][n] = v end
            moved[i].fwd = c.fwd + d
        end
        pose.crew = moved or nil
        S.objsBy, S.geoBy, S.search, S.setup = nil, nil, nil, nil
    end
    for d = 0, 12, 2 do
        move(d)
        if d == 0 or not Cart.worldBlocked(a, { { pose.fwd, pose.right - 4 }, { pose.fwd, pose.right + 4 } }, { 0, 0 }, 80) then
            local truck, crew = 0, 0
            for _, o in ipairs(objects()) do
                if o.name == PARKED_NAME or o.name == CONNECTED_NAME or o.crew then
                    if Cart.landsAt(a, o, transform(o, 'normal', 0)) > 0.5 then
                        if o.crew then crew = crew + 1 else truck = truck + 1 end
                    end
                end
            end
            if truck == 0 and not best then best = d end
            if truck == 0 and crew == 0 then best = d; break end
        end
    end
    move(best or 0)                                     -- (clear nowhere: where it was, and the scene's own check says no)
    if best and best > 0 then
        env.info(string.format('GroundCrewCart: the roof reaches out over its place - %d m further ahead', best))
    end
end

-- Would a truck inside a shelter stand in its wall? DCS says nothing about walls, but where there's another stand beside this one, there's
-- one half way at the latest, and as far off on the other side, with the jet in the middle (Hatzerim 114, the last of its row: 7.9 m, and
-- the truck reached 9.5). How far to the side it is, if so
Cart.inWall = function(a, f, r, h)
    if a.rule ~= 'shelter' or f > (S.box and S.box.nose or 7) + 2 then return nil end
    local wall
    for _, n in ipairs(a.neighbours or {}) do
        local d = math.abs(n.r) / 2
        if math.abs(n.f) < 8 and d > 4 and d < 15 and (not wall or d < wall) then wall = d end
    end
    for _, u in ipairs(wall and { { 3.4, -1.2 }, { 3.4, 1.2 }, { -4, -1.2 }, { -4, 1.2 } } or {}) do
        if math.abs(r + u[1] * math.sin(h) + u[2] * math.cos(h)) > wall then return wall end
    end
end

local relayout
local function finishNoScene(a, onDone)
    local pose = outsidePose(a)
    if pose then
        removeAll()
        S.outside = pose
        S.objsBy, S.geoBy, S.search, S.setup = nil, nil, nil, nil
        a.cartBad, a.bothOk, a.corKey, a.firstCand = {}, {}, nil, nil
        Cart.clearOfRoof(a)
        env.info(string.format('GroundCrewCart: nothing fits under the roof - the truck goes outside it, across the front at fwd=%.0f', pose.fwd))
        return relayout(true, onDone)
    end
    removeAll()
    a.noScene = true
    env.info('GroundCrewCart: no scene - no room for the cart here (it lands on a structure in every layout tried)')
    if onDone then onDone() end
end

-- a shelter tried with the fallback scene, and no room in front of it: crew only, as before; a
-- hangar the same - the cart inside where its hose reaches (21 Dec), kept only if it doesn't
-- land on the roof (the layout's roof checks; then no scene, as before)
local function shelterNoRoom(a, onDone)
    removeAll()
    a.towOk, a.shelterTry = false, nil
    S.rigid, S.objsBy, S.geoBy, S.search, S.setup = nil, nil, nil, nil, nil
    a.cartBad, a.bothOk, a.corKey, a.firstCand = {}, {}, nil, nil
    env.info('GroundCrewCart: no room in front of the shelter (' .. tostring(a.structure) .. ') for the vehicle - crew only')
    return relayout(true, onDone)
end

local settle
local finish
finish = function(a, cands, cors, idx, onDone)
    if not idx then return finishNoScene(a, onDone) end
    S.layout = cands[idx]
    S.setup = S.layout.setup or 1
    if Cart.useFallback and Cart.useFallback() then
        S.rigid = Cart.fallbackPose()
        if not S.rigid and a.shelterTry then return shelterNoRoom(a, onDone) end
    end
    pcall(Cart.slopeNote, a)
    local state = S.connected and 'connected' or 'parked'
    local left = 0
    for _, o in ipairs(movableCrew(state)) do
        local f, r = transform(o, S.layout.side, S.layout.angle)
        if roofKnown(a, f, r) then left = left + 1 end
    end
    logLayout(a, cors, left > 0 and string.format(' (%d crew left out: roof)', left) or '')
    placeState(state)          -- crew on a known roof are skipped
    placeState('always')
    if S.towRoofRetry then
        S.towRoofRetry, S.noTow = nil, nil
        a.noseTries = (a.noseTries or 0) + 1
        removeAll()
        S.rigid, S.objsBy, S.geoBy, S.search, S.setup = nil, nil, nil, nil, nil
        a.cartBad, a.bothOk, a.corKey, a.firstCand = {}, {}, nil, nil
        env.info('GroundCrewCart: the vehicle would stand on the roof at the nose inside ' .. tostring(a.structure) .. ' - not there')
        return relayout(true, onDone)
    end
    if onDone then onDone() end
end

settle = function(a, cands, cors, i, onDone, tries, cartOk)
    tries = tries or 0
    local state = S.connected and 'connected' or 'parked'
    S.layout = cands[i]
    S.setup = S.layout.setup or 1
    S.rigid = nil
    if Cart.turnOff and a.turnOff == nil and a.rule == 'open' and S.mode == 'full'
       and setting('fallbackScene') ~= 'never' and towVehicle() then
        if (a.fbWait or 0) < 3 and Cart.fallbackNetWait(a) then
            later('settle', 1, function() settle(a, cands, cors, i, onDone, tries, cartOk) end)
            return
        end
        Cart.turnOff(a)
    end
    if Cart.useFallback and Cart.useFallback() then
        -- (it stands along the stand's lead-out taxiway: wait a moment for the lines from the hook)
        if Cart.fallbackNetWait(a) then
            later('settle', 1, function() settle(a, cands, cors, i, onDone, tries, cartOk) end)
            return
        end
        S.rigid = Cart.fallbackPose()                 -- (before anything is placed)
        if not S.rigid and a.turnOff then                          -- (no room on the line: as usual)
            a.turnOff = false
        end
        if not S.rigid and a.shelterTry then return shelterNoRoom(a, onDone) end
    end
    local crew, carts = movableCrew(state), cartsOf(state)
    local function retry(nextI, newCartOk)
        for _, o in ipairs(carts) do removeStatic(o.name) end
        for _, o in ipairs(crew) do removeStatic(o.name) end
        if nextI and tries + 1 < num('maxRoofTries') then
            later('settle', num('roofRetryDelay'), function() settle(a, cands, cors, nextI, onDone, tries + 1, newCartOk) end)
        else
            later('settle', num('roofRetryDelay'), function() finish(a, cands, cors, newCartOk, onDone) end)
        end
    end
    -- a truck with its arm out is another model than with it in, and may stand on what the other doesn't: that one looked at first, and taken
    -- away again. (Hatzerim 114, a MiG-29's: arm in on the ground inside the shelter, arm out in its pillar, 3 m up - 26 Dec)
    if Cart.truckCart() and not S.cartAway and not a.bothOk[candKey(cands[i])] then
        a.bothOk[candKey(cands[i])] = true
        for _, o in ipairs(cartsOf(S.connected and 'parked' or 'connected')) do
            local f, r, h = transform(o, cands[i].side, cands[i].angle)
            local wall = Cart.inWall(a, f, r, math.rad(h))
            local agl = wall and 9 or Cart.landsAt(a, o, f, r, h)
            if agl > 0.5 then
                a.cartBad[candKey(cands[i])] = true
                a.cartBadPts = a.cartBadPts or {}
                a.cartBadPts[#a.cartBadPts + 1] = { f = f, r = r }
                env.info(string.format('GroundCrewCart: %s would stand %s at side=%s angle=%d - trying another layout', o.name,
                    wall and string.format('in the wall %.1f m to the side', wall) or string.format('%.1f m up', agl), cands[i].side, cands[i].angle))
                return retry(nextCandidate(a, cands, i, 'any', nil, crew, carts), cartOk)
            end
        end
        later('settle', num('roofRetryDelay'), function() settle(a, cands, cors, i, onDone, tries, cartOk) end)
        return
    end
    -- the cart first: if it lands on a structure, this layout has no room for it
    for _, o in ipairs(carts) do
        local agl = place(o)
        if agl == 0 and S.cartAway and not Cart.truckCart() and S.placeBad and not (S.rigid and S.rigid.nose) then
            if S.placeBad[candKey(cands[i])] then agl = 9 end        -- (a cart inside, its truck outside: the same)
        elseif agl == 0 and S.cartAway and Cart.truckCart() then
            -- it isn't here yet to see where it lands: the layouts that put it on a roof the last time here; at a
            -- new spot, those under a roof
            if S.placeBad then
                if S.placeBad[candKey(cands[i])] then agl = 9 end
            else
                local f, r = transform(o, S.layout.side, S.layout.angle)
                local cov, _, T = coveredAt(a, f, r)
                if cov and not Cart.openThere(a, { f, r }, T) then agl = 9 end
            end
        end
        if agl and agl > 0.5 and S.rigid and (S.rigid.underRoof or S.rigid.nose) and (a.noseTries or 0) < 6 then
            -- the cart at the nose landed on a roof: not there, then - at the other side of the nose, or the vehicle outside, apart
            local cf, cr = transform(o, S.layout.side, S.layout.angle)
            Cart.highAt(a, o, S.rigid.cartF or cf, S.rigid.cartR or cr, agl)
            a.noseTries = (a.noseTries or 0) + 1
            env.info(string.format('GroundCrewCart: %s landed %.1f m up at the nose - not there', o.name, agl))
            for _, c in ipairs(carts) do removeStatic(c.name) end
            for _, c in ipairs(crew) do removeStatic(c.name) end
            later('settle', num('roofRetryDelay'), function() settle(a, cands, cors, i, onDone, tries, cartOk) end)
            return
        end
        if agl and agl > 0.5 then
            a.cartBad[candKey(cands[i])] = true
            local f, r = transform(o, cands[i].side, cands[i].angle)
            a.cartBadPts = a.cartBadPts or {}
            a.cartBadPts[#a.cartBadPts + 1] = { f = f, r = r }
            env.info(string.format('GroundCrewCart: %s landed %.1f m up at side=%s angle=%d - trying another layout',
                o.name, agl, cands[i].side, cands[i].angle))
            return retry(nextCandidate(a, cands, i, 'any', nil, crew, carts), cartOk)
        end
    end
    cartOk = cartOk or i
    local roofed = 0
    for _, o in ipairs(crew) do
        local agl = place(o)
        if agl and agl > 0.5 then roofed = roofed + 1 end
    end
    if roofed > 0 then
        return retry(nextCandidate(a, cands, i, 'swing', cands[cartOk], crew, carts), cartOk)
    end
    finish(a, cands, cors, i, onDone)
end

relayout = function(initial, onDone)
    local a = getAnchor()
    if not a then return false end
    a.cartBad, a.bothOk = a.cartBad or {}, a.bothOk or {}
    -- types switched off (off = 'why' in GroundCrewCartAircraft.lua), and crew only while that's off
    -- (crewOnlyScenes = false): as in a closed hangar, no scene and nothing held (23 Dec)
    local off = S.override and S.override.off or S.mode == 'crew' and setting('crewOnlyScenes') == false and 'crew only is off (crewOnlyScenes = false)'
    -- (nor on a runway, whatever its engines do: at Batumi the cart stood in front of him, lined up to go - 30 Dec)
    off = off or Cart.onRunway(a) and 'on the runway'
    if off then a.rule = 'hangar' end
    if a.rule == 'hangar' or a.rule == 'carrier' then
        if initial then
            if off then
                env.info('GroundCrewCart: no scene - ' .. tostring(off))
            elseif a.rule == 'carrier' then
                env.info('GroundCrewCart: no scene - on a ship (' .. tostring(a.airbase) .. ')')
            else
                env.info('GroundCrewCart: no scene - parked in a hangar (' .. tostring(a.structure) .. ')')
            end
            if onDone then onDone() end
        end
        return true
    end
    local cors = corridors(a)
    local key = corridorsKey(cors)
    if not initial and (a.noScene or key == a.corKey) then return true end   -- nothing new
    a.corKey = key
    local cands = candidates(a, cors)
    if initial and S.mode == 'crew' then
        -- crew only: fixed positions; say if any reaches into a neighbour's taxi path
        for _, o in ipairs(objects()) do
            for _, c in ipairs(cors) do
                if intrusion(o.f, o.r, o.rad, c) > 0 then
                    env.info(string.format('GroundCrewCart: crew only - %s (%s) at fwd=%.1f right=%.1f is in %s\'s taxi path',
                        o.name, o.state, o.f, o.r, tostring(c.label)))
                end
            end
        end
    end
    if not initial then
        -- re-check: only start again if the taxi-path picture changed (neighbours arrived)
        if candKey(cands[1]) == a.firstCand then return true end
        a.firstCand = candKey(cands[1])
        removeAll()
        later('settle', math.max(num('roofRetryDelay'), 0.01), function() settle(a, cands, cors, 1, onDone) end)
        return true
    end
    a.firstCand = candKey(cands[1])
    -- First setup: wait until mission time runs, so nothing sits on a roof while the
    -- mission is paused at the start screen.
    later('settle', 0.01, function() settle(a, cands, cors, 1, onDone) end)
    return true
end

-- The tow vehicle and where it stands (the jet's frame, after the layout)
local function towObject()
    if S.noTow then return nil end
    for _, o in ipairs(objects()) do
        if o.tow then
            local f, r, h = transform(o, S.layout.side, S.layout.angle)
            if S.towPose then f, r, h = S.towPose.f, S.towPose.r, S.towPose.h end
            return o, f, r, h
        end
    end
end

-- for the other parts
Cart.objects, Cart.geometry, Cart.transform, Cart.intrusion, Cart.removeStatic = objects, geometry, transform, intrusion, removeStatic
Cart.inOwnPath, Cart.placeState, Cart.fallbacksOf, Cart.removeState, Cart.removeAll = inOwnPath, placeState, fallbacksOf, removeState, removeAll
Cart.later, Cart.swap, Cart.relayout, Cart.towObject = later, swap, relayout, towObject
end

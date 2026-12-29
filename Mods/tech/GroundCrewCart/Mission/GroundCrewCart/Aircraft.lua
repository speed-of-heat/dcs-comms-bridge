-- Aircraft.lua - a part of GroundCrewCart.lua
-- What each type of aircraft gets: the whole scene, another type's cart or the crew only; which tow vehicle and which
-- figures, by nation, year and season; which of them are installed.
CommsBridge.cartParts = CommsBridge.cartParts or {}
CommsBridge.cartParts.Aircraft = function(Cart)
local S; Cart.eachScene(function(new) S = new end)
local CREW_PREFIX, TAG, boxOf, env, num, setting = Cart.take('CREW_PREFIX TAG boxOf env num setting')   -- from Basics

-- Its own figures: a value in Settings\GroundCrewCart.lua, or in an aircraft's entry, goes before them
Cart.figures({
    -- A cart's tow vehicle (measured 16 Dec 2026 on the F-5, Ramp Test F-5 Vehicles.miz): parked hitched to the cart, in line with it. Which one comes
    -- when is in the settings (towVehicles)
    tow = {
        hitch = 1.25,          -- the M32 cart's hitch: metres ahead of the cart's origin, on its centreline
        fallback = 'Hummer',   -- if no rule gives an installed one
        -- back = its tow point, metres behind its origin; arc = headings (relative to the cart) at which it can stand hitched
        vehicles = {
            Hummer            = { back = 2.43, arc = { -45, 45 } },
            Land_Rover_109_S3 = { back = 2.61, arc = { -50, 53 } },
            Land_Rover_101_FC = { back = 2.14, arc = { -44, 44 } },
            M92_M151A2        = { back = 1.72, arc = { -38, 40 } },
            FORD150           = { back = 2.73, arc = { -55, 55 } },
        },
        stopShort = 6,         -- DCS stops a vehicle about this far short of its last waypoint: the route ends this far beyond its place
    },
    -- The crew figure; the shape is needed: DCS won't spawn personnel statics without it
    crewType = 'us carrier tech', crewShape = 'carrier_tech_USA',
    -- Where it's warm, a mod's lighter-clothed crew stand in for the carrier techs: a warm map any
    -- time of year, else spring and summer (months; southern maps the other way round). sets are
    -- whole crews in one uniform, never mixed: one is picked at random per mission among those
    -- installed (else carrier techs). Roles: the green who stays, the green who moves (to the
    -- socket), the brown. warmCrew = false in the settings: always carrier techs.
    warmCrew = {
        sets = {
            { name = 'VPC-NATO-MAN 2',                                  -- VPC Airfield Equipment
              stays = { type = 'VPC-NATO-MAN 2', livery = 'man_g' },
              moves = { type = 'VPC-NATO-MAN 2', livery = 'man_b' },
              brown = { type = 'VPC-NATO-MAN 2', livery = 'man_r' } },
            { name = 'VPC-NATO-MAN 4 / 4 v2',
              stays = { type = 'VPC-NATO-MAN 4' },
              moves = { type = 'VPC-NATO-MAN 4' },
              brown = { type = 'VPC-NATO-MAN 4 v2' } },
            { name = 'Massun92 Humans', category = 'Personnel',         -- Massun92-Humans
              -- five characters (one face and outfit each, the same in every pose): each role
              -- gets its own at random; poses per state at random from the lists (16 Dec)
              characters = { 'variation 1', 'variation 2', 'variation 3', 'variation 4', 'variation 5' },
              stays = { parked = { 'M92_Personnel05_PBR', 'M92_Personnel06_PBR', 'M92_Personnel07_PBR' } },
              moves = { parked = { 'M92_Personnel05_PBR', 'M92_Personnel06_PBR', 'M92_Personnel07_PBR' },
                        connected = { 'M92_Personnel01_PBR', 'M92_Personnel02_PBR' } },  -- ear defenders; 02 kneels
              brown = { parked = { 'M92_Personnel05_PBR', 'M92_Personnel06_PBR', 'M92_Personnel07_PBR' },
                        connected = { 'M92_Personnel04_PBR' } },                          -- hands raised
              turn = { M92_Personnel03_PBR = 180, M92_Personnel04_PBR = 180, M92_Personnel05_PBR = 180,
                       M92_Personnel06_PBR = 180, M92_Personnel07_PBR = 180 } },          -- they face the other way
            -- (VPC-NATO-MAN 1 is a carrier tech by another name; MAN 3 has a floppy hat; M92 03 'stop' unused)
        },
        maps = { Nevada = true, PersianGulf = true, Syria = true, SinaiMap = true,
                 Iraq = true, MarianaIslands = true },
        -- DCS's own season for the map and the date, where it says; else by the month
        seasons = { spring = true, summer = true },
        minTemp = 10,                    -- colder than this (C) at the stand: the carrier techs, on the warm maps too
        months = { [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true },
        southern = { Falklands = true },
    },
})

-- What this aircraft type gets (GroundCrewCartAircraft.lua): mode, the entry whose values
-- apply, and a note for the log
local function aircraftMode(typeName, box)
    local A = CommsBridge.config and CommsBridge.config.GroundCrewCartAircraft
    if type(A) ~= 'table' or type(A.types) ~= 'table' then
        return 'full', nil, 'no GroundCrewCartAircraft.lua - F-5E values'
    end
    local function entry(name)
        local e, n = A.types[name], 0
        while type(e) == 'string' and n < 5 do e, n = A.types[e], n + 1 end   -- 'same as' entries
        return type(e) == 'table' and e or nil
    end
    local e = entry(typeName)
    if not e then return 'crew', nil, 'not listed - crew only' end
    if e.off then return 'crew', e, tostring(e.off) end       -- (no scene at all)
    if e.tuned then return 'full', e, 'tuned' end
    if not e.cart then
        return 'crew', e, (e.note and (e.note .. ' - ') or 'starts itself - ') .. 'crew only'
            .. (e.crewOnly and ' (its own crew positions)' or '')
    end
    -- a cart type not tuned yet: the tuned type closest in size, if similar enough
    local tol, best, bestD, noApi = tonumber(A.similarSize) or 0.15, nil, nil, false
    local closest, closestD
    if box then
        for name, t in pairs(A.types) do
            if type(t) == 'table' and t.tuned then
                local ok, d = pcall(function() return Unit.getDescByName(name) end)
                if not ok then noApi = true end
                local b = ok and boxOf(d) or nil
                if b then
                    local ds = math.abs(b.half - box.half) / b.half
                    local dl = math.abs((b.nose + b.tail) - (box.nose + box.tail)) / (b.nose + b.tail)
                    if not closestD or ds + dl < closestD then
                        closest, closestD = string.format('%s span %.1f m, length %.1f m', name, b.half * 2, b.nose + b.tail), ds + dl
                    end
                    if ds <= tol and dl <= tol and (not bestD or ds + dl < bestD) then best, bestD = name, ds + dl end
                end
            end
        end
    end
    if best then return 'borrowed', entry(best), 'cart not tuned - borrows ' .. best .. ' (similar size), no hose' end
    if noApi then return 'crew', e, 'cart not tuned - crew only (tuned types\' sizes unavailable: Unit.getDescByName failed)' end
    return 'crew', e, 'cart not tuned, no tuned type of similar size (closest: ' .. (closest or 'no tuned type sizes found')
        .. ') - crew only'
end

-- A figure that names its own type has no shape unless it names one too (not the carrier tech's)
-- Light-clothed crew: the mods' figures wear T-shirts, so they stand in for the core carrier tech
-- only where it's warm - a warm map, or spring / summer (16 Dec 2026). warmCrew.sets are
-- whole crews in one uniform (never mixed): one set is picked at random per mission among those
-- installed; each names the figure (and shirt) for the green who stays, the green who moves and
-- the brown.
local warmCache, warmSet
local typeAvailable                -- (below: the test spawn)
local function warmHere()
    if warmCache ~= nil then return warmCache end
    local w = setting('warmCrew')
    if type(w) ~= 'table' or type(w.sets) ~= 'table' then warmCache = false; return false end
    local m = env.mission or {}
    local th = tostring(m.theatre or '?')
    local month = m.date and tonumber(m.date.Month)
    local why
    -- DCS's own season on this map, if the hook could tell (CommsBridge.season); else by the month
    local season = CommsBridge.season
    if type(season) ~= 'string' or not ({ summer = 1, winter = 1, spring = 1, autumn = 1 })[season] then season = nil end
    if (w.maps or {})[th] then why = 'a warm map (' .. th .. ')'
    elseif season then
        if (w.seasons or { summer = true, spring = true })[season] then why = 'it\'s ' .. season .. ' (' .. th .. ', month ' .. tostring(month) .. ')' end
    elseif month then
        local mm = month
        if (w.southern or {})[th] then mm = (month + 5) % 12 + 1 end     -- seasons the other way round
        if (w.months or {})[mm] then why = 'the time of year (' .. th .. ', month ' .. month .. ')' end
    end
    -- cold where the jet stands: the carrier techs, whatever the map or the season - until there's a crew
    -- in cold weather gear (23 Dec)
    local cold
    pcall(function()
        if not S.anchor then return end
        local p = { x = S.anchor.x, y = land.getHeight({ x = S.anchor.x, y = S.anchor.z }) + 2, z = S.anchor.z }
        local k = atmosphere.getTemperatureAndPressure(p)
        local c = k and k > 150 and k - 273.15
        if c and why and c < (tonumber(w.minTemp) or 10) then cold = string.format('%.0f C', c); why = nil end
    end)
    warmCache = why ~= nil
    if not warmCache then
        env.info('GroundCrewCart: crew - carrier techs (' .. th .. ', ' .. (season and season .. ', ' or '') .. 'month ' .. tostring(month) .. ': ' .. (cold or 'not warm') .. ')')
    else
        warmCache = why
    end
    return warmCache
end

-- the set for this mission: at random among those whose figures are all installed
local function pickWarmSet()
    if warmSet ~= nil then return warmSet end
    local why = warmHere()
    if not why then warmSet = false; return false end
    if not S.anchor then return nil end                     -- can't check what's installed yet
    local sets = setting('warmCrew').sets
    local order = {}
    for i = 1, #sets do order[i] = i end
    -- seed from a fresh table's address, scrambled (nearby addresses would give nearby seeds)
    pcall(function()
        local x = (tonumber(tostring({}):match('(%x+)$') or '1', 16) or 1) % 2147483647
        for _ = 1, 4 do x = (x * 16807 + 12345) % 2147483647 end
        math.randomseed(x)
        for _ = 1, 5 do math.random() end
    end)
    for i = #order, 2, -1 do local j = math.random(i); order[i], order[j] = order[j], order[i] end
    for _, i in ipairs(order) do
        local set, ok = sets[i], true
        for _, role in ipairs({ 'stays', 'moves', 'brown' }) do
            local f = set[role]
            if not f then ok = false
            elseif f.type then
                if not typeAvailable({ type = f.type, category = f.category or set.category or 'Infantry' }, S.anchor) then ok = false end
            else                                       -- poses per state: every type listed
                for _, st in ipairs({ 'parked', 'connected' }) do
                    for _, t in ipairs(f[st] or {}) do
                        if not typeAvailable({ type = t, category = set.category or 'Infantry' }, S.anchor) then ok = false end
                    end
                end
            end
        end
        if ok then
            warmSet = set
            env.info('GroundCrewCart: crew - ' .. tostring(set.name or i) .. ', light clothes: ' .. why)
            return set
        end
    end
    warmSet = false
    env.info('GroundCrewCart: crew - carrier techs (warm, but no light-clothed crew installed)')
    return false
end

-- A set with characters (e.g. Massun92: liveries 'variation 1'..'5', one face and outfit each,
-- the same in every pose) gives each role its own character at random, kept in every pose, and
-- picks each role's pose per state at random from its list (once per mission). turn: degrees to
-- add for models that face the other way.
local warmPick = {}
local function setChoice(set, role, state)
    local key = role .. '|' .. state
    if warmPick[key] then return warmPick[key] end
    if not warmPick.chars and set.characters then
        local ch = {}
        for i, v in ipairs(set.characters) do ch[i] = v end
        for i = #ch, 2, -1 do local j = math.random(i); ch[i], ch[j] = ch[j], ch[i] end
        warmPick.chars = { stays = ch[1], moves = ch[2], brown = ch[3] }
        env.info(string.format('GroundCrewCart: crew characters - stays %s, moves %s, brown %s',
            tostring(ch[1]), tostring(ch[2]), tostring(ch[3])))
    end
    local f = set[role]
    local list = f[state] or f.parked or {}
    local t = list[math.random(math.max(#list, 1))]
    warmPick[key] = { type = t, livery = warmPick.chars and warmPick.chars[role] }
    return warmPick[key]
end

local function figureFor(c)
    if c.type then return c end                            -- a figure of its own
    local set = pickWarmSet()
    if not set then return c end                           -- too cold, or none installed
    local role = (c.livery == 'brown') and 'brown' or ((c.when == 'always') and 'stays' or 'moves')
    local f = set[role]
    if not f.type then                                     -- poses per state, characters
        local st = (c.when == 'connected') and 'connected' or 'parked'
        local pick = setChoice(set, role, st)
        f = { type = pick.type, livery = pick.livery, category = set.category, turn = (set.turn or {})[pick.type] }
    end
    local c2 = {}
    for k, v in pairs(c) do c2[k] = v end
    c2.type, c2.category, c2.shape, c2.livery = f.type, f.category or set.category or 'Infantry', f.shape, f.livery
    if f.turn then c2.heading = ((c.heading or 0) + f.turn) % 360 end
    c2.otherwise = c.otherwise or { type = setting('crewType'), shape = setting('crewShape'),
                                    category = 'Personnel', livery = c.livery }
    return c2
end

local function crewShapeOf(c)
    if c.type then return c.shape end
    return c.shape or setting('crewShape')
end

local function buildCrewOnly()
    local list, b = {}, S.box or { nose = 7, tail = 7, half = 5 }
    local A = CommsBridge.config and CommsBridge.config.GroundCrewCartAircraft
    -- the type's own crewOnly list (e.g. next to a module's own cart), else the general one
    local positions = (S.override and S.override.crewOnly) or (type(A) == 'table' and A.crewOnly) or {}
    for i, c in ipairs(positions) do
        c = figureFor(c)
        list[#list + 1] = { name = CREW_PREFIX .. i, state = c.when or 'always', type = c.type or setting('crewType'),
            shape = crewShapeOf(c), category = c.category or 'Personnel',
            crew = true, otherwise = c.otherwise,
            f = c.nose and (b.nose + c.nose) or (c.fwd or 0), r = c.wing and (b.half + c.wing) or (c.right or 0),
            h = c.heading or 0, livery = c.livery, rad = num('crewRadius'), fixed = true }
    end
    return list
end

-- A cart's tow vehicle (setting 'tow'; 16 Dec): parked hitched to the cart, in line with
-- it; when power and air go off the crew get in and it takes the cart away. Not for carts that
-- are trucks themselves (drives / driveType), borrowed carts or crew-only scenes.
local function countryName(id)
    local name
    pcall(function() for n, v in pairs(country.id) do if v == id then name = n end end end)
    return name
end
-- Which tow vehicle: the first rule in towVehicles (settings) that fits the mission's year and the jet's
-- country, one of its vehicles at random (those installed), kept for the mission (16 Dec)
local towChosen = {}
local function towVehicle()
    local t = setting('tow')
    local rules = setting('towVehicles')
    if type(t) ~= 'table' or setting('drives') or setting('driveType') or S.mode ~= 'full' or not S.anchor then return nil end
    -- only out in the open: in a shelter or hangar it was put through the walls, and the cart is
    -- just there (it stays on power off - nothing could fetch it). 16 Dec (Normandy)
    -- (and on covered stands, and structures whose entry says tow = true: Nellis SHADER_03, Creech
    -- CANOPY_HUNGAR have room for it - 16 Dec; a vehicle that lands on a roof is left out)
    local rule = S.anchor.rule
    if not (rule == 'open' or rule == 'canopy' or S.anchor.towOk == true) then return nil end
    if S.anchor.towOk == false then return nil end
    local a = S.anchor
    local cn = countryName(a.country) or '?'
    local typ = towChosen[cn]
    if not typ then
        local m = env.mission or {}
        local year = m.date and tonumber(m.date.Year) or 2000
        for _, rule in ipairs(type(rules) == 'table' and rules or {}) do
            local fits = (not rule.countries or rule.countries[cn])
                and (not rule.before or (year and year < rule.before))
                and (not rule.from or (year and year >= rule.from))
                and (not rule.to or (year and year <= rule.to))
            if fits then
                local pool = {}
                for _, v in ipairs(rule.vehicles or {}) do
                    if type((t.vehicles or {})[v]) == 'table' and typeAvailable({ type = v, category = 'Unarmed' }, a) then pool[#pool + 1] = v end
                end
                if #pool > 0 then
                    typ = pool[math.random(#pool)]
                    env.info(string.format('GroundCrewCart: tow vehicle %s (%s, %s; from %s)', typ, cn, tostring(year),
                        table.concat(rule.vehicles, '/')))
                    break
                end
            end
        end
        typ = typ or t.fallback or 'Hummer'
        towChosen[cn] = typ
    end
    local v = type(t.vehicles) == 'table' and t.vehicles[typ]
    if type(v) ~= 'table' then
        env.info('GroundCrewCart: tow vehicle ' .. tostring(typ) .. ' has no entry in tow.vehicles - none')
        return nil
    end
    return { type = typ, back = tonumber(v.back) or 2.5, hitch = tonumber(t.hitch) or 0, rad = tonumber(v.radius) or 3,
             arc = v.arc }
end
-- Is this object type installed? DCS answers getDescByName for any name (tested 15 Dec 2026),
-- so the test is a real spawn: place it out of sight, see whether it exists, take it away.
-- Once per type per mission. Types from mods that aren't installed don't spawn.
local available, probeN = {}, 0
typeAvailable = function(o, a)
    local key = o.type .. '|' .. tostring(o.category)
    if available[key] ~= nil then return available[key] end
    probeN = probeN + 1
    local name = 'CommsBridge_Probe' .. TAG .. '_' .. probeN
    pcall(Cart.addStaticObject, a.country, { name = name, type = o.type, shape_name = o.shape or nil,
        category = o.category, x = a.x + a.fx * -1000, y = a.z + a.fz * -1000, heading = 0, dead = false })
    local st = StaticObject.getByName(name)
    available[key] = st ~= nil
    if st then pcall(function() st:destroy() end) end
    if not st then env.info('GroundCrewCart: ' .. o.type .. ' (' .. tostring(o.category) .. ') is not installed') end
    return available[key]
end

-- Swap in each object's 'otherwise' (or, for crew, the base crew figure) when its type isn't installed;
-- leave out a cart that has none.
local function resolveTypes(list, a)
    local out = {}
    for _, o in ipairs(list) do
        local keep = o
        if not typeAvailable(o, a) then
            local alt = o.otherwise
            if not alt and o.crew then alt = { type = setting('crewType'), shape = setting('crewShape'), category = 'Personnel' } end
            if alt and alt.type then
                keep = {}
                for k, v in pairs(o) do keep[k] = v end
                keep.type, keep.shape, keep.category = alt.type, alt.shape or nil, alt.category or o.category
                keep.livery = alt.livery
                if not typeAvailable(keep, a) then keep = nil end
                if keep then env.info('GroundCrewCart: ' .. o.name .. ' uses ' .. keep.type .. ' instead of ' .. o.type) end
            else
                keep = nil
                env.info('GroundCrewCart: ' .. o.name .. ' left out (' .. o.type .. ' not installed)')
            end
        end
        if keep then out[#out + 1] = keep end
    end
    return out
end

-- for the other parts
Cart.aircraftMode, Cart.figureFor, Cart.crewShapeOf, Cart.buildCrewOnly, Cart.towVehicle = aircraftMode, figureFor, crewShapeOf, buildCrewOnly, towVehicle
Cart.resolveTypes = resolveTypes
end

-- Hook.lua - GroundCrewCart's part on DCS's own side, run by CommsBridge (its hook): what a mission script can't find out for itself is asked for here
-- and sent to the mission, as fields of CommsBridge there: taxiTheatre, taxiIndex, taxiLines, gear, gears, wingtips, season.
--   bridge.root         this mod's folder
--   bridge.log(text)    a line in dcs.log
--   bridge.send(code)   run in the mission's scripting environment; returns ok, err
--                       (after the mission's scripts are loaded, or not: so 'if CommsBridge then' - a mission's own script asks the same to see if it's there)
--   bridge.flag(name)   a user flag of the mission, as a number (nil: can't be read)
-- What this file gives back is called with bridge and gives back: start(config), once the scripts are in the mission; tick(type), once a second, with the player's aircraft type (nil: none yet)
local bridge

-- Airfield taxi networks, from the player's own DCS (MapFiles.lua; none come with the mod, none are stored - 29 Dec): the mission gets the map's airfields
-- at the start; when it wants one's network it sets user flag CommsBridgeTaxiWant to its number there, and the hook reads that airfield's file, a few
-- milliseconds a frame, and sends its lines (CommsBridge.taxiLines[n]). Only the airfield you're at is read, and nothing is kept
local STEP = 3                 -- milliseconds a frame
local files                    -- MapFiles.lua
local taxi = { asked = {}, queue = {} }

local function theatreName()
    local th
    pcall(function() th = DCS.getCurrentMission().mission.theatre end)
    if not th then pcall(function() th = net.dostring_in('server', 'return env.mission.theatre') end) end
    if th == '' then th = nil end
    return th
end

local function sendTaxiIndex()
    local th = theatreName()
    if not th then bridge.log('taxi networks: the map could not be told'); return end
    local t0 = os.clock()
    files = dofile(bridge.root .. 'MapFiles.lua')
    taxi.theatre = th
    -- where DCS has the map's airfield files: it says so with each airfield
    taxi.terrain, taxi.folder = require('terrain'), nil
    for _, a in pairs(taxi.terrain.GetTerrainConfig('Airdromes') or {}) do
        taxi.folder = type(a) == 'table' and tostring(a.roadnet5 or a.roadnet):match('^(.*[/\\])[^/\\]+$') or nil
        if taxi.folder then break end
    end
    local why = 'DCS names no airfield files'
    if taxi.folder then taxi.index, why = files.index(taxi.folder) end
    if not taxi.index then bridge.log('taxi networks: none for ' .. th .. ': ' .. tostring(why)); return end
    local list = {}
    for n, a in ipairs(taxi.index) do list[n] = string.format('{ name = %q, box = { %.0f, %.0f, %.0f, %.0f } }', a.name, a.box[1], a.box[2], a.box[3], a.box[4]) end
    local sok, err = bridge.send('if CommsBridge then CommsBridge.taxiTheatre = ' .. string.format('%q', th)
        .. '; CommsBridge.taxiLines = {}; CommsBridge.taxiIndex = { ' .. table.concat(list, ', ') .. ' } end')
    bridge.log(string.format('taxi networks: %s, %d airfields in %s (%.0f ms)%s', th, #list, taxi.folder, (os.clock() - t0) * 1000,
        sok and '' or ' - not sent: ' .. tostring(err)))
end

local function checkTaxiWant()
    if not taxi.index then return end
    local n = bridge.flag('CommsBridgeTaxiWant')
    n = n and math.floor(n)
    if not n or not taxi.index[n] or taxi.asked[n] then return end
    taxi.asked[n] = true
    taxi.queue[#taxi.queue + 1] = { n = n, name = taxi.index[n].name, path = taxi.index[n].path, ms = 0, steps = 0, most = 0 }
end
-- The stands' names, as the game and the mission editor show them ('G03'): DCS gives them, by the name of the airfield's network
local function standNames(path)
    local out = {}
    for _, s in pairs(taxi.terrain.getStandList((path:gsub('%.rn5$', '.rn4')), { 'FOR_AIRPLANES' }) or {}) do
        local name = tostring(s.name or ''):gsub('%s+', '')
        if name ~= '' and tonumber(s.x) and tonumber(s.y) then out[#out + 1] = string.format('%.0f,%.0f,%s', s.x, s.y, name) end
    end
    return out
end
-- Each frame, while there's an airfield to read
local function readTaxi()
    local q = taxi.queue[1]
    if not q then return end
    local t0 = os.clock()
    local ok, done = pcall(function()
        if q.job then return q.job:step(STEP) end
        local d = files.read(q.path)
        if not d then error('its file is not there', 0) end
        q.job, q.kb = files.job(d), #d / 1024
    end)
    local took = (os.clock() - t0) * 1000
    q.ms, q.steps, q.most = q.ms + took, q.steps + 1, math.max(q.most, took)
    if ok and not done then return end
    table.remove(taxi.queue, 1)
    local text, stands = ok and q.job.lines, 0
    if text then
        local sok, names = pcall(standNames, q.path)
        if sok then stands = #names else bridge.log('taxi networks: no stand names: ' .. tostring(names)); names = {} end
        text = string.format('{ stands = %q,\n', table.concat(names, ' ')) .. text .. ' }'
    end
    local sok, err
    if text then sok, err = bridge.send('if CommsBridge and CommsBridge.taxiLines then CommsBridge.taxiLines[' .. q.n .. '] = ' .. text .. ' end') end
    local note = not ok and tostring(done) or q.job.note or not text and 'no lines in it' or nil
    bridge.log(string.format('taxi networks: %s airfield %d, %s: %s (%.0f KB read, %.0f ms in %d steps, the longest %.0f ms)%s', taxi.theatre, q.n, q.name,
        sok and string.format('sent, %.0f KB, %d stand names', #text / 1024, stands) or 'nothing sent' .. (err and ': ' .. tostring(err) or ''), q.kb or 0, q.ms, q.steps, q.most, note and ' - ' .. note or ''))
end

-- Where the player's aircraft has its wheels, from DCS's own unit data (main_gear_pos, nose_gear_pos:
-- metres ahead, up, right of its origin): the cart's hose is laid clear of them (23 Dec). Asked for
-- once per aircraft type; nothing sent if DCS doesn't say
local gear = { type = nil, tried = {} }
local function gearOf(ty)
    local out, how = {}, nil
    local function take(src, get)
        for _, k in ipairs({ 'main_gear_pos', 'nose_gear_pos', 'main_gear_wheel_diameter' }) do
            if out[k] == nil then
                local ok, v = pcall(get, k)
                if ok and v ~= nil and v ~= '' then
                    if type(v) == 'string' and k:find('pos') then
                        local n = {}
                        for x in v:gmatch('-?%d+%.?%d*') do n[#n + 1] = tonumber(x) end
                        v = #n >= 3 and n or nil
                    end
                    if v ~= nil then out[k] = v; how = how or src end
                end
            end
        end
    end
    take('unit attribute', function(k) return DCS.getUnitTypeAttribute(ty, k) end)
    if not out.main_gear_pos then
        take('unit database', function(k) return require('me_db_api').unit_by_type[ty][k] end)
    end
    return out, how
end
local function checkGear(ty)
    if not ty or ty == gear.type then return end
    gear.type = ty
    local g, how = gearOf(ty)
    local m, n = g.main_gear_pos, g.nose_gear_pos
    if type(m) ~= 'table' or not tonumber(m[1]) or not tonumber(m[3]) then
        bridge.log('wheels of ' .. ty .. ': DCS does not say (' .. type(m) .. ')')
        return
    end
    local text = string.format('{ type = %q, mainF = %.3f, mainR = %.3f, wheel = %.3f', ty, m[1], math.abs(m[3]), tonumber(g.main_gear_wheel_diameter) or 0.6)
    if type(n) == 'table' and tonumber(n[1]) then text = text .. string.format(', noseF = %.3f', n[1]) end
    text = text .. ' }'
    local sok, err = bridge.send('if CommsBridge then CommsBridge.gear = ' .. text .. ' end')
    bridge.log('wheels: ' .. text .. ' (' .. tostring(how) .. ')' .. (sok and '' or ' - not sent: ' .. tostring(err)))
end

-- The same for every type in GroundCrewCartAircraft.lua, at the start: the first layout has to know (the player's own came a second later), and so do the
-- jets of a test mission (the Sabre's hose through its nose wheel wasn't seen there - 28 Dec)
local function sendGears(all)
    local types = type(all) == 'table' and type(all.types) == 'table' and all.types or {}
    local list = {}
    for ty in pairs(types) do
        local ok, g = pcall(gearOf, ty)
        local m, n = ok and g.main_gear_pos, ok and g.nose_gear_pos
        if type(m) == 'table' and tonumber(m[1]) and tonumber(m[3]) then
            list[#list + 1] = string.format('[%q] = { type = %q, mainF = %.3f, mainR = %.3f, wheel = %.3f%s }', ty, ty, m[1], math.abs(m[3]), tonumber(g.main_gear_wheel_diameter) or 0.6,
                type(n) == 'table' and tonumber(n[1]) and string.format(', noseF = %.3f', n[1]) or '')
        end
    end
    table.sort(list)
    local sok, err = true, nil
    if #list > 0 then sok, err = bridge.send('if CommsBridge then CommsBridge.gears = { ' .. table.concat(list, ', ') .. ' } end') end
    bridge.log(string.format('wheels: %d types%s', #list, sok and '' or ' - not sent: ' .. tostring(err)))
end

-- Where the wingtips are, m ahead and to the side of an aircraft's origin, for the types in GroundCrewCartAircraft.lua: a script only gets a
-- box, as wide as the wings right up to the nose. With them the jet's outline is straight from its nose to its wingtips (26 Dec)
local function sendWingtips(all)
    local types = type(all) == 'table' and type(all.types) == 'table' and all.types or {}
    local list, none = {}, {}
    for ty in pairs(types) do
        local p
        for _, get in ipairs({ function() return DCS.getUnitTypeAttribute(ty, 'wing_tip_pos') end,
                               function() return require('me_db_api').unit_by_type[ty].wing_tip_pos end }) do
            local ok, v = pcall(get)
            if ok and type(v) == 'string' then
                local n = {}
                for x in v:gmatch('-?%d+%.?%d*') do n[#n + 1] = tonumber(x) end
                v = n
            end
            if ok and type(v) == 'table' and tonumber(v[1]) and tonumber(v[3]) then p = v; break end
        end
        if p then list[#list + 1] = string.format('[%q] = { %.2f, %.2f }', ty, p[1], math.abs(p[3])) else none[#none + 1] = ty end
    end
    table.sort(list); table.sort(none)
    local sok, err = true, nil
    if #list > 0 then sok, err = bridge.send('if CommsBridge then CommsBridge.wingtips = { ' .. table.concat(list, ', ') .. ' } end') end
    bridge.log(string.format('wingtips: %d types: %s%s%s', #list, table.concat(list, ', '), #none > 0 and ' - DCS does not say: ' .. table.concat(none, ', ') or '',
        sok and '' or ' - not sent: ' .. tostring(err)))
end

-- The season DCS has on this map on the mission's date ('summer', 'winter', 'spring', 'autumn'), for the
-- crew's clothes: the map's own, as the mission editor asks for its vehicles' paint (me_static.lua) - its
-- winter is as long as the map says, and the right way round south of the equator (23 Dec).
-- Nothing sent if DCS doesn't say: the mission goes by the month, as before
local function sendSeason()
    local d, ok, s
    pcall(function() d = DCS.getCurrentMission().mission.date end)
    if type(d) ~= 'table' or not d.Month then bridge.log('season: the mission has no date'); return end
    ok, s = pcall(function() return require('terrain').getTechSkinByDate(d.Day or 1, d.Month) end)
    s = ok and type(s) == 'string' and s:lower():match('^%a+$') or nil
    if not s then bridge.log(string.format('season: DCS does not say (day %s, month %s)', tostring(d.Day), tostring(d.Month))); return end
    local sok, err = bridge.send('if CommsBridge then CommsBridge.season = ' .. string.format('%q', s) .. ' end')
    bridge.log(string.format('season: %s (day %s, month %s)%s', s, tostring(d.Day), tostring(d.Month), sok and '' or ' - not sent: ' .. tostring(err)))
end

return function(b)
    bridge = b
    return {
        start = function(config)
            gear.type = nil
            local ok, err = pcall(sendTaxiIndex)                               -- (without them the cart does as it does where a map has none)
            if not ok then taxi.index = nil; bridge.log('taxi networks: ' .. tostring(err)) end
            sendSeason(); pcall(sendWingtips, config.GroundCrewCartAircraft); pcall(sendGears, config.GroundCrewCartAircraft)
        end,
        tick = function(ty) checkTaxiWant(); checkGear(ty) end,
        frame = readTaxi,
    }
end

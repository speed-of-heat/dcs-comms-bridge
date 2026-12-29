-- CommsBridge.lua (bridge)
-- Saved Games\DCS.openbeta\Mods\tech\CommsBridge\CommsBridge.lua
-- Loaded by the stub Saved Games\DCS.openbeta\Scripts\Hooks\CommsBridge.lua
--
-- A general bridge from DCS's comms menu to mission scripts. At mission start it loads the
-- mission API (Mission\CommsBridge.lua) and the scripts of its add-ons - other mods in Mods\tech with
-- a CommsBridgeAddon.lua (GroundCrewCart is one; docs/ADDONS.md) - into missions that ask for them - a trigger zone named CommsBridge, or a MISSION START script setting
-- CommsBridgeMission - or into every single-player mission with missions = 'all'.
-- Missions that load their own copies (DO SCRIPT FILE) keep them.
--
-- How it works:
--   * The comms panel (RadioCommandDialogsPanel) lives in the 'server' Lua state.
--     A wrapper on its onMsgStart queues every radio message (id, name, sender,
--     receiver, subtitle text).
--   * This hook (GUI state) drains that queue once a second.
--   * If there are messages, it calls CommsBridge.dispatch(...) in the mission
--     scripting environment (via a_do_script) - only if the mission defined it.
--   * Settings - Settings\Mission\*.lua here, Settings\*.lua of an add-on - reach the mission as
--     CommsBridge.config.<FileName> at mission start. With liveSettings = true they are
--     also watched while flying, and a changed file is sent again (features rebuild).
-- Single player / host only. Log tag: COMMSBRIDGE

local TAG = 'COMMSBRIDGE'
local ROOT = lfs.writedir() .. 'Mods/tech/CommsBridge/'
local POLL_INTERVAL = 1.0  -- seconds between queue checks

local function L(msg)
    local ok = pcall(function() log.write(TAG, log.INFO, msg) end)
    if not ok then pcall(net.log, TAG .. ': ' .. msg) end
end

----------------------------------------------------------------------------------------
-- 'server' state: wrap the comms panel and queue messages as Lua table literals
local SERVER_INSTALL = [==[
local P = (package and package.loaded and package.loaded['RadioCommandDialogsPanel']) or RadioCommandDialogsPanel
if type(P) ~= 'table' then return 'absent' end
__COMMSBRIDGE_Q = __COMMSBRIDGE_Q or {}
function __COMMSBRIDGE_drain(now)
    if __COMMSBRIDGE_powerTick then pcall(__COMMSBRIDGE_powerTick, now) end
    local q = __COMMSBRIDGE_Q
    if #q == 0 then return '' end
    __COMMSBRIDGE_Q = {}
    return table.concat(q, ',')
end
if rawget(P, '__commsbridge') then return 'already' end
local names = {}
if type(Message) == 'table' then
    for k, v in pairs(Message) do if type(v) == 'number' then names[v] = k end end
end
local function cid(c)
    if c == nil then return 'nil' end
    local ok, v = pcall(function() return c:tonumber() end)
    return ok and tostring(v) or 'nil'
end
local orig = P.onMsgStart
if type(orig) ~= 'function' then return 'no onMsgStart' end
P.onMsgStart = function(...)
    local m, _, text = ...
    pcall(function()
        local ev = m:getEvent()
        table.insert(__COMMSBRIDGE_Q, string.format('{id=%d,name=%q,sender=%s,receiver=%s,text=%q}',
            ev, names[ev] or '', cid(m:getSender()), cid(m:getReceiver()), tostring(text or '')))
    end)
    return orig(...)
end
rawset(P, '__commsbridge', true)
return 'wrapped'
]==]

local SERVER_DRAIN = "return __COMMSBRIDGE_drain and __COMMSBRIDGE_drain(%.3f) or ''"

-- 'server' state: holding ground power and air requests until the truck is in place.
-- The comms menu (and VAICOM) send every request through the player's communicator,
-- data.pComm:sendRawMessage(command, parameters); its method is wrapped (checked 16 Dec 2026:
-- the communicator is a Lua table and its method table can be written). A ground power or air
-- ON request (wMsgLeaderGroundToggleElecPower / ...ToggleAir, {true}) is held while the mission's
-- user flag CommsBridge<Power|Air>Hold is 1 (GroundCrewCart, say, sets it when that request would bring
-- a truck driving in, or one is on its way), and the mission is told (CommsBridgeHeld, kind).
-- The crew answer 'copy' on the radio. It is sent on when the mission sets
-- CommsBridge<Power|Air>Release to its number - the truck is in place, or no truck came after
-- all - or if the mission doesn't take it up within ACK seconds, or after LIMIT seconds whatever
-- happens. OFF always goes straight through and drops a held request (CommsBridgeHeldCancelled).
-- The mission can drop one itself (CommsBridge<Power|Air>Drop to its number): it was switched
-- off again before the truck came.
local SERVER_POWER = [==[
local P = (package and package.loaded and package.loaded['RadioCommandDialogsPanel']) or RadioCommandDialogsPanel
if type(P) ~= 'table' then return 'absent' end
local POWER = Message and Message.wMsgLeaderGroundToggleElecPower
if not POWER then return 'no power message id' end
local AIR = Message.wMsgLeaderGroundToggleAir
local KIND = { [POWER] = 'power' }
if AIR then KIND[AIR] = 'air' end
local FLAG = { power = 'Power', air = 'Air' }
local SAY = { power = 'ground power requested', air = 'ground air requested' }
local ACK, LIMIT = 5, 300
__COMMSBRIDGE_Q = __COMMSBRIDGE_Q or {}
__COMMSBRIDGE_holdN = __COMMSBRIDGE_holdN or 0
__COMMSBRIDGE_held = {}                  -- a new mission: nothing held
__COMMSBRIDGE_wrapLogged = nil
local function q(name, id, kind, text)
    table.insert(__COMMSBRIDGE_Q, string.format('{id=-1,name=%q,hold=%d,kind=%q,text=%q}', name, id or 0,
        tostring(kind or ''), tostring(text or '')))
end
local function flag(n)
    local ok, v = pcall(function() return trigger.misc.getUserFlag(n) end)
    return ok and tonumber(v) or nil
end
local function playerComm()
    local ok, c = pcall(P.getDataParameter, 'pComm')
    if ok then return c end
    return nil
end
-- The ground crew answer a held request: DCS's own crew 'copy' (wMsgGroundCrewCopy, their
-- recorded voice), sent from the player's communicator; speech.make (which builds a message's
-- sound files and subtitle) is wrapped to add what was asked for to the subtitle.
-- Tested 16 Dec 2026: DCS plays it in the crew's voice ('Speech/ENG/Common/Ground Crew/',
-- Messages/copy) with the subtitle 'Ground Crew: copy, ground power requested'.
local function wrapSpeech()
    local sp = (package and package.loaded and package.loaded['speech']) or speech
    if type(sp) ~= 'table' or type(sp.make) ~= 'function' or rawget(sp, '__commsbridge') then return end
    local orig = sp.make
    sp.make = function(message, ...)
        local r = orig(message, ...)
        pcall(function()
            local say = __COMMSBRIDGE_say
            if say and message.event == Message.wMsgGroundCrewCopy and type(r) == 'table' and os.clock() - say.t < 5 then
                __COMMSBRIDGE_say = nil
                r.subtitle = tostring(r.subtitle or '') .. ', ' .. say.text
            end
        end)
        return r
    end
    rawset(sp, '__commsbridge', true)
end
local function crewCopy(c, text)
    local M = Message
    if not (M.wMsgGroundCrewCopy and M.type and M.playMode) then return 'no copy message' end
    __COMMSBRIDGE_say = { text = text, t = os.clock() }
    local ok, err = pcall(function()
        c:sendMessage({ type = M.type.TYPE_CONSTRUCTABLE, playMode = M.playMode.PLAY_MODE_LIMITED_DURATION,
                        event = M.wMsgGroundCrewCopy, parameters = {} })
    end)
    return ok and 'crew copy sent' or ('crew copy failed: ' .. tostring(err))
end
local function same(a, b)
    if a == nil or b == nil then return false end
    local ok, r = pcall(function() return a == b end)
    return ok and r
end
function __COMMSBRIDGE_onSupply(self, cmd, params)
    local kind = KIND[cmd]
    if not kind then return 'pass' end
    local on = params[1]
    local h = __COMMSBRIDGE_held[kind]
    if on == false then
        if h then __COMMSBRIDGE_held[kind] = nil; q('CommsBridgeHeldCancelled', h.id, kind, kind .. ' off asked for') end
        return 'pass'
    end
    if on ~= true then
        if not __COMMSBRIDGE_oddLogged then
            __COMMSBRIDGE_oddLogged = true
            q('CommsBridgeHoldOdd', 0, kind, 'request parameter ' .. tostring(on) .. ' - passed on')
        end
        return 'pass'
    end
    if h then return 'hold' end          -- asked again while held: the one request goes on later
    if flag('CommsBridge' .. FLAG[kind] .. 'Hold') ~= 1 then return 'pass' end
    if not same(self, playerComm()) then return 'pass' end
    __COMMSBRIDGE_holdN = __COMMSBRIDGE_holdN + 1
    __COMMSBRIDGE_held[kind] = { id = __COMMSBRIDGE_holdN, comm = self, cmd = cmd, params = params, t = __COMMSBRIDGE_now }
    q('CommsBridgeHeld', __COMMSBRIDGE_holdN, kind, kind .. ' asked for - held for the truck; ' .. crewCopy(self, SAY[kind]))
    return 'hold'
end
local function wrap()
    local c = playerComm()
    if c == nil then return nil end
    local mt = getmetatable(c)
    if type(mt) ~= 'table' then return 'no metatable' end
    local idx = rawget(mt, '__index')
    if type(idx) ~= 'table' then return 'no method table' end
    if rawget(idx, '__commsbridgeSend') then return 'already wrapped' end
    local orig = rawget(idx, 'sendRawMessage')
    if type(orig) ~= 'function' then return 'no sendRawMessage' end
    local ok, err = pcall(rawset, idx, 'sendRawMessage', function(self, cmd, params, ...)
        if KIND[cmd] and type(params) == 'table' and __COMMSBRIDGE_onSupply then
            local okp, r = pcall(__COMMSBRIDGE_onSupply, self, cmd, params)
            if okp and r == 'hold' then return end
        end
        return orig(self, cmd, params, ...)
    end)
    if not ok then return 'could not wrap: ' .. tostring(err) end
    rawset(idx, '__commsbridgeSend', orig)
    return 'wrapped'
end
local function tickOne(kind, h, now)
    h.t = h.t or now
    local F = FLAG[kind]
    local why
    if flag('CommsBridge' .. F .. 'Drop') == h.id then
        -- the mission drops it: switched off again before the truck came (20 Dec - the OFF
        -- didn't come through here, so the held ON was sent on and the power came on)
        __COMMSBRIDGE_held[kind] = nil
        q('CommsBridgeDropped', h.id, kind, string.format('dropped by the mission after %.1f s', now - h.t))
        return
    end
    if flag('CommsBridge' .. F .. 'Release') == h.id then why = 'released by the mission'
    else
        if not h.ack and flag('CommsBridge' .. F .. 'Ack') == h.id then h.ack = true end
        if not h.ack and now - h.t > ACK then why = 'the mission did not take it up'
        elseif now - h.t > LIMIT then why = 'held too long' end
    end
    if not why then return end
    __COMMSBRIDGE_held[kind] = nil
    local c = playerComm()
    local mt = c ~= nil and getmetatable(c)
    local idx = type(mt) == 'table' and rawget(mt, '__index')
    local send = type(idx) == 'table' and rawget(idx, '__commsbridgeSend')
    if send and same(c, h.comm) then
        local ok, err = pcall(send, h.comm, h.cmd, h.params)
        q('CommsBridgeReleased', h.id, kind, string.format('%s after %.1f s%s', why, now - h.t, ok and '' or (' - send failed: ' .. tostring(err))))
    else
        q('CommsBridgeDropped', h.id, kind, why .. ' - no longer in that jet')
    end
end
function __COMMSBRIDGE_powerTick(now)
    __COMMSBRIDGE_now = now
    pcall(wrapSpeech)
    if not __COMMSBRIDGE_wrapLogged then
        local w = wrap()
        if w then
            __COMMSBRIDGE_wrapLogged = true
            q('CommsBridgeHoldWrap', 0, '', w .. (flag('CommsBridgePowerHold') and '' or ' - mission flags unreadable, nothing will be held'))
        end
    end
    for _, kind in ipairs({ 'power', 'air' }) do
        local h = __COMMSBRIDGE_held[kind]
        if h then tickOne(kind, h, now) end
    end
end
return 'ready'
]==]


-- One-time dump of every message name/id for the catalogue
local SERVER_DUMP = [==[
local out = {}
for k, v in pairs(Message or {}) do
    if type(v) == 'number' then out[#out + 1] = k .. ',' .. v end
end
table.sort(out)
return table.concat(out, '\n')
]==]

----------------------------------------------------------------------------------------
-- Settings
local PERF, LOGMSG, MISSIONS, FEATURES, LIVE = false, false, 'marked', {}, false
local LIVE_INTERVAL = 2.0  -- seconds between settings-file checks (liveSettings = true)
local clientSession = false   -- multiplayer client: no mission to send to
local addons = {}          -- (findAddons)

-- DCS Options > Special > CommsBridge (Options\optionsDb.lua). DCS keeps the values in
-- Config\options.lua under plugins["CommsBridge"]; an add-on's page has its own there. nil when DCS's options can't be read.
local function dcsOptions()
    local OD = rawget(_G, 'OptionsData')
    if not OD then
        local ok, m = pcall(require, 'Options.Data')
        if ok and type(m) == 'table' then OD = m end
    end
    if not (OD and type(OD.getPlugin) == 'function') then return nil end
    return function(plugin, key)
        local ok, v = pcall(OD.getPlugin, plugin, key)
        if ok then return v end
        return nil
    end
end

local OPTIONS_IN = {}      -- { [settings file] = { [field] = value } }: what an add-on's options page says, put into its settings
local function loadHookSettings()
    local ok, t = pcall(dofile, ROOT .. 'Settings/CommsBridgeSettings.lua')
    if not (ok and type(t) == 'table') then t = {} end
    t.features = type(t.features) == 'table' and t.features or {}
    -- The options page wins; the settings file is the fallback if DCS's options can't be read.
    local opt, used = dcsOptions(), {}
    OPTIONS_IN = {}
    if opt then
        local function take(key, apply)
            local v = opt('CommsBridge', key)
            if v ~= nil then apply(v); used[#used + 1] = key .. '=' .. tostring(v) end
        end
        take('cbMissions',       function(v) v = tonumber(v); t.missions = v == 1 and 'all' or v == 2 and 'off' or 'marked' end)
        take('cbLogMessages',    function(v) t.logMessages = v == true end)
        take('cbPerf',           function(v) t.perf = v == true end)
        take('cbLiveSettings',   function(v) t.liveSettings = v == true end)
    end
    L(#used > 0 and ('options (Special > CommsBridge): ' .. table.concat(used, ' '))
        or (opt and 'options: none saved yet - using CommsBridgeSettings.lua and defaults'
                or 'options: DCS options not readable - using CommsBridgeSettings.lua'))
    PERF     = t.perf == true
    LOGMSG   = t.logMessages == true
    MISSIONS = (t.missions == 'all' or t.missions == 'off') and t.missions or 'marked'
    LIVE     = t.liveSettings == true
    -- the add-ons': their own pages
    FEATURES = {}
    for _, a in ipairs(addons) do
        local said = {}
        local function ask(key)
            local v
            if opt and a.options and key then v = opt(a.options, key) end
            if v ~= nil then said[#said + 1] = key .. '=' .. tostring(v) end
            return v
        end
        for _, f in ipairs(a.features) do
            local v = ask(f.option)
            if v == nil then v = t.features[f.name] end
            if v == nil then v = f.on end
            FEATURES[f.name] = v == true
        end
        for file, fields in pairs(type(a.settings) == 'table' and a.settings or {}) do
            for field, key in pairs(fields) do
                local v = ask(key)
                if v ~= nil then OPTIONS_IN[file] = OPTIONS_IN[file] or {}; OPTIONS_IN[file][field] = v end
            end
        end
        if #said > 0 then L('options (Special > ' .. a.options .. '): ' .. table.concat(said, ' ')) end
    end
end

-- Options that live in a mission settings file (applied wherever that file is read)
local function applyOptions(name, t)
    for field, v in pairs(type(t) == 'table' and OPTIONS_IN[name] or {}) do t[field] = v end
    return t
end

-- Serialise a plain table (numbers/strings/booleans/nested tables) to Lua source
local function ser(v)
    local t = type(v)
    if t == 'number' or t == 'boolean' then return tostring(v)
    elseif t == 'string' then return string.format('%q', v)
    elseif t == 'table' then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return a < b end
            return type(a) == 'number'
        end)
        local parts = {}
        for _, k in ipairs(keys) do
            local key = type(k) == 'string' and string.format('[%q]', k) or ('[' .. tostring(k) .. ']')
            parts[#parts + 1] = key .. '=' .. ser(v[k])
        end
        return '{' .. table.concat(parts, ',') .. '}'
    end
    return 'nil'
end

-- Every settings file there is: { name, path }. An add-on's Settings\<Name>.lua, then our own Settings\Mission\<Name>.lua; of two with one name the
-- first (so what an update from before the add-ons left behind here does no harm)
local function settingsFiles()
    local list, taken = {}, {}
    local function from(dir)
        if lfs.attributes(dir, 'mode') ~= 'directory' then return end
        for f in lfs.dir(dir) do
            local name = f:match('^(.+)%.lua$')
            if name and not taken[name] then
                taken[name] = true
                list[#list + 1] = { name = name, path = dir .. '/' .. f }
            end
        end
    end
    for _, a in ipairs(addons) do from(a.root .. 'Settings') end
    from(ROOT .. 'Settings/Mission')
    return list
end

-- Read them all (each returns a table) -> { Name = table }
local function loadMissionConfig()
    local cfg = {}
    for _, f in ipairs(settingsFiles()) do
        local ok, t = pcall(dofile, f.path)
        if ok and type(t) == 'table' then cfg[f.name] = applyOptions(f.name, t)
        else L('config ' .. f.name .. '.lua not loaded: ' .. tostring(t)) end
    end
    return cfg
end

----------------------------------------------------------------------------------------
-- Into the mission scripting environment: did it run, and what DCS said if not (it raises no error when it won't: its answer has false after it).
-- By way of 'mission', the mission file's own environment, and its a_do_script. A paid campaign's missions come encrypted and have no 'mission'
-- ('Invalid state name'; 29 Dec: missions of four campaigns). For those it's sent straight to 'scripting', which DCS names among those a hook can
-- address. It has all the script needs, and it isn't the one a_do_script runs things in (after a campaign a normal mission's a_do_script saw nothing of
-- what was left there), but the same as 'server', where the comms menu is. Not there either: nothing of ours runs in the mission, and ground power is
-- DCS's own (a request is only held where our script in the mission asks for it)
local direct, shut = false, false                -- in this mission: straight to 'scripting'; nothing takes scripts (said once, then no more is sent)
local function noSuchState(res) return res == nil or tostring(res):find('Invalid state name', 1, true) ~= nil end
local function whichWay()
    local ok, res, ran = pcall(net.dostring_in, 'mission', "return 'here'")
    direct, shut = ok and ran == false and noSuchState(res), false
end
local function inMission(code)
    if shut then return false, 'this mission takes no scripts' end
    if not direct then
        local ok, res, ran = pcall(net.dostring_in, 'mission', 'a_do_script(' .. string.format('%q', code) .. ')')
        return ok and ran ~= false, res
    end
    local ok, res, ran = pcall(net.dostring_in, 'scripting', code .. "\nreturn 'done'")
    if ok and ran ~= false and res == 'done' then return true end
    shut = ok and noSuchState(res)
    return false, res
end
-- That way the environment isn't a new one for each mission: what was loaded for the last one is still there, and running (29 Dec: F-5E ACM's cart
-- was still at it when Speed & Angels began). So what's sent straight there can be stopped (LOADER, CommsBridge.stop), and is as the mission ends; if that
-- didn't come through, as the next one starts, whatever that is
local running = false
local function stopLast()
    if not running then return end
    local ok, res = pcall(net.dostring_in, 'scripting', "if type(CommsBridge) == 'table' and CommsBridge.stop then return CommsBridge.stop() end return 'nothing there'")
    running = not (ok and (res == 'stopped' or res == 'nothing there'))
    L('the scripts of that campaign mission: ' .. tostring(res))
end
-- A radio message on to it (only if the mission opted in)
local function dispatch(payload)
    if shut then return end
    local ok, err = inMission('if CommsBridge and CommsBridge.dispatch then CommsBridge.dispatch({' .. payload .. '}) end')
    if not ok then L('dispatch failed: ' .. tostring(err)) end
end

----------------------------------------------------------------------------------------
-- Loading the mission scripts. One a_do_script at simulation start carries the settings, the
-- script sources and the loader below; the loader decides in the mission (where the zone and
-- CommsBridgeMission can be seen), then compiles and runs the API and the chosen features.
-- Measured: a 36 KB script arrives intact and takes ~3 ms to send, once.
local LOADER = [==[
local function say(s) env.info('CommsBridge: ' .. s) end
local ok, err = pcall(function()
    if CommsBridge and CommsBridge.stop then CommsBridge.stop() end        -- (the last mission's, still there: see stopLast)
    if CommsBridge and CommsBridge.on then                                 -- (without it it's no copy, only something sent on before this)
        CommsBridge.config = CommsBridge.config or {}
        for k, v in pairs(P.config) do
            if CommsBridge.setConfig then CommsBridge.setConfig(k, v) else CommsBridge.config[k] = v end
        end
        say('this mission loads its own copy (DO SCRIPT FILE), kept, settings sent - remove those triggers to use the current scripts')
        return
    end
    local function flag(v)
        if v == nil then return nil end
        if type(v) == 'boolean' then return v end
        if type(v) == 'number' then return v ~= 0 end
        v = string.lower(tostring(v))
        return not (v == 'off' or v == 'false' or v == 'no' or v == '0')
    end
    -- the mission's choice: CommsBridgeMission (script), then a trigger zone named CommsBridge
    local script = CommsBridgeMission
    local zone = trigger.misc.getZone('CommsBridge') ~= nil
    local props = {}
    if zone then
        pcall(function()
            for _, z in ipairs(env.mission.triggers.zones) do
                if z.name == 'CommsBridge' then
                    for _, p in ipairs(z.properties or {}) do props[p.key] = p.value end
                end
            end
        end)
    end
    local on, how
    if script ~= nil then on, how = script ~= false, 'CommsBridgeMission'
    elseif zone then on, how = flag(props.enabled) ~= false, 'trigger zone'
    else on, how = P.default == 'all', "missions = 'all'" end
    if not on then
        if script ~= nil or zone then say('switched off by this mission (' .. how .. ')')
        else say("not loaded: no CommsBridge trigger zone or CommsBridgeMission (missions = 'marked')") end
        return
    end
    local function want(name)
        local v
        if type(script) == 'table' then v = flag(script[name]) end
        if v == nil then v = flag(props[name]) end
        if v == nil then v = P.features[name] end
        return v
    end
    CommsBridge = { config = P.config }
    -- An environment that outlives the mission (P.direct): all that's loaded gets a timer and a world of its own, which it loses when it's stopped
    local scope
    if P.direct then
        local over, handlers = false, {}
        scope = setmetatable({
            timer = setmetatable({ scheduleFunction = function(fn, arg, at)
                return timer.scheduleFunction(function(a, t) if over then return nil end return fn(a, t) end, arg, at)
            end }, { __index = timer }),
            world = setmetatable({ addEventHandler = function(h)
                local mine = { onEvent = function(_, e) if not over then return h:onEvent(e) end end }
                handlers[#handlers + 1] = mine
                return world.addEventHandler(mine)
            end }, { __index = world }),
        }, { __index = _G, __newindex = _G })
        CommsBridge.stop = function()
            over = true
            for _, h in ipairs(handlers) do pcall(world.removeEventHandler, h) end
            CommsBridge = nil
            return 'stopped'
        end
    end
    local function run(name, text)
        local fn, cerr = loadstring(text or P.sources[name], '=' .. name .. '.lua')
        if not fn then say(name .. '.lua not loaded: ' .. tostring(cerr)); return false end
        if scope then setfenv(fn, scope) end
        local rok, rerr = pcall(fn)
        if not rok then say(name .. '.lua error: ' .. tostring(rerr)) end
        return rok
    end
    if not P.sources.CommsBridge or not run('CommsBridge') then return end
    local waiting = {}
    for part in pairs(P.onDemand) do waiting[part] = P.sources[part] end
    CommsBridge.loadPart = function(part)
        local text = waiting[part]
        waiting[part] = nil
        return text ~= nil and run(part, text)
    end
    local loaded = {}
    for _, name in ipairs(P.order) do
        if P.sources[name] and want(name) then
            local all = true
            for _, part in ipairs(P.parts[name] or {}) do
                if not P.onDemand[name .. '/' .. part] then all = run(name .. '/' .. part) and all end
            end
            if all and run(name) then loaded[#loaded + 1] = name end
        end
    end
    P.sources = {}                             -- (loadPart keeps the few it still needs)
    say('loaded by the hook (' .. how .. '): ' .. (#loaded > 0 and table.concat(loaded, ', ') or 'API only'))
end)
if not ok then env.info('CommsBridge: loader error ' .. tostring(err)) end
]==]

local function readFile(path)
    local f = io.open(path, 'rb')
    if not f then return nil end
    local s = f:read('*a')
    f:close()
    return s
end

-- A feature that's in parts has them in a folder of its own name: Mission/<name>/*.lua. They only say what they are (the
-- feature puts them together), so any order will do
local function partsOf(root, name)
    local list, dir = {}, root .. 'Mission/' .. name
    if lfs.attributes(dir, 'mode') ~= 'directory' then return list end
    for f in lfs.dir(dir) do
        local part = f:match('^(.+)%.lua$')
        if part then list[#list + 1] = part end
    end
    table.sort(list)
    return list
end

local function multiplayer()
    local ok, mp = pcall(DCS.isMultiplayer)
    return ok and mp == true
end

local function isClient()
    if not multiplayer() then return false end
    local ok, srv = pcall(DCS.isServer)
    return ok and srv == false
end

----------------------------------------------------------------------------------------
-- Add-ons: the mods in Mods\tech with a CommsBridgeAddon.lua, which says what there is to load (docs/ADDONS.md). Looked for at every mission start
local ADDON_FILE, INTERFACE = 'CommsBridgeAddon.lua', 1

-- what an add-on's hook part is given: its file gives back a function, which is called with this and gives back { start = , tick = }
local function forHook(root)
    return {
        root = root, log = L, send = inMission,
        flag = function(name)
            local ok, v = pcall(net.dostring_in, 'server', 'return tostring(trigger.misc.getUserFlag(' .. string.format('%q', name) .. '))')
            return ok and tonumber(v) or nil
        end,
    }
end

-- ' 1.0.0': a mod's version, from its entry.lua, for the log (what's asked first when something is reported)
local function versionOf(root)
    local f = io.open(root .. 'entry.lua', 'r')
    local v = f and f:read('*a'):match('version%s*=%s*"([^"]+)"')
    if f then f:close() end
    return v and ' ' .. v or ''
end
local function findAddons()
    addons = {}
    local dir, folders, taken = lfs.writedir() .. 'Mods/tech/', {}, { CommsBridge = true }
    for f in lfs.dir(dir) do
        if f ~= '.' and f ~= '..' and lfs.attributes(dir .. f .. '/' .. ADDON_FILE) then folders[#folders + 1] = f end
    end
    table.sort(folders)
    for _, name in ipairs(folders) do
        local root = dir .. name .. '/'
        local ok, a = pcall(dofile, root .. ADDON_FILE)
        if not ok or type(a) ~= 'table' then L('add-on ' .. name .. ' not loaded: ' .. tostring(a))
        elseif (tonumber(a.interface) or 1) > INTERFACE then L('add-on ' .. name .. ' not loaded: it needs a newer CommsBridge')
        else
            local features = {}
            for _, f in ipairs(type(a.features) == 'table' and a.features or {}) do
                if type(f) ~= 'table' or type(f.name) ~= 'string' then L('add-on ' .. name .. ': a feature without a name')
                elseif taken[f.name] then L('add-on ' .. name .. ': there is a feature ' .. f.name .. ' already - left out')
                else taken[f.name] = true; features[#features + 1] = f end
            end
            a.name, a.root, a.features = name, root, features
            if type(a.hook) == 'string' then
                local hok, part = pcall(function() return dofile(root .. a.hook)(forHook(root)) end)
                if hok and type(part) == 'table' then a.part = part else L('add-on ' .. name .. ': ' .. a.hook .. ' not run: ' .. tostring(part)) end
            end
            addons[#addons + 1] = a
        end
    end
    local names = {}
    for i, a in ipairs(addons) do names[i] = a.name .. versionOf(a.root) end
    L('add-ons: ' .. (#names > 0 and table.concat(names, ', ') or 'none in Mods/tech - missions only get the API'))
end

-- start or tick of every add-on's hook part; one that fails says so once and isn't called again in this mission
local function eachHook(what, ...)
    for _, a in ipairs(addons) do
        local fn = a.part and a.part[what]
        if fn then
            local ok, err = pcall(fn, ...)
            if not ok then a.part = nil; L('add-on ' .. a.name .. ': ' .. what .. ' failed: ' .. tostring(err)) end
        end
    end
end

-- Live settings (liveSettings = true): a settings file whose modification time changed is
-- read again; if its settings differ from the ones last sent, they are sent to the mission
-- (CommsBridge.setConfig -> the feature rebuilds). A file that doesn't load keeps the last
-- good settings.
local live = { files = {}, last = 0 }

local function snapshotSettings(cfg)
    live.files = {}
    for _, f in ipairs(settingsFiles()) do
        live.files[f.name] = { mtime = lfs.attributes(f.path, 'modification'), sent = cfg[f.name] and ser(cfg[f.name]) }
    end
end

local function checkLiveSettings(now)
    if now - live.last < LIVE_INTERVAL then return end
    live.last = now
    for _, f in ipairs(settingsFiles()) do
        local mtime = lfs.attributes(f.path, 'modification')
        local rec = live.files[f.name] or {}
        live.files[f.name] = rec
        if mtime ~= rec.mtime then
            rec.mtime = mtime
            local ok, t = pcall(dofile, f.path)
            if not (ok and type(t) == 'table') then
                L('live settings: ' .. f.name .. '.lua not loaded, keeping the last good settings - ' .. tostring(t))
            else
                local text = ser(applyOptions(f.name, t))
                if text ~= rec.sent then
                    rec.sent = text
                    local q = string.format('%q', f.name)
                    local sok, err = inMission('if CommsBridge then if CommsBridge.setConfig then CommsBridge.setConfig('
                        .. q .. ', ' .. text .. ') else CommsBridge.config = CommsBridge.config or {}; CommsBridge.config['
                        .. q .. '] = ' .. text .. ' end end')
                    L('live settings: ' .. f.name .. '.lua changed - ' .. (sok and 'sent' or ('send failed: ' .. tostring(err))))
                end
            end
        end
    end
end

local function loadMissionScripts()
    if isClient() then return end                -- scripts run where the mission runs
    if MISSIONS == 'off' then L('Use in = off - no mission scripts loaded (Options > Special > CommsBridge)'); return end
    local sources, parts, later, order, size = {}, {}, {}, {}, 0
    local function add(key, path)
        sources[key] = readFile(path)
        size = size + (sources[key] and #sources[key] or 0)
    end
    add('CommsBridge', ROOT .. 'Mission/CommsBridge.lua')
    for _, a in ipairs(addons) do
        for _, f in ipairs(a.features) do
            order[#order + 1] = f.name
            add(f.name, a.root .. 'Mission/' .. f.name .. '.lua')
            if not sources[f.name] then L('add-on ' .. a.name .. ': no Mission/' .. f.name .. '.lua') end
            parts[f.name] = partsOf(a.root, f.name)
            for _, part in ipairs(parts[f.name]) do add(f.name .. '/' .. part, a.root .. 'Mission/' .. f.name .. '/' .. part .. '.lua') end
            -- (sent along, but only compiled when the feature asks for them: CommsBridge.loadPart)
            for _, part in ipairs(type(f.later) == 'table' and f.later or {}) do later[f.name .. '/' .. part] = true end
        end
    end
    if not sources.CommsBridge then L('Mission/CommsBridge.lua missing - nothing loaded'); return end
    local P = { default = (MISSIONS == 'all' and not multiplayer()) and 'all' or 'marked',
                features = FEATURES, order = order, sources = sources, parts = parts, onDemand = later, direct = direct,
                config = loadMissionConfig() }
    snapshotSettings(P.config)
    local t0 = os.clock()
    local ok, err = inMission('local P = ' .. ser(P) .. '\n' .. LOADER)
    if shut then
        L('this mission takes no scripts from outside (DCS: ' .. tostring(err) .. '): nothing of CommsBridge or its add-ons runs in it')
        return
    end
    running = direct
    L(string.format('mission scripts sent (%d KB, %.1f ms)%s', math.floor(size / 1024 + 0.5), (os.clock() - t0) * 1000,
        (direct and ", straight to 'scripting': a paid campaign's mission" or '') .. (ok and '' or (' - failed: ' .. tostring(err)))))
end

----------------------------------------------------------------------------------------
-- Perf measurement (only when perf = true in Settings\CommsBridgeSettings.lua)
local perf = { polls = 0, slow = 0, worst = 0, last = 0 }

local function perfBenchmark()
    local n = 500
    local t0 = os.clock()
    for _ = 1, n do pcall(net.dostring_in, 'server', "return __COMMSBRIDGE_drain and '' or ''") end
    local dt = os.clock() - t0
    L(string.format('perf: queue check benchmark %d calls in %.1f ms = %.1f us/call', n, dt * 1000, dt * 1e6 / n))
end

local function perfTick(dt, now)
    perf.polls = perf.polls + 1
    if dt >= 0.001 then perf.slow = perf.slow + 1 end
    if dt > perf.worst then perf.worst = dt end
    if now - perf.last >= 60 then
        L(string.format('perf: last minute %d checks, %d took >=1 ms, worst %.1f ms',
            perf.polls, perf.slow, perf.worst * 1000))
        perf.polls, perf.slow, perf.worst, perf.last = 0, 0, 0, now
    end
end

----------------------------------------------------------------------------------------
local installed, dumped = false, false
local lastInstall, lastPoll = 0, 0

local function dumpMessageIds()
    if dumped then return end
    dumped = true
    local ok, res = pcall(net.dostring_in, 'server', SERVER_DUMP)
    if not ok or not res or res == '' then L('message id dump failed'); return end
    local path = lfs.writedir() .. 'Logs/CommsBridge-MessageIds.csv'   -- output, not part of the mod
    local f = io.open(path, 'w')
    if not f then L('cannot write ' .. path); return end
    f:write('name,id\n', res, '\n')
    f:close()
    local n = select(2, string.gsub(res, '\n', '')) + 1
    L(string.format('wrote %d message ids to %s', n, path))
end

local function tryInstall()
    local ok, res = pcall(net.dostring_in, 'server', SERVER_INSTALL)
    local status = ok and tostring(res) or ('error: ' .. tostring(res))
    if clientSession then
        -- tested 14 Dec 2026: on a client net.dostring_in returns nil for every state
        L('multiplayer client: the comms menu cannot be reached from a client - inactive this session')
        return
    elseif multiplayer() then
        L('multiplayer server: comms wrapper ' .. status)
    end
    if status == 'wrapped' or status == 'already' then
        if not installed then L('comms wrapper ' .. status) end
        installed = true
        local okp, rp = pcall(net.dostring_in, 'server', SERVER_POWER)
        L('ground power/air hold: ' .. (okp and tostring(rp) or ('error: ' .. tostring(rp))))
        dumpMessageIds()
    end
end

-- What a jet's own crew chief is asked for, as it is asked (the F-4E: Mods/tech/CommsBridge/Extras/Jester adds each request as a
-- line to a file; which file: Settings/Mission/CartMonitor.lua, 'asked'). Missions get
-- { id = -1, name = 'CommsBridgeAsked', kind = 'power' | 'air', on = true | false }. Looked at once a second, in such a jet only
local asked = { all = nil, seen = 0, stamp = nil }
local function askedFile(ty)
    local own = type(asked.all) == 'table' and asked.all[ty]
    if type(own) ~= 'table' or type(own.asked) ~= 'string' then return nil end
    return (lfs.writedir():gsub('[^/\\]+[/\\]*$', '')) .. own.asked
end
local function askedLines(path)
    local out, f = {}, io.open(path, 'r')
    if not f then return out end
    for line in f:lines() do
        local kind, on = line:match('^(%a+) (o[nf]f?)%s*$')
        if kind == 'power' or kind == 'air' then out[#out + 1] = { kind, on == 'on' } end
    end
    f:close()
    return out
end
-- a new mission: what's in the files already was asked in an earlier one
local function startAsked(all)
    asked.all, asked.seen, asked.stamp = all, {}, {}
    for ty in pairs(type(all) == 'table' and all or {}) do
        local path = askedFile(ty)
        if path then asked.seen[ty] = #askedLines(path) end
    end
end
local function checkAsked(ty)
    local path = ty and askedFile(ty)
    local a = path and lfs.attributes(path)
    if not a then return end
    local stamp = tostring(a.size) .. '/' .. tostring(a.modification)
    if stamp == asked.stamp[ty] then return end
    asked.stamp[ty] = stamp
    local lines, seen = askedLines(path), asked.seen[ty] or 0
    if #lines < seen then seen = 0 end                -- the jet was entered anew: the file starts afresh
    asked.seen[ty] = #lines
    for i = seen + 1, #lines do
        L('asked for in the ' .. ty .. ': ' .. lines[i][1] .. (lines[i][2] and ' on' or ' off'))
        dispatch(string.format('{id=-1,name="CommsBridgeAsked",kind=%q,on=%s,source="cockpit"}', lines[i][1], tostring(lines[i][2])))
    end
end

local cb = {}
local drainFailLogged = false

-- The player's aircraft type, the last one there was in this mission
local playerType
local function jetType()
    local ok, ty = pcall(DCS.getPlayerUnitType)
    if ok and type(ty) == 'string' and ty ~= '' then playerType = ty end
    return playerType
end

-- Between two missions DCS goes on calling onSimulationFrame, and knows the next one's jet while that is still loading: what was sent then was in the way of
-- its scripts, so it had no cart (29 Dec: F-5E BFM after Speed & Angels)
local flying = false
function cb.onSimulationStart()
    drainFailLogged = false
    clientSession = isClient()
    stopLast()
    whichWay()
    tryInstall()
    findAddons()
    loadHookSettings()
    loadMissionScripts()
    playerType = nil
    local config = loadMissionConfig()
    startAsked(config.CartMonitor)
    if clientSession or shut or MISSIONS == 'off' then for _, a in ipairs(addons) do a.part = nil end end       -- (no mission to do it for)
    eachHook('start', config)
    flying = true
    if PERF then
        perf.polls, perf.slow, perf.worst, perf.last = 0, 0, 0, os.clock()
        perfBenchmark()
    end
end

function cb.onSimulationStop()
    flying = false
    stopLast()
end

function cb.onSimulationFrame()
    local now = os.clock()
    if clientSession then return end
    if LIVE and flying then checkLiveSettings(now) end
    if flying then eachHook('frame') end
    if not installed then
        if now - lastInstall > 5 then lastInstall = now; tryInstall() end
        return
    end
    if flying and now - lastPoll >= POLL_INTERVAL then
        lastPoll = now
        local ty = jetType()
        eachHook('tick', ty)
        pcall(checkAsked, ty)
        local okT, mt = pcall(DCS.getModelTime)
        local ok, res = pcall(net.dostring_in, 'server', string.format(SERVER_DRAIN, okT and tonumber(mt) or 0))
        if PERF then perfTick(os.clock() - now, now) end
        if not ok and not drainFailLogged then
            drainFailLogged = true
            L('reading the comms queue failed: ' .. tostring(res))
        end
        if ok and res and res ~= '' then
            for m in string.gmatch(res, '{[^}]*}') do
                if LOGMSG or m:find('{id=-1,', 1, true) then L('msg ' .. m) end
            end
            dispatch(res)
        end
    end
end

local ok, err = pcall(DCS.setUserCallbacks, cb)
L(ok and 'loaded (bridge)' .. versionOf(ROOT) or ('setUserCallbacks failed: ' .. tostring(err)))

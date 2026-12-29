-- GroundCrewCart.lua - ground cart and ground crew beside the player's jet
-- Its parts are the files in Mission\GroundCrewCart; the bridge loads those first, then this one. (By hand, in a mission:
-- MISSION START triggers, DO SCRIPT FILE: CommsBridge's Mission\CommsBridge.lua, each of the parts, this one last.)
--
-- Two states:
--   parked    - at spawn, and whenever ground power and air are both off:
--               cart without hose (M32-10C_04) + crew marked 'parked'
--   connected - when the ground crew confirms ground power or air is on:
--               cart with hose (M32-10C_01) + crew marked 'connected'
-- Crew marked 'always' stay throughout. The crew chief's "Hey! What are you doing!"
-- returns everything to parked.
--
-- Collision avoidance: the scene is laid out around the jet's position when it was first
-- placed. Each neighbouring parking spot in the same row gets a keep-out strip running
-- forward out of the spot (its taxi path), as wide as the aircraft parked there (measured
-- from its model) or, for an empty spot, emptySpotSpan. Your own path out gets one too
-- (for objects present while parked, widened by ownPathMargin for turning out). If the cart or crew fall inside a strip, the whole
-- group (cart + crew; crew with anchor = 'jet' stay put, 'jetSide' only swap sides with a
-- mirrored layout; anchor = 'cart' keeps its place relative to the cart in every set-up) is rotated about the pivot (where the hose meets the jet) towards
-- the tail - and, if allowMirror, the left-side mirror image is tried - until clear.
-- Re-checked every recheckInterval seconds, so aircraft arriving next to you are seen.
-- Settings: CommsBridge.config.GroundCrewCart (Settings\GroundCrewCart.lua: what people may want to change). The other figures are at the
-- top of the part that uses them (Cart.figures).

if not CommsBridge then
    env.info('GroundCrewCart: load CommsBridge.lua first')
    return
end

-- In this order: a part takes from those before it as it's loaded. What it needs of a later one it asks for when it runs,
-- as Cart.something
local PARTS = {
    'Basics',            -- settings, the player's jet and its frame, the state of the scene
    'Aircraft',          -- what each type gets: cart, tow vehicle, figures
    'Surroundings',      -- what stands round the jet: the one place that asks DCS
    'Placing',           -- where the cart, crew and vehicle go; putting them there and taking them away
    'Taxiways',          -- the airfield's taxi lines as a network
    'Routes',            -- the way out along them
    'LineUp',            -- the scene on the stand's line, ahead of the jet
    'Driving',           -- one drive, watched all the way
    'Leaving',           -- driving off
    'Arriving',          -- coming back
    'Scene',             -- what happens when: messages, held requests, a new jet
}
local parts = CommsBridge.cartParts or {}
for _, name in ipairs(PARTS) do
    if not parts[name] then
        env.info('GroundCrewCart: Mission\\GroundCrewCart\\' .. name .. '.lua isn\'t loaded - no ground cart. After an update DCS has to be restarted once')
        return
    end
end

-- (Planning a slice a frame, with coroutines, took DCS to the desktop at the first pause - 22 Dec.
-- Don't try that again: the way to keep the frame rate up is to have less to work out.)

-- One scene: the player's (main), or one per test jet when the auto-test runs the slots side by side (20 Dec: one
-- at a time took too long). Each has its own state, object names (tag) and message handlers, so each has its parts made
-- anew. Cart is what they share: what one part gives the others.
local makeInstance
makeInstance = function(INST)
    local Cart = { INST = INST }
    -- what another part gave, by name; there and then, so a wrong name shows when DCS loads it and not in the middle of a drive
    Cart.take = function(names)
        local out, n = {}, 0
        for name in names:gmatch('%S+') do
            n = n + 1
            out[n] = Cart[name]
            if out[n] == nil then error('no part before this one has given ' .. name, 2) end
        end
        return (unpack or table.unpack)(out, 1, n)
    end
    Cart.makeInstance = makeInstance
    for _, name in ipairs(PARTS) do parts[name](Cart) end
    if not INST.main then parts.AutoTest(Cart) end         -- (a test jet's)
    Cart.trySetup()
    return Cart
end

local main = makeInstance({ tag = '', main = true })

-- Two more parts, only loaded where they're wanted: AutoTest - the test missions (setting autoTest = true, or user flag CommsBridgeAutoTest set in
-- the mission within its first 25 s); DriveTest - vehicles sent down a route by themselves (setting driveTest)
local function wanted(name)
    if not parts[name] and CommsBridge.loadPart then CommsBridge.loadPart('GroundCrewCart/' .. name) end
    return parts[name]
end
local tries, test = 0, nil
timer.scheduleFunction(function()
    if test then return test() end
    tries = tries + 1
    local ok, flag = pcall(trigger.misc.getUserFlag, 'CommsBridgeAutoTest')
    if main.setting('autoTest') == true or ok and (tonumber(flag) or 0) > 0 then
        if not wanted('AutoTest') then env.info('GroundCrewCart: a test mission, but Mission\\GroundCrewCart\\AutoTest.lua isn\'t there'); return nil end
        parts.AutoTest(main)
        test = main.autoTest(tries)
        return test()
    end
    return tries <= 20 and timer.getTime() + 1 or nil          -- (not a test run)
end, nil, timer.getTime() + 5)
timer.scheduleFunction(function()
    if type(main.setting('driveTest')) ~= 'table' then return tries <= 20 and timer.getTime() + 5 or nil end
    if wanted('DriveTest') then parts.DriveTest(main) end
end, nil, timer.getTime() + 1)
env.info('GroundCrewCart: loaded')

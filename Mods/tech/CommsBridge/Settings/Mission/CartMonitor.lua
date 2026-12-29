-- CartMonitor.lua - the settings of the cart monitor: which part of a jet's own cart to watch, and what each position
-- of it means. (Not our cart: that's GroundCrewCart, and this works without it.)
--
-- Some jets bring a cart of their own, part of the jet's model, and are asked for it in the cockpit and not over the radio:
-- so far the F-4E, on the Jester wheel. CommsBridge can't hear those requests. Instead it watches that cart twice a second
-- (Mission\CommsBridge.lua), and when power or air is connected or taken off, missions get the message any other jet's ground
-- crew would have sent, with source = 'model':
--   wMsgGroundCrewGroundPowerOn / ...PowerOff / wMsgGroundCrewGroundAirOn / ...AirOff
-- It only watches: it can't make the jet's own crew do anything. Another jet can be added, if its cart shows on the outside
-- model. Missions find this table as CommsBridge.config.CartMonitor.
--
-- Keys are DCS type names.
--   arg     the draw argument of the jet's outside model that shows the cart
--   shows   its positions: value = the argument then, and what is connected (cart = false: it isn't there)
--   near    how close to a value counts as that position (0.03 if left out)
--   asked   optional, to know sooner: a file next to this Saved Games folder, with a line for each thing the crew chief is asked
--           for, as it is asked. It's written by Extras\Jester\CommsBridge.lua, if that's installed in the F-4's Jester. Missions
--           then get CommsBridgeAsked some 10 s before the cable is in; without it, only what the cart shows
return {
    -- Heatblur's AM32A-60 cart. AM32A_CART_Visibility in the module's Cockpit\draw_args.lua.
    -- Seen 23 and 24 Dec 2026: each as it was asked for on the wheel (air only: power taken off first). The air hose
    -- has two places: 0.35 and 0.55 to the right engine, 0.45 and 0.65 to the left
    ['F-4E-45MC'] = {
        arg = 2005,
        asked = 'DCS_F4E/jester/mods/CommsBridge.txt',
        shows = {
            { value = 0, cart = false },
            { value = 0.15 },                            -- the cart, nothing connected (a cold start begins so)
            { value = 0.25, power = true },
            { value = 0.35, air = true },
            { value = 0.45, air = true },
            { value = 0.55, power = true, air = true },
            { value = 0.65, power = true, air = true },
        },
    },
}

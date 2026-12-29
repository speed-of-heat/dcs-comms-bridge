-- GroundCrewCartAircraft.lua - what each aircraft type gets. Passed to missions as
-- CommsBridge.config.GroundCrewCartAircraft; with liveSettings = true, edits apply in flight.
--
-- Keys are DCS type names (dcs.log: "GroundCrewCart: <type> - ..."). An entry is either a
-- table or the name of another entry to share (same airframe).
--   cart = true   the real aircraft used a start cart (air or power)
--   cart = false  it starts itself (APU, jet fuel starter, cartridge), or the module brings its own
--                 cart (F-4E): crew only
--   crewOnly      this type's own crew-only positions (else the general list below)
--   note          shown in dcs.log
--   off = 'why'   no scene for this type (dcs.log says why)
--   drives = true the cart is a truck that drives itself (the APA)
--   tuned = true  cart and crew positions measured for this type: the full scene. What isn't given
--                 here (fwd, right, heading, shiftFwd, baseRotate, crew, ...) is the F-5E's: the
--                 figures at the top of Mission\GroundCrewCart\Placing.lua. Any figure of the script
--                 or setting can be given here.
--
-- A cart type that isn't tuned borrows the tuned type closest in size, if its span and length
-- are both within similarSize of it: parked cart and crew, crew move on power/air, but no
-- hose (its connection point isn't known). Otherwise, and for types not listed: crew only.
local WWII = 'WWII aircraft are off for now: no vehicles or carts that suit them'   -- (23 Dec 2026)

return {
    similarSize = 0.15,   -- 15%

    -- Crew only: positions from the jet's own model (its nose tip and wingtip), so they fit any
    -- size. nose = metres ahead of the nose tip, wing = metres beyond the right wingtip;
    -- otherwise fwd / right from the jet's origin. Headings relative to the jet's nose.
    -- when = 'parked' (standing by) / 'connected' (power or air on: start positions) / 'always'
    crewOnly = {
        -- All ahead of the nose and inside the jet's own span: beyond the wingtips is where
        -- neighbours taxi. (Ahead of the nose is your own path, cleared when you taxi.)
        { when = 'parked',    livery = 'green', nose = 4.0, right = 3.0, heading = 225 },  -- standing by, ahead and right of the nose
        { when = 'parked',    livery = 'brown', nose = 5.0, right = 4.5, heading = 225 },
        { when = 'connected', livery = 'brown', nose = 3.0, right = 0,   heading = 180 },  -- in front of the nose, facing the jet
        { when = 'connected', livery = 'green', nose = 1.5, right = 3.5, heading = 240 },  -- ahead of the right intake, watching the jet
    },

    types = {
        -- Tuned
        ['F-5E-3'] = { cart = true, tuned = true },
        ['F-14B'] = { cart = true, tuned = true,      -- measured 13 Dec 2026 (Nellis, stand-in static F-14B)
            fwd = 8.03, right = 11.04, heading = 52,  -- air cart; hose ends at fwd -2.02, right -1.42: the F-14's
                                                      -- connection is on the left, behind the left main gear
            shiftFwd = 0, baseRotate = 0,             -- positions used as measured
            -- (as a box, its wings right up to the nose, there was never room for the cart at 11:30: all 8 stands of Chain tidy 03, 26 Dec)
            crew = {
                { when = 'always',    fwd = 6.75,  right = 11.56, heading = 296.0, livery = 'green' },
                -- by the connection (left side): anchor 'jet' = stays put whichever side the cart is on
                { when = 'connected', fwd = -2.49, right = -5.33, heading = 80.0,  livery = 'green', anchor = 'jet', fallback = 4 },
                { when = 'connected', fwd = 19.61, right = 0.18,  heading = 180.0, livery = 'brown', anchor = 'jet', fallback = 5 },
                { when = 'parked',    fwd = 6.85,  right = 9.22,  heading = 80.0,  livery = 'green' },
                { when = 'parked',    fwd = 8.44,  right = 9.38,  heading = 262.0, livery = 'brown' },
            },
        },

        ['F-86F Sabre'] = { cart = true, tuned = true, -- measured 13 Dec 2026 (Nellis, stand-in static F-86F)
            fwd = 8.18, right = 11.84, heading = 52,  -- cart; hose ends at fwd -1.87, right -0.61: the Sabre's
                                                      -- ground power goes in on the left side
            shiftFwd = 0, baseRotate = 0,             -- positions used as measured
            crew = {
                { when = 'always',    fwd = 6.91,  right = 12.36, heading = 296.0, livery = 'green' },
                -- at the connection (left side): anchor 'jet' = stays put whichever side the cart is on
                { when = 'connected', fwd = -2.20, right = -1.09, heading = 80.0,  livery = 'green', anchor = 'jet', fallback = 4 },
                { when = 'connected', fwd = 8.34,  right = -0.07, heading = 180.0, livery = 'brown', anchor = 'jet', fallback = 5 },
                { when = 'parked',    fwd = 7.00,  right = 10.02, heading = 80.0,  livery = 'green' },
                { when = 'parked',    fwd = 8.60,  right = 10.18, heading = 262.0, livery = 'brown' },
            },
        },

        -- Soviet ground power truck (measured 15 Dec 2026, Nellis, stand-in static MiG-21Bis).
        -- Parked: the core Ural-4320 APA-5D, stowed. Connected: the same truck with its boom and
        -- cable out - VP-URAL АПА from the VPC Airfield Equipment mod. Crew: VPC's VP-MAN figures.
        -- Without the VPC mod: the APA-5D stays stowed and the crew are carrier techs.
        -- Ground power goes in on the left (photos; MiG-21F-13 manual: port side).
        ['MiG-21Bis'] = { cart = true, tuned = true,
            type = 'VP-URAL АПА', shape = false, category = 'Fortifications',             -- connected
            otherwise = { type = 'Ural-4320 APA-5D', category = 'Unarmed' },
            parkedType = 'Ural-4320 APA-5D', parkedShape = false, parkedCategory = 'Unarmed', -- parked
            drives = true,
            shiftFwd = 0, baseRotate = 0,
            allowMirror = false,      -- one boom, on the truck's right: mirrored it would point away
            cartRadius = 3.7,         -- a truck, not a cart (7.4 m long)
            maxRotate = 20, maxForward = 20,  -- it stands close to the jet: bigger turns about the
                                              -- socket would swing it under the wing or round the nose
            -- Two set-ups (both measured 15 Dec 2026); at each turn angle both are tried, in this
            -- order, so whichever fits with the smallest change is used.
            setups = {
                { name = 'wing root',  -- truck alongside on the left, facing forward; socket ahead of the wing root
                  fwd = 4.46, right = -7.57, heading = 0, hoseFwd = -2.23, hoseRight = 6.35 },
                { name = 'nose gear',  -- truck across the front, facing right; socket behind the nose gear
                  fwd = 11.49, right = 1.50, heading = 90, hoseFwd = -2.46, hoseRight = 7.19,
                  crewChanges = { [2] = { fwd = 4.30, right = -0.96, heading = 90 } } },
            },
            crew = {
                -- anchor 'cart': placed by the wing-root truck; moves and turns with it in the nose-gear set-up
                { when = 'always',    fwd = 1.10,  right = -5.88, heading = 323, type = 'VP-MAN_1_Idle', category = 'Fortifications',
                  anchor = 'cart',
                  otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                -- at the socket (wing root; the nose-gear set-up moves him) and checking from the right of the nose: anchor 'jet'
                { when = 'connected', fwd = 2.23,  right = -1.22, heading = 90,  type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'jet', fallback = 4,
                  otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = 4.41,  right = 2.77,  heading = 230, type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'jet', fallback = 5,
                  otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
                { when = 'parked',    fwd = 5.64,  right = -5.90, heading = 90,  type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'cart',
                  otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'parked',    fwd = 6.45,  right = -6.07, heading = 90,  type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'cart',
                  otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
            },
        },

        -- MiG-29 (FC3 A; G and S map to it; the full-fidelity one would too): measured 15 Dec 2026
        -- (Ramp Test MiG-29). Socket on the left, about 1 m ahead of the main gear (from a
        -- video). APA-5 trucks started MiG-29s (polot.net), despite its APU. Comms menu: ground
        -- power only, no air (FC3, checked).
        ['MiG-29A'] = { cart = true, tuned = true,
            type = 'VP-URAL АПА', shape = false, category = 'Fortifications',             -- connected
            otherwise = { type = 'Ural-4320 APA-5D', category = 'Unarmed' },
            parkedType = 'Ural-4320 APA-5D', parkedShape = false, parkedCategory = 'Unarmed', -- parked
            drives = true,
            fwd = 6.36, right = -6.79, heading = 26.6,   -- turned in towards the nose (clears the wing)
            hoseFwd = -2.20, hoseRight = 6.26,           -- the boom end, at the socket crewman
            shiftFwd = 0, baseRotate = 0, allowMirror = false, cartRadius = 3.7,
            maxRotate = 20, maxForward = 10,  -- already turned in: a forward swing brings it to the nose
            crew = {
                { when = 'always',    fwd = 2.78,  right = -6.34, heading = 349.6, type = 'VP-MAN_1_Idle', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = 1.59,  right = -2.18, heading = 90,    type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'jet', fallback = 4, otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = 6.21,  right = 3.35,  heading = 251,   type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'jet', fallback = 5, otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
                { when = 'parked',    fwd = 6.49,  right = -4.82, heading = 116.6, type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'parked',    fwd = 7.47,  right = -4.55, heading = 116.6, type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
            },
        },

        -- Su-25 and Su-25T (Su-25T maps here; assumed the same): measured 15 Dec 2026 on the
        -- Su-25T (Ramp Test Su-25T); socket on the left, ahead of the wing.
        ['Su-25'] = { cart = true, tuned = true,
            type = 'VP-URAL АПА', shape = false, category = 'Fortifications',             -- connected
            otherwise = { type = 'Ural-4320 APA-5D', category = 'Unarmed' },
            parkedType = 'Ural-4320 APA-5D', parkedShape = false, parkedCategory = 'Unarmed', -- parked
            drives = true,
            fwd = 7.90, right = -5.16, heading = 29.5,   -- turned in towards the nose
            hoseFwd = -2.00, hoseRight = 6.00,           -- the boom end, at the socket crewman
            shiftFwd = 0, baseRotate = 0, allowMirror = false, cartRadius = 3.7,
            maxRotate = 20, maxForward = 10,  -- already turned in: a forward swing brings it to the nose
            crew = {
                { when = 'always',    fwd = 4.31,  right = -4.90, heading = 352.5, type = 'VP-MAN_1_Idle', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = 3.21,  right = -0.92, heading = 119.5, type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'jet', fallback = 4, otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = 4.54,  right = 2.53,  heading = 220,   type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'jet', fallback = 5, otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
                { when = 'parked',    fwd = 7.94,  right = -3.19, heading = 119.5, type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'parked',    fwd = 8.90,  right = -2.87, heading = 119.5, type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
            },
        },

        -- MiG-15bis: measured 15 Dec 2026 (Ramp Test MiG-15bis). Socket on the left, about 1 m aft of
        -- the wing root (the research). Comms menu: ground power only.
        ['MiG-15bis'] = { cart = true, tuned = true,
            type = 'VP-URAL АПА', shape = false, category = 'Fortifications',             -- connected
            otherwise = { type = 'Ural-4320 APA-5D', category = 'Unarmed' },
            parkedType = 'Ural-4320 APA-5D', parkedShape = false, parkedCategory = 'Unarmed', -- parked
            drives = true,
            fwd = 0.20, right = -7.00, heading = 0,      -- alongside on the left, clear of the wingtip (5.0)
            hoseFwd = -2.00, hoseRight = 6.00,           -- the boom end, at the socket crewman
            shiftFwd = 0, baseRotate = 0, allowMirror = false, cartRadius = 3.7,
            maxRotate = 20, maxForward = 20,
            crew = {
                { when = 'always',    fwd = -3.37, right = -5.49, heading = 323, type = 'VP-MAN_1_Idle', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = -1.80, right = -1.00, heading = 90,  type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'jet', fallback = 4, otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'connected', fwd = 4.54,  right = 2.53,  heading = 220, type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'jet', fallback = 5, otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
                { when = 'parked',    fwd = 1.20,  right = -5.30, heading = 90,  type = 'VP-MAN_2_Idle', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'green' } },
                { when = 'parked',    fwd = 2.20,  right = -5.50, heading = 90,  type = 'VP-MAN_2_Check', category = 'Fortifications',
                  anchor = 'cart', otherwise = { type = 'us carrier tech', shape = 'carrier_tech_USA', category = 'Personnel', livery = 'brown' } },
            },
        },

        -- Start cart, not tuned yet
        ['F-14A-135-GR']        = 'F-14B',
        ['F-14A-135-GR-Early']  = 'F-14B',
        ['F-14A-95-GR']         = 'F-14B',
        ['F-14BU']              = 'F-14B',
        -- the Flaming Cliffs 2024 ones and the full MiG-29A: the same aircraft under names of their own (DCS's CoreMods/aircraft, 28 Dec 2026)
        ['F-5E-3_FC']           = 'F-5E-3',
        ['F-86F_FC']            = 'F-86F Sabre',
        ['MiG-15bis_FC']        = 'MiG-15bis',
        ['MiG-29 Fulcrum']      = 'MiG-29A',
        ['AJS37']               = { cart = true },   -- ground power
        ['Su-25T']              = 'Su-25',
        ['P-51D']               = { cart = true, off = WWII },   -- battery cart
        ['P-51D-30-NA']         = 'P-51D',
        ['TF-51D']              = 'P-51D',
        ['SpitfireLFMkIX']      = { cart = true, off = WWII },   -- battery cart
        ['SpitfireLFMkIXCW']    = 'SpitfireLFMkIX',
        ['MosquitoFBMkVI']      = { cart = true, off = WWII },   -- battery cart

        -- The module has its own crew chief and cart: crew figures only, standing by its cart.
        -- Its requests go through the module's own menu, not the comms menu: CommsBridge looks at its
        -- cart instead (CommsBridge's CartMonitor.lua), so 'parked' / 'connected' figures would work here too.
        -- Tune these in flight (liveSettings = true): summon the cart, edit, save, look again.
        -- fwd + forward / - aft of the jet's centre; right + right / - left; heading relative to the nose.
        ['F-4E-45MC'] = { cart = false, note = 'own crew chief and cart (Heatblur)',
            crewOnlyScenes = true,   -- its crew on, though the other crew-only types are off (24 Dec 2026)
            crewOnly = {   -- three, as by our own carts (24 Dec 2026): by its AM32A-60 on the left (the
                           -- first and the third tuned in flight 13 Dec 2026). With power or air on, one goes to the
                           -- cable's socket, at the wing root, and the brown shirt out in front, where the pilot sees him
                { when = 'always',    livery = 'green', fwd = 3.0,  right = -7.0, heading = 90 },   -- facing the jet
                { when = 'parked',    livery = 'green', fwd = 4.6,  right = -8.0, heading = 75 },
                { when = 'parked',    livery = 'brown', fwd = 6.0,  right = -6.0, heading = 120 },
                { when = 'connected', livery = 'green', fwd = 2.8,  right = -2.5, heading = 95 },
                { when = 'connected', livery = 'brown', fwd = 16.5, right = -1.2, heading = 180 },
            },
        },

        -- Start themselves: crew only
        ['F-100D']        = { cart = false },        -- cartridge ("bang start")
        ['F-15C']         = { cart = false },        -- jet fuel starter
        ['F-16C_50']      = { cart = false },        -- jet fuel starter
        ['FA-18C_hornet'] = { cart = false },        -- APU
        ['A-10A']         = { cart = false },        -- APU
        ['A-10C']         = 'A-10A',
        ['A-10C_2']       = 'A-10A',
        ['AV8BNA']        = { cart = false },        -- gas turbine starter
        ['M-2000C']       = { cart = false },        -- onboard starter turbine
        ['L-39C']         = { cart = false },        -- APU
        ['L-39ZA']        = 'L-39C',
        ['MiG-29G']       = 'MiG-29A',
        ['MiG-29S']       = 'MiG-29A',
        ['Su-27']         = { cart = false },        -- APU
        ['Su-33']         = 'Su-27',
        ['J-11A']         = 'Su-27',
        ['F4U-1D']        = { cart = false, off = WWII },        -- cartridge starter ?
        ['F4U-1D_CW']     = 'F4U-1D',
        -- the other WWII types
        ['P-47D-30']      = { cart = false, off = WWII },
        ['P-47D-30bl1']   = 'P-47D-30',
        ['P-47D-40']      = 'P-47D-30',
        ['Bf-109K-4']     = 'P-47D-30',
        ['FW-190A8']      = 'P-47D-30',
        ['FW-190D9']      = 'P-47D-30',
        ['I-16']          = 'P-47D-30',
        ['La-7']          = 'P-47D-30',
    },
}

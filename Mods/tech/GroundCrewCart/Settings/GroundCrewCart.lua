-- GroundCrewCart.lua - settings for the ground crew and start cart beside your jet
-- Change a value, save, and it applies from the next mission start (at once, with 'Apply changes to the settings files while in game' ticked in
-- DCS: Options > Special > CommsBridge). A line taken out: as it was delivered. A mod update puts this file back: keep a copy of your changes.
--
-- What each aircraft gets is in GroundCrewCartAircraft.lua. How the vehicles find their way isn't a setting: those figures are in the script itself,
-- at the top of each file in Mission\GroundCrewCart. To try another value for one of them, put its name in here.
return {
    -- Asking for power and air ------------------------------------------------------------------------------------------------------------------
    -- true: when the cart has to be driven in first, power comes on once it's there and connected; false: at once, as DCS does it
    holdGroundPower = true,
    holdGroundAir   = true,
    -- shown on the screen meanwhile; false = nothing (the crew still answer on the radio)
    holdMessage     = "Ground Crew: ground power requested - it's on the way",
    holdAirMessage  = "Ground Crew: ground air requested - it's on the way",
    arrivePause     = 5,     -- seconds between the cart stopping and the crew connecting it

    -- The vehicle that brings the cart, and takes it away -----------------------------------------------------------------------------------------
    tow = true,              -- false: no vehicle, the cart just stays beside you
    -- Which one: the first line that fits the mission's year and your jet's country (DCS's names for countries); of its vehicles one at random, the same
    -- for the whole mission. Those you haven't installed don't count (M92_M151A2: Massun92's asset pack; FORD150: VPC Airfield Equipment); if none
    -- is left, a Hummer. These are the vehicles it knows how to hitch up: Hummer, FORD150, M92_M151A2, Land_Rover_109_S3, Land_Rover_101_FC.
    towVehicles = {
        { before = 1955, vehicles = { 'M92_M151A2' } },
        { countries = { UK = true, AUSTRALIA = true, NEW_ZEALAND = true }, from = 1970, to = 1990, vehicles = { 'Land_Rover_109_S3', 'Land_Rover_101_FC' } },
        { countries = { UK = true, AUSTRALIA = true, NEW_ZEALAND = true }, from = 1970, vehicles = { 'Land_Rover_109_S3' } },
        { countries = { UK = true, AUSTRALIA = true, NEW_ZEALAND = true }, vehicles = { 'M92_M151A2' } },      -- 1955 to 1969
        { from = 1985, vehicles = { 'Hummer', 'FORD150' } },
        { vehicles = { 'M92_M151A2' } },                                                                       -- 1955 to 1984
    },

    -- The crew ------------------------------------------------------------------------------------------------------------------------------------
    warmCrew       = true,   -- where it's warm, crews in lighter clothes, if you have them installed (VPC Airfield Equipment, Massun92's Humans);
                             -- false: always DCS's carrier deck crew
    crewOnlyScenes = false,  -- true: crew without a cart, by aircraft that start by themselves or that there's no cart for yet

    -- Other --------------------------------------------------------------------------------------------------------------------------------------
    hideOnMap = true,           -- cart, vehicle and crew aren't shown on the F10 map
    debugLog  = false,          -- the detailed log, for reporting a problem: where the vehicles drive, what stands round the jet, in dcs.log (the tick
                                -- box on DCS's options page goes before this)
}

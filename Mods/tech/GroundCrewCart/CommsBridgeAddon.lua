-- CommsBridgeAddon.lua - what CommsBridge loads for GroundCrewCart. The bridge looks for a file of this name in every folder of Mods\tech at each
-- mission start; without CommsBridge nothing here does anything. What can be in it: CommsBridge's docs/ADDONS.md
return {
    interface = 1,
    -- Mission\<name>.lua, in this order, with the parts in Mission\<name>\ first. on: as delivered; option: its tick box on our page of DCS's options;
    -- later: parts that are only loaded when the script asks (CommsBridge.loadPart)
    features = {
        { name = 'GroundCrewCart', on = true,  option = 'gcGroundCrewCart', later = { 'AutoTest', 'DriveTest' } },   -- (those two: test missions)
        { name = 'MeasureParking', on = false, option = 'gcMeasureParking' },
        { name = 'MeasureOffsets', on = false, option = 'gcMeasureOffsets' },
    },
    -- DCS Options > Special > GroundCrewCart; and what goes from there into a settings file: Settings\GroundCrewCart.lua's debugLog
    options = 'GroundCrewCart',
    settings = { GroundCrewCart = { debugLog = 'gcDebugLog' } },
    hook = 'Hook.lua',        -- what only DCS's own side can tell: taxi networks, wheels, wingtips, season
}

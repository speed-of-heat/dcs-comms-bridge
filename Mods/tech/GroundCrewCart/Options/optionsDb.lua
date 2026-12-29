-- GroundCrewCart options (DCS Options > Special > GroundCrewCart). DCS saves the values in
-- Saved Games\DCS...\Config\options.lua under plugins["GroundCrewCart"]; CommsBridge reads them at
-- each mission start (CommsBridgeAddon.lua says what each is for). Each key matches a control in options.dlg (<key>Checkbox).
local DbOption = require('Options.DbOption')

return {
    gcGroundCrewCart = DbOption.new():setValue(true):checkbox(),
    gcDebugLog       = DbOption.new():setValue(false):checkbox(),
    gcMeasureParking = DbOption.new():setValue(false):checkbox(),
    gcMeasureOffsets = DbOption.new():setValue(false):checkbox(),
}

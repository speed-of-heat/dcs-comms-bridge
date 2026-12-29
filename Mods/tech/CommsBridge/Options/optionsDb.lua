-- CommsBridge options (DCS Options > Special > CommsBridge). DCS saves the values in
-- Saved Games\DCS...\Config\options.lua under plugins["CommsBridge"]; the hook reads them at
-- each mission start. Each key matches a control in options.dlg (<key>Checkbox / <key>ComboList).
local DbOption = require('Options.DbOption')
local _ = _ or function(s) return s end

return {
    cbMissions       = DbOption.new():setValue(0):combo({     -- 0 marked, 1 all, 2 off
                           DbOption.Item(_('Off - no missions')):Value(2),
                           DbOption.Item(_('Only missions marked for CommsBridge')):Value(0),
                           DbOption.Item(_('Every single-player mission, including campaigns')):Value(1),
                       }),
    cbLogMessages    = DbOption.new():setValue(false):checkbox(),
    cbPerf           = DbOption.new():setValue(false):checkbox(),
    cbLiveSettings   = DbOption.new():setValue(false):checkbox(),
}

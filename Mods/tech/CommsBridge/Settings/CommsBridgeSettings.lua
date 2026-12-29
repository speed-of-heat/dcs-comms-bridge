-- CommsBridgeSettings.lua - CommsBridge bridge settings. Read at each mission start.
-- These are set in DCS: Options > Special > CommsBridge, which always takes priority (DCS keeps
-- them in Config\options.lua, so they survive mod updates). This file is only used if DCS's
-- options can't be read.
return {
    perf        = false,  -- true: log queue-check timing to dcs.log (COMMSBRIDGE: perf ...)
    logMessages = false,  -- true: log every radio message to dcs.log (COMMSBRIDGE: msg {...})
    liveSettings = false, -- true (for tuning): watch the settings files (ours, the add-ons') while flying; a changed file is
                          -- applied within ~2 s and the scene rebuilt. false: settings read at mission start only

    -- Which missions get the mission scripts (ours, the add-ons'), loaded at mission start:
    --   'marked' - only missions that ask: a trigger zone named CommsBridge (anywhere, any size),
    --              or a MISSION START script setting CommsBridgeMission = {} (or true)
    --   'off'    - none
    --   'all'    - every single-player mission (campaigns too), unless it switches them off (zone property
    --              enabled = off, or CommsBridgeMission = false). Multiplayer hosts still need
    --              the zone or the script.
    missions    = 'marked',

    -- An add-on's features on or off, by name, if its own options page can't be read: { GroundCrewCart = false }. A mission can
    -- choose too: zone property GroundCrewCart = off, or CommsBridgeMission = { GroundCrewCart = false }.
    features    = {},
}

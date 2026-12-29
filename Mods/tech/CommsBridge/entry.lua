-- CommsBridge - declares the mod to DCS (Saved Games\DCS...\Mods\tech\CommsBridge\).
-- The work is done by the hook, Scripts\Hooks\CommsBridge.lua, which loads CommsBridge.lua
-- from this folder; this file only makes DCS list the mod.
declare_plugin("CommsBridge", {
    installed     = true,
    dirName       = current_mod_path,
    displayName   = "CommsBridge",
    shortName     = "CommsBridge",
    version       = "1.0.0",
    state         = "installed",
    developerName = "speed-of-heat",
    info          = _("Bridges comms-menu radio messages into mission scripts, for add-ons such as GroundCrewCart.\n\nSettings: Options > Special > CommsBridge.\n\nBy speed-of-heat, speedofheat@outlook.com.\nTHIS MATERIAL IS NOT MADE OR SUPPORTED BY EAGLE DYNAMICS SA."),
    Skins         = { { name = "CommsBridge", dir = "Theme" } },
    Options       = { { name = "CommsBridge", nameId = "CommsBridge", dir = "Options", allow_in_simulation = true } },
})

plugin_done()

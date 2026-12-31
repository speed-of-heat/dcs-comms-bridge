-- GroundCrewCart - declares the mod to DCS (Saved Games\DCS...\Mods\tech\GroundCrewCart\).
-- CommsBridge does the work: it finds CommsBridgeAddon.lua here and loads what that says into missions. Without CommsBridge this does nothing.
declare_plugin("GroundCrewCart", {
    installed     = true,
    dirName       = current_mod_path,
    displayName   = "Ground Crew Cart",
    shortName     = "Ground Crew Cart",
    version       = "1.0.2",
    state         = "installed",
    developerName = "speed-of-heat",
    info          = _("A ground power / air start cart and crew beside your jet. An add-on for CommsBridge, which it needs.\n\nSettings: Options > Special > GroundCrewCart.\n\nBy speed-of-heat, speedofheat@outlook.com.\nTHIS MATERIAL IS NOT MADE OR SUPPORTED BY EAGLE DYNAMICS SA."),
    Skins         = { { name = "Ground Crew Cart", dir = "Theme" } },     -- (the title under its icon in the main menu: broken at the spaces, a long word is cut off)
    Options       = { { name = "GroundCrewCart", nameId = "GroundCrewCart", dir = "Options", allow_in_simulation = true } },
})

plugin_done()

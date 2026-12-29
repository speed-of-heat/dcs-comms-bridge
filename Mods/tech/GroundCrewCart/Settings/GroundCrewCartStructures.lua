-- GroundCrewCartStructures.lua - what the ground crew does when your jet is parked in a
-- structure (shelter, hangar, sun shade...). Passed to missions as
-- CommsBridge.config.GroundCrewCartStructures; with liveSettings = true, edits apply in flight.
--
-- One entry per scenery type: the name dcs.log shows as
--   GroundCrewCart: parked in <TYPE> -> <rule> (spot n type t)
-- Fields (all optional):
--   rule    'canopy'  open-sided: the group may swing (maxRoofSwing) to free crew under the roof
--           'shelter' the scene in front of it, or crew only if there's no room
--           'hangar'  no scene
--           no rule: the patterns below, then 'unknown'
--   rotate  extra turn of the cart group about the hose end, degrees (- towards the nose):
--           about -47 puts the cart ahead of the wing (cleared when you taxi), 100 behind the jet
--   side    'normal' (cart on the right) or 'mirror' (left)
--   tow     false: a NATO cart's tow vehicle never comes here
--
-- Which structure the jet is in goes by its box, as big as it really is and turned the way it stands. Hardened shelters are shelters like any other (26 Dec).
-- No type needs a rule for where the scene goes: 38 had one from before the scene in front of a hangar or shelter (21 Dec). All went on
-- 26 Dec: each had been flown without it (Chain rules, F-5E) and gone through offline with six other aircraft. The four that had all of it out
-- on the taxiway, the hose short of the jet (Megiddo 16, Evreux 22 - the pictures), did so because of their rule.
return {
    unknown         = 'shelter',  -- a structure with no rule here that matches no pattern
    patterns = {                  -- Lua patterns for types without a rule; first match wins
        { 'SHADER',   'canopy' },
    },

    types = {
    },
}

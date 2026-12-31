# How it all works

**Just want to fly with it? Read the short [player guide](PLAYER_GUIDE.md).** This page is the detail.

Listens to DCS World's comms menu traffic (your radio calls and the replies) from a
Saved Games hook, without modifying any core DCS files, and lets you react to it.

Two mods live here:

- **CommsBridge** hears the comms menu and hands every message to the mission. It does nothing visible by itself; what's done with the messages is up to
  its add-ons.
- **GroundCrewCart** is an add-on: a parked `M32-10C_04` cart (no hose) and ground crew sit beside your jet; when the ground crew confirms **ground
  power** or **ground air** is connected the cart is swapped for the `M32-10C_01` with the hose and the crew rearrange, and everything goes back when
  both are disconnected (or when the crew chief shouts "Hey! What are you doing!").

You can make your own. Start with [Build on CommsBridge](BUILDING.md): a script in one mission, or a small mod; [Add-ons](ADDONS.md) has
the rest, with a small example, [GroundCrewLog](../examples/GroundCrewLog).

> Status: working in single player and when hosting a multiplayer session. Not on a multiplayer
> client, which can't reach the comms menu (see Known limits).

## How it works

Two parts, so nothing happens in a mission unless you add it deliberately:

1. **Bridge** (`Mods/tech/CommsBridge/CommsBridge.lua`, loaded by a hook stub). DCS runs the comms
   menu (`RadioCommandDialogsPanel`) in its `server` Lua state. The bridge wraps the
   panel's `onMsgStart`, which sees every radio message in both directions, queues them,
   and once a second hands any new ones to the mission by calling
   `CommsBridge.dispatch(...)` through `net.dostring_in('mission', 'a_do_script(...)')`. A paid campaign's missions have no
   `'mission'` environment; there it goes straight to `'scripting'`.
   If the mission hasn't loaded the API, the call does nothing.
2. **Mission scripts**, loaded by the bridge at mission start into missions that ask for them (see *Using it in a mission*):

    - `CommsBridge/Mission/CommsBridge.lua`: the API (loaded first): `CommsBridge.on(nameOrId, fn)`, `'*'` for all.
    - those of the add-ons, any mod in `Mods/tech` with a `CommsBridgeAddon.lua`. `GroundCrewCart/Mission/GroundCrewCart.lua` is in parts, in the folder
      `GroundCrewCart` beside it (loaded first): what stands round the jet, taxi lines, routes, driving, the scene ... Its head lists them.
      What a mission script can't find out (taxi networks, where the wheels are, the season) its `Hook.lua` asks DCS for.

Each message passed to handlers is `{ id, name, sender, receiver, text }`, e.g.
`{ id = 4483, name = 'wMsgGroundCrewGroundAirOn', text = 'Ground Crew: ground air supply is now connected', ... }`.

## Install

The installable files mirror the Saved Games folder, so `Scripts/` + `Mods/` can be used
directly as a mod-manager mod (OvGME / ModManFX) or copied by hand into
`Saved Games\DCS.openbeta\` (or `Saved Games\DCS\`). Like Tacview and VAICOM PRO, the mods
live in `Mods\tech\` with an `entry.lua` each, plus CommsBridge's small stub in `Scripts\Hooks\`.
GroundCrewCart needs CommsBridge; CommsBridge works without it.

```
Scripts/Hooks/CommsBridge.lua                          loader stub (DCS loads every file in Scripts\Hooks)
Mods/tech/CommsBridge/entry.lua                        declares the mod to DCS (icon, options page)
Mods/tech/CommsBridge/Options/                         the Options > Special > CommsBridge page
Mods/tech/CommsBridge/Theme/                           the mod's icon
Mods/tech/CommsBridge/Extras/Jester/CommsBridge.lua    optional, for the F-4E's Jester (see Aircraft with a ground crew of their own)
Mods/tech/CommsBridge/Extras/GroundCrewLog/            a small example of an add-on, in the download (examples/ on GitHub); does nothing where it is
Mods/tech/CommsBridge/CommsBridge.lua                  the bridge
Mods/tech/CommsBridge/Settings/CommsBridgeSettings.lua fallback for the options page (see Settings)
Mods/tech/CommsBridge/Settings/Mission/CartMonitor.lua     what to watch of a jet's own cart (F-4E)
Mods/tech/CommsBridge/Mission/CommsBridge.lua          mission API          (loaded by the bridge)

Mods/tech/GroundCrewCart/entry.lua, Options/, Theme/   the same for the cart
Mods/tech/GroundCrewCart/CommsBridgeAddon.lua          tells the bridge what there is to load
Mods/tech/GroundCrewCart/Hook.lua                      what only DCS's own side can tell
Mods/tech/GroundCrewCart/Settings/GroundCrewCart.lua           the ground crew's settings, passed to missions
Mods/tech/GroundCrewCart/Settings/GroundCrewCartStructures.lua shelters / hangars / shades, per type
Mods/tech/GroundCrewCart/Settings/GroundCrewCartAircraft.lua   what each aircraft type gets
Mods/tech/GroundCrewCart/Mission/GroundCrewCart.lua    the cart             (loaded by the bridge)
Mods/tech/GroundCrewCart/Mission/GroundCrewCart/       its parts            (loaded by the bridge, first)
Mods/tech/GroundCrewCart/Mission/MeasureOffsets.lua    positioning helper   (feature, off by default)
Mods/tech/GroundCrewCart/Mission/MeasureParking.lua    parking-spot helper  (feature, off by default)
Mods/tech/GroundCrewCart/MapFiles.lua                  reads the airfield's taxi lines from your own DCS (used by Hook.lua)
```

(The settings folder is called `Settings`, not `Config`: ModManFX would not install a
folder named `Config` inside the mod.)

Restart DCS and check `Logs\dcs.log` for `COMMSBRIDGE: loaded (bridge) 1.0.2` and, once a mission has
started, `COMMSBRIDGE: comms wrapper wrapped` and `COMMSBRIDGE: add-ons: GroundCrewCart 1.0.2`.

### Settings: Options > Special > CommsBridge and GroundCrewCart

The everyday switches are on DCS's options page, like SRS and Tacview. DCS keeps them in its own
`Config\options.lua` (under `plugins["CommsBridge"]` and `plugins["GroundCrewCart"]`), so they survive mod updates. They are read
at each mission start:

| CommsBridge | Default | Same as (`CommsBridgeSettings.lua`) |
|---|---|---|
| Use in: off / only marked missions / every single-player mission, including campaigns | marked | `missions` (`'off'`, `'marked'`, `'all'`) |
| Log every comms-menu radio message | off | `logMessages` |
| Log timing (performance check) | off | `perf` |
| Apply changes to the settings files while in game | off | `liveSettings` |

| GroundCrewCart | Default | Same as |
|---|---|---|
| Ground crew and start cart beside your jet | on | `features.GroundCrewCart` in `CommsBridgeSettings.lua` |
| Detailed log, for reporting a problem | off | `debugLog` in `Settings\GroundCrewCart.lua` |
| Measure parking spots / offsets (tools) | off | `features.MeasureParking` / `MeasureOffsets` |

The page's values always win: DCS returns its defaults even before the page has been saved
(checked in DCS). `CommsBridgeSettings.lua` is used only if DCS's options can't be read.
`dcs.log` shows the values used (`COMMSBRIDGE: options ...`). Carriers
are not supported (they have their own deck crew), so there is no carrier option. Per-aircraft
and structure tuning stays in `GroundCrewCart\Settings\*.lua`.

### Using it in a mission

The bridge loads the mission scripts at mission start, straight from the mods' `Mission`
folders, so missions always run the installed version and carry no copies. Which missions get
them (**Use in** on the options page, or `missions` in `CommsBridgeSettings.lua`):

| `missions` | Mission marked | Mission not marked |
|---|---|---|
| `'marked'` (default) | loaded, unless the marker says off | not loaded |
| `'all'` | loaded, unless the marker says off | loaded (single player only, campaigns too) |
| `'off'` | not loaded | not loaded |

A mission marks itself in either of two ways:

- **Trigger zone** named `CommsBridge` - anywhere, any size. Zone properties (optional):
  `enabled = off` switches CommsBridge off for this mission; `<Feature> = on / off`, e.g.
  `MeasureParking = on`, chooses features.
- **Script**: a **MISSION START** trigger with **DO SCRIPT** `CommsBridgeMission = {}`
  (or `true`; `false` switches it off). Features as fields:
  `CommsBridgeMission = { MeasureParking = true }`. The script wins over the zone.

**Live settings (for tuning):** with **Apply changes to the settings files while in game** ticked
(or `liveSettings = true`) the
bridge checks the settings files (its own, the add-ons') every 2 s while you fly. Save a change and the scene is
rebuilt for the same jet within ~2 s, keeping ground power / air as they are; a file that doesn't
load (a typo mid-edit) keeps the last good settings. Off by default: settings are then read once
at mission start. Edit the files in `Settings`, not the scripts in `Mission` (same names).

Which features load otherwise: their options pages (or `features` in `CommsBridgeSettings.lua`;
GroundCrewCart on, the measuring helpers off). The settings arrive with the
scripts, so the scene is laid out with them from the start. `dcs.log` shows
`CommsBridge: loaded by the hook (<how>): <features>`, or why nothing was loaded.

Older missions that load the scripts themselves (DO SCRIPT FILE triggers) keep their own embedded
copies (`CommsBridge: this mission loads its own copy`); delete those triggers and add the zone
to use the installed scripts.

To uninstall: disable the mods, or delete `Scripts\Hooks\CommsBridge.lua` and the
`Mods\tech\CommsBridge\` and `Mods\tech\GroundCrewCart\` folders. At runtime the bridge writes one file outside the mod:
`Logs\CommsBridge-MessageIds.csv`.

## Performance

Per frame the hook only compares a timestamp. Once a second it makes one small
`net.dostring_in('server', ...)` call to drain the message queue. Tick **Log timing** on the
options page (or `perf = true`) to log timing to `dcs.log`:

- at mission start: average cost of a queue check (500-call benchmark; causes a brief hitch)
- every minute: number of checks, how many took >= 1 ms, and the worst case

## Message logging

Tick **Log every comms-menu radio message** on the options page (or `logMessages = true`) to write every
radio message to `dcs.log` as `COMMSBRIDGE: msg {id=…,name=…,sender=…,receiver=…,text=…}`.

## Cart placement

What people may want to change is in `Mods/tech/GroundCrewCart/Settings/GroundCrewCart.lua`, 11 settings. It reaches the mission at mission
start; with `liveSettings = true` edits apply in flight.

| Setting | As delivered | |
|---|---|---|
| `holdGroundPower`, `holdGroundAir` | `true` | when the cart has to be driven in first, power / air comes on once it's there; `false`: at once |
| `holdMessage`, `holdAirMessage` | a line of text | on the screen meanwhile; `false`: nothing |
| `arrivePause` | `5` | seconds between the cart stopping and the crew connecting it |
| `tow` | `true` | `false`: no vehicle, the cart stays beside you |
| `towVehicles` | by year and country | which vehicle brings it |
| `warmCrew` | `true` | crews in lighter clothes where it's warm, if installed; `false`: always DCS's carrier deck crew |
| `crewOnlyScenes` | `false` | `true`: crew without a cart, by aircraft that don't get one |
| `hideOnMap` | `true` | cart, vehicle and crew aren't on the F10 map |
| `debugLog` | `false` | the detailed log: each vehicle's route and where it went, and what stands round the jet, in `dcs.log` (also on the options page, which goes first) |

Everything else - where the cart stands, distances, speeds, what a way out costs - is a figure of the part of the script that uses it, at the top of its
file in `Mission/GroundCrewCart/` (`Cart.figures`, some 80 of them). A value is looked for in the aircraft's entry (`GroundCrewCartAircraft.lua`), then in the
settings file (or what a test mission puts in `CommsBridge.config.GroundCrewCart`), then there. So to try another value, put its name in the settings file;
to change it for good, change it where it is.

The cart's place is among `Placing.lua`'s:

```lua
Cart.figures({
    fwd      = 9.0,   -- metres, + forward of the jet's reference point
    right    = 13.70, -- metres, + right
    heading  = 60,    -- degrees, relative to the jet's nose
    baseRotate = -5,  -- turns the cart group about the hose end (- towards the nose);
                      -- keeps the cart clear of revetment walls
    shiftFwd = -3,    -- moves where the hose plugs in (- aft); the carts, the crew round
                      -- the cart and 'jetSide' crew move with it
    hoseFwd  = -16.0, hoseRight = 0.25,  -- hose end in the cart's own frame (measured)
    crew = {          -- when = 'always' | 'parked' | 'connected'
        { when = 'connected', fwd = -0.29, right = 1.98, heading = 255, livery = 'green', anchor = 'jetSide' },
        ...
    },
})
```

Values are for the F-5E-3, with the hose plugging in aft of a 275 gal centreline tank.
Other aircraft will need their own offsets.

Crew `anchor`: none (default) - moves with the cart; `'jet'` - stays put relative to the
jet; `'jetSide'` - stays relative to the jet but swaps to the cart's side (facing
mirrored) when the layout is mirrored.

**Lighter-clothed crew where it's warm.** The NATO crew are the core carrier techs. Where it's
warm - a warm map (Nevada, Persian Gulf, Syria, Sinai, Iraq, Marianas) or March-August (the
Falklands the other way round) - `warmCrew` swaps in a lighter-clothed crew from VPC Airfield
Equipment, one whole set in one uniform per mission, at random among those installed:
`VPC-NATO-MAN 2` (green shirt for the crewman who stays, blue for the one who moves, red for the
brown), `VPC-NATO-MAN 4` for both greens with `VPC-NATO-MAN 4 v2` for the brown, or Massun92's
Humans: each role a different one of its five characters, kept in every pose - standing (poses
05-07, at random) while parked; once connected, the crewman at the socket wears ear defenders
(01 standing or 02 kneeling) and the checker raises his hands (04). Without them, the carrier
techs stay. `dcs.log`: `crew - ...`, `crew characters - ...`.

**Figures and carts from other mods.** A crew entry can name its own figure (`type`, `shape`,
`category` - e.g. `'Fortifications'` for the VPC figures, `'Infantry'` for animated ones;
`crewCategory` sets it for all) and the carts their own types (`parkedCategory` if the parked
cart's category differs). Each type is checked at mission start by spawning it out of sight
(`getDescByName` answers for any name, so it can't tell): a type from a mod that isn't installed
doesn't spawn. Then a figure uses its `otherwise = { type, shape, category, livery }`, or the
base crew figure; a cart uses `otherwise` / `parkedOtherwise`, or is left out. `dcs.log`:
`<type> is not installed`, `... uses <type> instead of <type>`, `... left out`.

**More than one set-up.** Where a type can be served from more than one place (the MiG-21: a
truck alongside feeding the wing-root socket, or one across the front feeding the socket behind
the nose gear), `setups = { { name = ..., fwd, right, heading, hoseFwd, hoseRight, ... }, ... }`
lists them; each set-up's values override the type's, and `crewChanges = { [n] = { fwd, right,
heading } }` moves crew entry n for that set-up; a crew entry with `anchor = 'cart'` is placed by
the first set-up's cart and keeps its place and facing relative to the cart in the others. At each turn angle every set-up is tried, in
order, so whichever fits with the smallest change is used (the first on a tie). `dcs.log` names
it: `layout setup=nose gear side=normal angle=0 ...`.

**Driving off and in.** A parked cart that is a vehicle itself (`drives = true`: the APA truck of the MiG-21, MiG-29, Su-25 and MiG-15)
drives as the ones that tow a cart do:

- Power and air off: it drives off along the airfield's taxi lines, with the crew, to where you don't see it. It's another
  model that drives off, and is put there facing its way out, turned no more than that takes.
- Power asked for again: it comes along the taxi lines and off them to by its place, at `driveSlowSpeed` at the end, and is put into its place,
  with its crew, when it stops there. If DCS takes it along beside its route it's left alone, and 45 m from its place the last part is planned
  from where it is. Off its line in the last 30 m (DCS often won't make the turn into a shelter), it's put back on it, 3 m on, up to three
  times. With no way in that's clear, it is back in place at once.
- Power asked for while it still drives off: once it has gone another drives in as above. Power off while it drives in: it drives off from where it is.
- Stuck (stopped 5 s short of its goal): driving off, it is removed; driving in, it is put in its
  place from there. AI vehicles drive off-road and can run over small destructible scenery.
- No room: it parks facing forward, so it comes and goes along one side (its left). If
  the gap between the jet's wingtip and the next aircraft on that side is less than `driveGap`
  (4.5 m; the truck is 2.5 m wide), it doesn't drive - it stays in place, stowed.
- Taxiing (taxi request, ATC clearance, or the jet rolling): a truck still in place drives off
  ahead of the jet, with the crew, whatever the gap - it goes forward and needn't come back.
- Somewhere new: the scene is set up only with the jet on the ground and stopped. Asking for power
  or air after landing and parking (or taxiing to another spot, or after an air start) rebuilds
  the scene around the jet with the truck away, and the truck is summoned as above; a cart
  that doesn't drive is just there.
- Shelters and covered stands: anything spawned under a roof lands on it (a driving vehicle stays on the ground, a static doesn't - tested 15
  Dec 2026). If nothing fits under it, a truck that drives goes outside instead: across the front of the jet, facing its right (boom towards
  the jet), `outsideDefault.ahead` m past the nose, further where the roof reaches out; the cable doesn't reach. (A truck is tried arm in and
  arm out - they are two models - and not where it would reach past half way to the next stand: that's where the wall of a row of shelters is.)
- At mission start it is simply there, parked. Ground power itself comes on when DCS says so,
  not when the truck arrives.

`dcs.log`: `... drives off`, `... gone (arrived)`, `... drives in (from spot 300)`,
`the truck is in place (arrived) - connected`.

### Aircraft types

`GroundCrewCartAircraft.lua` lists DCS aircraft types (names as their modules define them):

| Type | Scene |
|---|---|
| tuned (`tuned = true`; F-5E so far) | full scene: cart and crew measured for it, hose on power/air |
| real aircraft used a start cart (`cart = true`), not tuned | borrows the tuned type closest in size if span and length are within `similarSize` (15%): parked cart and crew, crew move on power/air, no hose. Otherwise crew only |
| starts itself (`cart = false`: APU, jet fuel starter, cartridge), or the module brings its own cart (F-4E) | crew only; a type can have its own `crewOnly` positions |
| not listed | crew only |
| `off = 'why'` (the WWII types for now: no vehicles or carts that suit them) | no scene |

Crew only is switched off for now (`crewOnlyScenes = false` in `GroundCrewCart.lua`): those types get no scene until it's
decided how they should work.

Crew only = figures placed from the jet's own model (`crewOnly`), so they fit any size, all ahead
of the nose and inside the jet's span (beyond the wingtips is where neighbours taxi): two stand by
ahead and right of the nose; on power/air they take start positions - a brown shirt in front of
the nose, a green shirt ahead of the right intake - and go back when it's off. A figure that would
still be in a neighbour's taxi path is logged (`crew only - ... is in <spot>'s taxi path`). A tuned entry overrides any
setting or figure (`Placing.lua`'s, the pose, are the F-5E's). `dcs.log` shows the decision:
`GroundCrewCart: F-14B - cart not tuned, no tuned type of similar size - crew only (span 19.6 m, length 19.0 m)`.
On ships (carriers) there is no scene for now.

### Collision avoidance

Statics collide with taxiing aircraft (tested at Nellis: an AI F-5 taxiing into the cart
was destroyed; one taxiing into a crew figure stopped and blocked the taxiway). So the
cart and crew are kept out of the taxi paths next to you:

- Each neighbouring parking spot in your row (from `Airbase:getParking()`) gets a keep-out
  strip running forward out of the spot, as wide as the aircraft parked there (measured
  from its model, live or static) or `emptySpotSpan` (15 m) if empty, plus `margin`.
- Your own path out isn't kept clear by the layout: anything in it is removed when you taxi
  (see Taxiing).
- If anything is in a strip, the group is mirrored to your left, or rotated towards the
  tail in `angleStep` steps, until clear. It rotates about the point where the hose meets
  the jet, so the hose stays plugged in at any angle.
- Re-checked every `recheckInterval` seconds, so aircraft spawning next to you are seen.
- The scene is fixed to where your jet was when it was first placed, and is set up once
  mission time starts running (not while paused at the start screen).

#### Other aircraft taxiing by

What DCS does by itself (Nellis, December 2026): meeting our truck head on, a taxiing AI jet stops and the truck
drives round it. A truck standing in its lane stops the jet for good. It only looks for the middle of the truck, about as far out
as its own wing, so an F-5 hit the front of a truck 4 m from its line, and it doesn't see the cart at all: both were destroyed.
So the cart keeps out of the way, and never the other way round:

- **Coming and leaving**, the truck waits while an aircraft taxies by its way (`giveWay` 35 m), a minute at most. Coming in, if there's still one
  in the way then, it doesn't drive: the cart and crew are just there once their place is clear.
- **On the road** it's left to DCS, as long as there's a way round. The truck is taken off when a jet is about to run into it, when the two have stood nose to
  nose for 5 s, and, coming in, when its place beside you is in that jet's lane too. Then it's in place, cart and crew with it, once the jet has gone by.
- **Standing by your jet**, the truck goes when an aircraft on its way brakes or stands for it (by the taxi line that's following, or if it has stood 8 s with the truck roughly in front of it), or would touch it within `asideSecs` (3 s). If it
  would touch the cart or a crewman as well, all of it goes at once. They're back 1 s after it's clear. Power and air stay on, and what you ask for meanwhile
  counts: the right scene comes back.
- Your own jet is another matter: the truck's distance to that is watched all the time, as before.

`dcs.log`: `F-5E-3 taxiing at 18,40 - the truck, cart and crew out of its way`, then `it has gone by - they are back`; `F-14B taxiing by at 33,86 - the truck waits for it`.

### Roofs, walls and structures

DCS puts statics on top of any roof above them in some cases: crew figures always (e.g. the
Nellis shelters: 11.9 m up), the cart when it is placed into a building. Their height can't
be set, and scenery reports no size to scripts. So the scene itself is the test: each try
places the cart and the crew and checks how far above the ground they landed.

- **Cart above ground** - no room for it in this layout: try any other layout (mirrored,
  rotated), skipping ones within `roofSkipRadius` of a spot where it already landed up. If it
  fits nowhere within `maxRoofTries`, there is **no scene** (`no room for the cart here`).
- **Crew on a roof** - try a layout turned a little further on the same side (only under a
  `canopy`, up to `maxRoofSwing`); otherwise keep the first layout where the cart fitted and
  leave the roofed crew out. `fallback = n` on a crew line keeps crew n instead (the near-jet
  green shirt and the nose brown shirt fall back to the parked ones by the cart).
- Tries are `roofRetryDelay` (0.01 s) apart - a removed static lingers for a moment - and roofed
  spots are remembered, so re-checks don't try them again.

The structure the jet is parked in is the one whose box it stands in, or within 5 m of (logged as
`GroundCrewCart: parked in <type> -> <rule>`). DCS gives no box for most maps' buildings, only
finds them by an outline lined up with the map, often much bigger than the building; the box
itself is worked out from how far that outline goes and which way the building faces. A box has
open ground in it too - a hangar's mouth, the yard inside a row of walls - so before a truck goes
there, a vehicle is set down for a moment to see whether it stands on the ground or on a roof.

In front of a hangar or shelter the scene is worked out from what's there, the same for every type and
airfield: the cart at the nose, at 11:30 or 12:30, with the truck hitched; if the truck would stand on the
roof there, it waits outside; if there's no room at the nose, the cart stands where its hose reaches the jet
and the truck outside; no room for that either: crew only. The cart is never put where its hose doesn't reach.

`GroundCrewCartStructures.lua` can say otherwise for a type (its `rule`, then the name `patterns`, else
`unknown`), but nothing needs it at present.

| Rule | Behaviour | Examples |
|---|---|---|
| `canopy` | open-sided: crew may be swung out from under it | any `SHADER*` |
| `shelter` | as above | unknown types |
| `hangar` | no scene | none now |

An entry can also set `rotate` - extra turn (- towards the nose) - `side` (`'normal'` right, `'mirror'` left),
`tow = false` (no truck there).

### Ground power and air when the truck drives in

When a ground power or air request will bring a truck driving in (it drove off earlier, or you
have parked somewhere new), or one is already on its way, the supply only comes on once the
truck is in place with its arm out: the bridge holds the request back and sends it on later
(`GroundCrewCart: ground power request N held until the truck is in place` ... `sent on after
x s`). When you ask, the ground crew answer "copy" in their own voice (DCS's recording), with
the subtitle "Ground Crew: copy, ground power requested" (or "ground air requested"), and
`holdMessage` / `holdAirMessage` stays in the message box until the truck is in place. When the
truck stops, the crew get out beside it (arm stowed); after `arrivePause` (5 s) the held
requests go on, your request and the crew's "copy" play, and the arm goes out with the crew in
their connected places when the crew say the power or air is on (or 20 s later without it).
Off while a request is held cancels it; with nothing left on, the truck turns back. If the truck
can't get there the request is sent on anyway; the hook also sends it on by itself if the
mission doesn't answer within 5 s, or after 300 s. Requests at the spawn spot, carts that are
just there, and crew-only types are never held. `holdGroundPower = false` / `holdGroundAir =
false` turn it off.

How: the comms menu (and VAICOM) send requests through the player's communicator
(`sendRawMessage` in the 'server' state), which the hook wraps. The mission and the hook talk
through user flags `CommsBridge<Power|Air>Hold`, `...Ack` and `...Release`. The hook logs
`ground power/air hold: ready` at start and each held request as `msg {id=-1,
name="CommsBridgeHeld", kind="power"...}`.

### Airfield taxi networks

The tow vehicle (NATO carts) drives off and comes back along the airfield's own taxi network,
the one AI aircraft taxi on, so it stays on the taxiways instead of crossing ground that can hold
things a script can't see (tents, clutter).

No map data comes with the mod. At mission start the hook asks DCS where the map's airfield files are and sends the mission a list of its airfields; the
mission asks for the one it's at (user flag `CommsBridgeTaxiWant`). The hook then reads that airfield's file in your own DCS, a few milliseconds a frame,
and sends its lines (`MapFiles.lua`), with the stands' names, which DCS gives. Nothing is stored: the lines are gone when the mission ends, and after a map
update the next mission reads the new file. `dcs.log` says what was read (`taxi networks: ...`). If there's nothing to read, the cart works without lines.

- Leaving: out along the jet's heading onto the network in front of it, then along the taxiways
  for `awayNet` metres (85), and gone. Closed to it: the jet itself and other parked
  aircraft; runways cost 20 times as much, so it only crosses one if it must.
- Coming back: from where it would have driven off to, along the taxiways, then off them
  towards the cart (swinging out first if the turn is sharp) and parked alongside it
  (`tow.alongside`, 5 m from its centre, or 6.5; level with it or 2.5 m either way), facing the way it came - clear of the jet, the crew
  and anything seen; else it stops in front of its place and is turned round as the crew get down.
- Leaving from alongside: it turns out on the side away from the jet, back to where it left the
  taxiways and on along them. With no room for that it goes on past the jet along its side, round
  behind the tail and up the other side (or round and back up its own side, further out) to in front
  of the jet, then onto the taxiways ahead - if that loop is clear of the jet (4 m), structures,
  scenery, statics and other units. Else it is turned round, hitched, as the cart and crew go, and
  drives straight off.
- No network for the airfield: it falls back to the ways out and starts
  worked out on the spot.

### Taxiing

When you request taxi (to runway / for takeoff), ATC clears you to taxi, or the jet starts
rolling (> `taxiSpeed` 1 m/s), anything in your own path out (`corridorLength` ahead, your
wingspan + `ownPathMargin` either side) is removed: `GroundCrewCart: path cleared (...)`. After
that, nothing is placed in your path. The radio triggers only count messages from/to your jet
(sender/receiver compared with the jet's object id - logged as `taxi message id ...`).

### Changing jets

When you take a different jet (slot change, respawn) the old scene is removed and a new one is
built around the new jet: `GroundCrewCart: scene removed (player now in ...)`.

`dcs.log` shows the result, e.g.
`GroundCrewCart: layout side=mirror angle=0 pivot=-2.22,-0.03 clear at Nellis (neighbours: 106 F-5E-3 span=8.1; ...)`.
Figures (`Placing.lua`, `Surroundings.lua`, `Scene.lua`): `allowMirror`, `angleStep`, `maxRotate`, `margin`, `ownPathMargin`,
`emptySpotSpan`, `emptySpotLength`, `corridorLength`, `cartRadius`, `crewRadius`,
`neighbourRadius`, `rowTolerance`, `recheckInterval`, `pivotFwd`/`pivotRight` (optional fixed pivot),
`maxRoofTries`, `roofRetryDelay`, `roofSkipRadius`, `maxRoofSwing`,
`taxiSpeed`; structures in `GroundCrewCartStructures.lua`.

### Measuring

To measure offsets: hand-place statics around your jet in the Mission Editor, add
`Mission/MeasureOffsets.lua` (DO SCRIPT FILE), run the mission, and read the
`MeasureOffsets:` lines in `dcs.log` (fwd / right / heading for every static within 40 m).
The Mission Editor doesn't show a player jet at its in-game heading, so place a static of
the same type at the spot and in-game heading, named `MeasureRef`; offsets are measured from it.
Give the stand-in your own coalition or neutral (see Known limits). Mission Editor
positions don't match in-game ones exactly; differences between two statics measured in
the same run are reliable.

`Mission/MeasureParking.lua` logs the parking spots near your jet in the same frame
(`MeasureParking: spot <n> type=<t> fwd=.. right=.. dist=..`), also from F10 > Measure parking.
Its `[occupied]` flag counts live aircraft only, not statics. It also logs a survey of the map
(F10 > Survey airfields): each airfield's spots by type, and the structure types covering
parking spots, with an example spot (airdromeId, position) for each:
`MeasureParking: survey - structure <TYPE>: n spots, e.g. <airfield> spot <n> (...)`.
DCS marks no spots as hardened shelters (type 68) on Nevada or Afghanistan, and the type isn't
reliable elsewhere, so the structure names are the way to find shelters. The Mission Editor may move a jet off a spot it can't use
(seen at several Afghanistan examples).

## The messages

Every message's name and number is in `Saved Games\DCS\Logs\CommsBridge-MessageIds.csv`, written from your own DCS once each time it starts.

### Ground crew messages used

| id | name | meaning |
|---|---|---|
| 4174 | wMsgLeaderGroundToggleElecPower | player: ground power on/off request |
| 4178 | wMsgLeaderGroundToggleAir | player: ground air connect/disconnect request |
| 4179 | wMsgLeaderGroundApplyAir | player: apply air |
| 4471 | wMsgGroundCrewCopy | crew: copy |
| 4477 | wMsgGroundCrewGroundPowerOn | crew: ground power is now on |
| 4478 | wMsgGroundCrewGroundPowerOff | crew: ground power is now off |
| 4483 | wMsgGroundCrewGroundAirOn | crew: ground air supply is now connected |
| 4484 | wMsgGroundCrewGroundAirOff | crew: ground air supply is now disconnected |
| 4485 | wMsgGroundCrewGroundAirDone | crew: air is now applied |
| 4490 | wMsgGroundCrewStop | crew: "Hey! What are you doing!" |

Ids observed on DCS 2.9.33.31054; check the dump after DCS updates.

### Aircraft with a ground crew of their own (F-4E)

The F-4E's crew chief is asked on its Jester wheel, and those requests never go through the comms menu, so there
is no message to hear. CommsBridge looks at the F-4's own cart instead (part of the jet's model) and hands on what
changed as the usual four messages - ground power on / off, ground air on / off - with `source = 'model'` added:

```lua
CommsBridge.on('wMsgGroundCrewGroundPowerOn', function(msg)
    -- msg.source is 'model' in the F-4E, nil where the ground crew said it on the radio
end)
```

- They come within half a second of the cart being connected or disconnected.
- **Optional: the request as it is made.** Copy `Mods/tech/CommsBridge/Extras/Jester/CommsBridge.lua` to
  `Saved Games\DCS_F4E\jester\mods\init`. It listens in Jester's own Lua and writes each request (wheel, key or VAICOM) to
  `CommsBridge.txt` there. Missions then get `CommsBridgeAsked` with `kind = 'power'` or `'air'` and `on = true` or `false`,
  some 10 s before the cable is in, and the ground crew go to their places at once. Without it, or where a mission doesn't
  allow Jester mods, they go when it's connected.
- A request can't be held until a truck is there: once asked, the crew chief can't be stopped (24 Dec 2026).
- Asked by voice or over the comms menu, DCS's own ground crew answers in the F-4E too ("ground power is now on"), but its cart
  doesn't react (24 Dec 2026). Those messages have no `source`.
- Which aircraft are watched, and what each position of their cart means: `CommsBridge/Settings/Mission/CartMonitor.lua`.

## Known limits

- Whether you start with the engines running is read from the mission (its start type: from the runway, or from parking or the ground, hot). A **dynamic
  slot** isn't in the mission, so in a session you host the cart is waiting there however you start. On a runway it never is.
- The truck gives way to aircraft taxiing by, for a minute at most, and nothing is put down under one. An aircraft that starts to taxi
  once the truck is on its way still meets it: DCS's own stop, and the truck drives round them, sometimes close under a wing.
- Stock DCS (tested without CommsBridge): a **static aircraft of another coalition** anywhere on
  the airfield stops the AI ground crew responding to requests. Same-coalition and neutral statics,
  and live hostile aircraft, don't. Hiding the static makes no difference, nor does the airfield's
  own setting. (Statics count towards airfield ownership, so a hostile one makes it contested.)
  The cart and crew are always spawned in your jet's country.

- Collision avoidance has no taxiway data (DCS doesn't expose it): it assumes neighbours in your
  row face the same way as you, and doesn't model the row behind or the main taxi lane.
- Walls are only detected when the cart lands on top of them: in enclosed shelters and
  revetments the cart can still clip a wall. Per-type `rotate` / `side` in
  `GroundCrewCartStructures.lua` fix the known ones.
- Each failed try can show the cart or crew on a roof for a frame.
- Roofs: DCS spot data doesn't mark covered stands (they're `type=72` like open ones), so roofs
  are found by placing crew and checking their height. A crew try that lands on a roof can be
  visible for a frame. A removed static lingers for a moment: a figure placed on the same spot
  straight away stands on it (seen as `1.8 m up`) - if that shows up, raise `roofRetryDelay`.

- DCS's own drivers won't take a vehicle up to some shelters, though the ground in front is open:
  sent there, it turns away and drives along the front to the end of the building (seen in plain
  test missions as well, without this mod). At Punta Arenas' rows it comes no nearer than about
  32 m from the jet, at Hatzerim's and Nevatim's 27 m. There the truck makes one jump into its
  place at the end. If DCS lets it in one day, it drives in and the jump doesn't happen.
- Single player, or hosting a multiplayer session (GUI host). On a multiplayer client the bridge is
  inactive: DCS gives a client's hooks no access to its other Lua states (`net.dostring_in` returns
  nil for all of them; tested on a dedicated server on the same PC), so the comms menu can't be
  watched, and the server never sees a client's ground crew requests. A hosted session starts
  paused: the scene appears once it is unpaused.
- The scene follows one player's jet.
- Tested with and without VAICOM PRO (which patches the same comms panel file).
- Uses `a_do_script` to reach mission scripting. In a paid campaign's missions, where that isn't there, `net.dostring_in('scripting', ...)`.

## Licence

MIT, see [LICENSE](../LICENSE). Eagle Dynamics' terms say that mods for DCS stay free, so please don't charge for it.

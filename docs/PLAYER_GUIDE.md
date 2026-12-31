# Ground Crew Cart: player guide

Start parked and there's a start cart and a ground crew waiting by your jet. Ask for power or air and they plug you in. When you're done they pack up
and drive off.

![F-5E with the cart connected](images/f5-connected.jpg)

It comes as two mods and you need both: **CommsBridge** hears your calls to the ground crew, **GroundCrewCart** does the rest.

## Why two mods?

DCS doesn't tell a mission what you say on the radio. CommsBridge does. It listens to the comms menu and passes on every call, and that's all it does.
You won't see anything from it by itself.

GroundCrewCart is the first thing made with it. It puts the crew by your jet, and when DCS says "ground power is on" they plug you in.

Keeping them apart means:

- Anyone can make something else with CommsBridge, without the cart: a script in one mission, or a mod. See [Build on CommsBridge](BUILDING.md).
- You can switch the cart off, or update it, and leave everything else that uses CommsBridge alone.

So CommsBridge works without GroundCrewCart, but GroundCrewCart doesn't work without CommsBridge.

## Install

**Get the mods.** Take the newest `CommsBridge-GroundCrewCart` zip, from the [download page](https://github.com/speed-of-heat/dcs-comms-bridge/releases) or
from [User Files](https://files.digitalcombatsimulator.com/en/files/3352873/) on the DCS website. Both mods are in it.

Only want CommsBridge, to build something of your own? Untick the cart in Options > Special > GroundCrewCart.

**With a mod manager** ([ModManFX](https://flightsim.to/addon/7051/modmanfx) or [OvGME](https://wiki.hoggitworld.com/view/OVGME), both free)

1. Set it up for your `Saved Games\DCS` folder (`DCS.openbeta` on some PCs), not the DCS install folder.
2. ModManFX: add the zip as it is. OvGME: unzip it into a folder of its own in its mods folder.
3. Switch it on and restart DCS.

When there's a new version, switch the old one off before you add it.

**By hand**

1. Unzip it.
2. Copy the `Mods` and `Scripts` folders into `Saved Games\DCS`.
3. Restart DCS.

## Turn it on

Installing it changes nothing by itself. You have to turn it on.

In DCS go to Options > Special > CommsBridge and set **Use in**:

| Use in | |
|---|---|
| Every single-player mission, including campaigns | The crew are there whenever you start parked. |
| Only missions marked for CommsBridge | How it comes. Only in missions made for it. |
| Off | Nowhere. |

![The CommsBridge options page with the Use in list open](images/options-use-in.jpg)

It applies from the next mission you start.

## Use

1. Start parked, engines off. The cart, its truck and the crew are already there.
2. Open the comms menu, **F8 Ground Crew**, and ask for ground power or ground air. VAICOM works too.
3. Start up, then ask them to disconnect. Once power and air are both off, they drive away.
4. Need them again, or just landed? Park, stop and ask. The truck takes about a minute, and power or air comes on once it's plugged in.
   If another aircraft is taxiing past, the truck lets it go first, on its way in and out.
5. Forgot to send them away? Just taxi. Anything in your way is cleared.

If a taxiing jet would clip the truck or the cart where they stand, they disappear until it has gone by, then come back. Your power and air stay on.

If you start with the engines running, nobody's waiting. Park and ask, and the truck drives in. They never come to you on a runway.

In the F-4E, ask your crew chief on the Jester wheel as normal.

![From above](images/f5-from-above.jpg)

## Which aircraft

| Aircraft | What you get |
|---|---|
| F-5E, F-86F, every F-14: the A, the B and the B(U) | Start cart, a truck to tow it, crew of three |
| MiG-15bis, MiG-21bis, MiG-29A/G/S, Su-25, Su-25T | Ural power truck, crew of three |
| F-4E | Crew of three, working with the F-4's own cart |

The Flaming Cliffs versions count too. In anything else you won't see a thing, and ground power works as it always has.

![MiG-29 in a shelter](images/mig29-shelter.jpg)

## What to expect

- It works at any airfield: open stands, sun shades, shelters and most hangars. It looks at what's around your jet and works out what fits. It's been
  tried at over 11,600 stands on 11 maps.
- If it's too tight, the truck waits outside. If nothing fits, nothing shows up.
- The truck follows the taxi lines, but DCS does the driving. It will cut the odd corner, and now and then it hops the last few metres into place.
- It drives off a little way and then disappears. You may see that happen.
- The cart and crew are solid. They keep out of the way of the jets next to you.
- It works in paid campaigns too, if you've set it to every mission. If a campaign mission misbehaves, untick the cart in Options > Special >
  GroundCrewCart and start that mission again.

## Mods it uses if you have them

You don't need any of these. If they're installed it picks them up by itself, nothing to set.

| Mod | What it adds | Without it |
|---|---|---|
| **VPC Airfield Equipment 0.9.6** by voc, updated by Rudel_chw: [download](https://1drv.ms/u/s!Ai6cuX3YQI26h9JE4RY9YQlWXv9SRw?e=8eaIZo), [forum](https://forum.dcs.world/topic/211575-vpc-airfield-equipment-094-beta/?do=findComment&comment=4631724) | The Ural's cable and its Soviet crew, a pickup to 'tow' the cart (1985 on), crew in lighter clothes where it's warm | The Ural has no cable, a Hummer 'tows', everyone wears DCS's carrier deck kit |
| **Massun92's Asset Pack MOD 2.01**: [download](https://drive.google.com/file/d/1fzklK90v-8MBZY5hURuJkNPdF_iw3Fwk/view), [forum](https://forum.dcs.world/topic/316316-massun92s-asset-pack-official/) | An M151 jeep to tow the cart, for missions before 1985 | A Hummer |
| **Massun92-Humans 1.1**, his older crew: [download](https://drive.google.com/file/d/1vP0q2fonFRo5LyrKo3Ah8lf4opGxZhnp/view) | More faces for the crew where it's warm | VPC's crew, or the carrier deck crew |

If you only get one, get VPC. They all go in `Saved Games\DCS\Mods\tech`, the same as this one. If a download has moved, look on the forum page.

- **VPC:** the post has a second download, a fix for its lights that goes in DCS's own folder. You don't need it for this.
- **Massun92:** his older pack is already part of DCS, but the jeep is only in the new one.

British, Australian and New Zealand jets get a Land Rover from 1970 on. That one comes with DCS.

## What it doesn't do

- **Carriers.** They have their own deck crew.
- **Multiplayer, unless you're the host.** DCS won't let a mod hear the comms menu on someone else's server. If you host, the mission has to be marked
  (see below).
- **Other jets, AI or human.** One crew, and they're yours.
- **Aircraft that start themselves,** such as the F-16, F/A-18 and A-10. No helicopters or WWII aircraft either, for now.
- **Rearming and refuelling.** That still works the way DCS does it.
- **Reverse and Three Point Turns.** We are limited by the types of turn that DCS allows and we can't reverse vehicles into tight spaces.

## For mission makers

Add a trigger zone called `CommsBridge`:

1. In the mission editor press **Trigger zones** in the toolbar on the left, under OBJ. (Not *Trigger rules*, that's something else.)
2. Click anywhere on the map. The size doesn't matter.
3. In the panel, change its NAME to `CommsBridge`.

That's it. Anyone without the mods can still fly the mission, there's just no crew.

To keep it out of a mission, switch it off in that zone:

1. Click the zone in the mission editor, so its panel (TRIGGER ZONE) opens.
2. Press **Add** in that panel. A new line appears, called `PROPERTY_1`.
3. Change `PROPERTY_1` to `enabled`, and type `off` in the box next to it.

Want your mission to react to other radio calls? A few lines of script will do it, no mod to make. See [Build on CommsBridge](BUILDING.md).

## Remove

Close DCS, then switch it off in your mod manager. If you installed by hand, delete these:

```
Saved Games\DCS\Scripts\Hooks\CommsBridge.lua
Saved Games\DCS\Mods\tech\CommsBridge
Saved Games\DCS\Mods\tech\GroundCrewCart
```

It never touches DCS's own files, so there's nothing to repair.

## Nobody there?

1. Have you turned it on? **Use in** has to be set to every mission, unless this one is marked for it.
2. Is your aircraft in the list above?
3. Is it switched on in your mod manager, and has DCS been restarted since?
4. Crew there but not answering? DCS's ground crew go quiet if a mission has an enemy *static* aircraft on your airfield. It happens without this
   mod too.

Still stuck? In Options > Special > GroundCrewCart tick **Detailed log** and fly it once more. Then send me the map, airfield, stand number, aircraft, a
screenshot, and `Saved Games\DCS\Logs\dcs.log`.

*Want the details? They're in [How it all works](DETAILS.md).*

## Who made this

By speed-of-heat, speedofheat@outlook.com. THIS MATERIAL IS NOT MADE OR SUPPORTED BY EAGLE DYNAMICS SA.

It's free: use it, change it, share it ([MIT licence](../LICENSE)). It has no map data in it: the cart reads your airfield's taxi lines from your own DCS, and doesn't store them.

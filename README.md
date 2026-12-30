# CommsBridge and Ground Crew Cart, for DCS World

![F-5E with the cart connected](docs/images/f5-connected.jpg)

Start parked and there's a start cart and a ground crew waiting by your jet. Ask for power or air and they plug you in. When you're done they pack up
and drive off.

**[Watch it work](https://youtu.be/GE8z8_e_bco)** (under 2 minutes) | **Download** from [DCS User Files](https://files.digitalcombatsimulator.com/en/files/3352873/) or [GitHub](https://github.com/speed-of-heat/dcs-comms-bridge/releases) | **[Player guide](docs/PLAYER_GUIDE.md)** | **[Build your own](docs/BUILDING.md)**

## Two mods

- **CommsBridge** hears what's said on the comms menu and passes it on to the mission. You won't see anything from it by itself.
- **GroundCrewCart** is made with it: the cart, its truck and the crew. It needs CommsBridge.

Want your mission to react to a radio call instead? CommsBridge is enough for that: [a few lines of script](docs/BUILDING.md) will do it.

## Quick start

1. Download the newest `CommsBridge-GroundCrewCart` zip. Both mods are in it.
2. Add it to your mod manager and switch it on. Or unzip it and copy the `Mods` and `Scripts` folders into `Saved Games\DCS`.
3. Start DCS, go to Options > Special > CommsBridge and set **Use in** to *Every single-player mission*. It does nothing until you do.
4. Start parked with the engines off, open the comms menu, **F8 Ground Crew**, and ask for ground power.

The [player guide](docs/PLAYER_GUIDE.md) has the rest: which aircraft get what, what to expect, and what to do if nobody's there.

## Good to know

- **Aircraft:** F-5E, F-86F, every F-14, MiG-15bis, MiG-21bis, MiG-29A/G/S, Su-25 and Su-25T. The F-4E has a cart of its own, so it gets a crew.
- **Where:** airfields, not carriers. Single player, or a session you host.
- **It never changes DCS's own files.** Remove it and it's gone.
- **It has no map data in it.** The cart reads your airfield's taxi lines from your own DCS, each time, and doesn't store them.

## Help and comments

Something not right, or something to say? Post in [the forum thread](https://forum.dcs.world/topic/395588-ground-crew-cart-and-commsbridge-a-start-cart-and-crew-that-react-to-your-radio-calls/) or [open an issue](https://github.com/speed-of-heat/dcs-comms-bridge/issues). The end of the [player guide](docs/PLAYER_GUIDE.md) says what
to send.

## For the curious

- [How it all works](docs/DETAILS.md): settings, how the cart finds its place, how the truck drives, known limits.
- [Add-ons](docs/ADDONS.md): make a mod of your own on CommsBridge. There's a small working one in [examples/GroundCrewLog](examples/GroundCrewLog).

## Made with AI

Claude, Anthropic's AI, wrote all of the code and most of the guides. The idea, the decisions about how it should behave and the test flying are mine: I flew it in
DCS, over and over, until it did what I wanted. If something's broken, it's mine to sort out.

There's no AI in the mods themselves. They're plain Lua scripts you can read, they run on your own PC and they don't send anything anywhere.

## Who made this

By speed-of-heat, speedofheat@outlook.com. THIS MATERIAL IS NOT MADE OR SUPPORTED BY EAGLE DYNAMICS SA.

The code is under the [MIT licence](LICENSE): use it, change it, share it, and keep the name and the licence with it. Eagle Dynamics' terms say that mods for DCS
stay free, so please don't charge for it.

# Add-ons for CommsBridge

CommsBridge hears the comms menu and hands every message to the mission. What's done with them is up to add-ons. GroundCrewCart is one; this is how to
make another. There is a small working one, [GroundCrewLog](../examples/GroundCrewLog). New to it? Start with [Build on CommsBridge](BUILDING.md).

An add-on is a folder of its own in `Saved Games\DCS...\Mods\tech\` with a file `CommsBridgeAddon.lua`. The bridge looks for those at every mission
start, so nothing has to be registered, and a new or changed add-on is there from the next mission start.

```
Mods/tech/MyAddon/
    CommsBridgeAddon.lua      what there is to load
    Mission/MyFeature.lua     runs in the mission (where DO SCRIPT runs), if the mission asks for CommsBridge
    Mission/MyFeature/*.lua   optional: its parts, run before it, in no particular order
    Settings/MySettings.lua   optional: gives back a table; the mission gets it as CommsBridge.config.MySettings
    Hook.lua                  optional: runs on DCS's own side (see below)
    entry.lua, Options/       optional: to be listed as a mod by DCS, with an options page of its own
```

## CommsBridgeAddon.lua

```lua
return {
    interface = 1,                      -- what's described here; a bridge that is older than that leaves the add-on out and says so
    features = {                        -- in this order
        { name = 'MyFeature', on = true, option = 'myFeature', later = { 'BigPart' } },
    },
    options  = 'MyAddon',               -- the name of your options page (Options in entry.lua)
    settings = { MySettings = { debug = 'myDebug' } },     -- option myDebug goes into MySettings as debug
    hook     = 'Hook.lua',
}
```

- `on`: as delivered. Then your options page (`option`, a tick box), then the mission: zone property `MyFeature = off`, or
  `CommsBridgeMission = { MyFeature = false }`.
- `later`: parts in `Mission/MyFeature/` that only run when asked for, with `CommsBridge.loadPart('MyFeature/BigPart')`.
- Names of features and settings are shared by all add-ons: of two with the same name the second (by folder name) is left out, and `dcs.log` says so.

## In the mission

```lua
CommsBridge.on('wMsgGroundCrewGroundPowerOn', function(msg) ... end)    -- a message by name, by number, or '*' for all
-- msg = { id, name, sender, receiver, text }, and source where it wasn't heard on the radio
CommsBridge.config.MySettings                                           -- your settings
CommsBridge.onConfig('MySettings', function(new) ... end)               -- they were changed in flight
```

The messages' names are in `Saved Games\DCS\Logs\CommsBridge-MessageIds.csv`, which the bridge writes each time DCS starts. A handler that fails is logged and doesn't stop the others.

**Holding a request.** Ground power and air can be held back until you're ready, whichever way they're asked for over the comms menu (VAICOM too). With
user flag `CommsBridgePowerHold` (or `CommsBridgeAirHold`) at 1, the player's next request is held, and the crew answer 'copy'. You get `CommsBridgeHeld`
with `kind = 'power'` or `'air'` and its number `hold`. Then set, to that number:

- `CommsBridgePowerAck` within 5 s: you've taken it up. If not, it goes on by itself.
- `CommsBridgePowerRelease`: now. DCS gets the request and the crew connect. After 300 s it goes on anyway.
- `CommsBridgePowerDrop`: never mind.

You're told how it ended: `CommsBridgeReleased`, `CommsBridgeDropped`, or `CommsBridgeHeldCancelled` (switched off again by the player). Only one add-on
at a time can do this.

## Hook.lua

A mission script can't read files, or ask DCS for things like the season or where an aircraft's wheels are. An add-on that needs that has a part on
DCS's own side. The file gives back a function; it's called at each mission start with what it can use, and gives back what the bridge is to call:

```lua
return function(bridge)
    -- bridge.root        this add-on's folder
    -- bridge.log(text)   a line in dcs.log
    -- bridge.send(code)  runs Lua in the mission; gives back ok, error
    -- bridge.flag(name)  a user flag of the mission, as a number
    return {
        start = function(config) bridge.send('CommsBridge.hello = true') end,     -- the scripts are in the mission; config: all settings
        tick  = function(aircraft) end,                                           -- once a second; the player's aircraft type, or nil
        frame = function() end,                                                   -- every frame: for long work, a few milliseconds at a time
    }
end
```

If one of them fails, `dcs.log` says so and it isn't called again in that mission. Not called at all with *Use in* off, or on a multiplayer client.

# Build on CommsBridge

You can use CommsBridge without the ground crew cart. It tells your mission, or a mod of your own, what's said on the radio: "tower, request takeoff",
"request refuelling", "ground power is on". What happens next is up to you.

There are two ways:

- **With a script, in one mission.** No mod to make. You add a few lines, or a script file, in the mission editor and it's saved with the mission.
- **As a mod.** A folder of your own that isn't tied to one mission. GroundCrewCart is made this way.

Not sure? Start with a script. The same lines work in a mod later.

You need CommsBridge installed for both, and so does anyone who flies your mission. Leave GroundCrewCart out if you don't want it.

## With a script, in one mission

You need a trigger *zone* and a *trigger*. They're two different things, in two different places.

**1. Mark the mission with a zone.** Press **Trigger zones** in the toolbar on the left, under OBJ, and click anywhere on the map. In the panel, change its
NAME to `CommsBridge`. The size doesn't matter.

Don't want the ground crew cart in this mission? Press **Add** in the zone's panel. In the new line, change `PROPERTY_1` to `GroundCrewCart` and type `off` in
the box next to it.

**2. Say what you're listening for with a trigger.** Press **Trigger rules** in the same toolbar, under MIS, then:

- Under TRIGGERS press NEW. Set TYPE to ONCE and leave EVENT at NO EVENT. The name can be anything.
- Under CONDITIONS press NEW, choose TIME MORE and set the seconds to 2.
- Under ACTIONS press NEW, choose DO SCRIPT and put this in it:

```lua
if CommsBridge then
    CommsBridge.on('wMsgLeaderRequestTakeOff', function(msg)
        trigger.action.outText('The tower heard you ask for takeoff.', 10)
        trigger.action.setUserFlag('AskedForTakeoff', true)
    end)
end
```

That's all. When you ask the tower for takeoff, the text comes up and the flag goes on. Your other triggers can use the flag, so this may be the only script
you need.

- Use TIME MORE 2, and MISSION START nowhere: not as the TYPE, not as the EVENT. CommsBridge isn't there yet at mission start, and with that EVENT the
  trigger never runs.
- Keep the `if CommsBridge then`. Without the mod the mission still runs, and nothing happens when you call.

### Using a script file

For more than a few lines, put them in a file. Write it in any text editor and save it as, say, `radio.lua`, anywhere on your PC. Then make the same trigger,
but with the action DO SCRIPT FILE, and pick your file.

This one does three things:

```lua
-- No CommsBridge on this PC: do nothing
if not CommsBridge then return end

-- Ask for takeoff: a flag goes on. Only the first call counts
local asked = false
CommsBridge.on('wMsgLeaderRequestTakeOff', function(msg)
    if asked then return end
    asked = true
    trigger.action.setUserFlag('AskedForTakeoff', true)
end)

-- Call the tanker: the group Escort (LATE ACTIVATION) appears
CommsBridge.on('wMsgLeaderIntentToRefuel', function(msg)
    local escort = Group.getByName('Escort')
    if escort then trigger.action.activateGroup(escort) end
end)

-- The ground crew have finished refuelling: a message
CommsBridge.on('wMsgGroundCrewRefuelDone', function(msg)
    trigger.action.outText('All fuelled up. Have a good flight.', 10)
end)
```

- To react to another call, add another `CommsBridge.on(...)`.
- DCS puts a copy of the file in the mission, so you only have to share the mission. If you change the file later, pick it again in the trigger and save the
  mission.

## What can I listen for?

Everything on the comms menu, in both directions: what you say and what you're told. There are over 1,000 messages. Some useful ones:

| Name | When |
|---|---|
| `wMsgLeaderRequestTakeOff` | You ask the tower for takeoff |
| `wMsgATCYouAreClearedForTO` | The tower clears you for takeoff |
| `wMsgLeaderInbound` | You call inbound |
| `wMsgLeaderIntentToRefuel` | You call the tanker |
| `wMsgLeaderRequestRefueling` | You ask the ground crew for fuel |
| `wMsgLeaderRequestRearming` | You ask the ground crew to rearm |
| `wMsgGroundCrewRefuelDone` | The ground crew have finished refuelling |
| `wMsgGroundCrewGroundPowerOn` | Ground power is connected |

To find the name of any other, make the call and look: tick **Log every comms-menu radio message** in Options > Special > CommsBridge, and each one is in
`Saved Games\DCS\Logs\dcs.log` with its name. Or see them on the screen as you fly, with this as your script:

```lua
if CommsBridge then
    CommsBridge.on('*', function(msg)
        trigger.action.outText(msg.name .. ': ' .. tostring(msg.text), 10)
    end)
end
```

`'*'` means every message. `msg.name` is its name and `msg.text` is the subtitle.

All the names are on your own PC: CommsBridge writes them to `Saved Games\DCS\Logs\CommsBridge-MessageIds.csv` each time DCS starts. Open it in Excel or any
text editor and search for a word, such as `Taxi`.

## As a mod

Make a folder in `Saved Games\DCS\Mods\tech` with two files in it:

```
Mods\tech\MyMod\CommsBridgeAddon.lua
Mods\tech\MyMod\Mission\MyMod.lua
```

`CommsBridgeAddon.lua` tells CommsBridge what to load:

```lua
return {
    interface = 1,
    features = { { name = 'MyMod', on = true } },
}
```

`Mission\MyMod.lua` is your script. It has the same `CommsBridge.on(...)` as above, and no trigger is needed:

```lua
CommsBridge.on('wMsgLeaderInbound', function(msg)
    trigger.action.outText('Welcome home.', 10)
end)
```

It's there from the next mission you start. CommsBridge finds it by itself.

**Then:**

- Start from a working one: [GroundCrewLog](../examples/GroundCrewLog) is a small mod that shows how long ground power was on. Copy it and change it.
- Settings, an options page, or holding a request for ground power until you're ready: that's all in [ADDONS.md](ADDONS.md).

## Good to know

- **It only listens.** The call goes on to DCS as always. The one thing it can hold back is a request for ground power or air.
- **The player decides.** It runs in missions marked for it, or in every mission if the player has set that.
- **Single player, or the host.** It can't hear the comms menu on someone else's server.
- **It may be up to a second late.** Messages are passed on once a second.

## If nothing happens

Look in `dcs.log` for lines with `CommsBridge`:

- `loaded by the hook` is good. If it says `not loaded`, the zone's name isn't exactly `CommsBridge`.
- That's good, but your script does nothing? Look at the trigger: TYPE is ONCE, EVENT is NO EVENT, TIME MORE is 2.
- `handler error` means your script has a mistake in it. The rest goes on working.

## Who made this

By speed-of-heat, speedofheat@outlook.com. THIS MATERIAL IS NOT MADE OR SUPPORTED BY EAGLE DYNAMICS SA.

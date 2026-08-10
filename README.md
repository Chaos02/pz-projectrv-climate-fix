# Project RV — Cabin Climate Fix (Build 42.20)

Weather leaks straight through an RV cabin's walls: rain always soaks you indoors,
and cabin temperature followed raw outdoor weather regardless of the RV's own
heating. This corrects both, while still respecting whether the AC/heater is
actually switched on.

- **Steam Workshop:** [3781225795](https://steamcommunity.com/sharedfiles/filedetails/?id=3781225795)
- **Fixes:** [\[B42\]PROJECT RV Interior](https://steamcommunity.com/sharedfiles/filedetails/?id=3543229299)
  by **Mickey Knox** — all credit for the original mod belongs to them
- **Requires** PROJECT RV Interior, and loads after it.

This is a **separate companion mod, not a repack.** It contains no files from
PROJECT RV Interior, whose author asks that it not be repacked.

## The bug

RV interiors are not rooms. Each vehicle type gets a strip of plain map tiles
placed far outside the normal playable map, and entering an RV simply teleports you
onto one of those tiles. There is no roof geometry there for the engine's
room/roof detection to find.

Project Zomboid decides "is this square outside" from roof sprites, so **every RV
cabin is permanently flagged outdoors by the engine itself.** Full outdoor rain and
temperature apply exactly as if you were standing in a field — worst during rain.

The base mod's own code fills rain barrels placed *inside* the room from "rain",
which is the same bug, visible from inside the author's own logic.

## The fix

The outdoors flag itself cannot be changed from a mod, so this corrects its effects
on you directly, about once a second, while you are inside any RV interior.

- **Wetness** (body and every worn item) is always driven back down. The interior's
  rain simulation keeps re-wetting the room every tick. The cabin has a roof
  whether or not it has power, so rain should not reach you either way.
- **Body temperature** is corrected *only* if the RV has a real `Heater` part
  installed, switched on, with battery charge available — the same part behind the
  vanilla driver-seat "Heater On/Off" radial toggle, which doubles as AC via a
  negative target temperature. No heater, heater off, or a flat battery means **no
  correction at all**: a desert-parked RV with the AC off still cooks you, a
  snowed-in one with no heater still freezes you.

**Reaching the heater from inside:** the vanilla toggle only works from the
driver's seat, which you are not in once teleported into the interior. Adds a
right-click "Toggle RV Heater/AC" option while you are inside.

Runs authoritatively on whichever process actually owns your character — the server
on a dedicated server, your own game in singleplayer — never on a remote client. So
singleplayer and multiplayer behave the same.

## Sandbox options

| Option | Default | Effect |
|---|---|---|
| Respect vehicle Heater/AC for cabin temperature | on | Off disables the whole temperature behaviour server-wide, leaving only the wetness fix |

## Known issues, not yet fixed

Two more reported problems in the base mod are under investigation for a future
version:

- A tile bug in the school bus interior's back seat row that blocks movement and
  prevents disassembly.
- Odd furniture placement behaviour inside RV interiors.

## Notes

- Safe to add or remove mid-save. No new items, recipes or save data.

## Repository layout

This repository is the Steam Workshop upload folder as-is:

```text
workshop.txt                           Workshop metadata and description
preview.png                            Workshop preview image
Contents/mods/ProjectRVFix/common/     the mod itself
```

`mod.info` must stay CRLF — the in-game uploader reports "missing mod.info"
otherwise.

## Licence

**The Unlicense** — this fix is released into the public domain. Copy it, fold it
into PROJECT RV Interior, ship it in a modpack; no attribution required, though it
is always welcome. See [`LICENSE`](LICENSE).

This covers **this fix only**. PROJECT RV Interior itself remains Mickey Knox's
work under their own terms, including their request that it not be repacked.

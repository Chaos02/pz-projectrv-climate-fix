# Changelog — Project RV Fix

Companion fix for `[B42]PROJECT RV Interior` (workshop `3543229299`, mod id
`PROJECTRVInterior42`). Not a shadow of any base-mod file — ships as its own
`server/` script, `require=\PROJECTRVInterior42`, load order doesn't matter
beyond that.

## 1.1.0 — 2026-08-10

### Changed — temperature now follows the RV's real Heater/AC instead of a flat comfort band

1.0.0's flat 5–28°C indoor band is gone. It made every RV interior a free
climate-controlled shelter regardless of whether anything was actually
running — including a desert-parked RV with no AC on, which should cook you
and didn't.

Discovered that Build 42 vehicles already have a real `Heater` part
(`vehicle:getPartById("Heater")`) — an on/off flag plus a signed target
temperature, so it doubles as heater *and* AC — with its own driver-seat
radial toggle in vanilla (`ISVehicleMenu.lua`, key `VehicleHeater`). This is
exactly the "AC settings of the cabin" to respect instead of inventing a
second system.

New behavior: body temperature is corrected only when the RV has a `Heater`
part, it's switched `active`, **and** the interior currently has power (the
same generator-charge signal `RVServerMP_V3.lua`'s `UpdateGen` already
computes for lights/appliances — reused rather than re-derived, so heater/AC
draws from the same single power model as everything else in the cabin). If
any of those three isn't true, temperature is left completely alone — full
outdoor weather applies, same as unmodified PROJECT RV Interior. Wetness is
unaffected by any of this and stays unconditionally fixed every update, since
having a roof over your head doesn't depend on whether the AC is running.

Getting the live `Vehicle` object required forcing its last-known-position
chunk to load via `getOrCreateGridSquare` — the same trade already made once
for the hidden power generator
(`mod-patches/ProjectRVInterior-IsoGenerator-chunk-nullguard.md`). Accepted
deliberately rather than worked around; can return `nil` (chunk still
streaming, vehicle moved, vehicle destroyed) and every caller just skips that
update rather than erroring.

### Added — context-menu Heater/AC toggle

Vanilla's `Commands.toggleHeater` (`server/Vehicles/VehicleCommands.lua`)
requires `player:getVehicle()` to be non-nil, which is never true once
you've been teleported into the interior room — so the existing driver-seat
radial toggle has no reachable equivalent from inside the cabin. Added a
right-click context-menu option, "Toggle RV Heater/AC," shown whenever you're
inside any RV interior. It performs the identical three-line effect vanilla's
own command does (flip `active`, keep or seed `temperature`, transmit) via
our own vehicle lookup instead of `player:getVehicle()`. Refuses with an
on-screen message if there's no `Heater` part or no power, same gating as the
temperature fix itself.

### Added — `EnableCabinClimateControl` sandbox option

Page "Project RV Fix," boolean, default **on**. Turns off the entire
Heater/AC-respecting temperature behavior (and hides the context-menu
option) when disabled, leaving only the wetness fix — an escape hatch for
servers that want rain kept out but nothing else automated.

## 1.0.0 — 2026-08-10

### Added — cabin climate fix

RV interiors are plain map tiles at `x >= 22560, y in [12060, 12420]`, far
outside the normal playable map, with no roof geometry for the engine's
room/roof detection to find. `square:isOutside()` is baked in as `true` for
every tile in every cabin at map load and has no Lua setter — so full outdoor
rain and temperature apply inside the cabin exactly as if standing in a
field. Worst during rain: the base mod's own `FillRainCollectorsInRoom`
(`RVServerMP_V3.lua`) fills any rain barrel placed inside the room from
"rain", which is the same bug visible from the inside of the author's own
code.

> **Superseded by 1.1.0 below** — the flat temperature band described here was
> replaced with logic that respects the RV's actual Heater/AC part. Kept for
> history; don't read this section as current behavior.

Since the flag itself can't be flipped, `ClimateFix.lua` counters its two
player-facing effects directly, about once a second, for anyone standing in
any RV interior (detected with the same `x > 22500, y > 12000` bounding check
the base mod uses for its own "am I inside" logic):

- **Temperature** is pulled toward a 5-28°C indoor band instead of tracking
  the raw outdoor reading, so a snowed-in or heatwave-parked RV doesn't
  freeze or cook you, while mild weather still reads as mild.
- **Wetness** - body and every worn clothing item - is driven back to 0 each
  update, because the rain simulation keeps re-wetting the room every tick.

Deliberately not gated on the hidden generator's charge/power state - staying
independent of it means this keeps working even while power is broken or
mid-repair. A charge-aware version (unheated cabin drifts colder in winter,
heated one holds the comfort band) is a plausible v1.1, not done here.

Server-authoritative: runs in singleplayer and on the dedicated server
(`if isClient() then return end`), never on a remote MP client, so every
player benefits without needing per-client trust.

### Known, not fixed — see [NOTES.md](NOTES.md)

- **School bus interior: back seat row blocks movement and can't be
  disassembled.** The character tries to path through the room's west wall
  to reach the interaction tile, gets stuck, and gives up. Root cause is very
  likely wrong seat-object placement/anchoring in the bus room's own map
  tiles (`map_distanciado`/`map_rv` lotheader data) - a tile-authoring bug,
  not something `ClimateFix.lua`'s Lua-only approach reaches. Needs an
  in-game reproduction (exact seat tile, sprite name) before a targeted patch
  is possible; not attempted in this release.
- **Furniture placement inside RV interiors is "very odd."** Not yet
  root-caused. Candidate explanations in NOTES.md; needs reproduction steps
  from you (what furniture, what happens when placing it) to narrow down.

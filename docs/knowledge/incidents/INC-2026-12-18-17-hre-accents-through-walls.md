---
id: INC-2026-12-18-17
date: 2026-12-18
milestone: HRE 0.4 (prototype/hre-fixtures, a92d02c)
status: fixed-verified
certainty: confirmed # the selection through walls is confirmed; a visible leak was not seen
agent: not attributable from Git
origin: HRE 0.4 commits 55606ec (HREFixtures.luau) and bde8b09 (HorrorRender.client.luau)
files: [src/client/HREFixtures.luau, src/client/HorrorRender.client.luau, tests/hre_fixtures.luau]
tags: [incident, hre, lighting]
---
# HRE accent lights are chosen through walls and have no shadows

**Description.** Live check in Studio (2026-12-18, Ultra): the 0.4 fixture code picks shelter lanterns by distance only, so rooms get an `HREAccent` from a lantern on the other side of a wall. Seen at room centres: storage room ← kitchen lantern (through `StorageWall_S_End`, 0.6 stud thick); pantry ← storage and kitchen lanterns; secondary bedroom ← upper hall lantern (through `HallWall_E_Upper_S2`). Every accent has `Shadows = false`, while the lanterns they copy have `Shadows = true`, so an accent's light is not stopped by the wall.

**Root cause.** By design in 0.4: the selection does not test occlusion (docs/HRE.md says so) and accents are made without shadows to keep them cheap.

**Consequences.** In the cases measured the leaking accent is weak (brightness 0.01–0.09 at 10–17 studs; the cap is 35% of 0.54) and no leak could be told apart in the captures (`docs/screenshots/hre-live/21`–`24`). A brighter or closer lantern behind a thin wall could light a room that should be dark, which matters for a horror map. It also uses one of the 1–4 accent slots on a light the player cannot see.

**Why it was missed.** The 0.4 checks were offline; the docs asked for this exact live check.

**Correction.** Owner chose a line-of-sight check (2026-12-18). With each 0.5 s index refresh, `HREFixtures` asks `visible(part, position)` for fixtures within 36 studs and leaves the hidden ones out of the ranking. `HorrorRender` raycasts from the fixture to the character's head (+1.5) and chest, ignoring the Lighting folder, the character and parts with Transparency ≥ 0.95. Accents keep no shadows.

**Verification.** Before: live Studio, single client — selection lists and raycasts per room; U on/off captures in the storage room (Sunset) and secondary bedroom (Night). After the fix: Lune `tests/hre_fixtures.luau` "Fixture line of sight OK" (hidden → no accent, visible again → accent back, one check per 0.5 s, far fixtures not ray-tested); live Studio at Sunset, Ultra, room centres: each ground and upper room gets only its own lantern (storage no longer gets kitchen; pantry and secondary bedroom get none; living room no longer gets the hall lantern behind `HallWall_W_Ground_S2`); market Day 0, 30 points between gondolas unchanged (max 4), only the back row (z 94) lost tubes behind the wall. No HRE errors in Output.

**Prevention rule.** Any client light that copies a map light copies its shadow setting, or the selection checks line of sight.

**Related.** [[audit-log/2026-12-18-hre-live-verification]], [HRE](../../HRE.md).

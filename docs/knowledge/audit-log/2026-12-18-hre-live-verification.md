---
date: 2026-12-18
scope: live verification of HRE 0.1–0.4 against the docs/HRE.md acceptance criteria (no code changes)
branch: prototype/hre-fixtures (PR #17, a92d02c)
tags: [audit, hre, visual, performance]
---
# HRE live verification

Owner request (2026-12-18): verify only. No code, colour or profile changes; no merge, publish or upload; the cloud place was not opened. Captures: `docs/screenshots/hre-live/` (numbers below).

**Setup.** Local test copy built from the branch: `rojo build default.project.json -o build/hre.rbxl`, opened in Studio, Play solo, then Local Server with 2 clients (`StudioTestService:ExecuteMultiplayerTestAsync`). Machine: Intel i5-11400F, NVIDIA RTX 4060 (driver 32.0.16.1088), 31.9 GB RAM, monitor 2560×1080 at 60 Hz, Studio client viewport 1666×636. Roblox graphics quality: Studio default (automatic), not changed. Inputs sent by the Studio MCP (keyboard) and state read with client scripts.

## Automated (run here)
| Check | Result |
|---|---|
| `lune run tests/hre.luau` | HRE logic, volume boundaries, analog, lighting: OK (exit 0) |
| `lune run tests/hre_fixtures.luau` | Fixture lifecycle OK (exit 0) |
| `lune run tests/run_tests.luau` | 51 passed, 0 failed |
| `lune run tools/compile_all.luau .` | 49 files, 0 failed |
| `rojo build default.project.json -o build/hre.rbxl` | ok |

## Live in Studio
| Criterion | What was done | Seen |
|---|---|---|
| 1. A/B per profile | J, then L through the 7 profiles; K for each pair, 1.5 s after each key, Medium, Day 1 Day phase | 14 captures `03`–`18`. Output printed the expected profile and A/B each time. HREGrade values per profile match docs/HRE.md (e.g. Supermarket 223/244/215, Night 202/226/239). |
| 2. Normal view | Day 0 market (B `01`, A `02`), shelter rooms, Sunset → Night, dawn rations, match end (Defeat on Day 2: nobody ate, by the rules, `26`) | HUD, timer, ration screen and red warning text readable in A and B. HRE turned itself off at MatchEnd (0 objects). Output: no HRE error or warning; only Studio plugin icon errors and asset 203785492. Threat warnings not seen: threats are disabled in this build, so none appeared. |
| 3. K ×10 + reset | 11 presses of K, then `LoadCharacter` | B: 1 HREGrade, 1 HREBloom, 0–1 HRELocalFill (1 only inside J). A: 0 of each, 0 HREAccent. After the reset: still 1/1, camera Custom on the Humanoid. After leaving J: camera back, WalkSpeed 14, fill removed. |
| 4. Two clients | K on Player1 only | Player1: 0 HRE objects, overlay off. Player2: unchanged (1 grade, 1 bloom, 2 accents, same tint, phase DawnRation). Same server ClockTime/Brightness on both. Server: 0 HRE objects. Captures `27`, `28` (ration screen on top). |
| 5. Frame time | 30 s per mode after 3 s warm-up, character anchored in the living room, same camera | See table. Every mode is capped by the 60 Hz display, so differences under 16.7 ms cannot be seen here. |

| Mode | Median ms | p95 ms | Max ms | Phase |
|---|---|---|---|---|
| A (HREEnabled=false) | 16.66 | 17.96 | 22.0 | DayZero |
| B Low | 16.66 | 18.04 | 41.4 | DayZero → DawnRation (spike at the change) |
| B Medium | 16.69 | 18.05 | 20.0 | DawnRation |
| B High | 16.67 | 17.97 | 21.2 | DawnRation → Day |
| B Ultra | 16.67 | 18.13 | 20.9 | Day |

**Luminaires 0.4 (U, P).**
- Market, Day 0, Ultra, 36 points between the gondolas: at most 4 accents (1–4 by place), all on FluorescentTube parts, none with shadows. 51 of the 90 tubes are dark; none of them got an accent. EXIT and lane signs keep their look (`19`/`20`).
- Shelter: accents only at Sunset and Night (none in DayZero or Day). In the living room at Sunset: 2 accents, Low 1, Medium/High/Ultra 2 (only two lanterns in range there).
- Between floors: no accent crossed floors (basement 0, upper floor only upper lanterns).
- Thin walls: accents are chosen through walls and have no shadows: [[incidents/INC-2026-12-18-17-hre-accents-through-walls]]. No visible leak told apart in `21`–`24`.
- After U off or K to A: 0 HREAccent every time.

**Analog 0.3 (M, N, G, Y, V, reduced motion).**
- Low creates no grain image. Medium, High and Ultra create it.
- Lines: 0, 0, 80, 120 by quality.
- In High, N turns the grain off and on, Y turns the lines off and on, and V turns the vignette off and on. G showed the tracking band within 14 s.
- In J, the grain stays still until M is pressed. With M on, it moves and the band shows.
- With HREReducedMotion, the grain and band are gone, and the lines and vignette stay still.
- In A, the overlay is disabled and no grain is left.
- No "Grain unavailable" warning.

**Key conflicts.** J, K, L, P, U, M, N, G, Y and V are not used by the game, and none was seen to trigger a game action. The game uses E, F, Left Shift, I, B, R, H, T, F8, Esc, Backspace and the gamepad buttons. The HRE ignores keys while a text box has focus and keys the game already handled. Gamepad and touch were not tested.

## Visual opinion (not a pass/fail)
- **Interior, Night, Supermarket, Kitchen and Basement:** the B tints are clear and match their goals (warm lamp, cold night, green fluorescent).
- **Day profile inside the living room:** close to A, only slightly warmer and darker (`05`/`06`).
- **Grain and lines:** very faint in the captures (JPEG may hide them).
- **Market, Day 0:** B is greener and slightly brighter than A. The "LIMIT 2 WATER" sign reads better in B (`01`/`02`).

## Not done or not verified
- **Mouse clicks (INC-13):** this branch does not have the PR #12 fix, but clicks were not tested here.
- **Gamepad, touch devices and the Dossier reduced-motion toggle:** not tested. Reduced motion was tested only through the attribute.
- **Frame time:** under 16.7 ms it cannot be measured on a 60 Hz display, and it was measured in Studio, not in the Roblox player.
- **Phase:** the seven A/B lab pairs share a phase (Day 1 Day), but the frame-time modes span DayZero to Day.
- **Night threats:** threats are disabled, so night warnings could not be seen.

## Follow-up: INC-17 fixed (owner chose the raycast)
Line-of-sight check added to the 0.4 accent selection (`HREFixtures.luau`, `HorrorRender.client.luau`, test in `tests/hre_fixtures.luau`). Lune HRE suites OK, general suite 51/51, compile 49 ok, `rojo build` ok. Live in Studio (`build/hre_los.rbxl`, Sunset, Ultra): every shelter room now gets only its own lantern; the market aisles are unchanged. Details in [[incidents/INC-2026-12-18-17-hre-accents-through-walls]].

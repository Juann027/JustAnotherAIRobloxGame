---
name: playtest-qa
description: Verification standards distinguishing automated Lune logic tests, Rojo builds, live Studio MCP interaction tests, and multi-client coverage.
---

# Playtest & QA Skill

## Verification Layers (Report Each Separately)
1. **Automated Luau Logic Tests (`lune run tests/run_tests.luau`)**: Exercise core state machines, conservation laws, failure atomicity, edge cases, and simulated 2-player concurrency. Avoid trivial/repetitive assertions.
   - Also run `python3 simulations/survival_economy.py` when economy data changes, and rebuild the map (`lune run tools/build_map.luau`) to confirm `map/AuthoredMap.rbxm` is unchanged unless the map was meant to change.
2. **Syntax & Build Check**: Compile-check all `.luau` files via `lune` (`luau.compile`) and run `rojo build default.project.json -o build/<milestone>.rbxl`.
3. **Live Roblox Studio Playtest (MCP)**:
   - Do not stop at "game started without errors".
   - Exercise actual end-to-end interactions in Play mode (collecting items, transitioning to Shelter, depositing, upgrading, observing real capacity change, damaging/restoring rooms, verifying blocked access & item preservation, testing unauthorized rejection and match reset).
   - Inspect Studio Output for zero game script errors and capture screenshots of key gameplay states.
4. **Multi-Client Verification**: Run 2-client Studio Local Server when supported; if MCP only supports single-client Play mode, explicitly report that limitation alongside automated 2-player concurrency test results.

## Honesty Rules
- Never invent test counts, screenshots, or multi-client results.
- Always state clearly what was verified live in Studio vs verified in Lune vs left for manual owner testing.

# JustAnotherAIRobloxGame
Working repository name for an original 1–4 player Roblox cooperative psychological horror/survival management game. Public title TBD.

Collect supplies in 60 seconds, manage your shelter by day, survive the night. Planned five episodes; first release contains only Episode I.

Start with [AGENTS.md](AGENTS.md), [game design](docs/GAME_DESIGN.md), [roadmap](docs/ROADMAP.md) and [status](docs/STATUS.md).

## Running Version 0.1.0 (Rojo + Roblox Studio)
Source of truth is Git + [default.project.json](default.project.json) (Rojo 7.x). All graybox geometry is generated at server startup by `src/server/WorldBuilder.luau`, so a fresh checkout builds directly into a runnable place file with no external mesh or audio asset dependencies.

```bash
# Option A: Build a standalone place file and open it in Roblox Studio
rojo build -o build/vertical-slice.rbxl

# Option B: Live-sync into an open Roblox Studio place with the Rojo plugin
rojo serve
```

## Running Automated Luau Logic Tests (Lune)
```bash
lune run tests/run_tests.luau
```

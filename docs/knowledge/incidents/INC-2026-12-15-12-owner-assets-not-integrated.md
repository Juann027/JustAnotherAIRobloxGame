---
id: INC-2026-12-15-12
date: 2026-12-16
milestone: "0.7.1 → 0.7.3"
status: fixed-verified
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "assets first recorded in fec76ec (0.7.1, A06 complete); import plan only in 9bd280d (0.7.2); 0.7.3 (496d05c) staged keycaps only"
files: [docs/ASSET_IMPORT.md, docs/PLAYTEST_FEEDBACK.md, docs/STATUS.md, src/server/Map/]
tags: [incident, assets, visuals]
---
# Owner-provided Blender assets A01–A06 still unused

**Description.** The owner supplied batches A01–A06 (55 FBX models, per the owner) for food, water, tools, materials, survival equipment, furniture and analog technology. Three milestones later the game still shows placeholder parts for those objects. No mesh has been imported, and no manifest or swap step exists.

**Root cause.** Each milestone treated the import as someone else's next step. 0.7.1 recorded the batches; 0.7.2 wrote an investigation plan (`docs/ASSET_IMPORT.md`) and stopped at the need for upload permissions; 0.7.3 inspected the archives and staged only four keycap images. The blockers (Studio import or Open Cloud scopes, owner consent per upload, FBX scale) were described but never turned into an owner request or a tracked task.

**Consequences.** The playable build does not reflect the owner's art; visual and UI work was reviewed against placeholders; status reports could read as "environment done" while supplied assets sat unused.

**Why it was missed.** Milestone status focused on systems and placeholders; no checklist compared the asset library with what the game uses, and "asset integration" had no acceptance criterion.

**Correction.** Not fixed in 0.7.3.1 (out of scope by owner decision). Asset integration belongs to Claude Code in the upcoming milestone. Agents must not import or recreate the models outside that milestone.

**Verification (0.7.3.1).** Repository inspection: `assets/` holds only `assets/prompts` keycaps; `docs/ASSET_IMPORT.md` says nothing was imported.

**Progress (0.7.4a, branch `phase/0.7.4a-asset-infrastructure`).** The 55 FBX are in the repository unchanged (`assets/source/owner/`), measured into a generated manifest, registered with their ItemIds, AssetKeys and shelf pools, and wired into the map (72 new marker parts), pickups, dropped items, expedition loot, supermarket shelf decor, shelter furniture and inventory previews. Status per model: [OWNER_ASSET_STATUS](../../assets/OWNER_ASSET_STATUS.md) (55 prepared, 0 imported). The Studio import itself is still needed: MeshParts need uploaded asset ids, which the cloud environment cannot create ([ASSET_IMPORT](../../ASSET_IMPORT.md)). Status stays open until the models are seen in Studio.

**Import (0.7.4a, Studio, 2026-12-16, with the owner's OK for the uploads).** All 55 FBX were imported in Studio with the "OwnerAssets" preset (meters, anchored, meshes not merged). Studio uploaded the meshes and textures and generated the asset ids; none was typed by hand. Result: 160 MeshParts, all textured. `stage_owner_imports.lua` first moved 0 models, because `Workspace` is itself a Model in the engine; it was fixed, then moved 55. `split_owner_assets.luau` wrote 55 `.rbxm` files with 0 blocked.

**Live result (Play in Studio, client view).** 53 of 55 models in the world, 33 map spots dressed, 428 of 430 shelf volumes dressed. Four layout bugs blocked models from reaching the shelves and were fixed with tests:
- the shelf budget (1400, two rows) ran out after 99 volumes;
- same-named sibling volumes shared one seed, and the old generator lost precision in doubles, so every household shelf got the same products (`AssetFit.VolumeSeed`, Park–Miller);
- a "ransacked" gap could come before the first product and empty a short shelf;
- one cluster of backpacks filled a whole equipment shelf, so the sleeping bag never appeared (shuffled bag, cluster capped at a third of the shelf).
Two models were then blocked: `A04_02_AdvancedBackpack` (1.97 studs) and `A04_09_TravelerPack` (2.12 studs) were taller than every equipment shelf (1.90). The owner chose a taller shelf: the two equipment shelves in the shelter storage room went from 7 to 8.2 studs (2.30 per level), and a test checks that every shelf model fits a volume of its pools. Live after that: **55 of 55** in the world. Details per model: [OWNER_ASSET_STATUS](../../assets/OWNER_ASSET_STATUS.md).

**Prevention rule.**
- Before creating a placeholder or replacement model, inspect the owner's asset library and use the supplied model when one exists.
- Record each import blocker explicitly (what is needed, from whom) in STATUS and as an owner request.
- Never report visual integration as complete while supplied assets remain unused; list the unused batches instead.
- Never recreate an owner model.

**Related.** [[lessons/L-004-claims-need-evidence]], [ASSET_IMPORT](../../ASSET_IMPORT.md)

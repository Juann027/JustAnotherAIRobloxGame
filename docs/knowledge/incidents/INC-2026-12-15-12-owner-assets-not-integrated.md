---
id: INC-2026-12-15-12
date: 2026-12-16
milestone: "0.7.1 → 0.7.3"
status: in-progress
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

**Prevention rule.**
- Before creating a placeholder or replacement model, inspect the owner's asset library and use the supplied model when one exists.
- Record each import blocker explicitly (what is needed, from whom) in STATUS and as an owner request.
- Never report visual integration as complete while supplied assets remain unused; list the unused batches instead.
- Never recreate an owner model.

**Related.** [[lessons/L-004-claims-need-evidence]], [ASSET_IMPORT](../../ASSET_IMPORT.md)

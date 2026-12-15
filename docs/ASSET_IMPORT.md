# Importing the owner's FBX assets (investigation, 0.7.2)

Status: **investigation only — nothing has been uploaded or imported.** The owner's models must never be recreated by agents.

## What exists
`Downloads/ROBLOXGAME_02_Assets/Assets/Survival_Horror_Assets_Roblox.zip` holds the owner's batches (A01 Food & Water, A03 Tools & Materials, A04 Survival Equipment, A06 Analog Technology, …) as **FBX** files of 20–70 KB each, plus `Scripts/AnalogProps.lua`, `Scripts/PropHinges.lua` and `LEIA-ME.txt`. The A01–A07 folders contain PNG previews.

## Option A — Studio 3D Importer (manual, owner-driven) — recommended first
1. In Studio: **File → Import 3D** (or Avatar/Home tab → *Import 3D*), select one or several `.fbx` files.
2. In the importer preview, check scale (FBX usually arrives 1 cm = 1 stud → too large), keep **Anchored** enabled, keep *Insert using scene position* off.
3. Import. Studio uploads the meshes to the owner's account (MeshPart asset IDs) and inserts a Model in Workspace.
4. Rename the Model to its **AssetKey** (e.g. `item_canned_beans`, `prop_shelter_refrigerator`) and move it to `ServerStorage.ImportedAssets` (see "Preservation" below).

Pros: owner sees each model before upload, no API permissions needed, textures handled by the importer UI. Cons: manual, one batch at a time.

## Option B — Studio MCP + Open Cloud (agent-driven)
The Studio MCP exposes `open_cloud_invoke` and `insert_asset`. Flow (per the `rbx-import-asset` skill):
1. Owner grants, in Studio's **MCP Permissions**: *Publish & manage assets → `asset:read` + `asset:write`*, and approves an **upload folder** (the FBX files must be unzipped into it by the owner; agents don't move the owner's files).
2. Agent probes scopes, reads each FBX header (unit scale, axes, triangle counts vs the per-mesh limit), then `POST /assets/v1/assets` (`assetType: Model`) per file and polls the operation until moderation is `Approved`.
3. `insert_asset` → verify mesh count, textures/colours, **scale** (expect ~28× too big for FBX), anchoring, orientation; screenshot.
4. Store result as in "Preservation".

Important: uploads create **permanent assets on the owner's account** (Open Cloud cannot delete Model/Image assets). Needs explicit owner consent per batch. Never re-upload to bypass a pending moderation state.

## Option C — Blender MCP → GLB → Option B
If the owner keeps the `.blend` sources, the Blender MCP can export GLB with embedded textures (preferred format), avoiding FBX unit issues. Still requires Option B permissions and consent.

## Preservation when the map is regenerated
`tools/build_map.luau` rebuilds `map/AuthoredMap.rbxm` from Luau only, so **imported meshes must never live inside `AuthoredMap`** or they would be lost on the next regeneration. Planned contract (to implement when the first import happens, not in 0.7.2):

1. **Storage** — imported models live in `ServerStorage.ImportedAssets/<AssetKey>` (Model, anchored, pivot at the base centre, facing −Z). This folder is persisted by Rojo as `assets/ImportedAssets.rbxm` (`"$path"` entry under ServerStorage in `default.project.json`), committed to Git. After an import in Studio, right-click the folder → *Save to File* over that path (or export via the Rojo plugin) and commit.
2. **Manifest** — `src/shared/AssetManifest.luau` maps `AssetKey → { Source = "ImportedAssets", Scale, YawOffset }` so code knows which keys have a real asset.
3. **Placeholders stay** — the map modules keep placing placeholder parts/models with the `AssetKey` attribute (already the case for interactables, doors, windows and pickups via `ItemCatalog`).
4. **Swap step** — at server start (after `ensureAuthoredMap`) a small `AssetSwap` pass clones `ImportedAssets[AssetKey]` onto every placeholder with that key: aligns pivot to the placeholder's base, copies gameplay attributes/prompts to the new root, hides (Transparency 1, CanCollide kept as the collision proxy) the placeholder. Pickups do the same in `spawnPickupPart`.
5. Result: regenerating the map never touches imported art; adding an asset only needs the import + manifest entry; deleting the manifest entry falls back to the placeholder.

`Scripts/AnalogProps.lua` and `Scripts/PropHinges.lua` from the owner's zip were not read into the game yet; review them before wiring hinges, because door/window motion is currently driven by `ClosedCFrame`/`OpenCFrame` attributes in `WorldBuilder`.

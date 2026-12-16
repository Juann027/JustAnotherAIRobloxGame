# Importing the owner's models (0.7.4a)

Status: **the game is ready for the owner's 55 models; none is imported yet.** This replaces the 0.7.2 investigation plan with what is implemented on `phase/0.7.4a-asset-infrastructure`. Never recreate an owner model, never invent an asset id. Per-model status: [assets/OWNER_ASSET_STATUS.md](assets/OWNER_ASSET_STATUS.md).

## What the cloud environment could and could not do
| Step | Cloud (no Studio) | Evidence |
|---|---|---|
| Extract the `.rar` and the nested zips, keep originals | done | `assets/source/SOURCE.md` (hashes) |
| Read every FBX: axes, units, size, parts, hinge markers, textures | done with Blender's Python module (`bpy`, headless) | `tools/assets/owner_manifest.py` → `src/shared/Assets/OwnerAssetManifest.luau` |
| Render previews of all 55 | done (Cycles, CPU) | `docs/assets/owner_models_contact_sheet.jpg` |
| Convert FBX to GLB/OBJ | possible with the same `bpy`, not needed: Studio and Open Cloud both accept FBX | — |
| Create `MeshPart`s the game can show | **blocked**: a MeshPart needs a mesh asset id that only exists after an upload | — |
| Upload through Open Cloud (`POST /assets/v1/assets`, type Model accepts `.fbx/.gltf/.glb`) | **blocked**: needs the owner's API key with asset write permission, and creates permanent assets on the owner's account. Owner decision; no key exists here | [Open Cloud assets guide](https://create.roblox.com/docs/cloud/guides/usage-assets) |
| Build meshes at runtime with `EditableMesh` from vertex data, no upload | investigated, not used: it would ship tens of MB of vertex and texture data in source, has platform restrictions I could not confirm from here, and still needs Studio to check | — |
| Write `.rbxm` files once Studio has imported | done as a tool: `tools/assets/split_owner_assets.luau` (tested on synthetic exports) | — |

So the one step left is the Studio 3D import. Everything after it is scripted.

## Facts about the FBX pack (measured)
- Binary FBX 7400, **Y up, +Z front axis, centimetres** (UnitScaleFactor 100). Each model rests on its base, centred, facing Blender −Y (the camera side in the previews). 32,904 triangles in total, 1,992 at most per model.
- Textures are embedded (atlases up to 1024 px). Hinge and clock markers are magenta parts named `…_Hinge`, `…_HingeDir`, `…_Pivot`, `…_Mark12`, `…_Mark3`, `…_Press`, `…_Eject`.
- The game resizes each clone to the real size from the manifest (1 stud = 0.28 m), so the importer's unit choice does not change the result. Hand props are drawn 1.6× (`Config.Assets.PropScale`) so they read at third-person camera distance.

## How the game uses them (no Studio needed for this part)
- `src/shared/Assets/AssetRegistry.luau`: each model's role (collectible, decor, furniture, electronics, equipment), the ItemIds and AssetKeys it replaces, the shelf pools it fills, and its hinge or clock motion.
- `src/shared/Assets/OwnerModels.luau`: finds `ReplicatedStorage.OwnerAssets/<Name>`, clones it without scripts, prompts, ClickDetectors or DragDetectors, hides markers, anchors, normalises size, moves the pivot to the bottom centre and turns it by `Config.Assets.ImportFrontYawDegrees` (180 for this pack). Also makes inventory `ViewportFrame` previews.
- `src/server/OwnerAssetDresser.luau` (server, at start): furniture, appliances and electronics on every map spot marked with `OwnerPivot`; owner models inside pickups, dropped items and expedition loot. The gameplay part keeps its prompt, collision and focus; only its look changes.
- `src/client/OwnerAssets.client.luau` (each client): fills supermarket gondolas, checkout racks, the bakery case, pharmacy and hardware shelves and some shelter shelves with decor from the shelf pools. Decor is local, has no collision, cannot be focused and is never loot. Also runs the wall clock.
- `src/shared/Assets/OwnerPropMotion.luau`: the owner's hinge and clock maths without native prompts. Doors and lids can be opened by code; no gameplay uses them yet.
- With nothing imported, every lookup returns nil and the game looks exactly like 0.7.3.1.

## Handoff: Studio import (Claude Code with Studio)
1. Check out `phase/0.7.4a-asset-infrastructure`, `rojo serve`, connect, open the place.
2. **File → Import 3D**, select the 55 `.fbx` under `assets/source/owner/Survival_Horror_Assets_Roblox/` (by batch is fine). Settings from the owner's `LEIA-ME.txt`: units **Meters**, **Anchored** on, **Merge Meshes off** (hinged parts must stay separate), insert in Workspace. This uploads the meshes to the account that owns the place: ask the owner before the first upload.
3. Paste `tools/studio/stage_owner_imports.lua` into the Command Bar. It moves the models into `ServerStorage.OwnerAssetsStaging` and lists missing names. Do **not** import into `ReplicatedStorage.OwnerAssets`: Rojo owns that folder and a live sync removes anything that is not a file.
4. Right-click `ServerStorage.OwnerAssetsStaging` → **Save to File…** → e.g. `/tmp/owner_import.rbxm`.
5. `lune run tools/assets/split_owner_assets.luau /tmp/owner_import.rbxm` → writes `assets/roblox/OwnerAssets/<batch>/<Name>.rbxm`, strips scripts and prompts, refuses MeshParts without a MeshId. Then `lune run tools/assets/status_table.luau` to refresh the status table.
6. Let Rojo sync, delete the staging folder, press Play and check, in this order:
   - Sofa `A05_01_Sofa` in the living room faces into the room. If it faces the wall, set `Config.Assets.ImportFrontYawDegrees = 0` and replay (one setting for all models).
   - Supermarket: gondolas show products (the coloured boxes disappear), the 24 loot items are the owner's models, E collects them, the golden outline is on the model.
   - Inventory: slots show a 3D preview for the 13 mapped items.
   - Shelter: fridge, food cabinet, kitchen counter, couch, beds, tables, chairs, bookshelf, wardrobe, TV, VHS, radio, phone, clock (hands move with in-game time), floor lamp.
   - Output: `[OwnerAssets] N map spots dressed; 0 registered models not imported yet`.
7. Commit `assets/roblox/OwnerAssets/**` and the refreshed status table on the same branch.

Size budget: shelf decor is capped at `Config.Assets.MaxShelfDecorModels = 1400` clones per client. If the supermarket feels heavy, lower that number or set `ShelfDecorMaxRows = 1`.

Mouse report: before or after the import, read the `[InteractionDiagnostics]` lines in Output and follow [INC-2026-12-16-13](knowledge/incidents/INC-2026-12-16-13-mouse-collects-pickups.md).

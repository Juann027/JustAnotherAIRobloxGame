# OwnerAssets (Rojo → ReplicatedStorage.OwnerAssets)

The owner's imported models live here as `.rbxm` files, one per model, grouped by batch:

```
assets/roblox/OwnerAssets/A01_Food_Water/A01_01_CannedBeans.rbxm
...
assets/roblox/OwnerAssets/A06_Analog_Electronics/A06_08_EmergencySpeaker.rbxm
```

Each file holds one `Model` whose name is the original FBX name (`A01_01_CannedBeans`). The game finds
models by name anywhere under `ReplicatedStorage.OwnerAssets`, so the folder layout is only for people.

This folder is empty until the models are imported in Roblox Studio (MeshParts need asset ids that only
Studio's importer or the owner's Open Cloud key can create). Follow `docs/ASSET_IMPORT.md`, then run
`lune run tools/assets/split_owner_assets.luau <export.rbxm>` to write the files here.

Rojo owns this folder: a live sync removes anything inside `ReplicatedStorage.OwnerAssets` that is not a
file here. Never import straight into it in Studio; import into `ServerStorage.OwnerAssetsStaging` and
export as described in the guide.

# Owner asset sources

## Where these files come from
`Assets(1).rar` on `main`, commit `a62784b` ("Add files via upload"), uploaded by the owner.
SHA-256 `c0f279b6f147be6bfe60eea5265a86a965e45dacf7649898e17950ad27308c42`, 26,027,978 bytes.

Nested archives inside it:

| Archive | SHA-256 | Kept here |
|---|---|---|
| `Survival_Horror_Assets_Roblox.zip` | `1d13d5d316292f3d0fea4243e46a091847e187d100272d4ffc7e0b149bd930c9` | extracted, unchanged: `owner/Survival_Horror_Assets_Roblox/` |
| `kenney_input-prompts_1.5.zip` | `ac2fcf599080b0f3ba2d174c9474db6df1a0e96ff0662580e2da79a122ab78a1` | license only (`third_party/kenney_input-prompts_1.5/`); the keycaps the game uses are in `assets/prompts/` |
| `kenney_particle-pack (1).zip` | `b631d4b07f7002549fdcf155f01141ad482f79f3440e4e301eed49ce5f1d8958` | license only (`third_party/kenney_particle-pack/`) |
| `kenney_skyboxes.zip` | `ff339713105fe1b777ecafa0b66094e8fb1431cfcf88df761b9ad015aadf4028` | license only (`third_party/kenney_skyboxes/`) |

## Layout
```
owner/Survival_Horror_Assets_Roblox/
  A01_Food_and_Water/ … A06_Analog_Technology/   55 FBX (binary FBX 7400, Y up, +Z front axis, centimetres)
  Scripts/PropHinges.lua, Scripts/AnalogProps.lua   owner sample scripts (reference only, never synced)
  LEIA-ME.txt                                       owner instructions
third_party/<pack>/License.txt                      Kenney CC0 licenses
```

## Decisions
- Original names, folders, textures (embedded in the FBX) and scripts are kept byte for byte.
- The `.rar` stays on `main` only. It is not copied to this branch, and the Kenney packs are not extracted here, so nothing is stored twice. The extracted owner pack is 2.2 MB, so Git LFS is not needed.
- `default.project.json` does not sync this folder. The owner's sample scripts create native ProximityPrompts, which would bypass the game's E/F input path (INC-2026-12-15-09). `src/shared/Assets/OwnerPropMotion.luau` ports their hinge and clock maths without prompts.
- The game reads models from `assets/roblox/OwnerAssets` (Rojo → `ReplicatedStorage.OwnerAssets`), filled after the Studio import. `src/shared/Assets/OwnerAssetManifest.luau` is generated from these FBX by `tools/assets/owner_manifest.py` (Blender's Python module, headless).

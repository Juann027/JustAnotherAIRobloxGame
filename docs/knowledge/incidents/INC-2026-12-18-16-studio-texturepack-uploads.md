---
id: INC-2026-12-18-16
date: 2026-12-18
milestone: 0.7.4c (seen during 0.7.5 live tests)
status: suspected
certainty: suspected
agent: not attributable from Git
origin: unknown; the place built from phase/0.7.4c-texture-batch2 (2faacb4) and phase/0.7.5-dev-mode
files: []
tags: [incident, assets, studio, upload]
---
# Studio tries to upload "TexturePack" assets when the local place loads

**Description.** Opening the local place built from the branch (`build/dev_mode2.rbxl`) and starting Play printed six times: `Failed to upload TexturePack (Reason: PublishService AssetUpload failed ... HTTP 429 ... Rate limit exceeded for TexturePack uploads ...). PBR textures may not be visible in game. Change a TextureId property to retry.` So Studio itself tried to create assets on the owner's account and was stopped by a rate limit. No agent called an upload tool.

**Root cause.** Not found. Suspected: Studio packs the images of some PBR-capable instance (a `MaterialVariant` or a `SurfaceAppearance`) into a TexturePack asset when the place loads. Since 0.7.4c the map has 13 `MaterialVariant`s with a `ColorMap` (`assets/roblox/MaterialService/Owner*.model.json`); the owner models (0.7.4a) may carry `SurfaceAppearance`s. Which one triggers it was not identified.

**Consequences.** Possible uploads to the owner's account that nobody asked for (the owner's rule: no uploads without OK). Here every attempt failed (429), and the textures still rendered in the captures.

**Why it was missed.** Earlier passes did not read the whole Output for upload messages; the message appears only once the rate limit is hit.

**Correction.** None yet (out of the 0.7.5 scope). Next step: in a place opened without Play, look for `SurfaceAppearance` and `MaterialVariant` instances whose maps point at local or non-asset content, and check the owner's Creator Dashboard for TexturePack assets created on 2026-12-18.

**Verification.** Live Studio Output only (2026-12-18, two sessions).

**Prevention rule.** In every live pass, search the Output for "upload" and report any hit.

**Related.** [[incidents/INC-2026-12-15-12-owner-assets-not-integrated]], [ASSET_IMPORT](../../ASSET_IMPORT.md).

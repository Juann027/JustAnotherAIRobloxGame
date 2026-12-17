---
id: INC-2026-12-16-14
date: 2026-12-16
milestone: "0.7.4a → 0.7.4b"
status: fixed-verified
certainty: confirmed (seen live in Studio)
agent: not attributable from Git (see agents/README)
origin: "c75c2dd (0.7.4a owner model integration)"
files: [src/shared/Assets/AssetRegistry.luau, src/shared/Assets/OwnerModels.luau]
tags: [incident, assets, visuals]
---
# The owner's CRT television faced the wall

**Description.** In the living room the owner's `A06_01_CRTTelevision` stood on the rack with its screen toward the window and the wall; the room saw the back of the set. 0.7.4a's live pass listed the "TV corner" as seen, but the corner is dark and backlit by the window, so the direction of the screen was not judged.

**Root cause.** Every imported model is turned by one global value, `Config.Assets.ImportFrontYawDegrees = 180`, which is right for the sofa and the other furniture checked live. The CRT was modelled with its screen on the other side, and the registry had no way to correct a single model.

**Correction (0.7.4b).** `AssetRegistry` entries take an optional `FrontYawDegrees`, added on top of the global turn in `OwnerModels.Clone`; only the CRT uses it (180). The same entry names its screen part (`Screen`), on which `OwnerAssetDresser` shows the emergency broadcast image.

**Verification.** Live in Studio (local place built from the branch): before, the screen was visible only from outside the window (`docs/screenshots/0.7.4b/before_crt_seen_from_outside.jpg`); after, it faces the room and shows the broadcast (`after_crt_broadcast.jpg`). A Lune test checks the CRT entry and that no other model has a correction.

**Prevention rule.** When a model is integrated, judge its front from a lit camera in front of it, not from the room's usual view.

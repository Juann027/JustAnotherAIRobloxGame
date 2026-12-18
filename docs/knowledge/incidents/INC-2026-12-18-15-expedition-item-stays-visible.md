---
id: INC-2026-12-18-15
date: 2026-12-18
milestone: "0.7.4a"
status: fixed-verified-live
certainty: confirmed
agent: not attributable from Git
origin: "hide/reset code from 0.6.0 (a2a99d1) meets the owner visual added in 0.7.4a (288b913)"
files: [src/shared/Assets/ProxyVisibility.luau, src/server/GameManager.server.luau, tests/run_tests.luau]
tags: [incident, expeditions, assets]
---
# A collected expedition item stays visible

**Description.** Found in the live pass of 2026-12-18. Depart, press E on an expedition item: it enters the pack and its prompt turns off, but the owner's model is still drawn where it lay. A second problem in the same code: a match restart set the item's proxy part back to `Transparency = 0`, so the grey placeholder came back around the owner model.

**Root cause.** Expedition site items are hidden, not destroyed, so later expeditions can reuse them. The 0.6.0 code hid a collected item by setting its proxy part to Transparency 1 and reset it to 0 on restart. Since 0.7.4a the visible item is the owner model (`OwnerVisual`) drawn inside that proxy, and the proxy is kept invisible (`OwnerModels.AttachToProxy`). Neither the hide nor the reset touched the owner model. Supermarket and dropped items are destroyed when taken, so they were not affected.

**Consequences.** Loot looked uncollected; players could try it again and get no response.

**Why it was missed.** The 0.7.4a live pass collected supermarket items, not expedition items, and nothing checked a collected item's look.

**Correction.** `src/shared/Assets/ProxyVisibility.luau` shows or hides the proxy together with its owner model (remembering each part's own transparency) and keeps the placeholder hidden when an owner model is present. The expedition collect handler and `resetExpeditionSiteVisuals` use it.

**Verification.** Automated: Lune test "0.7.4a expedition items" (fails on the old `GameManager.server.luau`, passes now). Live Studio, single client (`build/expedition_fix.rbxl`): after collecting the coffee tin its owner parts were at Transparency 1 and it was gone from view ([capture](../../screenshots/0.7.4a-live/06_expedition_item_collected.jpg)); after a match restart it came back as the owner model, prompt on, proxy invisible. The only placeholders drawn on the site were the three seed packets, which have no owner model.

**Prevention rule.** When an owner model is drawn inside a gameplay proxy, show and hide them through one function; a live asset check includes collecting each item kind and restarting the match.

**Related.** [[incidents/INC-2026-12-15-12-owner-assets-not-integrated]], [[audit-log/2026-12-18-0.7.4a-mouse-fix-live]]
</content>
</invoke>

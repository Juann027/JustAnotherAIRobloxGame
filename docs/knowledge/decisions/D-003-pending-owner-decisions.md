---
id: D-003
date: 2026-12-15
status: awaiting-owner
tags: [decision]
---
# Choices made provisionally in 0.7.3.1, waiting for the owner

1. Removing a barricade returns no materials.
2. A Damaged barricade still protects; an Unusable one does not.
3. A locked window without a barricade is not night-safe.
4. Composition counts every human present on Day 0, even one who later leaves for good.
5. Players who join after Day 0 are not added to the composition.
6. The permission split (humans direct themselves; the host directs NPCs, rations and major upgrades) is provisional.
7. Room door ids in Config can receive door_reinforcement although they have no physical door (see [[audit-log/2026-12-15-door-window-registration]]).
8. `Config.Version` still reads 0.7.1; the release number is the owner's call.
9. Unchanged on purpose: rations for disconnected survivors.

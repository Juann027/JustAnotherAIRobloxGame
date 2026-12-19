---
type: home
tags: [knowledge-base]
---
# Knowledge base

A learning record, not a blame record. It explains what went wrong, why the checks of the time missed it, and the rule that now prevents it. It links to the project docs instead of repeating them.

## Before you change a system
1. Find the system in the table below and read its incidents and lessons (only those).
2. Check [[decisions/D-003-pending-owner-decisions|the 0.7.3.1 owner decisions]] before touching behaviour that depends on them.
3. After your change, add or update an incident when a regression is found, and add an audit-log entry for each audit.

| System | Read first |
|---|---|
| World interaction, input, prompts | [[incidents/INC-2026-12-15-09-mouse-world-interaction]], [[incidents/INC-2026-12-16-13-mouse-collects-pickups]], [[lessons/L-003-validate-every-entry-point]], [[audit-log/2026-12-18-0.7.4a-mouse-fix-live]] |
| Windows, doors, locks, barricades | [[incidents/INC-2026-12-15-10-window-state-machine]], [[incidents/INC-2026-12-15-06-lock-lifecycle]], [[lessons/L-001-one-source-of-truth]], [[decisions/D-002-windows-and-barricades]], [[audit-log/2026-12-15-door-window-registration]] |
| Base storage, production, trade, construction | [[incidents/INC-2026-12-15-01-base-storage-remote-access]], [[incidents/INC-2026-12-15-08-obsolete-containers]] |
| Expeditions and dawn | [[incidents/INC-2026-12-15-02-expedition-remote-travel]], [[incidents/INC-2026-12-15-04-dawn-overdue-scope]], [[incidents/INC-2026-12-18-15-expedition-item-stays-visible]], [[decisions/D-001-physical-expeditions]] |
| Inventory drops | [[incidents/INC-2026-12-15-05-drop-floor-detection]] |
| Labor, NPCs, host powers | [[incidents/INC-2026-12-15-07-labor-permissions]] |
| Economy and simulator | [[incidents/INC-2026-12-15-03-economy-simulator]], [[lessons/L-002-fail-loudly]] |
| Rations, composition, barter | [[incidents/INC-2026-12-15-11-minor-server-issues]] |
| Visuals, props, map art, assets | [[incidents/INC-2026-12-15-12-owner-assets-not-integrated]], [[incidents/INC-2026-12-16-14-crt-faces-wall]], [[lessons/L-005-use-supplied-assets-first]], [[audit-log/2026-12-16-0.7.4a-asset-infrastructure]], [ASSET_IMPORT](../ASSET_IMPORT.md), [[incidents/INC-2026-12-18-16-studio-texturepack-uploads]] |
| Joining, reconnecting, composition, lobby | [[decisions/D-003-pending-owner-decisions]] (decisions 4 and 6), [[decisions/D-005-lobby]], [[audit-log/2026-12-16-0.7.3.1-final-corrections]], [[audit-log/2026-12-18-0.8.0-lobby]] |
| Dev mode, live testing tools | [[decisions/D-004-dev-mode]], [DEV_MODE](../DEV_MODE.md), [[incidents/INC-2026-12-18-16-studio-texturepack-uploads]] |
| Any report of a fix | [[lessons/L-004-claims-need-evidence]] |

## Folders
- `incidents/` one file per regression or defect (template: `templates/incident.md`).
- `lessons/` short rules that came out of incidents.
- `decisions/` owner decisions, and decisions still waiting for the owner.
- `audit-log/` one entry per audit or verification pass.
- `agents/` what the Git history shows about each contributor, and what it does not.

## Status words
- **fixed-verified**: an automated test reproduces the defect and passes after the fix.
- **fixed-verified-live**: the behaviour was exercised in a live Studio playtest (single or multi-client) and passed; see the incident's Live Studio paragraph.
- **fixed-awaiting-studio**: code changed and logic tested, but the behaviour needs a live Studio or multi-client check.
- **in-progress**: partly done; the incident says what is left.
- **open**: confirmed, not fixed. **suspected**: not confirmed.

Project docs: [STATUS](../STATUS.md) · [PLAYTEST_FEEDBACK](../PLAYTEST_FEEDBACK.md) · [ECONOMY](../ECONOMY.md) · [GAME_DESIGN](../GAME_DESIGN.md) · skills in `.agents/skills/`.

---
id: INC-2026-12-15-06
date: 2026-12-15
milestone: "0.7.1 → 0.7.3"
status: fixed-verified
certainty: confirmed
agent: not attributable from Git (see agents/README)
origin: "fec76ec (door and window foundation, 0.7.1)"
files: [src/shared/DoorWindowLogic.luau, src/server/GameManager.server.luau]
tags: [incident]
---
# Lock and unlock trusted the client and could be completed repeatedly

**Description.** The client reported the minigame result; the server committed it without checking time, ownership, token or distance, and a stale interaction could block a door.

**Root cause.** The provisional minigame was designed client-first.

**Consequences.** Instant locking from a distance; doors stuck after a disconnect.

**Why it was missed.** Tests completed the interaction only on the happy path.

**Correction (0.7.3.1).** The server owns the lifecycle: Start returns a token; completion needs owner + token + elapsed `Config.DoorWindow.LockDurationSeconds`, revalidates distance and phase, and consumes the token. Stale interactions expire after `MaxInteractionAgeSeconds`. F starts the lock and the server completes it. The final minigame is deferred to the next milestone.

**Verification.** Lune tests: early, foreign, wrong-token and repeated completions rejected; stale expiry frees the target without locking. Two clients on one door need Studio.

**Live Studio (2026-12-15, build 5f8fff6).** Two clients on the front door: while Player1 was locking, Player2 got "Front Door is already being used by another survivor"; Player1's lock completed. Player1 then started an unlock and walked away: "Lock interaction interrupted.", state unchanged. See [[audit-log/2026-12-15-0.7.3.1-live-studio]].

**Prevention rule.** Never commit a client-reported success; the server times and completes the action.

**Related.** [[incidents/INC-2026-12-15-10-window-state-machine]]

--!strict
-- LobbyConfig.luau (0.8.0): lobby pads, countdown and teleport settings. Pure data.
local LobbyConfig = {}

-- Place id of the Match place in the same universe. 0 until the owner creates the Match place
-- (docs/knowledge/decisions/D-005-lobby.md); with 0 every teleport fails and the group goes back
-- to its pad with a notice, which is how it is tested in Studio today.
LobbyConfig.MatchPlaceId = 0

-- Players per mode. Must match MatchRoster.ModeCapacity in the Match place (a Lune test checks).
LobbyConfig.Modes = {
	Solo = 1,
	Duo = 2,
	Squad = 4,
}

-- Pads in the hub: stable ids, mode, and centre on the floor (studs). Plain numbers so Lune can load it.
LobbyConfig.Pads = {
	{ Id = "solo_1", Mode = "Solo", X = -48, Z = -30 },
	{ Id = "solo_2", Mode = "Solo", X = -48, Z = 0 },
	{ Id = "solo_3", Mode = "Solo", X = -48, Z = 30 },
	{ Id = "duo_1", Mode = "Duo", X = 0, Z = -48 },
	{ Id = "duo_2", Mode = "Duo", X = 30, Z = -48 },
	{ Id = "duo_3", Mode = "Duo", X = -30, Z = -48 },
	{ Id = "squad_1", Mode = "Squad", X = 48, Z = -30 },
	{ Id = "squad_2", Mode = "Squad", X = 48, Z = 0 },
	{ Id = "squad_3", Mode = "Squad", X = 48, Z = 30 },
}

LobbyConfig.PadSize = 14 -- square pad, studs
LobbyConfig.PadHeightTolerance = 7 -- studs above the pad top that still count as standing on it
LobbyConfig.CountdownSeconds = 5
LobbyConfig.PollSeconds = 0.25 -- how often the server checks who stands on which pad

LobbyConfig.TeleportAttempts = 3 -- TeleportAsync calls before giving up on a group
LobbyConfig.TeleportRetryDelaySeconds = 1.5
LobbyConfig.TeleportInitFailedRetries = 2 -- per player, after a call that succeeded but then failed
LobbyConfig.RemoteRateLimitSeconds = 0.5

return LobbyConfig

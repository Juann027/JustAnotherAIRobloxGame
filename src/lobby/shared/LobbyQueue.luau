--!strict
--[[
	LobbyQueue.luau (0.8.0)
	Pure lobby queue and room logic, decided only by the lobby server and tested in Lune.

	A pad is a room of one mode (Solo 1, Duo 2, Squad 4). Standing on a pad joins its queue,
	stepping off leaves it. A room starts a short countdown when it fills, or when the first player
	in its queue asks to start (at least 1 player). Anyone leaving during the countdown cancels it.
	When the countdown ends the room is "Launching": its members are frozen and handed to the
	server to teleport. A failed teleport puts the room back to "Open" with the same members in
	the same order, so nobody is dropped from a queue in silence.

	Every function returns what changed, and never reads the clock: the caller passes `now`.
]]

local LobbyQueue = {}

export type PadStatus = "Open" | "Countdown" | "Launching"

export type Pad = {
	Id: string,
	Mode: string,
	Capacity: number,
	Members: { number }, -- UserIds in arrival order; Members[1] is the leader
	Status: PadStatus,
	CountdownEndsAt: number?,
}

export type State = {
	Pads: { [string]: Pad },
	PadOrder: { string },
	PlayerPad: { [number]: string },
	MaxPlayersPerMatch: number,
	CountdownSeconds: number,
}

export type Launch = {
	PadId: string,
	Mode: string,
	Members: { number },
}

export type PadSpec = { Id: string, Mode: string }
export type Settings = { Modes: { [string]: number }, CountdownSeconds: number }

LobbyQueue.MaxPlayersPerMatch = 4

function LobbyQueue.New(pads: { PadSpec }, settings: Settings): State
	local state: State = {
		Pads = {},
		PadOrder = {},
		PlayerPad = {},
		MaxPlayersPerMatch = LobbyQueue.MaxPlayersPerMatch,
		CountdownSeconds = settings.CountdownSeconds,
	}
	for _, spec in ipairs(pads) do
		local capacity = settings.Modes[spec.Mode]
		assert(type(capacity) == "number", "unknown lobby mode " .. tostring(spec.Mode))
		assert(capacity >= 1 and capacity <= LobbyQueue.MaxPlayersPerMatch, "mode capacity out of range: " .. spec.Mode)
		assert(state.Pads[spec.Id] == nil, "duplicate pad id " .. spec.Id)
		state.Pads[spec.Id] = {
			Id = spec.Id,
			Mode = spec.Mode,
			Capacity = capacity,
			Members = {},
			Status = "Open",
			CountdownEndsAt = nil,
		}
		table.insert(state.PadOrder, spec.Id)
	end
	return state
end

local function startCountdown(state: State, pad: Pad, now: number)
	pad.Status = "Countdown"
	pad.CountdownEndsAt = now + state.CountdownSeconds
end

local function cancelCountdown(pad: Pad)
	pad.Status = "Open"
	pad.CountdownEndsAt = nil
end

-- Joins `userId` to the queue of `padId`. Returns ok, refusal reason.
function LobbyQueue.Join(state: State, padId: string, userId: number, now: number): (boolean, string?)
	local pad = state.Pads[padId]
	if not pad then
		return false, "Unknown room."
	end
	local current = state.PlayerPad[userId]
	if current == padId then
		return true, nil
	end
	if current ~= nil then
		return false, "You are already in another room."
	end
	if pad.Status == "Launching" then
		return false, "This room is starting. Wait for the next one."
	end
	if #pad.Members >= pad.Capacity then
		return false, "This room is full."
	end
	table.insert(pad.Members, userId)
	state.PlayerPad[userId] = padId
	if #pad.Members >= pad.Capacity and pad.Status == "Open" then
		startCountdown(state, pad, now)
	end
	return true, nil
end

-- Removes `userId` from whatever queue it is in. Stepping off a launching room is ignored unless
-- `force` is set (the player left the server): the teleport is already under way.
-- Returns the pad id it left (nil if none) and whether a countdown was cancelled.
function LobbyQueue.Leave(state: State, userId: number, force: boolean?): (string?, boolean)
	local padId = state.PlayerPad[userId]
	if not padId then
		return nil, false
	end
	local pad = state.Pads[padId]
	if pad.Status == "Launching" and not force then
		return nil, false
	end
	local idx = table.find(pad.Members, userId)
	if idx then
		table.remove(pad.Members, idx)
	end
	state.PlayerPad[userId] = nil
	local cancelled = false
	if pad.Status == "Countdown" then
		cancelCountdown(pad)
		cancelled = true
	elseif pad.Status == "Launching" and #pad.Members == 0 then
		cancelCountdown(pad) -- everyone has gone to the match: the room is free again
	end
	return padId, cancelled
end

-- The first player in a room's queue asks to start before it is full.
function LobbyQueue.RequestStart(state: State, userId: number, now: number): (boolean, string?)
	local padId = state.PlayerPad[userId]
	if not padId then
		return false, "Stand on a room pad first."
	end
	local pad = state.Pads[padId]
	if pad.Members[1] ~= userId then
		return false, "Only the first player in the room can start it."
	end
	if pad.Status ~= "Open" then
		return false, "This room is already starting."
	end
	if #pad.Members < 1 then
		return false, "The room is empty."
	end
	startCountdown(state, pad, now)
	return true, nil
end

-- Advances countdowns. Returns the rooms whose countdown ended this step (now Launching).
function LobbyQueue.Step(state: State, now: number): { Launch }
	local launches: { Launch } = {}
	for _, padId in ipairs(state.PadOrder) do
		local pad = state.Pads[padId]
		if pad.Status == "Countdown" and pad.CountdownEndsAt ~= nil and now >= pad.CountdownEndsAt then
			if #pad.Members == 0 then
				cancelCountdown(pad)
			else
				pad.Status = "Launching"
				pad.CountdownEndsAt = nil
				table.insert(launches, { PadId = pad.Id, Mode = pad.Mode, Members = table.clone(pad.Members) })
			end
		end
	end
	return launches
end

-- The teleport of a whole room failed: the room goes back to Open with the same members, in the
-- same order. Members who left the server meanwhile are already gone (Leave with force).
function LobbyQueue.LaunchFailed(state: State, padId: string): { number }
	local pad = state.Pads[padId]
	if not pad or pad.Status ~= "Launching" then
		return {}
	end
	cancelCountdown(pad)
	return table.clone(pad.Members)
end

-- One player's teleport failed after the room left (TeleportInitFailed, retries used up): that
-- player is released from the launching room so they can join another one.
function LobbyQueue.ReleaseFromLaunch(state: State, userId: number): string?
	local padId = state.PlayerPad[userId]
	if not padId or state.Pads[padId].Status ~= "Launching" then
		return nil
	end
	local left = LobbyQueue.Leave(state, userId, true)
	return left
end

-- Snapshot of one pad for display (counter, leader, countdown).
function LobbyQueue.Describe(state: State, padId: string): { Count: number, Capacity: number, Status: PadStatus, LeaderUserId: number, CountdownEndsAt: number? }
	local pad = state.Pads[padId]
	return {
		Count = #pad.Members,
		Capacity = pad.Capacity,
		Status = pad.Status,
		LeaderUserId = pad.Members[1] or 0,
		CountdownEndsAt = pad.CountdownEndsAt,
	}
end

return LobbyQueue

--!strict
--[[
	MatchRoster.luau (0.8.0)
	Match-side entry from the lobby. Pure: the server passes player:GetJoinData(), whether it runs
	in Studio and the clock.

	The lobby teleports a whole room into a reserved Match server with TeleportData
	{ source = "lobby", mode, ticket }. GetJoinData().Members lists the UserIds who were teleported
	together. The first valid arrival fixes the group (mode, ticket, expected members); after that:
	- only expected members with the same ticket are admitted;
	- the Day 0 clock holds until every expected member is in, or WaitSeconds after the first
	  arrival, whichever comes first; then the group plays with whoever arrived. The composition
	  still locks at the Day 0 -> Day 1 boundary (SurvivorRegistry.LockMatchComposition), counting
	  the humans present, and SurvivorRegistry.CheckMatchAdmission keeps refusing anyone new after it.
	- a player without lobby TeleportData is refused outside Studio. In Studio, a match with no
	  lobby group keeps working as before (tests, dev mode).
]]

local MatchRoster = {}

-- Players per lobby mode. Must match LobbyConfig.Modes in the Lobby place (a Lune test checks).
MatchRoster.ModeCapacity = {
	Solo = 1,
	Duo = 2,
	Squad = 4,
}
MatchRoster.MaxPlayers = 4

export type Roster = {
	FromLobby: boolean,
	Mode: string?,
	Ticket: string?,
	Expected: { [number]: boolean },
	ExpectedOrder: { number },
	Arrived: { [number]: boolean },
	FirstArrivalAt: number?,
	HoldReleased: boolean,
}

function MatchRoster.New(): Roster
	return {
		FromLobby = false,
		Mode = nil,
		Ticket = nil,
		Expected = {},
		ExpectedOrder = {},
		Arrived = {},
		FirstArrivalAt = nil,
		HoldReleased = false,
	}
end

local function isPositiveInteger(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n == math.floor(n) and n >= 1
end

-- Reads lobby TeleportData from a GetJoinData() table. Returns nil when it is not a lobby entry.
function MatchRoster.ParseJoinData(joinData: any): { Mode: string, Ticket: string, Members: { number } }?
	if type(joinData) ~= "table" then
		return nil
	end
	local data = joinData.TeleportData
	if type(data) ~= "table" or data.source ~= "lobby" then
		return nil
	end
	if type(data.mode) ~= "string" or MatchRoster.ModeCapacity[data.mode] == nil then
		return nil
	end
	if type(data.ticket) ~= "string" or #data.ticket < 8 or #data.ticket > 64 then
		return nil
	end
	local members: { number } = {}
	local seen: { [number]: boolean } = {}
	if type(joinData.Members) == "table" then
		for _, uid in ipairs(joinData.Members) do
			if isPositiveInteger(uid) and not seen[uid] then
				seen[uid] = true
				table.insert(members, uid)
			end
		end
	end
	return { Mode = data.mode, Ticket = data.ticket, Members = members }
end

-- Decides whether `userId` may enter. Records the group on the first valid arrival.
-- Returns admitted, refusal reason.
function MatchRoster.Admit(roster: Roster, userId: number, joinData: any, isStudio: boolean, now: number): (boolean, string?)
	local entry = MatchRoster.ParseJoinData(joinData)

	if entry == nil then
		if roster.FromLobby then
			return false, "This match is for a group from the lobby. Please join from the lobby."
		end
		if isStudio then
			return true, nil -- Studio without a lobby: the match works as it always has
		end
		return false, "Please join the game from the lobby."
	end

	if not roster.FromLobby then
		-- First lobby arrival fixes the group. The arriving player is always part of it.
		local members = table.clone(entry.Members)
		if not table.find(members, userId) then
			table.insert(members, userId)
		end
		if #members > MatchRoster.ModeCapacity[entry.Mode] then
			return false, "This group is larger than its mode allows."
		end
		roster.FromLobby = true
		roster.Mode = entry.Mode
		roster.Ticket = entry.Ticket
		for _, uid in ipairs(members) do
			roster.Expected[uid] = true
			table.insert(roster.ExpectedOrder, uid)
		end
		roster.FirstArrivalAt = now
	end

	if entry.Ticket ~= roster.Ticket then
		return false, "This match belongs to another lobby group."
	end
	if not roster.Expected[userId] then
		return false, "You are not part of this match's group."
	end
	roster.Arrived[userId] = true
	return true, nil
end

-- Number of expected members who have arrived.
function MatchRoster.ArrivedCount(roster: Roster): number
	local n = 0
	for _, uid in ipairs(roster.ExpectedOrder) do
		if roster.Arrived[uid] then
			n += 1
		end
	end
	return n
end

-- True while the Day 0 clock should wait for the rest of the group. Once released it stays
-- released (a restart does not wait again).
function MatchRoster.IsHolding(roster: Roster, now: number, waitSeconds: number): boolean
	if not roster.FromLobby or roster.HoldReleased then
		return false
	end
	if MatchRoster.ArrivedCount(roster) >= #roster.ExpectedOrder then
		roster.HoldReleased = true
		return false
	end
	if roster.FirstArrivalAt ~= nil and now - roster.FirstArrivalAt >= waitSeconds then
		roster.HoldReleased = true
		return false
	end
	return true
end

return MatchRoster

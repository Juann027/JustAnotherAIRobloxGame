--!strict
--[[
	WindowProtection.luau
	0.7.3.1: the ONE protection evaluation for windows.

	Window state lives in a single record (MatchState.Windows[id]):
	  OpenState  "Open" | "Closed"           -- physical sash (E)
	  LockState  "Unlocked" | "Locked"       -- latch (F)
	  Condition  "Intact" | "Damaged" | "Broken"
	Barricades are construction and live ONLY in ShelterLogic.Defenses
	("window_barricade:<id>"), built through the window_barricade project.

	Everything that asks "is this window protected?" (room exposure, room
	availability at night, HUD payload, cover geometry, future threats) must
	call WindowProtection.Evaluate so the answer can never diverge again.
	Pure module: no requires, no Roblox services.
]]

local WindowProtection = {}

export type Protection = "Exposed" | "Closed" | "Locked" | "Barricaded"

export type Evaluation = {
	Id: string,
	OpenState: string,
	LockState: string,
	Condition: string,
	BarricadeLevel: number,
	BarricadeCondition: string?,
	IsBarricaded: boolean,
	Protection: Protection,
	IsSafeAtNight: boolean,
}

-- A barricade protects while it exists at Lv>=1 and is not Unusable.
-- (Before 0.7.3.1 room exposure required "Intact" while the HUD counted anything
-- not "Unusable"; this is now the single rule.)
function WindowProtection.GetBarricade(defenses: any?, windowId: string): (number, string?)
	if not defenses then
		return 0, nil
	end
	local def = defenses["window_barricade:" .. windowId]
	if not def or (def.Level or 0) < 1 or def.Condition == "Unusable" then
		return 0, if def then def.Condition else nil
	end
	return def.Level, def.Condition
end

function WindowProtection.Evaluate(win: any, defenses: any?): Evaluation
	local level, defCondition = WindowProtection.GetBarricade(defenses, win.Id)
	local barricaded = level >= 1
	local openState = if win.OpenState == "Open" then "Open" else "Closed"
	local lockState = if win.LockState == "Locked" then "Locked" else "Unlocked"
	local protection: Protection
	if barricaded then
		protection = "Barricaded"
	elseif openState == "Open" then
		protection = "Exposed"
	elseif lockState == "Locked" then
		protection = "Locked"
	else
		protection = "Closed"
	end
	return {
		Id = win.Id,
		OpenState = openState,
		LockState = lockState,
		Condition = win.Condition or "Intact",
		BarricadeLevel = level,
		BarricadeCondition = defCondition,
		IsBarricaded = barricaded,
		Protection = protection,
		-- Only a real barricade makes a window safe at night (supernatural threats are
		-- disabled in the Sandbox; whether a lock alone should count is a pending design call).
		IsSafeAtNight = barricaded,
	}
end

function WindowProtection.IsSafeAtNight(win: any, defenses: any?): boolean
	return WindowProtection.Evaluate(win, defenses).IsSafeAtNight
end

return WindowProtection

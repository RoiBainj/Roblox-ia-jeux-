--!strict
--[[
	GameFeel — règles de confort, sans effet de bord (testées par GameFeelTests).
	  - saut : petite marge après le bord (« coyote ») et appui mémorisé avant l'atterrissage ;
	  - son de ramassage plus aigu quand on enchaîne.
]]

local GameFeel = {}

GameFeel.CoyoteSeconds = 0.12
GameFeel.BufferSeconds = 0.15
GameFeel.ComboWindowSeconds = 3

local Jump = {}
Jump.__index = Jump

function GameFeel.newJump()
	return setmetatable({ groundedAt = -math.huge, requestedAt = -math.huge, used = false }, Jump)
end

-- appui sur saut : true = il faut forcer le saut (le joueur vient de quitter le bord)
function Jump.request(self: any, t: number, grounded: boolean): boolean
	if grounded then
		return false -- au sol, Roblox saute tout seul
	end
	if not self.used and t - self.groundedAt <= GameFeel.CoyoteSeconds then
		self.used = true
		return true
	end
	self.requestedAt = t
	return false
end

-- à chaque image : true = le joueur vient d'atterrir avec un appui récent
function Jump.step(self: any, t: number, grounded: boolean): boolean
	if not grounded then
		return false
	end
	self.groundedAt = t
	self.used = false
	if t - self.requestedAt <= GameFeel.BufferSeconds then
		self.requestedAt = -math.huge
		self.used = true
		return true
	end
	return false
end

-- un saut est parti : plus de marge jusqu'au prochain sol
function Jump.jumped(self: any)
	self.used = true
end

-- Double saut : un seul par passage en l'air, sur un NOUVEL appui (JumpRequest se répète tant que
-- la touche reste enfoncée), un court instant après avoir quitté le sol.
GameFeel.AirJumpDelay = 0.18
GameFeel.HeldRepeatSeconds = 0.1

local Air = {}
Air.__index = Air

function GameFeel.newAirJump()
	return setmetatable({ used = false, leftAt = 0, grounded = true, lastRequest = -math.huge }, Air)
end

function Air.step(self: any, t: number, grounded: boolean)
	if grounded then
		self.used = false
	elseif self.grounded then
		self.leftAt = t
	end
	self.grounded = grounded
end

-- true = double saut possible (l'appelant pose used = true s'il le fait)
function Air.request(self: any, t: number, grounded: boolean, unlocked: boolean): boolean
	local fresh = t - self.lastRequest > GameFeel.HeldRepeatSeconds
	self.lastRequest = t
	return unlocked and fresh and not grounded and not self.used and t - self.leftAt >= GameFeel.AirJumpDelay
end

function GameFeel.comboPitch(streak: number): number
	return math.min(1 + 0.08 * (math.max(streak, 1) - 1), 1.6)
end

return GameFeel

--!nonstrict
--[[
	PCService — s'asseoir au PC de son studio, se lever, tester son jeu et revenir au PC.

	PCService.new({ studios, core }) -> PCService
		:Sit(player, seat)      -> true | (false, raison)
		:Stand(player)          -> true
		:StartTest(player)      -> true | (false, raison)   se lève et rejoint son propre jeu
		:ReturnToPC(player)     -> true | (false, raison)   quitte le jeu et se rassoit au même siège
		:OnCharacterAdded(player) / :OnPlayerRemoving(player)   libèrent sans erreur

	Règles : le directeur peut s'asseoir à tous les postes de son studio, un membre seulement
	aux postes secondaires (le poste principal porte AIC_Main = true). Les sièges sont
	Disabled : seul le serveur appelle seat:Sit(humanoid). L'occupation est suivie ici, pas
	par seat.Occupant, pour qu'un joueur réapparu ou parti libère toujours son siège.

	Attributs du joueur : AIC_AtPC = index du studio pendant qu'il est assis ;
	AIC_ReturnToPC = true pendant un test lancé depuis le PC.
]]

local PCService = {}
PCService.__index = PCService

local function reason(err, fallback)
	if type(err) == "table" then
		return tostring(err.message or err.code or fallback)
	end
	return err and tostring(err) or fallback
end

local function humanoidOf(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid") or nil
end

local function unweld(seat)
	if typeof(seat) == "Instance" then
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
end

function PCService.new(deps)
	assert(type(deps) == "table" and deps.studios and deps.core, "PCService.new : studios et core requis")
	return setmetatable({
		_studios = deps.studios,
		_core = deps.core,
		_seated = {}, -- player -> { seat, hum, walk, jump, jumpPower }
		_occupant = {}, -- seat -> player
		_returnSeat = {}, -- player -> seat
	}, PCService)
end

function PCService:Sit(player, seat)
	if self._seated[player] then
		return false, "Tu es déjà assis à un PC."
	end
	local base = seat:GetAttribute("AIC_BaseIndex")
	local main = seat:GetAttribute("AIC_Main") == true
	local index, role = self._studios:RoleOf(player.UserId)
	if not index or index ~= base then
		return false, "Ce PC n'appartient pas à ton studio."
	end
	if main and role ~= "owner" then
		return false, "Le PC principal est réservé au directeur du studio."
	end
	local other = self._occupant[seat]
	if other and other ~= player then
		return false, "Ce poste est déjà occupé."
	end
	local hum = humanoidOf(player)
	if not hum then
		return false, "Personnage introuvable."
	end
	self._seated[player] = {
		seat = seat,
		hum = hum,
		walk = hum.WalkSpeed,
		jump = hum.JumpHeight,
		jumpPower = hum.JumpPower,
	}
	self._occupant[seat] = player
	hum.WalkSpeed = 0
	hum.JumpHeight = 0
	if type(hum.JumpPower) == "number" then
		hum.JumpPower = 0
	end
	seat:Sit(hum)
	player:SetAttribute("AIC_AtPC", base)
	return true
end

-- libère le siège et l'attribut ; restore = false quand l'humanoïde a disparu (réapparition)
function PCService:_release(player, restore)
	local rec = self._seated[player]
	if not rec then
		return
	end
	self._seated[player] = nil
	if self._occupant[rec.seat] == player then
		self._occupant[rec.seat] = nil
	end
	if restore then
		local hum = rec.hum
		hum.WalkSpeed = rec.walk
		hum.JumpHeight = rec.jump
		if type(rec.jumpPower) == "number" then
			hum.JumpPower = rec.jumpPower
		end
		hum.Sit = false
		unweld(rec.seat)
	end
	player:SetAttribute("AIC_AtPC", nil)
end

function PCService:Stand(player)
	self:_release(player, true)
	return true
end

-- Un jeu se construit : se lever, en gardant « Retour au PC » (sauf s'il a changé de studio).
function PCService:StandForGame(player)
	local rec = self._seated[player]
	if not rec then
		return
	end
	self:Stand(player)
	if self._studios:RoleOf(player.UserId) == rec.seat:GetAttribute("AIC_BaseIndex") then
		self._returnSeat[player] = rec.seat
		player:SetAttribute("AIC_ReturnToPC", true)
	end
end

function PCService:StartTest(player)
	local rec = self._seated[player]
	if not rec then
		return false, "Assieds-toi d'abord à ton PC."
	end
	local seat = rec.seat
	self:Stand(player)
	local ok, err = self._core:JoinGame(player, player.UserId)
	if not ok then
		self:Sit(player, seat)
		return false, reason(err, "Impossible de lancer le test.")
	end
	self._returnSeat[player] = seat
	player:SetAttribute("AIC_ReturnToPC", true)
	return true
end

function PCService:ReturnToPC(player)
	local seat = self._returnSeat[player]
	if not seat then
		return false, "Aucun PC où revenir."
	end
	local hum = humanoidOf(player)
	if hum and hum.Health == 0 then -- mort : la réapparition annulerait l'assise, le bouton reste
		return false, "Attends de réapparaître, puis réessaie."
	end
	self._returnSeat[player] = nil
	player:SetAttribute("AIC_ReturnToPC", nil)
	self._core:LeaveGame(player)
	return self:Sit(player, seat)
end

function PCService:OnCharacterAdded(player)
	self:_release(player, false)
end

function PCService:OnPlayerRemoving(player)
	self:_release(player, false)
	self._returnSeat[player] = nil
end

return PCService

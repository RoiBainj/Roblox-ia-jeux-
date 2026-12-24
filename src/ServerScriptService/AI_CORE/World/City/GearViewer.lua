--!nonstrict
--[[
	GearViewer — « Voir au studio » : dépose le joueur devant un article de matériel.

	GearViewer.new({ studios, count, stand, clock? })   stand(player) : le lève de son PC
		:Resolve(userId, itemId) -> CFrame? , raison?
		:View(player, itemId)    -> (true) | (false, raison)

	Le client n'envoie que l'identifiant de l'article ; la destination vient de son studio et de sa
	place (InteriorLayout.view). AIC_ViewGear = "article|horodatage" : le client le met en valeur.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local InteriorLayout = require(Shared:WaitForChild("InteriorLayout"))
local Layout = require(script.Parent.CityLayout)

local COOLDOWN = 1.5

local GearViewer = {}
GearViewer.__index = GearViewer

function GearViewer.new(deps)
	assert(type(deps) == "table" and deps.studios and deps.stand, "GearViewer.new : studios et stand requis")
	return setmetatable({
		_studios = deps.studios,
		_count = deps.count or Layout.MAX_STUDIOS,
		_stand = deps.stand,
		_clock = deps.clock or os.clock,
		_last = {}, -- [userId] = dernier déplacement
	}, GearViewer)
end

local function isHardware(itemId)
	for _, h in ipairs(Catalog.Hardware) do
		if h.id == itemId then
			return true
		end
	end
	return false
end

function GearViewer:Resolve(userId, itemId)
	if not isHardware(itemId) then
		return nil, "Article inconnu."
	end
	local index = self._studios:RoleOf(userId)
	if not index then
		return nil, "Rejoins ou fonde un studio d'abord."
	end
	for desk, seat in pairs(self._studios:Crew(index).seats) do
		if seat.userId == userId then
			return Layout.studioCFrame(index, self._count) * InteriorLayout.view(desk, itemId)
		end
	end
	return nil, "Tu n'as pas de bureau dans ce studio."
end

-- le personnage prêt à bouger, ou la raison du refus
local function ready(player)
	if type(player:GetAttribute("AIC_Objective")) == "string" then
		return nil, "Quitte d'abord le jeu en cours."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return nil, "Attends de réapparaître, puis réessaie."
	end
	return character, nil, root
end

function GearViewer:View(player, itemId)
	local userId, now = player.UserId, self._clock()
	local last = self._last[userId]
	if last and now - last < COOLDOWN then
		return false, "Patiente une seconde."
	end
	local destination, why = self:Resolve(userId, itemId)
	if not destination then
		return false, why
	end
	local character, refused = ready(player)
	if not character then
		return false, refused
	end
	self._last[userId] = now
	pcall(player.RequestStreamAroundAsync, player, destination.Position, 2)
	-- l'attente du chargement a pu tout changer : jeu lancé, mort, studio quitté
	destination, why = self:Resolve(userId, itemId)
	local root
	character, refused, root = ready(player)
	if not destination or not character then
		return false, why or refused
	end
	if player:GetAttribute("AIC_AtPC") then
		self._stand(player)
	end
	player:SetAttribute("AIC_TransitFrom", root.Position)
	player:SetAttribute("AIC_TransitAt", now)
	character:PivotTo(destination)
	player:SetAttribute("AIC_ViewGear", itemId .. "|" .. now)
	return true
end

return GearViewer

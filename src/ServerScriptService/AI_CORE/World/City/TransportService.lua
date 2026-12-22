--!nonstrict
--[[
	TransportService — transport rapide entre les secteurs (côté serveur uniquement).

	Quais :
		- un quai par studio (invites : AI CORE Market / Studio suivant / Studio précédent) ;
		- 12 quais dans l'atrium du Market (un par studio, orienté vers lui).
	Les invites portent AIC_Action = "Transit" et AIC_Target ("Market" | "Next" | "Prev" | "Studio").
	Le serveur calcule la destination à partir des attributs posés à la construction (jamais d'une
	donnée envoyée par le client) et applique un délai entre deux trajets par joueur.

	API :
		TransportService.new({ count, clock? })
		:Resolve(prompt) -> CFrame?           (pure : utilisé par les tests)
		:Travel(player, prompt) -> (true) | (false, raison)
		:Bind(folder)                          (relie toutes les invites du dossier de la ville)
		:Destroy()
]]

local Layout = require(script.Parent.CityLayout)

local COOLDOWN = 1.5

local TransportService = {}
TransportService.__index = TransportService

function TransportService.new(deps)
	deps = deps or {}
	return setmetatable({
		_count = deps.count or Layout.MAX_STUDIOS,
		_clock = deps.clock or os.clock,
		_last = {}, -- [userId] = horodatage du dernier trajet
		_connections = {},
	}, TransportService)
end

function TransportService:Resolve(prompt)
	local target = prompt:GetAttribute("AIC_Target")
	local count = self._count
	if target == "Market" then
		return Layout.marketArrival(prompt:GetAttribute("AIC_From"), count)
	elseif target == "Next" or target == "Prev" then
		local from = prompt:GetAttribute("AIC_From")
		if type(from) ~= "number" then
			return nil
		end
		local step = target == "Next" and 1 or -1
		return Layout.studioArrival((from - 1 + step) % count + 1, count)
	elseif target == "Studio" then
		local to = prompt:GetAttribute("AIC_To")
		if type(to) ~= "number" or to < 1 or to > count then
			return nil
		end
		return Layout.studioArrival(to, count)
	end
	return nil
end

function TransportService:Travel(player, prompt)
	local now = self._clock()
	local last = self._last[player.UserId]
	if last and now - last < COOLDOWN then
		return false, "Transport en recharge."
	end
	local destination = self:Resolve(prompt)
	if not destination then
		return false, "Destination inconnue."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid or humanoid.Health <= 0 then
		return false, "Personnage indisponible."
	end
	self._last[player.UserId] = now
	-- StreamingEnabled : on demande au client de charger la zone avant de déplacer le personnage
	pcall(function()
		player:RequestStreamAroundAsync(destination.Position, 2)
	end)
	-- retours visuels et sonores côté client (AI_CORE_WorldFX) : point de départ puis horodatage
	player:SetAttribute("AIC_TransitFrom", root.Position)
	player:SetAttribute("AIC_TransitAt", now)
	character:PivotTo(destination)
	return true
end

function TransportService:Bind(folder)
	local function hook(inst)
		if inst:IsA("ProximityPrompt") and inst:GetAttribute("AIC_Action") == "Transit" then
			table.insert(
				self._connections,
				inst.Triggered:Connect(function(player)
					local ok, why = self:Travel(player, inst)
					if not ok and why then
						player:SetAttribute("AIC_Toast", why .. "|" .. tostring(os.clock()))
					end
				end)
			)
		end
	end
	for _, inst in ipairs(folder:GetDescendants()) do
		hook(inst)
	end
end

function TransportService:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return TransportService

--!nonstrict
--[[
	ElevatorService — ascenseurs des studios (rez-de-chaussée <-> terrasse du toit).

	La cabine est une plateforme ancrée déplacée par TweenService côté serveur (8 studs/s) : les
	personnages debout dessus sont portés. Invites :
		AIC_Call = "Toggle" (sur la cabine) : va à l'autre niveau
		AIC_Call = "Low" / "High" (boutons d'appel) : fait venir la cabine à ce niveau
	Une cabine en mouvement ignore les nouvelles demandes. Tout le monde peut l'utiliser :
	la terrasse fait partie de la visite (les portes protègent l'intérieur des studios).

	API :
		ElevatorService.new()
		:Register(car) :Bind(folder)
		:Request(car, call) -> (true, cible) | (false, raison)
		:Destroy()
]]

local TweenService = game:GetService("TweenService")

local SPEED = 8

local ElevatorService = {}
ElevatorService.__index = ElevatorService

function ElevatorService.new()
	return setmetatable({ _cars = {}, _connections = {} }, ElevatorService)
end

function ElevatorService:Register(car)
	local state = {
		car = car,
		level = "Low",
		moving = false,
		low = car:GetAttribute("AIC_LowY"),
		high = car:GetAttribute("AIC_HighY"),
	}
	self._cars[car] = state
	return state
end

function ElevatorService:Request(car, call)
	local state = self._cars[car]
	if not state then
		return false, "Ascenseur inconnu."
	end
	if state.moving then
		return false, "L'ascenseur est déjà en mouvement."
	end
	local target
	if call == "Toggle" then
		target = state.level == "Low" and "High" or "Low"
	elseif call == "Low" or call == "High" then
		target = call
	else
		return false, "Demande invalide."
	end
	if target == state.level then
		return true, target
	end
	local y = target == "High" and state.high or state.low
	local pos = car.Position
	local goal = CFrame.new(pos.X, y, pos.Z) * (car.CFrame - car.CFrame.Position)
	local duration = math.abs(y - pos.Y) / SPEED
	state.moving = true
	car:SetAttribute("AIC_Moving", true) -- lu par AI_CORE_WorldFX (moteur + carillon côté client)
	local tween = TweenService:Create(
		car,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = goal }
	)
	tween.Completed:Connect(function()
		state.level = target
		state.moving = false
		car:SetAttribute("AIC_Moving", false)
	end)
	tween:Play()
	return true, target
end

function ElevatorService:Bind(folder)
	-- cabines puis invites : les boutons d'appel retrouvent la cabine de leur studio
	local byIndex = {}
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("AIC_Elevator") then
			self:Register(d)
			byIndex[d:GetAttribute("AIC_BaseIndex")] = d
		end
	end
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d:GetAttribute("AIC_Action") == "Elevator" then
			local car = d.Parent:GetAttribute("AIC_Elevator") and d.Parent or byIndex[d:GetAttribute("AIC_BaseIndex")]
			if car then
				table.insert(
					self._connections,
					d.Triggered:Connect(function(player)
						local ok, why = self:Request(car, d:GetAttribute("AIC_Call"))
						if not ok then
							player:SetAttribute("AIC_Toast", why .. "|" .. tostring(os.clock()))
						end
					end)
				)
			end
		end
	end
end

function ElevatorService:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return ElevatorService

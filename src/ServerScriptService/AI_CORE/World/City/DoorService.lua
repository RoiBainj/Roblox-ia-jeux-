--!nonstrict
--[[
	DoorService — portes coulissantes automatiques (24 : 12 studios + 12 entrées du Market).

	Toutes les 0,25 s, le serveur regarde qui se tient à moins de OPEN_DISTANCE d'une porte :
		- porte du Market : s'ouvre pour tout le monde ;
		- porte d'un studio : s'ouvre pour son directeur et ses membres (StudioService:CanEnter),
		  et pour tout le monde si le studio est libre (visite).
	Un visiteur refusé reçoit une notification (au plus une toutes les 6 s par porte).
	Les battants glissent avec TweenService côté serveur : tous les joueurs voient la même porte.
	Limite connue : un visiteur peut entrer derrière un membre tant que la porte est ouverte.

	API :
		DoorService.new({ studios, clock?, notify? })
		:Register(doorModel)  :Bind(folder)
		:Wants(door, positions) -> open?, deniedUserIds   (pur : testé sans personnages)
		:SetOpen(door, open)  :Step()  :Start()  :Destroy()
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local OPEN_DISTANCE = 9
local TICK = 0.25
local DENY_COOLDOWN = 6

local DoorService = {}
DoorService.__index = DoorService

function DoorService.new(deps)
	deps = deps or {}
	return setmetatable({
		_studios = deps.studios,
		_clock = deps.clock or os.clock,
		_notify = deps.notify or function(player, text)
			player:SetAttribute("AIC_Toast", text .. "|" .. tostring(os.clock()))
		end,
		_doors = {}, -- liste de { model, kind, index, center, panels = { { part, closed, open } }, isOpen }
		_denied = {}, -- [door][userId] = horodatage
		_running = false,
	}, DoorService)
end

function DoorService:Register(model)
	local slide = model:GetAttribute("AIC_DoorSlide") or 4
	local door = {
		model = model,
		kind = model:GetAttribute("AIC_DoorKind"),
		index = model:GetAttribute("AIC_BaseIndex"),
		panels = {},
		isOpen = false,
	}
	local sum, n = Vector3.zero, 0
	for _, p in ipairs(model:GetChildren()) do
		local side = p:IsA("BasePart") and p:GetAttribute("AIC_Side")
		if side then
			local closed = p.CFrame
			table.insert(door.panels, { part = p, closed = closed, open = closed * CFrame.new(side * slide, 0, 0) })
			sum += closed.Position
			n += 1
		end
	end
	door.center = n > 0 and sum / n or model:GetPivot().Position
	table.insert(self._doors, door)
	return door
end

function DoorService:Bind(folder)
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("AIC_Door") then
			self:Register(d)
		end
	end
	return #self._doors
end

-- positions : liste de { userId, position }. Renvoie (ouvrir ?, { userId refusés à proximité }).
function DoorService:Wants(door, positions)
	local open, denied = false, {}
	for _, entry in ipairs(positions) do
		local d = entry.position - door.center
		if Vector3.new(d.X, 0, d.Z).Magnitude <= OPEN_DISTANCE and math.abs(d.Y) < 14 then
			local allowed = door.kind ~= "Studio"
				or not self._studios
				or self._studios:CanEnter(entry.userId, door.index)
			if allowed then
				open = true
			else
				table.insert(denied, entry.userId)
			end
		end
	end
	return open, denied
end

function DoorService:SetOpen(door, open)
	if door.isOpen == open then
		return
	end
	door.isOpen = open
	door.model:SetAttribute("AIC_DoorOpen", open) -- lu par AI_CORE_WorldFX (son de porte côté client)
	local info = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, panel in ipairs(door.panels) do
		panel.part.CanCollide = not open
		TweenService:Create(panel.part, info, { CFrame = open and panel.open or panel.closed }):Play()
	end
end

local function positions()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			table.insert(list, { userId = player.UserId, position = root.Position, player = player })
		end
	end
	return list
end

function DoorService:Step(list)
	list = list or positions()
	local now = self._clock()
	for _, door in ipairs(self._doors) do
		if door.model.Parent then
			local open, denied = self:Wants(door, list)
			self:SetOpen(door, open)
			if #denied > 0 and not open then
				self._denied[door] = self._denied[door] or {}
				for _, userId in ipairs(denied) do
					local last = self._denied[door][userId]
					if not last or now - last > DENY_COOLDOWN then
						self._denied[door][userId] = now
						local player = Players:GetPlayerByUserId(userId)
						if player and self._studios then
							local hub = self._studios._hub
							self._notify(
								player,
								("Studio privé : %s. Demande à rejoindre depuis le panneau Studios."):format(
									hub:GetStudioName(door.index)
								)
							)
						end
					end
				end
			end
		end
	end
end

function DoorService:Start()
	if self._running then
		return
	end
	self._running = true
	task.spawn(function()
		while self._running do
			local ok, err = pcall(self.Step, self)
			if not ok then
				warn("[AI_CORE] DoorService : " .. tostring(err))
			end
			task.wait(TICK)
		end
	end)
end

function DoorService:Destroy()
	self._running = false
end

return DoorService

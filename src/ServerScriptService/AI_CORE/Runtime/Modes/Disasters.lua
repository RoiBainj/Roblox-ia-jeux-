--!nonstrict
--[[
	Disasters — météores, foudre, inondation et pluie acide se succèdent ; il faut lire l'annonce et
	aller au bon endroit. Durée à tenir : Survival. Impacts et eau dessinés par AI_CORE_GameWorld.
]]

local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Movers = require(Shared:WaitForChild("Movers"))

local WARN, LAST, PAUSE = 4, 9, 2.5
local FLOOD_HEIGHT = 7.5
local LIST = {
	Meteor = "☄️  Pluie de météores : évite les cercles rouges !",
	Bolt = "⚡  Orage : ne reste pas sur place !",
	Flood = "🌊  Inondation : monte sur une butte !",
	Rain = "☣️  Pluie acide : mets-toi à l'abri sous un toit !",
}
local ORDER = { "Meteor", "Flood", "Bolt", "Rain" }

return function(ctx)
	local power = ctx.container:GetAttribute("AIC_Disasters")
	if not power then
		return nil
	end
	local shelters = ctx.named("Shelter_")
	local water = ctx.container:FindFirstChild("Water")
	local ground = ctx.origin.Y + 0.5
	local kind, phase, left, nextHit, index = nil, "pause", 3, 0, 0
	local strikes = {}
	local floodAt = nil
	local hurtAt = {} -- [joueur] = heure du prochain dégât continu
	local clock = 0
	local mode = {}

	local function clear()
		for _, strike in ipairs(strikes) do
			strike.part:Destroy()
		end
		table.clear(strikes)
		floodAt, kind, phase, left = nil, nil, "pause", 3
		if water then
			water:SetAttribute("AIC_At", nil)
		end
		ctx.container:SetAttribute("AIC_Rain", nil)
	end
	clear()

	local function sheltered(position)
		for _, roof in ipairs(shelters) do
			local offset = position - roof.Position
			if math.abs(offset.X) < 6.5 and math.abs(offset.Z) < 6.5 and offset.Y < 0 then
				return true
			end
		end
		return false
	end
	mode.sheltered = sheltered

	local function strike(at, radius, delay)
		local part = Instance.new("Part")
		part.Name = "Strike"
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(0.3, 2 * radius, 2 * radius)
		part.CFrame = CFrame.new(at.X, ground + 0.25, at.Z) * CFrame.Angles(0, 0, math.pi / 2)
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
		part.Material = Enum.Material.Neon
		part.Color = kind == "Bolt" and Color3.fromRGB(255, 235, 120) or Color3.fromRGB(255, 60, 50)
		part.Transparency = 0.45
		part:SetAttribute("AIC_At", workspace:GetServerTimeNow() + delay)
		part:SetAttribute("AIC_Kind", kind)
		CollectionService:AddTag(part, "AIC_Strike")
		part.Parent = ctx.container
		table.insert(strikes, { part = part, at = clock + delay, radius = radius, position = at })
	end

	local function every(player, delay)
		if clock >= (hurtAt[player] or 0) then
			hurtAt[player] = clock + delay
			return true
		end
		return false
	end

	function mode.start(player)
		if ctx.alone(player) then
			clear()
		end
	end
	function mode.removed(player)
		hurtAt[player] = nil
	end
	mode.stop = clear

	function mode.force(name) -- tests : lance cette catastrophe tout de suite
		clear()
		kind, phase, left, nextHit = name, "active", LAST, 0
		if name == "Flood" then
			floodAt = workspace:GetServerTimeNow() - 6
		elseif name == "Rain" then
			ctx.container:SetAttribute("AIC_Rain", true)
		end
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		clock += dt
		left -= dt
		if left <= 0 then
			if phase == "pause" then
				index += 1
				if index % #ORDER == 1 then -- nouvel ordre à chaque tour
					for i = #ORDER, 2, -1 do
						local j = math.random(1, i)
						ORDER[i], ORDER[j] = ORDER[j], ORDER[i]
					end
				end
				kind, phase, left = ORDER[(index - 1) % #ORDER + 1], "warn", WARN
			elseif phase == "warn" then
				phase, left, nextHit = "active", LAST, 0
				if kind == "Flood" then
					left = Movers.FLOOD_SECONDS
					floodAt = workspace:GetServerTimeNow()
					if water then
						water:SetAttribute("AIC_Height", FLOOD_HEIGHT)
						water:SetAttribute("AIC_At", floodAt)
					end
				elseif kind == "Rain" then
					ctx.container:SetAttribute("AIC_Rain", true)
				end
			else
				phase, left, kind, floodAt = "pause", PAUSE, nil, nil
				ctx.container:SetAttribute("AIC_Rain", nil)
				if water then
					water:SetAttribute("AIC_At", nil)
				end
			end
		end

		if phase == "active" then
			nextHit -= dt
			local target = actors[math.random(1, #actors)].position
			if kind == "Meteor" and nextHit <= 0 then
				nextHit = 0.75 - 0.15 * power
				-- une fois sur trois près d'un joueur, sinon au hasard
				local close = math.random(1, 3) == 1
				local spread = close and 10 or 44
				local from = close and target or ctx.origin
				strike(from + Vector3.new(math.random(-spread, spread), 0, math.random(-spread, spread)), 7, 1.6)
			elseif kind == "Bolt" and nextHit <= 0 then
				nextHit = 1.7 - 0.3 * power
				for _, actor in ipairs(actors) do
					strike(actor.position, 5, 1.1)
				end
			elseif kind == "Flood" and floodAt then
				local height = Movers.flood(workspace:GetServerTimeNow() - floodAt) * FLOOD_HEIGHT
				for _, actor in ipairs(actors) do
					if height > 1 and actor.position.Y - 2 < ground + height and every(actor.player, 0.5) then
						ctx.api.hurt(actor.player, 8 + 4 * power)
					end
				end
			elseif kind == "Rain" then
				for _, actor in ipairs(actors) do
					if not sheltered(actor.position) and every(actor.player, 0.5) then
						ctx.api.hurt(actor.player, 5 + 3 * power)
					end
				end
			end
		end

		for i = #strikes, 1, -1 do
			local s = strikes[i]
			if clock >= s.at then
				for _, actor in ipairs(actors) do
					local offset = actor.position - s.position
					if Vector2.new(offset.X, offset.Z).Magnitude < s.radius and not sheltered(actor.position) then
						ctx.api.hurt(actor.player, 30 + 10 * power)
					end
				end
				s.part:Destroy()
				table.remove(strikes, i)
			end
		end
		ctx.banner(kind and LIST[kind] or nil, phase == "warn" and "info" or "danger")
	end

	return mode
end

--!nonstrict
--[[
	Builder Race — piste en lacets entre des murs. Sur la piste : haies à sauter, fosses, blocs qui
	traversent, éclairs de vitesse. Une porte (point de contrôle) à l'entrée de chaque ligne droite.
	Écrit dans ctx.state : endPosition, enemySpots, track.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local ProgressRules = require(Shared:WaitForChild("ProgressRules"))
local Util = require(script.Parent._Util)
local Tags = Constants.Tags

local WALL_HEIGHT = 9
local KINDS = { "hurdle", "pit", "slider", "boost" }

return {
	phase = 2,
	Build = function(ctx, params)
		local state, random = ctx.state, ctx.random
		if not state.startX then
			return false, "Exploration doit être construite avant Race"
		end
		local half = state.mapSize / 2
		local lanes = params.lanes
		local reach = half - 3
		local width = math.min(24, 2 * reach / lanes)
		local side = width * lanes / 2
		local ground = state.groundTop
		local walls = 0
		local function wall(size, position)
			walls += 1
			local p = Util.part(ctx, "Race", "Wall_" .. walls, size, position, Color3.fromRGB(95, 100, 115))
			Util.role(p, "Wall")
		end
		local wallY = ground + WALL_HEIGHT / 2
		for _, sign in ipairs({ -1, 1 }) do
			wall(Vector3.new(2 * reach, WALL_HEIGHT, 1.5), Vector3.new(0, wallY, sign * side))
			wall(Vector3.new(1.5, WALL_HEIGHT, 2 * side), Vector3.new(sign * reach, wallY, 0))
		end
		local function laneZ(lane)
			return -side + (lane - 0.5) * width
		end
		for lane = 1, lanes - 1 do
			local direction = lane % 2 == 1 and 1 or -1 -- ouverture au bout de la ligne droite
			wall(
				Vector3.new(2 * reach - width, WALL_HEIGHT, 1.5),
				Vector3.new(-direction * width / 2, wallY, -side + lane * width)
			)
		end

		-- emplacements d'obstacles, loin des virages
		local slots = {}
		local from, to = -reach + width + 4, reach - width - 4
		local perLane = math.max(2, math.floor((to - from) / 15))
		for lane = 1, lanes do
			for k = 1, perLane do
				table.insert(slots, { lane = lane, x = from + (to - from) * (k - 0.5) / perLane })
			end
		end
		Util.shuffle(slots, random)
		local boosts, hazards = 0, 0
		state.enemySpots = {}
		for i, slot in ipairs(slots) do
			local z = laneZ(slot.lane)
			if i > params.obstacleCount then
				table.insert(state.enemySpots, Vector3.new(slot.x, ground, z))
				continue
			end
			local kind = KINDS[(i - 1) % #KINDS + 1]
			if kind == "hurdle" then
				local p = Util.part(
					ctx,
					"Race",
					"Hurdle_" .. i,
					Vector3.new(1.5, 3, width - 1.5),
					Vector3.new(slot.x, ground + 1.5, z),
					Color3.fromRGB(240, 170, 60)
				)
				Util.role(p, "Cover")
			elseif kind == "boost" then
				boosts += 1
				local orb = Util.part(
					ctx,
					"Race",
					"Boost_" .. boosts,
					Vector3.new(2.4, 2.4, 2.4),
					Vector3.new(slot.x, ground + 2.4, z + random:NextInteger(-3, 3)),
					ProgressRules.POWERS.Speed.color,
					Tags.PowerUp
				)
				orb.Shape = Enum.PartType.Ball
				orb.Material = Enum.Material.Neon
				orb.CanCollide = false
				orb:SetAttribute("AIC_Index", boosts)
				orb:SetAttribute("AIC_Kind", "Speed")
			else
				hazards += 1
				local pit = kind == "pit"
				local h = Util.part(
					ctx,
					"Race",
					"Hazard_" .. hazards,
					pit and Vector3.new(5, 0.4, width - 1.5) or Vector3.new(2.5, 4, 6),
					Vector3.new(slot.x, ground + (pit and 0.2 or 2), z),
					Color3.fromRGB(230, 50, 50),
					Tags.Hazard
				)
				h.Material = Enum.Material.Neon
				h.CanCollide = false
				if not pit then
					Util.mover(h, "Slide", random:NextNumber(1, 1.6), random:NextNumber(0, 6), (width - 8) / 2)
				end
			end
		end

		-- portes : on réapparaît à la dernière franchie
		for lane = 2, lanes do
			local direction = lane % 2 == 1 and 1 or -1
			local pad = Util.part(
				ctx,
				"Race",
				"Gate_" .. (lane - 1),
				Vector3.new(4, 0.2, width - 1.5),
				Vector3.new(-direction * (reach - width / 2 - 2), ground + 0.1, laneZ(lane)),
				Color3.fromRGB(70, 160, 255),
				Tags.Checkpoint
			)
			pad.Material = Enum.Material.Neon
			pad.CanCollide = false
			pad:SetAttribute("AIC_Order", lane - 1)
			pad:SetAttribute("AIC_Gate", true) -- à franchir, dans l'ordre
		end

		local start = Vector3.new(-reach + 7, 1, laneZ(1))
		Util.moveSpawn(ctx, start, start + Vector3.xAxis)
		local lastDirection = lanes % 2 == 1 and 1 or -1
		state.endPosition = Vector3.new(lastDirection * (reach - 7), 1, laneZ(lanes))
		state.track = true
		return true
	end,
}

--!nonstrict
--[[
	Builder Collectibles — objets à récupérer. Posés sur les plateformes si Parkour a été
	construit, sinon répartis le long de la carte. Un terrain peut imposer ses emplacements
	(state.itemSpots, du meilleur au moins bon) ; spread = 1 : sur toute la carte.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Util = require(script.Parent._Util)

return {
	phase = 3,
	Build = function(ctx, params)
		local state = ctx.state
		if not state.startX then
			return false, "Exploration doit être construite avant Collectibles"
		end
		local platforms = state.platforms or {}
		local spots = state.itemSpots
		for i = 1, params.count do
			local pos
			if spots and #spots > 0 then
				-- plus d'objets que d'emplacements : on refait un tour, un peu décalé
				local lap = math.floor((i - 1) / #spots)
				local shift = lap == 0 and Vector3.zero
					or Vector3.new(math.cos(lap * 2.4), 0, math.sin(lap * 2.4)) * 2.2
				pos = spots[(i - 1) % #spots + 1] + shift
			elseif params.spread == 1 then
				local reach = state.mapSize / 2 - 14
				pos = Vector3.new(
					ctx.random:NextNumber(-reach, reach),
					state.groundTop + 2.5,
					ctx.random:NextNumber(-reach, reach)
				)
			elseif i <= #platforms then
				pos = platforms[i] + Vector3.new(0, 2.5, 0)
			else
				local x = state.startX + 10 + ctx.random:NextNumber() * (state.endX - state.startX - 20)
				local z = ctx.random:NextInteger(-12, 12)
				pos = Vector3.new(x, state.groundTop + 2.5, z)
			end
			local c = Util.part(
				ctx,
				"Collectibles",
				"Collectible_" .. i,
				Vector3.new(2, 2, 2),
				pos,
				Color3.fromRGB(255, 205, 40),
				Constants.Tags.Collectible
			)
			c.Shape = Enum.PartType.Ball
			c.Material = Enum.Material.Neon
			c.CanCollide = false
			c:SetAttribute("Value", 1)
			c:SetAttribute("AIC_Index", i) -- identifiant stable : chaque joueur ramasse ses propres objets
		end
		state.collectibleCount = params.count
		return true
	end,
}

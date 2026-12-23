--!nonstrict
--[[
	Builder Enemies — points d'apparition et réglages des vagues (règles : Runtime/EnemyRuntime).
	Sans autre terrain, construit aussi une arène : remparts et abris.
]]

local Util = require(script.Parent._Util)

local STONE = Color3.fromRGB(105, 105, 120)

local function arena(ctx)
	local state, random = ctx.state, ctx.random
	local reach = state.mapSize / 2 - 9
	local y = state.groundTop + 5
	for i, sign in ipairs({ -1, 1 }) do
		Util.role(
			Util.part(
				ctx,
				"Enemies",
				"WallX_" .. i,
				Vector3.new(1.5, 10, 2 * reach),
				Vector3.new(sign * reach, y, 0),
				STONE
			),
			"Wall"
		)
		Util.role(
			Util.part(
				ctx,
				"Enemies",
				"WallZ_" .. i,
				Vector3.new(2 * reach, 10, 1.5),
				Vector3.new(0, y, sign * reach),
				STONE
			),
			"Wall"
		)
	end
	for k = 1, 8 do -- abris en couronne, tous grimpables
		local angle = (k + random:NextNumber(-0.25, 0.25)) * math.pi / 4
		local radius = reach * (k % 2 == 0 and 0.42 or 0.66)
		local size = random:NextInteger(5, 8)
		local height = random:NextInteger(2, 5)
		local p = Util.part(
			ctx,
			"Enemies",
			"Cover_" .. k,
			Vector3.new(size, height, size),
			Vector3.new(math.cos(angle) * radius, state.groundTop + height / 2, math.sin(angle) * radius),
			STONE
		)
		Util.role(p, "Cover")
	end
	-- départ au centre : les ennemis arrivent de partout
	Util.moveSpawn(ctx, Vector3.new(0, 1, 0), Vector3.new(1, 1, 0))
end

return {
	phase = 3,
	Build = function(ctx, params)
		local state = ctx.state
		if not state.startX then
			return false, "Exploration doit être construite avant Enemies"
		end
		local open = not (state.platforms or state.maze or state.track or state.hills or state.economy or state.board)
		if open then
			arena(ctx)
		end
		local spots = state.enemySpots
		if not spots or #spots == 0 then
			spots = {}
			local radius = state.mapSize / 2 - 18
			for k = 1, 10 do
				local angle = k * math.pi / 5
				local spot = Vector3.new(math.cos(angle) * radius, state.groundTop, math.sin(angle) * radius)
				if (spot - state.spawnPosition).Magnitude > 28 then
					table.insert(spots, spot)
				end
			end
		end
		for k = 1, math.min(#spots, 16) do
			Util.marker(ctx, "Enemies", "EnemySpawn_" .. k, spots[k], "AIC_EnemySpawn")
		end
		local container = ctx.container
		container:SetAttribute("AIC_EnemyCount", params.count)
		container:SetAttribute("AIC_EnemyWaves", params.waves)
		container:SetAttribute("AIC_EnemyBoss", params.boss == 1)
		container:SetAttribute("AIC_EnemyPower", params.power)
		container:SetAttribute("AIC_EnemyMustKill", params.mustKill ~= 0)
		container:SetAttribute("AIC_EnemyKind", state.maze and "Ghost" or "Monster")
		container:SetAttribute("AIC_EnemyPhase", (state.maze or state.track) and true or false)
		return true
	end,
}

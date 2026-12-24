--!nonstrict
--[[
	Builder Exploration — sol, point d'apparition, bornes de la carte.
	Écrit dans ctx.state : mapSize, groundTop, startX, endX, endPosition.
]]

local Util = require(script.Parent._Util)

return {
	phase = 1,
	Build = function(ctx, params)
		local size = params.mapSize
		local half = size / 2
		Util.part(
			ctx,
			"Exploration",
			"Ground",
			Vector3.new(size, 1, size),
			Vector3.new(0, 0, 0),
			Color3.fromRGB(86, 140, 74)
		)

		local startX = -half + 6
		local endX = half - 6
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(6, 1, 6)
		-- orienté vers le parcours (+X) : le joueur est téléporté sur ce CFrame et doit voir
		-- la première plateforme et le repère d'arrivée dès l'apparition (sans rotation, il regardait -Z)
		local spawnPos = Vector3.new(startX, 1, 0)
		spawn.CFrame = CFrame.lookAt(spawnPos, spawnPos + Vector3.xAxis)
		spawn.Neutral = true
		spawn.Duration = 0
		-- point de départ du jeu, pas un point d'apparition Roblox : avec plusieurs bases, Roblox
		-- choisirait au hasard. Le runtime y place les joueurs qui rejoignent le jeu.
		spawn.Enabled = false
		spawn:SetAttribute("AIC_Mechanic", "Exploration")
		spawn.Parent = ctx.container

		ctx.state.spawnPosition = spawnPos
		ctx.state.mapSize = size
		ctx.state.groundTop = 0.5
		ctx.state.startX = startX
		ctx.state.endX = endX
		ctx.state.endPosition = Vector3.new(endX, 1, 0)
		return true
	end,
}

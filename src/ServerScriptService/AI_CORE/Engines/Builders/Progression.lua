--!nonstrict
--[[
	Builder Progression — zone d'arrivée + condition de victoire (portée par des attributs
	du container, lus par le Runtime).
	Victoire = avoir récupéré au moins requiredPercent % des objets, puis toucher l'arrivée.
	goalZone = 0 : pas d'arrivée (arène, survie, simulateur).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Util = require(script.Parent._Util)

return {
	phase = 4,
	Build = function(ctx, params)
		local state = ctx.state
		if not state.endPosition then
			return false, "Exploration doit être construite avant Progression"
		end
		ctx.container:SetAttribute("AIC_RequiredPercent", params.requiredPercent)
		if params.goalZone == 0 then
			return true -- victoire dès que tous les objectifs sont remplis
		end
		local goal = Util.part(
			ctx,
			"Progression",
			"Goal",
			Vector3.new(8, 1, 8),
			state.endPosition,
			Color3.fromRGB(60, 200, 90),
			Constants.Tags.Goal
		)
		goal.Material = Enum.Material.Neon

		-- repère d'arrivée : colonne lumineuse haute, visible depuis le spawn (décor pur : ni
		-- collision, ni contact, ni requête ; la victoire reste sur la dalle « Goal »)
		local beacon = Util.part(
			ctx,
			"Progression",
			"GoalBeacon",
			Vector3.new(2, 40, 2),
			state.endPosition + Vector3.new(0, 20.5, 0),
			Color3.fromRGB(80, 230, 120)
		)
		beacon.Material = Enum.Material.Neon
		beacon.Transparency = 0.45
		beacon.CanCollide = false
		beacon.CanTouch = false
		beacon.CanQuery = false
		beacon.CastShadow = false
		local light = Instance.new("PointLight")
		light.Color = beacon.Color
		light.Range = 16
		light.Brightness = 1.5
		light.Parent = beacon

		return true
	end,
}

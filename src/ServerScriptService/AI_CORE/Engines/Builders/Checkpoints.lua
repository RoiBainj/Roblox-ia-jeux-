--!nonstrict
--[[
	Builder Checkpoints — points de contrôle posés sur des plateformes réparties le long du parcours.
	Un point de contrôle est une dalle fine, non solide (le joueur marche sur la plateforme dessous),
	taggée AIC_Checkpoint avec l'attribut AIC_Order (1 = le plus proche du départ).
	La première plateforme n'en reçoit jamais (elle est à côté du spawn).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Util = require(script.Parent._Util)

return {
	phase = 3,
	Build = function(ctx, params)
		local platforms = ctx.state.platforms
		if not platforms or #platforms < 2 then
			return false, "Parkour (au moins 2 plateformes) doit être construit avant Checkpoints"
		end
		-- plateformes candidates : 2..n ; répartition régulière
		local available = #platforms - 1
		local count = math.min(params.count, available)
		local placed = {}
		for k = 1, count do
			local index = 1 + math.max(1, math.floor(k * available / (count + 1) + 0.5))
			index = math.clamp(index, 2, #platforms)
			-- jamais sur une plateforme piégée ou qui disparaît : y réapparaître serait mortel
			local special = ctx.state.specialPlatforms or {}
			while (placed[index] or special[index]) and index < #platforms do
				index += 1
			end
			while (placed[index] or special[index]) and index > 2 do
				index -= 1
			end
			placed[index] = true
			local top = platforms[index]
			local pad = Util.part(
				ctx,
				"Checkpoints",
				"Checkpoint_" .. k,
				Vector3.new(4, 0.2, 4),
				top + Vector3.new(0, 0.1, 0),
				Color3.fromRGB(70, 160, 255),
				Constants.Tags.Checkpoint
			)
			pad.Material = Enum.Material.Neon
			pad.CanCollide = false
			pad:SetAttribute("AIC_Order", k)
			pad:SetAttribute("AIC_PlatformIndex", index)
		end
		ctx.state.checkpointCount = count
		ctx.container:SetAttribute("AIC_CheckpointCount", count)
		return true
	end,
}

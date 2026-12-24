--!nonstrict
--[[
	Builder Parkour — chaîne de plateformes franchissables + zones dangereuses.
	Contraintes de jouabilité (vérifiées aussi par QualityEngine) :
	  - écart horizontal entre plateformes <= maxGap (<= 6 studs, saut standard ~ 8 studs)
	  - dénivelé montant <= 2 studs entre deux plateformes consécutives
layout 0 : ligne droite (ci-dessous). layout 1 et 2 : parcours à virages et tour (_Course).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Util = require(script.Parent._Util)
local Course = require(script.Parent._Course)

local PLATFORM = 6 -- côté d'une plateforme

return {
	phase = 2,
	Build = function(ctx, params)
		local state = ctx.state
		if not state.startX then
			return false, "Exploration doit être construite avant Parkour"
		end
		if params.layout == 1 or params.layout == 2 then
			return Course.build(ctx, params)
		end
		local from = state.startX + 8
		local to = state.endX - 8
		local length = to - from
		local gap = params.maxGap
		-- nombre de plateformes réellement possible sur la carte
		local count = math.min(params.platformCount, math.floor((length + gap) / (PLATFORM + gap)))
		if count < 1 then
			return false, "carte trop petite pour une plateforme"
		end

		state.platforms = {}
		local height = 0
		local z = 0
		local x = from + PLATFORM / 2
		for i = 1, count do
			if i > 1 then
				height = math.clamp(height + ctx.random:NextInteger(-1, 2), 1, 8)
				x += PLATFORM + gap
			else
				height = 1
			end
			-- décalage latéral : marche aléatoire (≤ 2 studs entre deux voisines, jamais au-delà de ±2 : la ligne droite reste toujours sur chaque plateforme) pour que deux plateformes
			-- consécutives se chevauchent toujours d'au moins 4 studs de large
			z = math.clamp(z + ctx.random:NextInteger(-2, 2), -2, 2)
			local top = state.groundTop + height
			local p = Util.part(
				ctx,
				"Parkour",
				"Platform_" .. i,
				Vector3.new(PLATFORM, 1, PLATFORM),
				Vector3.new(x, top - 0.5, z),
				Color3.fromRGB(120, 120, 140),
				Constants.Tags.Platform
			)
			p:SetAttribute("AIC_Index", i)
			table.insert(state.platforms, Vector3.new(x, top, z))
		end

		-- zones dangereuses au sol : au centre des écarts d'abord, puis sur les côtés
		for k = 1, params.hazardCount do
			local pos
			local size = Vector3.new(4, 1, 4)
			if k < count then
				local a, b = state.platforms[k], state.platforms[k + 1]
				-- dans un écart : plus étroit que l'écart (marge de 1,5 stud de chaque côté du bord) et bas,
				-- sinon un saut depuis le bord touche la zone avant de décoller (constaté en Play).
				local width = math.max(1, gap - 3)
				size = Vector3.new(width, 0.4, 4)
				pos = Vector3.new((a.X + b.X) / 2, state.groundTop + 0.2, (a.Z + b.Z) / 2)
			else
				local side = (k % 2 == 0) and 1 or -1
				pos = Vector3.new(
					from + ctx.random:NextNumber() * length,
					state.groundTop + 0.5,
					side * ctx.random:NextInteger(8, 16)
				)
			end
			local h =
				Util.part(ctx, "Parkour", "Hazard_" .. k, size, pos, Color3.fromRGB(200, 40, 40), Constants.Tags.Hazard)
			h.Material = Enum.Material.Neon
		end
		return true
	end,
}

--!nonstrict
--[[
	Builder Farming — potager (passer sur une parcelle récolte et replante) et étals de graines.
	Les plantes poussent pour chaque joueur séparément (Runtime/Modes, dessin : AI_CORE_GameWorld).
]]

local CollectionService = game:GetService("CollectionService")
local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local GOLD = Color3.fromRGB(255, 205, 60)
local STALLS = { -- genre, valeur, prix, nom
	{ "Seed", 2, 20, "Graines de fraises" },
	{ "Water", 0.5, 45, "Arrosoir magique" },
	{ "Seed", 3, 70, "Graines de citrouilles" },
	{ "Seed", 4, 160, "Graines dorées" },
}

return {
	phase = 2,
	Build = function(ctx, params)
		local ground = ctx.state.groundTop
		local part = Board.maker(ctx, "Farming")
		ctx.container:SetAttribute("AIC_Economy", true)
		local rows = 3
		local columns = math.max(1, math.ceil(params.plots / rows))
		for i = 1, params.plots do
			local column, row = math.floor((i - 1) / rows), (i - 1) % rows
			local at = Vector3.new((column - (columns - 1) / 2) * 11 + 6, ground + 0.3, (row - 1) * 11)
			local plot = part("Plot_" .. i, Vector3.new(8, 0.6, 8), at, Color3.fromRGB(105, 70, 45))
			plot.Material = Enum.Material.Ground
			plot:SetAttribute("AIC_Index", i)
		end
		local function pad(index, item, at)
			local p = part("Pad_" .. index, Vector3.new(6, 0.4, 6), at, Color3.fromRGB(80, 200, 120))
			CollectionService:AddTag(p, "AIC_Pad")
			p.Material = Enum.Material.Neon
			p.CanCollide = false
			p:SetAttribute("AIC_Index", index)
			p:SetAttribute("AIC_Kind", item[1])
			p:SetAttribute("AIC_Value", item[2])
			p:SetAttribute("AIC_Price", item[3])
			p:SetAttribute("AIC_Text", item[4])
		end
		for i, item in ipairs(STALLS) do
			local at = Vector3.new(-42, ground, (i - 2.5) * 13)
			pad(i, item, at + Vector3.new(4, 0.2, 0))
			part(
				"Stall_" .. i,
				Vector3.new(4, 3.5, 9),
				at + Vector3.new(-3, 1.75, 0),
				Color3.fromRGB(150, 105, 65),
				"Cover"
			)
			local awning = part(
				"Awning_" .. i,
				Vector3.new(7, 0.6, 10),
				at + Vector3.new(-2, 8, 0),
				Color3.fromHSV(i * 0.2, 0.6, 1)
			)
			awning.CanCollide = false
		end
		-- la serre à construire : ce qui fait gagner
		local index = #STALLS + 1
		pad(index, { "Monument", 0, params.goalPrice, "La serre d'or" }, Vector3.new(6, ground + 0.2, 30))
		local center = Vector3.new(6, ground, 43)
		for i, size in ipairs({ Vector3.new(24, 9, 13), Vector3.new(18, 4, 9), Vector3.new(10, 3, 5) }) do
			local y = ({ 4.5, 11, 14.5 })[i]
			local piece = part("Monument_" .. i, size, center + Vector3.new(0, y, 0), GOLD)
			piece.Material = i == 3 and Enum.Material.Neon or Enum.Material.Metal
			piece.CanCollide = false
			piece:SetAttribute("AIC_PadIndex", index)
		end
		local spots = {}
		for k = 1, 12 do -- quelques pièces autour du potager pour démarrer
			local a = k * math.pi / 6
			table.insert(spots, Vector3.new(6 + math.cos(a) * 34, ground + 2.5, math.sin(a) * 24))
		end
		Util.moveSpawn(ctx, Vector3.new(-24, 1, 0), Vector3.new(6, 1, 0))
		Board.claim(ctx, spots)
		ctx.container:SetAttribute("AIC_Farm", true)
		ctx.container:SetAttribute("AIC_CoinsReturn", true)
		return true
	end,
}

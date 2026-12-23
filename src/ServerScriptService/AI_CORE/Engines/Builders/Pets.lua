--!nonstrict
--[[
	Builder Pets — socles d'œufs dans le simulateur (tirage : Runtime/Modes/Pets). Les œufs se paient
	avec les pièces ramassées dans CE mini-jeu, jamais avec des Robux ni des DevBux.
]]

local CollectionService = game:GetService("CollectionService")
local Board = require(script.Parent._Board)

local EGGS = {
	{ "Œuf de la ferme", 15, Color3.fromRGB(255, 245, 225), 40 },
	{ "Œuf de la jungle", 60, Color3.fromRGB(110, 220, 120), -40 },
	{ "Œuf magique", 160, Color3.fromRGB(190, 120, 255), 51 },
}

return {
	phase = 4,
	Build = function(ctx, params)
		local state = ctx.state
		if not state.economy then
			return false, "Les animaux vivent dans un simulateur"
		end
		local part = Board.maker(ctx, "Pets")
		for i, egg in ipairs(EGGS) do
			local at = Vector3.new(state.startX + 13, state.groundTop, egg[4])
			local pad = part("Egg_" .. i, Vector3.new(6, 0.4, 6), at + Vector3.new(0, 0.2, 0), egg[3])
			CollectionService:AddTag(pad, "AIC_Pad")
			pad.Material = Enum.Material.Neon
			pad.CanCollide = false
			pad:SetAttribute("AIC_Index", 100 + i)
			pad:SetAttribute("AIC_Kind", "Egg")
			pad:SetAttribute("AIC_Value", i)
			pad:SetAttribute("AIC_Price", egg[2])
			pad:SetAttribute("AIC_Text", egg[1])
			local shell = part("EggShell_" .. i, Vector3.new(4.5, 4.5, 4.5), at + Vector3.new(-9, 3.5, 0), egg[3])
			shell.Shape = Enum.PartType.Ball
			part("EggStand_" .. i, Vector3.new(4, 1.6, 4), at + Vector3.new(-9, 0.8, 0), nil, "Wall")
		end
		ctx.container:SetAttribute("AIC_Pets", params.maxPets)
		return true
	end,
}

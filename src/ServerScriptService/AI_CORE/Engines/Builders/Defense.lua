--!nonstrict
--[[
	Builder Defense — chemin des ennemis jusqu'au cristal, emplacements de tourelles à acheter.
	Les ennemis suivent AIC_PathPoint (Runtime/EnemyRuntime) ; achats et tirs : Runtime/Modes.
]]

local CollectionService = game:GetService("CollectionService")
local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local PATH = { { -56, -35 }, { 36, -35 }, { 36, 0 }, { -34, 0 }, { -34, 35 }, { 46, 35 } }
local TURRETS = { -- x, z, prix, dégâts, délai entre deux tirs
	{ 14, -17, 20, 12, 0.7 },
	{ -14, 17, 30, 12, 0.7 },
	{ -14, -17, 40, 34, 1.5 },
	{ 14, 17, 55, 34, 1.5 },
	{ 46, -17, 70, 16, 0.4 },
	{ -46, 17, 90, 16, 0.4 },
}

return {
	phase = 2,
	Build = function(ctx, params)
		local ground = ctx.state.groundTop
		local part = Board.maker(ctx, "Defense")
		local road = Color3.fromRGB(190, 160, 115)
		for i, point in ipairs(PATH) do
			local at = Vector3.new(point[1], ground, point[2])
			local marker = Util.marker(ctx, "Defense", "Path_" .. i, at, "AIC_PathPoint")
			marker:SetAttribute("AIC_Order", i)
			local previous = PATH[i - 1]
			if previous then
				local from = Vector3.new(previous[1], ground, previous[2])
				local span = at - from
				local size = Vector3.new(math.abs(span.X) + 7, 0.2, math.abs(span.Z) + 7)
				-- hauteurs légèrement différentes : pas de scintillement aux croisements
				local strip = part("Road_" .. i, size, (from + at) / 2 + Vector3.new(0, 0.05 + i * 0.01, 0), road)
				strip.CanCollide = false
				strip.Material = Enum.Material.Sand
			end
		end
		local home = Vector3.new(PATH[#PATH][1], ground, PATH[#PATH][2])
		part("CrystalBase", Vector3.new(9, 2, 9), home + Vector3.new(7, 1, 0), nil, "Wall")
		local crystal =
			part("Crystal", Vector3.new(4, 10, 4), home + Vector3.new(7, 7.5, 0), Color3.fromRGB(90, 220, 255))
		crystal.Material = Enum.Material.Neon
		crystal.CFrame *= CFrame.Angles(0, math.pi / 4, 0)

		for i, t in ipairs(TURRETS) do
			local at = Vector3.new(t[1], ground, t[2])
			local pad =
				part("Pad_" .. i, Vector3.new(6, 0.4, 6), at + Vector3.new(-5, 0.2, 0), Color3.fromRGB(80, 200, 120))
			CollectionService:AddTag(pad, "AIC_Pad")
			pad.Material = Enum.Material.Neon
			pad.CanCollide = false
			pad:SetAttribute("AIC_Index", i)
			pad:SetAttribute("AIC_Kind", "Turret")
			pad:SetAttribute("AIC_Value", i)
			pad:SetAttribute("AIC_Price", t[3])
			pad:SetAttribute("AIC_Text", t[5] < 0.6 and "Mitrailleuse" or t[4] > 20 and "Canon" or "Tourelle")
			local color = t[5] < 0.6 and Color3.fromRGB(255, 200, 70)
				or t[4] > 20 and Color3.fromRGB(255, 100, 90)
				or Color3.fromRGB(90, 200, 255)
			local base = part("TurretBase_" .. i, Vector3.new(4, 5, 4), at + Vector3.new(4, 2.5, 0), nil)
			local head = part("Turret_" .. i, Vector3.new(3, 2.4, 3), at + Vector3.new(4, 6.2, 0), color)
			head.Material = Enum.Material.Neon
			for _, piece in ipairs({ base, head }) do
				piece.CanCollide = false
				piece:SetAttribute("AIC_PadIndex", i)
			end
			CollectionService:AddTag(head, "AIC_Turret")
			head:SetAttribute("AIC_Index", i)
			head:SetAttribute("AIC_Power", t[4])
			head:SetAttribute("AIC_Every", t[5])
		end
		ctx.state.enemySpots = { Vector3.new(PATH[1][1], ground, PATH[1][2]) }
		Util.moveSpawn(ctx, Vector3.new(0, 1, -17), Vector3.new(0, 1, -35))
		Board.claim(ctx, { Vector3.new(0, ground + 2.5, 17), Vector3.new(26, ground + 2.5, -17) })
		ctx.container:SetAttribute("AIC_Economy", true)
		ctx.container:SetAttribute("AIC_StartingMoney", 25)
		ctx.container:SetAttribute("AIC_BaseHP", params.health)
		return true
	end,
}

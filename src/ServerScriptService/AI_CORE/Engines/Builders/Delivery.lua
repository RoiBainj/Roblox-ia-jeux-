--!nonstrict
-- Builder Delivery — petite ville : dépôt au centre, huit maisons de couleur, voitures sur les rues.

local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local HOUSES = { -- x, z, couleur, nom
	{ -44, -44, Color3.fromRGB(225, 75, 75), "rouge" },
	{ 0, -44, Color3.fromRGB(70, 130, 230), "bleue" },
	{ 44, -44, Color3.fromRGB(85, 190, 95), "verte" },
	{ -44, 0, Color3.fromRGB(250, 205, 70), "jaune" },
	{ 44, 0, Color3.fromRGB(165, 100, 220), "violette" },
	{ -44, 44, Color3.fromRGB(245, 150, 60), "orange" },
	{ 0, 44, Color3.fromRGB(250, 140, 190), "rose" },
	{ 44, 44, Color3.fromRGB(240, 240, 245), "blanche" },
}
local ROAD = 22

return {
	phase = 2,
	Build = function(ctx, params)
		local ground = ctx.state.groundTop
		local part = Board.maker(ctx, "Delivery")
		local grey = Color3.fromRGB(70, 74, 86)
		local spots = {}
		for i, sign in ipairs({ -1, 1 }) do
			part("RoadX_" .. i, Vector3.new(130, 0.2, 12), Vector3.new(0, ground + 0.06, sign * ROAD), grey).Material =
				Enum.Material.Asphalt
			part("RoadZ_" .. i, Vector3.new(12, 0.2, 130), Vector3.new(sign * ROAD, ground + 0.09, 0), grey).Material =
				Enum.Material.Asphalt
		end
		for i, house in ipairs(HOUSES) do
			local at = Vector3.new(house[1], ground, house[2])
			part("House_" .. i, Vector3.new(14, 10, 14), at + Vector3.new(0, 5, 0), house[3])
			part("Roof_" .. i, Vector3.new(16, 1.5, 16), at + Vector3.new(0, 10.7, 0), Color3.fromRGB(85, 60, 55))
			part("RoofTop_" .. i, Vector3.new(10, 1.5, 10), at + Vector3.new(0, 12.2, 0), Color3.fromRGB(85, 60, 55))
			-- la porte regarde le centre-ville
			local toward = house[1] ~= 0 and Vector3.new(-math.sign(house[1]), 0, 0)
				or Vector3.new(0, 0, -math.sign(house[2]))
			local doorSize = toward.X ~= 0 and Vector3.new(0.4, 6, 4) or Vector3.new(4, 6, 0.4)
			part("Door_" .. i, doorSize, at + toward * 7.1 + Vector3.new(0, 3, 0), Color3.fromRGB(110, 75, 50))
			local mat =
				part("DoorMat_" .. i, Vector3.new(6, 0.3, 6), at + toward * 11 + Vector3.new(0, 0.15, 0), house[3])
			mat.CanCollide = false
			mat.Material = Enum.Material.Neon
			mat:SetAttribute("AIC_Index", i)
			mat:SetAttribute("AIC_Text", house[4])
			table.insert(spots, at + toward * 11 + Vector3.new(0, 2.5, 5))
		end
		local depot =
			part("Depot", Vector3.new(9, 0.4, 9), Vector3.new(7, ground + 0.2, 0), Color3.fromRGB(255, 190, 70))
		depot.CanCollide = false
		depot.Material = Enum.Material.Neon
		for k, offset in ipairs({ Vector3.new(0, 1.5, 0), Vector3.new(0, 1.5, 3.2), Vector3.new(0, 4.5, 1.6) }) do
			part(
				"Parcel_" .. k,
				Vector3.new(3, 3, 3),
				Vector3.new(13.5, ground, -1.6) + offset,
				Color3.fromRGB(190, 140, 90)
			)
		end
		for k = 1, math.min(params.cars, 8) do
			local alongX = k % 2 == 0
			local lane = (k % 4 < 2 and -1 or 1) * ROAD + (k > 4 and 3 or -3)
			local at = alongX and Vector3.new(0, ground + 1.8, lane) or Vector3.new(lane, ground + 1.8, 0)
			local color = Color3.fromHSV(k * 0.17 % 1, 0.75, 0.95)
			local turn = alongX and CFrame.Angles(0, math.pi / 2, 0) or CFrame.new()
			local phase = k * 1.7
			local car = part("Car_" .. k, Vector3.new(5, 3, 10), at, color)
			local cabin =
				part("Cabin_" .. k, Vector3.new(4.4, 2, 5), at + Vector3.new(0, 2.4, 0), Color3.fromRGB(170, 215, 240))
			for _, piece in ipairs({ car, cabin }) do
				piece.CFrame = CFrame.new(piece.Position) * turn
				piece.CanCollide = false
				piece:SetAttribute("AIC_Toast", "Attention aux voitures !")
				Util.mover(piece, "Loop", params.speed / 10, phase, 60)
			end
		end
		Util.moveSpawn(ctx, Vector3.new(-6, 1, 0), Vector3.new(7, 1, 0))
		Board.claim(ctx, spots)
		Board.objective(ctx)
		ctx.container:SetAttribute("AIC_Deliveries", params.parcels)
		return true
	end,
}

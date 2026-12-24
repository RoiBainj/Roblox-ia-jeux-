--!nonstrict
--[[
	Builder Rooms — couloir de chambres fermées à clé. Dans chaque pièce : une clé derrière les
	meubles et une armoire où se cacher quand la créature passe (règles : Runtime/Modes).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local LENGTH, HALF, HEIGHT, DOOR = 22, 14, 14, 8
local WOOD = Color3.fromRGB(120, 78, 48)

return {
	phase = 2,
	Build = function(ctx, params)
		local ground, random = ctx.state.groundTop, ctx.random
		local part = Board.maker(ctx, "Rooms")
		local rooms = params.rooms + 1 -- la dernière contient la sortie
		local from = -rooms * LENGTH / 2
		local y = ground + HEIGHT / 2
		for i, sign in ipairs({ -1, 1 }) do
			part(
				"SideWall_" .. i,
				Vector3.new(rooms * LENGTH, HEIGHT, 1.5),
				Vector3.new(0, y, sign * HALF),
				nil,
				"Wall"
			)
			part("EndWall_" .. i, Vector3.new(1.5, HEIGHT, 2 * HALF), Vector3.new(sign * -from, y, 0), nil, "Wall")
		end
		local spots = {}
		for i = 1, rooms do
			local x0 = from + (i - 1) * LENGTH
			local lamp = part(
				"Lamp_" .. i,
				Vector3.new(2, 0.6, 2),
				Vector3.new(x0 + LENGTH / 2, ground + HEIGHT, 0),
				Color3.fromRGB(255, 205, 130)
			)
			Board.ghost(lamp, Enum.Material.Neon)
			local light = Instance.new("PointLight")
			light.Color, light.Range, light.Brightness = lamp.Color, 24, 1.3
			light.Parent = lamp
			-- armoire : trois côtés et un toit, ouverte vers le milieu de la pièce
			local side = i % 2 == 0 and -1 or 1
			local at = Vector3.new(x0 + 6, ground, side * (HALF - 4))
			part("Closet_" .. i, Vector3.new(6, 0.2, 6), at + Vector3.new(0, 0.1, 0), Color3.fromRGB(90, 220, 170)):SetAttribute(
				"AIC_Index",
				i
			)
			part("ClosetL_" .. i, Vector3.new(0.5, 8, 6), at + Vector3.new(-3, 4, 0), WOOD)
			part("ClosetR_" .. i, Vector3.new(0.5, 8, 6), at + Vector3.new(3, 4, 0), WOOD)
			part("ClosetTop_" .. i, Vector3.new(6.5, 0.5, 6), at + Vector3.new(0, 8.2, 0), WOOD)
			if i == rooms then
				break
			end
			-- cloison et porte
			local wallX = x0 + LENGTH
			local doorZ = ({ -7, 0, 7 })[random:NextInteger(1, 3)]
			local left, right = doorZ - DOOR / 2 + HALF, HALF - doorZ - DOOR / 2
			part("WallA_" .. i, Vector3.new(1, HEIGHT, left), Vector3.new(wallX, y, -HALF + left / 2), nil, "Wall")
			part("WallB_" .. i, Vector3.new(1, HEIGHT, right), Vector3.new(wallX, y, HALF - right / 2), nil, "Wall")
			part(
				"WallTop_" .. i,
				Vector3.new(1, HEIGHT - 9, DOOR),
				Vector3.new(wallX, ground + 9 + (HEIGHT - 9) / 2, doorZ),
				nil,
				"Wall"
			)
			local door = part(
				"Door_" .. i,
				Vector3.new(0.8, 9, DOOR),
				Vector3.new(wallX, ground + 4.5, doorZ),
				Color3.fromRGB(150, 60, 50)
			)
			door:SetAttribute("AIC_Index", i)
			Board.label(door, tostring(i), 0)
			-- meubles et clé : la clé est derrière l'un d'eux, contre le mur opposé à l'armoire ou au fond
			local places = {
				Vector3.new(x0 + 5, ground, -side * (HALF - 3)),
				Vector3.new(x0 + 16, ground, -side * (HALF - 3)),
				Vector3.new(x0 + 16, ground, side * (HALF - 3)),
			}
			local hidden = random:NextInteger(1, 3)
			for k, place in ipairs(places) do
				local inward = place.Z > 0 and -1 or 1
				part(
					("Desk_%d_%d"):format(i, k),
					Vector3.new(5, 3.5, 2),
					place + Vector3.new(0, 1.75, inward * 3.5),
					WOOD,
					"Cover"
				)
				if k == hidden then
					local key = part(
						"Key_" .. i,
						Vector3.new(1.6, 1.6, 1.6),
						place + Vector3.new(0, 1.8, 0),
						Color3.fromRGB(255, 215, 70)
					)
					key.Shape = Enum.PartType.Ball
					Board.ghost(key, Enum.Material.Neon)
					key:SetAttribute("AIC_Index", i)
				else
					table.insert(spots, place + Vector3.new(0, 2.5, 0))
				end
			end
			local pad = part(
				"Checkpoint_" .. i,
				Vector3.new(4, 0.2, 6),
				Vector3.new(wallX + 3, ground + 0.1, doorZ),
				Color3.fromRGB(70, 160, 255),
				nil,
				Constants.Tags.Checkpoint
			)
			pad.CanCollide = false
			pad.Material = Enum.Material.Neon
			pad:SetAttribute("AIC_Order", i)
		end
		Util.moveSpawn(ctx, Vector3.new(from + 5, 1, 0), Vector3.new(0, 1, 0))
		ctx.state.endPosition = Vector3.new(-from - 7, 1, 0)
		Board.claim(ctx, spots)
		ctx.container:SetAttribute("AIC_Rooms", params.rooms)
		ctx.container:SetAttribute("AIC_RoomsSpan", rooms * LENGTH)
		return true
	end,
}

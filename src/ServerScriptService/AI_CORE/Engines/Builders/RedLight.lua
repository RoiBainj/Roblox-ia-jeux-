--!nonstrict
-- Builder RedLight — grand terrain, caisses, lignes de reprise et poupée qui surveille (1, 2, 3 soleil).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local LINES = { -18, 16 }

return {
	phase = 2,
	Build = function(ctx, params)
		local ground, random = ctx.state.groundTop, ctx.random
		local part = Board.maker(ctx, "RedLight")
		Board.fence(part, 64, 24, 8, ground)
		local spots = {}
		local slot = 0
		for x = -44, 40, 7 do -- caisses : elles obligent à zigzaguer, jamais sur une ligne de reprise
			slot += 1
			if math.abs(x - LINES[1]) > 5 and math.abs(x - LINES[2]) > 5 and slot % 4 ~= 0 then
				for _, side in ipairs({ -1, 1 }) do
					local size = random:NextInteger(5, 8)
					local z = side * random:NextInteger(4, 17)
					part(
						"Crate_" .. slot,
						Vector3.new(3, 7, size),
						Vector3.new(x, ground + 3.5, z),
						Color3.fromRGB(150, 110, 70),
						"Cover"
					)
				end
			else
				table.insert(spots, Vector3.new(x, ground + 2.5, slot % 2 == 0 and 9 or -9))
			end
		end
		for order, x in ipairs(LINES) do
			local line = part(
				"Line_" .. order,
				Vector3.new(3, 0.2, 46),
				Vector3.new(x, ground + 0.1, 0),
				Color3.fromRGB(70, 160, 255),
				nil,
				Constants.Tags.Checkpoint
			)
			line.CanCollide = false
			line.Material = Enum.Material.Neon
			line:SetAttribute("AIC_Order", order)
		end
		-- la poupée : robe, tête, cheveux derrière ; le serveur tourne la tête, le voyant change de couleur
		local base = Vector3.new(60, ground, 0)
		part("DollDress", Vector3.new(6, 9, 6), base + Vector3.new(0, 4.5, 0), Color3.fromRGB(255, 150, 60))
		local head = part("DollHead", Vector3.new(5, 5, 5), base + Vector3.new(0, 12, 0), Color3.fromRGB(255, 215, 180))
		head.Shape = Enum.PartType.Ball
		local face =
			part("DollFace", Vector3.new(0.6, 1.4, 3), base + Vector3.new(-2.4, 12.3, 0), Color3.fromRGB(30, 25, 30))
		Board.ghost(face, Enum.Material.Neon)
		local signal =
			part("DollSignal", Vector3.new(3, 3, 24), base + Vector3.new(0, 19, 0), Color3.fromRGB(70, 220, 110))
		Board.ghost(signal, Enum.Material.Neon)

		Util.moveSpawn(ctx, Vector3.new(-57, 1, 0), Vector3.new(0, 1, 0))
		ctx.state.endPosition = Vector3.new(50, 1, 0)
		Board.claim(ctx, spots)
		ctx.container:SetAttribute("AIC_RedLight", params.pace)
		return true
	end,
}

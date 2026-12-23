--!nonstrict
--[[
	Builder GlassBridge — deux files de vitres au-dessus du vide. Laquelle casse n'est PAS dans le
	jeu construit : le serveur la tire au sort au démarrage (Runtime/Modes), rien à lire côté client.
]]

local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local PANE, PITCH, TOP, SIDE = 5, 9, 16, 4.5

return {
	phase = 2,
	Build = function(ctx, params)
		local part = Board.maker(ctx, "GlassBridge")
		local rows = params.rows
		local first = -(rows - 1) * PITCH / 2
		local reach = -first + PITCH + PANE / 2 -- bord des plateformes de départ et d'arrivée
		local spots = {}
		for row = 1, rows do
			for side = 1, 2 do
				local at = Vector3.new(first + (row - 1) * PITCH, TOP - 0.25, side == 1 and -SIDE or SIDE)
				local pane = part(
					"Pane_" .. (row - 1) * 2 + side,
					Vector3.new(PANE, 0.5, PANE),
					at,
					Color3.fromRGB(150, 225, 255)
				)
				pane.Material = Enum.Material.Neon -- le verre mat se perdait dans le vide sombre
				pane.Transparency = 0.45
				pane:SetAttribute("AIC_Index", (row - 1) * 2 + side)
			end
		end
		local center = reach + 4
		for i, sign in ipairs({ -1, 1 }) do
			part("End_" .. i, Vector3.new(13, 1, 22), Vector3.new(sign * center, TOP - 0.5, 0), nil, "Platform")
			table.insert(spots, Vector3.new(sign * center, TOP + 2.5, 7))
			table.insert(spots, Vector3.new(sign * center, TOP + 2.5, -7))
			for _, z in ipairs({ -SIDE - 5, SIDE + 5 }) do -- câbles : la longueur du pont se lit d'un coup d'œil
				local post =
					part("Post_" .. i, Vector3.new(1, 12, 1), Vector3.new(sign * (reach - 2), TOP + 5, z), nil, "Wall")
				Board.ghost(post)
			end
		end
		for i, z in ipairs({ -SIDE - 5, SIDE + 5 }) do
			local cable = part(
				"Cable_" .. i,
				Vector3.new(2 * reach, 0.3, 0.3),
				Vector3.new(0, TOP + 10, z),
				Color3.fromRGB(255, 210, 90)
			)
			Board.ghost(cable, Enum.Material.Neon)
		end
		Util.moveSpawn(ctx, Vector3.new(-center - 1, TOP + 0.5, 0), Vector3.new(0, TOP, 0))
		ctx.state.endPosition = Vector3.new(center, TOP + 0.5, 0)
		Board.deadlyFloor(ctx, "GlassBridge")
		Board.claim(ctx, spots)
		ctx.container:SetAttribute("AIC_GlassRows", rows)
		return true
	end,
}

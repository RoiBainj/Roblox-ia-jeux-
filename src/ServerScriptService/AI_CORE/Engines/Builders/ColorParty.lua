--!nonstrict
-- Builder ColorParty — damier de couleurs au-dessus du vide, départ sur un balcon (règles : Runtime/Modes).

local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local N, TILE, TOP = 8, 7, 12

return {
	phase = 2,
	Build = function(ctx, params)
		local part = Board.maker(ctx, "ColorParty")
		local spots = {}
		for ix = 1, N do
			for iz = 1, N do
				local x, z = (ix - (N + 1) / 2) * TILE, (iz - (N + 1) / 2) * TILE
				local index = (ix - 1) * N + iz
				local tile = part(
					"Tile_" .. index,
					Vector3.new(TILE - 0.2, 1, TILE - 0.2),
					Vector3.new(x, TOP - 0.5, z),
					Color3.new(1, 1, 1)
				)
				tile:SetAttribute("AIC_Index", index)
				if (ix + iz) % 4 == 0 then
					table.insert(spots, Vector3.new(x, TOP + 2.5, z))
				end
			end
		end
		local edge = N * TILE / 2
		part("Balcony", Vector3.new(14, 1, 20), Vector3.new(-edge - 7.2, TOP - 0.5, 0), nil, "Platform")
		local sign = part("ColorSign", Vector3.new(2, 12, 34), Vector3.new(edge + 8, TOP + 12, 0), Color3.new(1, 1, 1))
		Board.ghost(sign, Enum.Material.Neon)
		Util.moveSpawn(ctx, Vector3.new(-edge - 8, TOP + 0.5, 0), Vector3.new(0, TOP, 0))
		Board.deadlyFloor(ctx, "ColorParty")
		Board.claim(ctx, spots)
		Board.objective(ctx)
		ctx.container:SetAttribute("AIC_ColorRounds", params.rounds)
		return true
	end,
}

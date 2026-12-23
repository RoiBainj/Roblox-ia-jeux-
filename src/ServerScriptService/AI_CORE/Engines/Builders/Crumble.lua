--!nonstrict
-- Builder Crumble — étages de dalles qui tombent une fois touchées (règles : Runtime/Modes).

local Board = require(script.Parent._Board)

local N, TILE, FIRST, STEP = 8, 6, 12, 14

return {
	phase = 2,
	Build = function(ctx, params)
		local part = Board.maker(ctx, "Crumble")
		local spots = {}
		local top = FIRST
		for layer = 1, params.layers do
			top = FIRST + (params.layers - layer) * STEP
			local color = Color3.fromHSV((0.55 + layer * 0.13) % 1, 0.55, 0.95)
			for ix = 1, N do
				for iz = 1, N do
					local x, z = (ix - (N + 1) / 2) * TILE, (iz - (N + 1) / 2) * TILE
					local index = (layer - 1) * N * N + (ix - 1) * N + iz
					local tile = part(
						"Tile_" .. index,
						Vector3.new(TILE - 0.2, 1, TILE - 0.2),
						Vector3.new(x, top - 0.5, z),
						color
					)
					tile:SetAttribute("AIC_Index", index)
					if layer == 1 and (ix + iz) % 4 == 0 then
						table.insert(spots, Vector3.new(x, top + 2.5, z))
					end
				end
			end
		end
		local y = FIRST + (params.layers - 1) * STEP + 0.5
		Board.hiddenSpawn(ctx, Vector3.new(0, y, 0), Vector3.new(10, y, 0))
		Board.deadlyFloor(ctx, "Crumble")
		Board.claim(ctx, spots)
		ctx.container:SetAttribute("AIC_CrumbleBack", params.back)
		return true
	end,
}

--!nonstrict
--[[
	Builder Disasters — arène avec des buttes (contre l'inondation) et des abris (contre ce qui tombe
	du ciel). Les catastrophes elles-mêmes : Runtime/Modes.
]]

local CollectionService = game:GetService("CollectionService")
local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

return {
	phase = 2,
	Build = function(ctx, params)
		local ground = ctx.state.groundTop
		local part = Board.maker(ctx, "Disasters")
		Board.fence(part, 50, 50, 10, ground)
		local spots = {}
		for i, c in ipairs({ { -28, -28 }, { 28, 28 }, { -28, 28 }, { 28, -28 } }) do
			for level = 1, 4 do
				part(
					("Butte_%d_%d"):format(i, level),
					Vector3.new(27 - level * 5, 3, 27 - level * 5),
					Vector3.new(c[1], ground + level * 3 - 1.5, c[2]),
					nil,
					"Hill"
				)
			end
			table.insert(spots, Vector3.new(c[1], ground + 14.5, c[2]))
		end
		for i, c in ipairs({ { 0, -30 }, { 30, 0 }, { 0, 30 }, { -30, 0 } }) do
			local at = Vector3.new(c[1], ground, c[2])
			local roof = part("Shelter_" .. i, Vector3.new(13, 1, 13), at + Vector3.new(0, 9.5, 0), nil, "Cover")
			roof:SetAttribute("AIC_Index", i)
			for _, sx in ipairs({ -5.5, 5.5 }) do
				for _, sz in ipairs({ -5.5, 5.5 }) do
					part("Pillar_" .. i, Vector3.new(1.2, 9, 1.2), at + Vector3.new(sx, 4.5, sz), nil, "Wall")
				end
			end
			table.insert(spots, at + Vector3.new(0, 2.5, 0))
		end
		local size = ctx.state.mapSize
		local water =
			part("Water", Vector3.new(size, 0.2, size), Vector3.new(0, ground, 0), Color3.fromRGB(50, 130, 220))
		Board.ghost(water, Enum.Material.SmoothPlastic).Transparency = 1
		CollectionService:AddTag(water, "AIC_Flood")
		Util.moveSpawn(ctx, Vector3.new(0, 1, 0), Vector3.new(1, 1, 0))
		Board.claim(ctx, spots)
		ctx.container:SetAttribute("AIC_Disasters", params.power)
		return true
	end,
}

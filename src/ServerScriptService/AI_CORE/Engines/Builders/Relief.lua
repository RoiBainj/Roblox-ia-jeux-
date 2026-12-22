--!nonstrict
--[[
	Builder Relief — collines en gradins (3 studs par marche : un saut suffit). Les meilleurs
	emplacements d'objets sont aux sommets. Écrit dans ctx.state : hills, itemSpots.
]]

local Util = require(script.Parent._Util)

local STEP = 3
local GRASS = Color3.fromRGB(96, 150, 84)

return {
	phase = 2,
	Build = function(ctx, params)
		local state, random = ctx.state, ctx.random
		if not state.startX then
			return false, "Exploration doit être construite avant Relief"
		end
		local reach = state.mapSize / 2 - 14
		local start = state.spawnPosition
		local hills = {}
		local function clear(position, distance)
			local function near(other, d)
				return Vector2.new(position.X - other.X, position.Z - other.Z).Magnitude < d
			end
			if near(start, 20) or near(state.endPosition, 18) then
				return false
			end
			-- couloir libre au milieu : un parcours de plateformes peut s'y ajouter
			if math.abs(position.Z) < 14 then
				return false
			end
			for _, hill in ipairs(hills) do
				if near(hill, distance) then
					return false
				end
			end
			return true
		end
		local tops = {}
		for _ = 1, params.count do
			for _ = 1, 30 do
				local position = Vector3.new(random:NextNumber(-reach, reach), 0, random:NextNumber(-reach, reach))
				if clear(position, 21) then
					table.insert(hills, position)
					local levels = random:NextInteger(2, 4)
					for level = 1, levels do
						local size = 6 + (levels - level) * 5
						local p = Util.part(
							ctx,
							"Relief",
							("Hill_%d_%d"):format(#hills, level),
							Vector3.new(size, STEP, size),
							position + Vector3.new(0, state.groundTop + (level - 0.5) * STEP, 0),
							GRASS
						)
						Util.role(p, "Hill")
					end
					table.insert(tops, position + Vector3.new(0, state.groundTop + levels * STEP + 2.5, 0))
					break
				end
			end
		end
		state.hills = hills
		-- puis des cachettes au sol, entre les collines
		local ground = {}
		for _ = 1, 60 do
			local position = Vector3.new(random:NextNumber(-reach, reach), 0, random:NextNumber(-reach, reach))
			if #ground < 30 and clear(position, 15) then
				table.insert(ground, position + Vector3.new(0, state.groundTop + 2.5, 0))
			end
		end
		table.move(ground, 1, #ground, #tops + 1, tops)
		state.itemSpots = #tops > 0 and tops or nil
		return true
	end,
}

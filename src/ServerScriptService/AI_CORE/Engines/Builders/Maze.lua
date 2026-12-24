--!nonstrict
--[[
	Builder Maze — labyrinthe tiré au hasard (parcours en profondeur) : chaque case est reliée à
	toutes les autres, donc la sortie est toujours atteignable. Quelques murs en moins créent des
	boucles pour semer les fantômes. Les murs alignés sont fusionnés (peu de pièces).

	Écrit dans ctx.state : itemSpots (culs-de-sac d'abord), enemySpots (loin de l'entrée),
	endPosition (case la plus éloignée), maze (pour le contrôle qualité).
]]

local Util = require(script.Parent._Util)

local WALL_HEIGHT = 12
local THICK = 1.5
local SIDES = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

return {
	phase = 2,
	Build = function(ctx, params)
		local state, random = ctx.state, ctx.random
		if not state.startX then
			return false, "Exploration doit être construite avant Maze"
		end
		local n = params.size
		local left = state.startX + 8
		local width = state.mapSize / 2 - 5 - left
		local cell = width / n
		local bottom = -width / 2

		-- open[key] : passage entre deux cases voisines
		local function id(c, r)
			return (r - 1) * n + c
		end
		local open = {}
		local function key(a, b)
			return math.min(a, b) * 1000 + math.max(a, b)
		end
		local function inside(c, r)
			return c >= 1 and c <= n and r >= 1 and r <= n
		end
		local startRow = math.ceil(n / 2)
		local visited = { [id(1, startRow)] = true }
		local stack = { { 1, startRow } }
		while #stack > 0 do
			local at = stack[#stack]
			local options = {}
			for _, side in ipairs(SIDES) do
				local c, r = at[1] + side[1], at[2] + side[2]
				if inside(c, r) and not visited[id(c, r)] then
					table.insert(options, { c, r })
				end
			end
			if #options == 0 then
				table.remove(stack)
			else
				local pick = options[random:NextInteger(1, #options)]
				open[key(id(at[1], at[2]), id(pick[1], pick[2]))] = true
				visited[id(pick[1], pick[2])] = true
				table.insert(stack, pick)
			end
		end
		for _ = 1, n do -- boucles
			local c, r = random:NextInteger(1, n - 1), random:NextInteger(1, n)
			open[key(id(c, r), id(c + 1, r))] = true
		end

		local function center(c, r)
			return Vector3.new(left + (c - 0.5) * cell, state.groundTop, bottom + (r - 0.5) * cell)
		end

		-- distances depuis l'entrée
		local distance = { [id(1, startRow)] = 0 }
		local queue, head = { { 1, startRow } }, 1
		while queue[head] do
			local at = queue[head]
			head += 1
			for _, side in ipairs(SIDES) do
				local c, r = at[1] + side[1], at[2] + side[2]
				if inside(c, r) and open[key(id(at[1], at[2]), id(c, r))] and not distance[id(c, r)] then
					distance[id(c, r)] = distance[id(at[1], at[2])] + 1
					table.insert(queue, { c, r })
				end
			end
		end
		local exit = queue[#queue]

		-- murs : segments alignés fusionnés
		local walls = 0
		local function wall(from, to, fixed, vertical)
			walls += 1
			local length = (to - from) * cell + THICK
			local mid = (from + to) / 2 * cell
			local position = vertical and Vector3.new(left + fixed * cell, 0, bottom + mid)
				or Vector3.new(left + mid, 0, bottom + fixed * cell)
			local size = vertical and Vector3.new(THICK, WALL_HEIGHT, length) or Vector3.new(length, WALL_HEIGHT, THICK)
			local p = Util.part(
				ctx,
				"Maze",
				"Wall_" .. walls,
				size,
				position + Vector3.new(0, state.groundTop + WALL_HEIGHT / 2, 0),
				Color3.fromRGB(95, 100, 115)
			)
			Util.role(p, "Wall")
		end
		for line = 0, n do
			for _, vertical in ipairs({ true, false }) do
				local from = nil
				for k = 1, n + 1 do
					local solid = false
					if k <= n then
						local c1, r1 = line, k
						local c2, r2 = line + 1, k
						if not vertical then
							c1, r1, c2, r2 = k, line, k, line + 1
						end
						if inside(c1, r1) and inside(c2, r2) then
							solid = not open[key(id(c1, r1), id(c2, r2))]
						else
							solid = not (vertical and line == 0 and k == startRow) -- entrée
						end
					end
					if solid and not from then
						from = k - 1
					elseif not solid and from then
						wall(from, k - 1, line, vertical)
						from = nil
					end
				end
			end
		end

		-- objets : culs-de-sac d'abord ; ennemis : dans la moitié la plus lointaine
		local deadEnds, others, far = {}, {}, {}
		for _, at in ipairs(queue) do
			local c, r = at[1], at[2]
			local exits = 0
			for _, side in ipairs(SIDES) do
				local c2, r2 = c + side[1], r + side[2]
				if inside(c2, r2) and open[key(id(c, r), id(c2, r2))] then
					exits += 1
				end
			end
			local spot = center(c, r) + Vector3.new(0, 2.5, 0)
			if at ~= exit and distance[id(c, r)] > 1 then
				table.insert(exits == 1 and deadEnds or others, spot)
				if distance[id(c, r)] > distance[id(exit[1], exit[2])] / 3 then
					table.insert(far, center(c, r))
				end
			end
		end
		Util.shuffle(deadEnds, random)
		Util.shuffle(others, random)
		table.move(others, 1, #others, #deadEnds + 1, deadEnds)
		state.itemSpots = deadEnds
		state.enemySpots = Util.shuffle(far, random)
		state.endPosition = center(exit[1], exit[2]) + Vector3.new(0, 0.5, 0)
		state.maze = { cell = cell, start = center(1, startRow), size = n }
		return true
	end,
}

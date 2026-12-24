--!nonstrict
--[[
	Landscape — terrain autour et entre les bâtiments : plage, lagon, pelouses vallonnées.

	Le relief se déduit de la ville déjà construite : chaque pièce posée au sol réserve sa surface
	(« dur »), et l'herbe monte doucement à mesure qu'on s'en éloigne. Déplacer un bâtiment suffit
	donc à déplacer la pelouse. Sous l'esplanade il n'y a rien : les reflets y sont affichés.

	Landscape.apply(folder)   appelé par HubManager:Start (jamais par Build : les tests construisent
	                          des villes jetables et ne doivent pas toucher au terrain partagé)
	Landscape.clear()
	Landscape.heights(folder) -> grille de hauteurs (testable sans écrire le terrain)
]]

local Layout = require(script.Parent.CityLayout)

local Landscape = {}

local CELL = 4
local HALF = 704 -- demi-côté de la zone écrite, en studs
local N = HALF * 2 / CELL
local ROWS, BOTTOM = 8, -20 -- de y = -20 à y = 12
local WATER_Y = -3.2
local SKIN = CELL / 2 -- la surface affichée passe une demi-cellule au-dessus de l'occupation écrite (mesuré)
local CHUNK = 88

local ISLAND = Layout.ISLAND_RADIUS
local GROUND = { Island = true, IslandLawn = true, Lawn = true, Sea = true, Rim = true, Cliff = true }
-- Modèles posés dans l'herbe : ils ne la repoussent pas.
local SOFT = { Tree = true, TreePalm = true, Flowers = true }

local function idx(ix, iz)
	return ix * N + iz + 1
end

local function reserve(mask, part)
	local cf, half = part.CFrame, part.Size / 2
	local right, up, look = cf.RightVector, cf.UpVector, cf.LookVector
	local ex = math.abs(right.X) * half.X + math.abs(up.X) * half.Y + math.abs(look.X) * half.Z
	local ey = math.abs(right.Y) * half.X + math.abs(up.Y) * half.Y + math.abs(look.Y) * half.Z
	local ez = math.abs(right.Z) * half.X + math.abs(up.Z) * half.Y + math.abs(look.Z) * half.Z
	local p = cf.Position
	if p.Y - ey > 2.6 or p.Y + ey < -0.6 then
		return
	end
	local round = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder
	local margin = 1.5
	local x0 = math.max(0, math.floor((p.X - ex - margin + HALF) / CELL))
	local x1 = math.min(N - 1, math.floor((p.X + ex + margin + HALF) / CELL))
	local z0 = math.max(0, math.floor((p.Z - ez - margin + HALF) / CELL))
	local z1 = math.min(N - 1, math.floor((p.Z + ez + margin + HALF) / CELL))
	for ix = x0, x1 do
		for iz = z0, z1 do
			local at = Vector3.new((ix + 0.5) * CELL - HALF, p.Y, (iz + 0.5) * CELL - HALF)
			local l = cf:PointToObjectSpace(at)
			local inside
			if round then
				inside = math.abs(l.X) <= half.X + margin and l.Y * l.Y + l.Z * l.Z <= (half.Y + margin) ^ 2
			else
				inside = math.abs(l.X) <= half.X + margin
					and math.abs(l.Y) <= half.Y + margin
					and math.abs(l.Z) <= half.Z + margin
			end
			if inside then
				mask[idx(ix, iz)] = 0
			end
		end
	end
end

-- Distance (en studs) à la surface dure la plus proche : deux passes de chanfrein.
local function distances(mask)
	local D = CELL * 1.414
	for ix = 0, N - 1 do
		for iz = 0, N - 1 do
			local i = idx(ix, iz)
			local d = mask[i]
			if d > 0 then
				if ix > 0 then
					d = math.min(d, mask[i - N] + CELL)
					if iz > 0 then
						d = math.min(d, mask[i - N - 1] + D)
					end
					if iz < N - 1 then
						d = math.min(d, mask[i - N + 1] + D)
					end
				end
				if iz > 0 then
					d = math.min(d, mask[i - 1] + CELL)
				end
				mask[i] = d
			end
		end
	end
	for ix = N - 1, 0, -1 do
		for iz = N - 1, 0, -1 do
			local i = idx(ix, iz)
			local d = mask[i]
			if d > 0 then
				if ix < N - 1 then
					d = math.min(d, mask[i + N] + CELL)
					if iz > 0 then
						d = math.min(d, mask[i + N - 1] + D)
					end
					if iz < N - 1 then
						d = math.min(d, mask[i + N + 1] + D)
					end
				end
				if iz < N - 1 then
					d = math.min(d, mask[i + 1] + CELL)
				end
				mask[i] = d
			end
		end
	end
	return mask
end

local function smooth(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Hauteur du sol et matière en un point ; nil = pas de terrain (sol construit).
local function ground(x, z, dist)
	local r = math.sqrt(x * x + z * z)
	if r > ISLAND - 14 then
		local shore = ISLAND + 26 + 9 * math.noise(x * 0.011, z * 0.011, 3.7) -- ligne d'eau irrégulière
		local h = r < shore and 1.1 - 4.3 * smooth((r - ISLAND + 6) / (shore - ISLAND + 6))
			or WATER_Y - 13 * smooth((r - shore) / 42)
		if r < ISLAND + 2 and dist < 6 then
			h = math.min(h, 0.9)
		end
		return h, r < ISLAND - 8 and dist > 8 and Enum.Material.Grass or Enum.Material.Sand
	end
	if r < Layout.PLAZA_RADIUS + 8 then
		return nil
	end
	-- sous les sols construits le terrain continue, enterré : pas de falaise au bord des allées
	local mound = 0.5 + 0.5 * math.noise(x * 0.021, z * 0.021, 9.1)
	local top = (r < 250 and 1.5 or 3.6) * (0.35 + 0.65 * mound)
	local h = -2.6 + 2.75 * smooth(dist / 9) + top * smooth((dist - 7) / 30)
	return h, dist > 5 and Enum.Material.Grass or Enum.Material.Ground
end

function Landscape.heights(folder)
	local mask = table.create(N * N, 1e4)
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") and not GROUND[d.Name] then
			local owner = d.Parent
			if not (GROUND[owner.Name] or SOFT[owner.Name]) then
				reserve(mask, d)
			end
		end
	end
	return distances(mask)
end

function Landscape.at(dist, x, z)
	local ix = math.clamp(math.floor((x + HALF) / CELL), 0, N - 1)
	local iz = math.clamp(math.floor((z + HALF) / CELL), 0, N - 1)
	return ground(x, z, dist[idx(ix, iz)])
end

local function writeChunk(terrain, dist, cx, cz)
	local A = Enum.Material.Air
	local mat, occ, liquid = table.create(CHUNK), table.create(CHUNK), table.create(CHUNK)
	for i = 1, CHUNK do
		mat[i], occ[i], liquid[i] = table.create(ROWS), table.create(ROWS), table.create(ROWS)
		for y = 1, ROWS do
			mat[i][y] = table.create(CHUNK, A)
			occ[i][y] = table.create(CHUNK, 0)
			liquid[i][y] = table.create(CHUNK, 0)
		end
		for k = 1, CHUNK do
			local ix, iz = cx + i - 1, cz + k - 1
			local x, z = (ix + 0.5) * CELL - HALF, (iz + 0.5) * CELL - HALF
			local h, m = ground(x, z, dist[idx(ix, iz)])
			local sea = x * x + z * z > (ISLAND - 2) ^ 2
			local floorY = sea and BOTTOM or -2 * CELL -- couche mince : les reflets de l'esplanade voient dessous
			for y = 1, ROWS do
				local y0 = BOTTOM + (y - 1) * CELL
				local solid = 0
				if h and y0 >= floorY then
					solid = math.clamp((h - SKIN - y0) / CELL, 0, 1)
				end
				if solid > 0.004 then
					mat[i][y][k], occ[i][y][k] = m, solid
				end
				if sea and solid < 1 then
					liquid[i][y][k] = math.clamp((WATER_Y - y0) / CELL, 0, 1)
				end
			end
		end
	end
	local corner = Vector3.new(cx * CELL - HALF, BOTTOM, cz * CELL - HALF)
	terrain:WriteVoxelChannels(
		Region3.new(corner, corner + Vector3.new(CHUNK * CELL, ROWS * CELL, CHUNK * CELL)),
		CELL,
		{ SolidMaterial = mat, SolidOccupancy = occ, LiquidOccupancy = liquid }
	)
end

local function dressTerrain(terrain)
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(116, 164, 76))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(104, 146, 70))
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(236, 218, 184))
	terrain.WaterColor = Color3.fromRGB(28, 156, 172)
	terrain.WaterTransparency = 0.72
	terrain.WaterReflectance = 1
	terrain.WaterWaveSize = 0.12
	terrain.WaterWaveSpeed = 9
end

function Landscape.apply(folder)
	local terrain = workspace.Terrain
	dressTerrain(terrain)
	local dist = Landscape.heights(folder)
	local platform = folder:FindFirstChild("Platform")
	for _, d in ipairs(platform and platform:GetChildren() or {}) do
		if d.Name == "Sea" or d.Name == "Cliff" or d.Name == "Rim" then
			d:Destroy()
		end
	end
	-- arbres et palmiers montent avec le sol
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("Model") and SOFT[d.Name] and d.Name ~= "Flowers" then
			local p = d:GetPivot().Position
			local h = math.abs(p.Y) < 1 and Landscape.at(dist, p.X, p.Z)
			if h then
				d:PivotTo(d:GetPivot() + Vector3.new(0, h - p.Y - 0.2, 0))
			end
		end
	end
	for cx = 0, N - 1, CHUNK do
		for cz = 0, N - 1, CHUNK do
			writeChunk(terrain, dist, cx, cz)
			task.wait()
		end
	end
	-- eau du large, par grandes plaques
	local R = 1600
	for _, slab in ipairs({
		{ 0, -(HALF + R) / 2, R * 2, R - HALF },
		{ 0, (HALF + R) / 2, R * 2, R - HALF },
		{ -(HALF + R) / 2, 0, R - HALF, HALF * 2 },
		{ (HALF + R) / 2, 0, R - HALF, HALF * 2 },
	}) do
		terrain:FillBlock(
			CFrame.new(slab[1], (WATER_Y - 16) / 2, slab[2]),
			Vector3.new(slab[3], 16 + WATER_Y, slab[4]),
			Enum.Material.Water
		)
		task.wait()
	end
end

function Landscape.clear()
	workspace.Terrain:Clear()
end

Landscape.WATER_Y = WATER_Y
return Landscape

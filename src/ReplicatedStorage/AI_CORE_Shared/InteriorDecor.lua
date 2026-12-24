--!nonstrict
--[[
	InteriorDecor — dessins des 12 thèmes : sols, murs et plafonds (InteriorThemes donne le nom du
	dessin et les couleurs). Chaque fonction pose des pièces fines dans le repère local du studio ;
	le tirage est fixe, donc tous les joueurs voient le même studio.

		InteriorDecor.floor / wall / ceiling (draw, theme, accent, light)
			draw(taille, cf local, couleur, matière, props?) -> Part ; light : moins de pièces (tactile)
]]

local Shared = script.Parent
local L = require(Shared:WaitForChild("InteriorLayout"))

local M = Enum.Material
local V, CF = Vector3.new, CFrame.new
local rgb = Color3.fromRGB
local rad = math.rad

local X, Z0, Z1 = L.HALF_WIDTH - 0.3, L.FRONT + 0.6, L.BACK - 0.1
local TOP = 27.8
local HEART = V(L.HEART.X, 0, L.HEART.Z)
local DISC = { Shape = Enum.PartType.Cylinder }

local InteriorDecor = {}

-- Segment [a, b] (x, z) coupé au rectangle de la salle ; nil s'il est dehors.
local function clip(ax, az, bx, bz)
	local t0, t1 = 0, 1
	local dx, dz = bx - ax, bz - az
	for _, e in ipairs({ { -dx, ax + X }, { dx, X - ax }, { -dz, az - Z0 }, { dz, Z1 - az } }) do
		local p, q = e[1], e[2]
		if p == 0 then
			if q < 0 then
				return nil
			end
		elseif p < 0 then
			t0 = math.max(t0, q / p)
		else
			t1 = math.min(t1, q / p)
		end
	end
	if t0 >= t1 then
		return nil
	end
	return ax + t0 * dx, az + t0 * dz, ax + t1 * dx, az + t1 * dz
end

local function kit(draw, light)
	local layer = 0
	local k = {}
	-- chaque pièce de sol un cheveu plus haut que la précédente : pas de scintillement
	local function y()
		layer = (layer + 1) % 24
		return L.FLOOR + 0.05 + layer * 0.002
	end
	function k.line(ax, az, bx, bz, w, color, material)
		local x0, z0, x1, z1 = clip(ax, az, bx, bz)
		if not x0 then
			return
		end
		local a, b = V(x0, y(), z0), V(x1, 0, z1)
		b = V(b.X, a.Y, b.Z)
		if (b - a).Magnitude > 0.05 then
			draw(V(w, 0.03, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b), color, material)
		end
	end
	function k.tile(x, z, sx, sz, color, material, turn)
		draw(V(sx, 0.03, sz), CF(x, y(), z) * CFrame.Angles(0, turn or 0, 0), color, material)
	end
	function k.disc(x, z, d, color, material)
		draw(V(0.03, d, d), CF(x, y(), z) * CFrame.Angles(0, 0, rad(90)), color, material, DISC)
	end
	k.count = function(n)
		return light and math.ceil(n * 0.55) or n
	end
	return k
end

-- ------------------------------------------------------------------ sols

local floors = {}

function floors.veins(k, _, t, rng)
	for i = 1, 9 do -- veines de lave qui partent du creuset
		local a = i * math.pi * 2 / 9 + 0.2
		local p = HEART + V(math.cos(a), 0, math.sin(a)) * 4.6
		for _ = 1, 6 do
			a += rng:NextNumber(-0.6, 0.6)
			local q = p + V(math.cos(a), 0, math.sin(a)) * rng:NextNumber(4, 7)
			k.line(p.X, p.Z, q.X, q.Z, rng:NextNumber(0.12, 0.34), t.floor.second, M.Neon)
			p = q
		end
	end
end

function floors.pixels(k, _, t, rng)
	local s = 4.3
	for ix = -7, 6 do
		for iz = -2, 7 do
			local x, z = (ix + 0.5) * s, 0.6 + iz * s
			if (ix + iz) % 2 == 0 and z > Z0 + 2 and z < Z1 - 2 then
				local c = t.floor.color:Lerp(t.floor.second, rng:NextNumber(0.1, 0.6))
				k.tile(x, z, s - 0.1, s - 0.1, c, M.SmoothPlastic)
			end
		end
	end
end

function floors.bricks(k, _, t, rng)
	for row = 0, 9 do
		for col = -4, 3 do
			local x, z = col * 7.6 + (row % 2) * 3.8 + 2, Z0 + 2.2 + row * 4.25
			if math.abs(x) < X - 3.8 and rng:NextNumber() < 0.8 then
				k.tile(x, z, 7.3, 3.95, t.floor.color:Lerp(t.floor.second, rng:NextNumber(0, 0.22)), M.Brick)
			end
		end
	end
	for _, x in ipairs({ -X + 0.4, X - 0.4 }) do
		k.line(x, Z0, x, Z1, 0.3, t.floor.second, M.Neon)
	end
end

function floors.carpet(k, _, t, rng)
	local colors = { t.floor.second, rgb(90, 220, 255), rgb(255, 90, 180), rgb(150, 110, 255) }
	for i = 1, k.count(70) do -- moquette de salle d'arcade
		local x, z = rng:NextNumber(-X + 2, X - 2), rng:NextNumber(Z0 + 2, Z1 - 2)
		local c = colors[i % #colors + 1]
		if i % 3 == 0 then
			k.disc(x, z, rng:NextNumber(0.8, 2), c, M.Carpet)
		else
			local a = rng:NextNumber(0, math.pi * 2)
			local d = V(math.cos(a), 0, math.sin(a)) * 1.6
			local e = V(math.cos(a + 2), 0, math.sin(a + 2)) * 1.6
			k.line(x, z, x + d.X, z + d.Z, 0.35, c, M.Carpet)
			k.line(x, z, x + e.X, z + e.Z, 0.35, c, M.Carpet)
		end
	end
end

function floors.city(k, _, t, rng)
	for x = -26, 26, 10.4 do -- avenues allumées
		k.line(x, Z0, x, Z1, 0.18, t.floor.second, M.Neon)
	end
	for z = -5, 30, 8.6 do
		k.line(-X, z, X, z, 0.18, t.floor.second, M.Neon)
	end
	for _ = 1, k.count(56) do -- toits vus d'avion
		local x = -26 + 10.4 * rng:NextInteger(-1, 5) + rng:NextNumber(2.2, 8.2)
		local z = -5 + 8.6 * rng:NextInteger(-1, 4) + rng:NextNumber(2, 6.6)
		if math.abs(x) < X - 2 and z > Z0 + 2 and z < Z1 - 2 then
			k.tile(
				x,
				z,
				rng:NextNumber(1.2, 3),
				rng:NextNumber(1.2, 3),
				t.floor.color:Lerp(rgb(120, 140, 200), rng:NextNumber(0.15, 0.7)),
				M.SmoothPlastic
			)
		end
	end
end

function floors.plates(k, _, t)
	for ix = -3, 3 do
		for iz = 0, 4 do
			local x, z = ix * 8.7, Z0 + 4.3 + iz * 8.5
			k.tile(x, z, 8.2, 8, t.floor.color:Lerp(rgb(130, 132, 142), (ix + iz) % 2 * 0.35), M.DiamondPlate)
		end
	end
	for _, s in ipairs({ -1, 1 }) do -- bandes d'atelier
		for i = 0, 9 do
			k.tile(s * 5.6, Z0 + 1 + i * 1.6, 0.5, 0.9, t.floor.second, M.SmoothPlastic, rad(35))
		end
	end
end

function floors.rings(k, _, t)
	for i, r in ipairs({ 7, 11.5, 17, 23.5, 31 }) do
		local n = 18 + i * 3
		for j = 0, n - 1 do
			local a, b = j * math.pi * 2 / n, (j + 1) * math.pi * 2 / n
			k.line(
				HEART.X + r * math.cos(a),
				HEART.Z + r * math.sin(a),
				HEART.X + r * math.cos(b),
				HEART.Z + r * math.sin(b),
				0.5 - i * 0.07,
				t.floor.second,
				M.Neon
			)
		end
	end
end

function floors.rays(k, _, t)
	for i = 0, 23 do
		local a = i * math.pi / 12 + 0.06
		local c, s = math.cos(a), math.sin(a)
		k.line(
			HEART.X + 5 * c,
			HEART.Z + 5 * s,
			HEART.X + 60 * c,
			HEART.Z + 60 * s,
			i % 2 == 0 and 0.5 or 0.14,
			t.floor.second,
			i % 2 == 0 and M.Marble or M.Neon
		)
	end
end

function floors.stars(k, _, t, rng)
	for _ = 1, k.count(80) do
		k.disc(
			rng:NextNumber(-X + 1, X - 1),
			rng:NextNumber(Z0 + 1, Z1 - 1),
			rng:NextNumber(0.08, 0.4),
			t.floor.second,
			M.Neon
		)
	end
	for _ = 1, 5 do -- constellations
		local p = V(rng:NextNumber(-22, 22), 0, rng:NextNumber(-5, 28))
		for _ = 1, 4 do
			local q = p + V(rng:NextNumber(-6, 6), 0, rng:NextNumber(-5, 5))
			k.line(p.X, p.Z, q.X, q.Z, 0.06, rgb(120, 150, 255), M.Neon)
			k.disc(math.clamp(q.X, -X + 1, X - 1), math.clamp(q.Z, Z0 + 1, Z1 - 1), 0.5, t.floor.second, M.Neon)
			p = q
		end
	end
end

function floors.triangles(k, _, t)
	local step = 8
	for i = -8, 8 do
		for _, a in ipairs({ 0, 60, 120 }) do
			local d = V(math.cos(rad(a)), 0, math.sin(rad(a)))
			local n = V(-d.Z, 0, d.X) * (i * step * 0.866)
			local o = HEART + n
			k.line(
				o.X - d.X * 80,
				o.Z - d.Z * 80,
				o.X + d.X * 80,
				o.Z + d.Z * 80,
				0.16,
				t.floor.second,
				i % 2 == 0 and M.Neon or M.Metal
			)
		end
	end
end

function floors.moss(k, _, t, rng)
	for x = -27, 27, 4.5 do -- lames de plancher
		k.line(x, Z0, x, Z1, 0.08, t.floor.color:Lerp(Color3.new(), 0.35), M.Wood)
	end
	for i = 1, k.count(46) do -- mousse le long des murs et autour du nid
		local x, z
		if i % 3 == 0 then
			local a = rng:NextNumber(0, math.pi * 2)
			x, z = HEART.X + 5.6 * math.cos(a), HEART.Z + 5.6 * math.sin(a)
		else
			x = (i % 2 == 0 and 1 or -1) * (X - rng:NextNumber(1.5, 3.5))
			z = rng:NextNumber(Z0 + 3, Z1 - 3)
		end
		k.disc(x, z, rng:NextNumber(1.4, 3), t.floor.second:Lerp(rgb(150, 190, 90), rng:NextNumber(0, 0.6)), M.Grass)
	end
end

function floors.terrazzo(k, _, _, rng)
	local colors =
		{ rgb(255, 130, 140), rgb(255, 205, 110), rgb(110, 240, 180), rgb(110, 190, 255), rgb(180, 140, 255) }
	for i = 1, k.count(120) do
		k.tile(
			rng:NextNumber(-X + 1, X - 1),
			rng:NextNumber(Z0 + 1, Z1 - 1),
			rng:NextNumber(0.5, 1.5),
			rng:NextNumber(0.3, 0.9),
			colors[i % 5 + 1],
			M.SmoothPlastic,
			rng:NextNumber(0, 3)
		)
	end
end

function InteriorDecor.floor(draw, theme, accent, light)
	local depth = Z1 - Z0
	draw(V(X * 2, 0.06, depth), CF(0, L.FLOOR + 0.02, (Z0 + Z1) / 2), theme.floor.color, theme.floor.material, {
		Reflectance = theme.floor.material == M.Glass and 0.05 or 0.02,
	})
	floors[theme.floor.pattern](kit(draw, light), accent, theme, Random.new(#theme.name * 7 + 3))
end

-- ------------------------------------------------------------------ murs
-- f(x, y, profondeur) -> repère sur le mur : x le long du mur, avant (-Z) vers la salle

local walls = {}

function walls.ribs(w, t)
	for x = -w.width / 2 + 2.5, w.width / 2 - 2, 5 do
		w.box(x, 13.9, 0.55, 27, 0.4, t.wall.trim, M.Metal)
		w.box(x, 13.9, 0.1, 27, 0.46, t.floor.second, M.Neon)
	end
end

function walls.sunset(w, t, rng)
	local rows = 9
	for r = 1, rows do
		local c = t.wall.trim:Lerp(rgb(255, 214, 120), (r - 1) / (rows - 1))
		w.box(0, 0.6 + (r - 0.5) * 3.02, w.width, 3.02, 0.1, c, M.SmoothPlastic)
		for _ = 1, w.count(3) do -- pixels qui débordent d'une bande sur l'autre
			w.box(
				math.round(rng:NextNumber(-w.width / 2 + 2, w.width / 2 - 2) / 1.5) * 1.5,
				0.6 + r * 3.02,
				1.5,
				1.5,
				0.14,
				c,
				M.SmoothPlastic
			)
		end
	end
end

function walls.blocks(w, t, rng)
	for x = -w.width / 2 + 2.6, w.width / 2 - 2.6, 5.2 do
		for r = 0, 5 do
			if rng:NextNumber() < 0.62 then
				local c = t.wall.color:Lerp(t.wall.trim, rng:NextNumber() < 0.2 and 0.8 or rng:NextNumber(0, 0.2))
				w.box(x + (r % 2) * 1.2 - 0.6, 2.9 + r * 4.6, 4.9, 4.3, rng:NextNumber(0.12, 0.55), c, M.Concrete)
			end
		end
	end
end

function walls.tubes(w, t)
	for i, c in ipairs({ t.wall.trim, rgb(90, 220, 255), t.floor.second }) do
		local y, x, up = 17 + i * 1.4, -w.width / 2 + 1, true
		while x < w.width / 2 - 5 do -- éclair continu
			local y2 = up and y + 3 or y
			local y1 = up and y or y + 3
			local dx = 4
			w.bar(x, y1, x + dx, y2, 0.2, c, M.Neon)
			x += dx
			up = not up
		end
	end
	for x = -w.width / 2 + 3, w.width / 2 - 3, 6 do
		w.box(x, 7, 0.16, 11.5, 0.2, (x // 6) % 2 == 0 and t.wall.trim or rgb(90, 220, 255), M.Neon)
	end
end

function walls.blades(w, t, rng)
	for x = -w.width / 2 + 1.4, w.width / 2 - 1.4, 2.3 do -- lames découpées comme des tours
		local h = 9 + 13 * math.abs(math.sin(x * 0.21)) + rng:NextNumber(0, 4)
		w.box(x, 0.6 + h / 2, 1.5, h, 0.4, t.wall.color:Lerp(t.wall.trim, rng:NextNumber(0, 0.45)), M.Metal)
		if rng:NextNumber() < 0.45 then
			w.box(x, h - 0.4, 1.1, 0.3, 0.46, t.floor.second, M.Neon)
		end
	end
end

function walls.arches(w, t)
	local step = w.width / math.round(w.width / 8.6)
	for x = -w.width / 2, w.width / 2 + 0.1, step do
		w.box(
			math.clamp(x, -w.width / 2 + 0.7, w.width / 2 - 0.7),
			14,
			1.4,
			26.8,
			0.6,
			t.wall.color:Lerp(Color3.new(), 0.35),
			M.DiamondPlate
		)
	end
	for x = -w.width / 2 + step / 2, w.width / 2, step do
		for _, y in ipairs({ 9.5, 23 }) do
			for _, s in ipairs({ -1, 1 }) do
				w.bar(x + s * (step / 2 - 0.6), y, x + s * 0.2, y + 3, 0.9, t.wall.trim, M.Metal)
			end
		end
		w.box(x, 4.5, step - 2.6, 0.3, 0.2, t.floor.second, M.Neon)
	end
end

function walls.waves(w, t)
	for x = -w.width / 2 + 1.1, w.width / 2 - 1, 2.1 do
		local s = math.sin(x * 0.42) * 0.5 + 0.5
		w.box(x, 14, 1.5, 24 - 4 * s, 0.14 + 0.5 * s, t.wall.color:Lerp(t.wall.trim, s * 0.55), M.Fabric)
	end
	w.box(0, 1.2, w.width - 1, 0.18, 0.2, t.wall.trim, M.Neon)
end

function walls.niches(w, t)
	for x = -w.width / 2 + 4, w.width / 2 - 4, 6.8 do
		for _, y in ipairs({ 6.6, 21 }) do
			w.box(x, y, 4, 9, 0.16, t.wall.trim, M.SmoothPlastic)
			w.box(x, y, 3.5, 8.5, 0.2, rgb(255, 236, 196), M.SmoothPlastic)
			w.box(x, y - 4, 3, 0.14, 0.26, t.floor.second, M.Neon)
		end
	end
end

function walls.portholes(w, t)
	for x = -w.width / 2 + 5, w.width / 2 - 5, 8.4 do
		for _, y in ipairs({ 7, 21 }) do
			w.disc(x, y, 6.2, 0.24, t.wall.trim, M.Metal)
			w.disc(x, y, 5.2, 0.3, t.ceiling.color, M.SmoothPlastic)
			w.disc(x + 0.9, y + 0.7, 1.3, 0.34, t.wall.trim:Lerp(rgb(255, 214, 160), 0.6), M.SmoothPlastic)
			w.disc(x - 1.3, y - 1, 0.25, 0.36, rgb(255, 255, 255), M.Neon)
		end
	end
end

function walls.facets(w, t)
	local i = 0
	for x = -w.width / 2 + 2.6, w.width / 2 - 2, 4.6 do
		i += 1
		for r, y in ipairs({ 7.2, 20.8 }) do
			local s = (i + r) % 2 == 0 and 1 or -1
			w.box(
				x,
				y,
				4.7,
				13.4,
				0.36,
				t.wall.color:Lerp(t.wall.trim, s > 0 and 0.32 or 0.04),
				M.SmoothPlastic,
				CFrame.Angles(0, rad(5 * s), rad(4 * s))
			)
		end
	end
	w.box(0, 14, w.width, 0.2, 0.62, t.wall.trim, M.Neon)
end

function walls.weave(w, t, rng)
	local h = 26.8
	for x = -w.width / 2 - h * 0.5, w.width / 2, 5 do
		for _, s in ipairs({ 1, -1 }) do
			-- lattes en diagonale coupées aux bords du mur
			local x0, x1, y0, y1 = x, x + h * 0.6, 0.8, 0.8 + h
			local a = math.max(x0, -w.width / 2)
			local b = math.min(x1, w.width / 2)
			if b - a > 1 then
				local k0, k1 = (a - x0) / (x1 - x0), (b - x0) / (x1 - x0)
				local ya, yb = y0 + (y1 - y0) * k0, y0 + (y1 - y0) * k1
				if s < 0 then
					a, b = -b, -a
					ya, yb = yb, ya
				end
				local c = t.wall.color:Lerp(rgb(110, 74, 48), rng:NextNumber(0.05, 0.45))
				w.bar(a, ya, b, yb, 0.75, c, M.Wood, s > 0 and 0.2 or 0.32)
			end
		end
	end
	w.box(0, 13.8, w.width, 0.12, 0.4, t.wall.trim, M.Neon)
end

function walls.dichroic(w, t)
	local colors =
		{ rgb(255, 150, 190), rgb(255, 214, 140), rgb(150, 245, 200), rgb(140, 205, 255), rgb(190, 160, 255) }
	local i = 0
	for x = -w.width / 2 + 2.4, w.width / 2 - 2, 4.4 do
		i += 1
		local c = colors[i % 5 + 1]:Lerp(colors[(i + 1) % 5 + 1], 0.3)
		w.box(x, 14, 4, 26, 0.24, c, M.SmoothPlastic, nil, { Reflectance = 0.25, Transparency = 0.1 })
		w.box(x + 2.2, 14, 0.12, 26, 0.3, t.wall.trim, M.Neon)
	end
end

function InteriorDecor.wall(draw, theme, _, light)
	local depth, midZ = Z1 - Z0, (Z0 + Z1) / 2
	local faces = {
		{ CF(X, 0, midZ) * CFrame.Angles(0, rad(90), 0), depth },
		{ CF(-X, 0, midZ) * CFrame.Angles(0, rad(-90), 0), depth },
		{ CF(0, 0, Z1), X * 2 },
	}
	for i, face in ipairs(faces) do
		local cf, width = face[1], face[2]
		draw(V(width, 27.2, 0.08), cf * CF(0, 14.2, 0), theme.wall.color, theme.wall.material)
		local w = { width = width }
		function w.box(x, y, sx, sy, d, color, material, turn, props)
			draw(V(sx, sy, d), cf * CF(x, y, -d / 2) * (turn or CFrame.identity), color, material, props)
		end
		function w.disc(x, y, size, d, color, material)
			draw(V(d, size, size), cf * CF(x, y, -d / 2) * CFrame.Angles(0, rad(90), 0), color, material, DISC)
		end
		function w.bar(x0, y0, x1, y1, thick, color, material, d)
			local len = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
			d = d or 0.2
			draw(
				V(len, thick, 0.14),
				cf * CF((x0 + x1) / 2, (y0 + y1) / 2, -d) * CFrame.Angles(0, 0, math.atan2(y1 - y0, x1 - x0)),
				color,
				material
			)
		end
		function w.count(n)
			return light and math.ceil(n * 0.55) or n
		end
		walls[theme.wall.pattern](w, theme, Random.new(#theme.name * 11 + i))
	end
end

-- ------------------------------------------------------------------ plafonds

local ceilings = {}

function ceilings.beams(draw, c, t)
	for z = Z0 + 3, Z1 - 2, 6 do
		draw(V(X * 2, 1, 0.8), CF(0, TOP - 0.6, z), c, M.Metal)
		draw(V(X * 2 - 4, 0.12, 0.2), CF(0, TOP - 1.15, z), t.floor.second, M.Neon)
	end
end

function ceilings.tiles(draw, c, t, rng, n)
	for _ = 1, n(46) do
		local s = 3.4
		local x = math.round(rng:NextNumber(-X + 3, X - 3) / s) * s
		local z = math.round(rng:NextNumber(Z0 + 3, Z1 - 3) / s) * s
		draw(
			V(s - 0.1, 0.4, s - 0.1),
			CF(x, TOP - rng:NextInteger(1, 4) * 0.3, z),
			c:Lerp(t.wall.trim, rng:NextNumber(0, 0.6)),
			M.SmoothPlastic
		)
	end
end

function ceilings.cubes(draw, c, t, rng, n)
	for i = 1, n(44) do
		local s = rng:NextNumber(1.4, 3)
		draw(
			V(s, s, s),
			CF(rng:NextNumber(-X + 3, X - 3), TOP - rng:NextNumber(0.2, 1.6), rng:NextNumber(Z0 + 3, Z1 - 3)),
			i % 7 == 0 and t.floor.second or c,
			i % 7 == 0 and M.Neon or M.SmoothPlastic
		)
	end
end

function ceilings.zigzag(draw, c, t)
	for i, color in ipairs({ c, t.wall.trim, t.floor.second }) do
		local x, z, s = -X + 3, Z0 + 3 + i * 9, 1
		while x < X - 6 do
			local a, b = V(x, TOP - 0.3, z), V(x + 5, TOP - 0.3, z + 5 * s)
			draw(V(0.35, 0.25, (b - a).Magnitude + 0.2), CFrame.lookAt((a + b) / 2, b), color, M.Neon)
			x, z, s = x + 5, z + 5 * s, -s
		end
	end
end

function ceilings.sky(draw, _, _, rng, n)
	for _ = 1, n(12) do -- nuages : trois ellipses chacun
		local x, z = rng:NextNumber(-X + 6, X - 6), rng:NextNumber(Z0 + 5, Z1 - 5)
		for j = -1, 1 do
			local p = draw(
				V(5 - math.abs(j) * 1.4, 1.6 - math.abs(j) * 0.4, 3.2),
				CF(x + j * 2.4, TOP - 0.9, z + j * 0.6),
				rgb(244, 248, 255),
				M.SmoothPlastic
			)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
	end
end

function ceilings.girders(draw, c, t)
	for z = Z0 + 5, Z1 - 3, 9 do
		for _, y in ipairs({ TOP - 0.4, TOP - 2.4 }) do
			draw(V(X * 2, 0.4, 0.7), CF(0, y, z), c, M.Metal)
		end
		local s = 1
		for x = -X + 3.5, X - 3, 5.4 do
			draw(V(5.7, 0.25, 0.4), CF(x, TOP - 1.4, z) * CFrame.Angles(0, 0, rad(20 * s)), t.wall.trim, M.Metal)
			s = -s
		end
	end
end

function ceilings.baffles(draw, c, t)
	for x = -X + 2, X - 2, 2.6 do
		local d = 1.1 + 0.8 * math.sin(x * 0.35)
		draw(
			V(0.4, d * 2, Z1 - Z0 - 3),
			CF(x, TOP - d, (Z0 + Z1) / 2),
			c:Lerp(t.wall.trim, 0.2 + 0.2 * math.sin(x * 0.35)),
			M.Fabric
		)
	end
end

function ceilings.petals(draw, c, t)
	for ring, n in ipairs({ 10, 16 }) do
		for i = 0, n - 1 do
			local a = i * math.pi * 2 / n + ring * 0.2
			local r = ring == 1 and 8 or 17
			local at = CF(HEART.X, TOP - 1.3 + ring * 0.4, HEART.Z)
				* CFrame.Angles(0, a, 0)
				* CF(0, 0, r)
				* CFrame.Angles(rad(-9), 0, 0)
			if math.abs(at.X) < X - 4 and at.Z > Z0 + 4 then
				local p = draw(V(4.6, 0.5, 11), at, c:Lerp(t.floor.second, ring == 1 and 0.35 or 0.1), M.SmoothPlastic)
				local mesh = Instance.new("SpecialMesh")
				mesh.MeshType = Enum.MeshType.Sphere
				mesh.Parent = p
			end
		end
	end
end

function ceilings.dome(draw, c, t, rng, n)
	for i, r in ipairs({ 19, 15, 11 }) do
		draw(
			V(0.3, r * 2, r * 2),
			CF(HEART.X, TOP - i * 0.35, HEART.Z + 9) * CFrame.Angles(0, 0, rad(90)),
			c:Lerp(rgb(80, 110, 200), i * 0.12),
			M.SmoothPlastic,
			DISC
		)
	end
	for _ = 1, n(46) do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(1, 18)
		local d = rng:NextNumber(0.12, 0.4)
		draw(
			V(0.2, d, d),
			CF(HEART.X + r * math.cos(a), TOP - 1.3, HEART.Z + 9 + r * math.sin(a)) * CFrame.Angles(0, 0, rad(90)),
			t.floor.second,
			M.Neon,
			DISC
		)
	end
end

function ceilings.folds(draw, c, t)
	local s = 1
	for x = -X + 2.6, X - 2, 5 do
		draw(
			V(5.4, 0.3, Z1 - Z0 - 1),
			CF(x, TOP - 1.1, (Z0 + Z1) / 2) * CFrame.Angles(0, 0, rad(20 * s)),
			c:Lerp(t.wall.trim, s > 0 and 0.3 or 0),
			M.SmoothPlastic
		)
		s = -s
	end
end

function ceilings.slats(draw, c, t)
	for x = -X + 1.5, X - 1, 2.2 do
		draw(
			V(0.7, 0.9, Z1 - Z0 - 1),
			CF(x, TOP - 0.7 - 0.5 * math.cos(x * 0.1), (Z0 + Z1) / 2),
			c:Lerp(rgb(130, 90, 56), (math.floor(x) % 3) * 0.12),
			M.Wood
		)
	end
	for _, z in ipairs({ -4, 8, 20 }) do
		draw(V(X * 2 - 4, 0.12, 0.2), CF(0, TOP - 1.8, z), t.wall.trim, M.Neon)
	end
end

function ceilings.shards(draw, _, t, rng, n)
	local colors = { rgb(255, 150, 190), rgb(255, 220, 150), rgb(150, 245, 200), rgb(140, 205, 255), t.ceiling.color }
	for i = 1, n(40) do
		draw(
			V(0.2, rng:NextNumber(1.6, 3.4), rng:NextNumber(1.2, 2.4)),
			CF(rng:NextNumber(-X + 3, X - 3), TOP - rng:NextNumber(1, 2.6), rng:NextNumber(Z0 + 3, Z1 - 3))
				* CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), rng:NextNumber(-0.5, 0.5)),
			colors[i % 5 + 1],
			M.SmoothPlastic,
			{ ClassName = "WedgePart", Transparency = 0.25, Reflectance = 0.3 }
		)
	end
end

function InteriorDecor.ceiling(draw, theme, _, light)
	draw(V(X * 2, 0.1, Z1 - Z0), CF(0, TOP + 0.1, (Z0 + Z1) / 2), theme.ceiling.color, M.SmoothPlastic)
	ceilings[theme.ceiling.kind](draw, theme.ceiling.color, theme, Random.new(#theme.name * 13 + 1), function(n)
		return light and math.ceil(n * 0.55) or n
	end)
end

return InteriorDecor

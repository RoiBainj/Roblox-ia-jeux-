--!nonstrict
--[[
	Scenery — végétation, rochers et cristaux autour du terrain, selon le décor.
	Purement visuel : sans collision ni contact, sur la bordure de la carte, jamais sur le chemin.

	Scenery.Apply(container, state, themeId?, random) -> nombre de pièces (jeu à l'origine)
]]

local Scenery = {}

local SPOTS = 26
local BAND = 5 -- largeur de la bordure décorée
local M = Enum.Material
local rgb = Color3.fromRGB

local function piece(add, shape, size, cframe, color, material)
	local p = Instance.new("Part")
	p.Name = "Scenery"
	p.Shape = shape
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
	p:SetAttribute("AIC_Mechanic", "Scenery")
	add(p)
	return p
end

local UP = CFrame.Angles(0, 0, math.pi / 2) -- un cylindre est couché par défaut
local Block, Ball, Cylinder = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder

local function tree(add, at, s, random)
	local h = 7 * s
	piece(add, Cylinder, Vector3.new(h, 1.4 * s, 1.4 * s), at * CFrame.new(0, h / 2, 0) * UP, rgb(110, 78, 50), M.Wood)
	local green = rgb(60 + random:NextInteger(0, 40), 140 + random:NextInteger(0, 40), 60)
	piece(add, Ball, Vector3.one * 6 * s, at * CFrame.new(0, h + 1.5 * s, 0), green, M.Grass)
	piece(add, Ball, Vector3.one * 4 * s, at * CFrame.new(2 * s, h, 1 * s), green, M.Grass)
end

local function pine(add, at, s)
	piece(
		add,
		Cylinder,
		Vector3.new(3 * s, 1.2 * s, 1.2 * s),
		at * CFrame.new(0, 1.5 * s, 0) * UP,
		rgb(95, 70, 55),
		M.Wood
	)
	for level = 0, 2 do
		local size = (5.5 - level * 1.6) * s
		local cf = at * CFrame.new(0, (4 + level * 2.4) * s, 0) * CFrame.Angles(0, level * 0.6, 0)
		piece(add, Block, Vector3.new(size, 2.4 * s, size), cf, rgb(70, 130, 120), M.SmoothPlastic)
		piece(
			add,
			Block,
			Vector3.new(size * 0.9, 0.5, size * 0.9),
			cf * CFrame.new(0, 1.3 * s, 0),
			rgb(245, 250, 255),
			M.Snow
		)
	end
end

local function crystal(color)
	return function(add, at, s, random)
		for k = 1, 3 do
			local lean = CFrame.Angles(random:NextNumber(-0.4, 0.4), k * 2.1, random:NextNumber(-0.4, 0.4))
			local h = (k == 1 and 8 or 4.5) * s
			piece(add, Block, Vector3.new(1.4 * s, h, 1.4 * s), at * lean * CFrame.new(0, h * 0.4, 0), color, M.Neon)
		end
	end
end

local function rock(color, material)
	return function(add, at, s, random)
		for k = 1, 2 do
			local size = (k == 1 and 5 or 3) * s
			local turn = CFrame.Angles(random:NextNumber(0, 1), random:NextNumber(0, 6), random:NextNumber(0, 1))
			piece(
				add,
				Block,
				Vector3.new(size, size * 1.1, size),
				at * CFrame.new((k - 1) * 3 * s, size * 0.35, 0) * turn,
				color,
				material
			)
		end
	end
end

local function lollipop(add, at, s, random)
	local colors = { rgb(255, 90, 140), rgb(120, 200, 255), rgb(255, 210, 80), rgb(170, 120, 255) }
	piece(add, Cylinder, Vector3.new(8 * s, 0.7 * s, 0.7 * s), at * CFrame.new(0, 4 * s, 0) * UP, rgb(255, 255, 255))
	local color = colors[random:NextInteger(1, #colors)]
	piece(
		add,
		Cylinder,
		Vector3.new(1.2 * s, 5 * s, 5 * s),
		at * CFrame.new(0, 9 * s, 0) * CFrame.Angles(0, math.pi / 2, 0),
		color
	)
	piece(
		add,
		Cylinder,
		Vector3.new(1.4 * s, 2.4 * s, 2.4 * s),
		at * CFrame.new(0, 9 * s, 0) * CFrame.Angles(0, math.pi / 2, 0),
		rgb(255, 255, 255)
	)
end

local function lantern(add, at, s)
	piece(add, Block, Vector3.new(0.6, 7 * s, 0.6), at * CFrame.new(0, 3.5 * s, 0), rgb(45, 48, 58), M.Metal)
	local lamp = piece(add, Block, Vector3.new(1.6, 2, 1.6), at * CFrame.new(0, 7.4 * s, 0), rgb(255, 200, 110), M.Neon)
	local light = Instance.new("PointLight")
	light.Color = lamp.Color
	light.Range = 26
	light.Brightness = 1.4
	light.Parent = lamp
end

local function deadTree(add, at, s, random)
	local bark = rgb(58, 50, 55)
	piece(
		add,
		Block,
		Vector3.new(1.2 * s, 9 * s, 1.2 * s),
		at * CFrame.new(0, 4.5 * s, 0) * CFrame.Angles(0, 0, 0.08),
		bark,
		M.Wood
	)
	for k = 1, 2 do
		local turn = CFrame.Angles(0, k * 2.6 + random:NextNumber(), 0) * CFrame.Angles(0, 0, 0.9)
		piece(
			add,
			Block,
			Vector3.new(0.7 * s, 4 * s, 0.7 * s),
			at * CFrame.new(0, (5 + k) * s, 0) * turn * CFrame.new(0, 1.8 * s, 0),
			bark,
			M.Wood
		)
	end
end

local SETS = {
	Jungle = { tree, tree, tree, rock(rgb(120, 125, 115), M.Cobblestone) },
	Ice = { pine, pine, crystal(rgb(140, 220, 255)), rock(rgb(225, 238, 250), M.Snow) },
	Night = { deadTree, lantern, deadTree, rock(rgb(70, 75, 90), M.Cobblestone) },
	Lava = { rock(rgb(60, 48, 48), M.Basalt), crystal(rgb(255, 120, 40)), rock(rgb(80, 55, 45), M.CrackedLava) },
	Space = { crystal(rgb(120, 90, 255)), rock(rgb(95, 90, 125), M.Slate), crystal(rgb(80, 240, 220)) },
	Candy = { lollipop, lollipop, rock(rgb(255, 175, 210), M.SmoothPlastic) },
}

function Scenery.Apply(container, state, themeId, random)
	if not state.mapSize then
		return 0
	end
	local kinds = SETS[themeId] or SETS.Jungle
	local reach = state.mapSize / 2 - BAND / 2
	local spawn, goal = state.spawnPosition, state.endPosition
	local count = 0
	local function add(p)
		count += 1
		p.Parent = container
	end
	for i = 1, SPOTS do
		-- tour de la carte, un emplacement régulier un peu décalé par côté
		local along = (i - 0.5) / SPOTS * 4 + random:NextNumber(-0.04, 0.04)
		local side, t = math.floor(along) % 4, (along % 1) * 2 - 1
		local edge = reach - random:NextNumber(0, 1)
		local x = side == 0 and t * edge or side == 1 and edge or side == 2 and -t * edge or -edge
		local z = side == 0 and -edge or side == 1 and t * edge or side == 2 and edge or -t * edge
		local position = Vector3.new(x, state.groundTop, z)
		local clear = (position - spawn).Magnitude > 13 and (position - goal).Magnitude > 12
		if clear then
			local at = CFrame.new(position) * CFrame.Angles(0, random:NextNumber(0, 6), 0)
			kinds[(i - 1) % #kinds + 1](add, at, random:NextNumber(0.8, 1.25), random)
		end
	end
	return count
end

return Scenery

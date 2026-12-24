--!strict
--[[
	InteriorThemes — une fiche par emplacement de studio (l'ordre de CityLayout.STUDIO_NAMES).
	Le thème reste attaché à l'emplacement, même si le directeur renomme son studio.

	floor.pattern, wall.pattern et ceiling.kind désignent les dessins d'InteriorDresser ;
	core = décor Blender de la pièce centrale.
]]

local rgb = Color3.fromRGB
local M = Enum.Material

export type Theme = {
	name: string,
	core: string,
	floor: { material: Enum.Material, color: Color3, pattern: string, second: Color3 },
	wall: { material: Enum.Material, color: Color3, trim: Color3, pattern: string },
	ceiling: { kind: string, color: Color3 },
	plants: number,
}

local function theme(name, floor, wall, ceiling, plants): Theme
	return {
		name = name,
		core = "Core" .. string.gsub(name, " ", ""),
		floor = { material = floor[1], color = floor[2], pattern = floor[3], second = floor[4] },
		wall = { material = wall[1], color = wall[2], trim = wall[3], pattern = wall[4] },
		ceiling = { kind = ceiling[1], color = ceiling[2] },
		plants = plants,
	}
end

local WHITE = rgb(224, 228, 236)

return {
	theme(
		"Nova Forge",
		{ M.Slate, rgb(44, 40, 46), "veins", rgb(255, 138, 60) },
		{ M.SmoothPlastic, WHITE, rgb(190, 112, 70), "ribs" },
		{ "beams", rgb(190, 112, 70) },
		2
	),
	theme(
		"Pixel Horizon",
		{ M.SmoothPlastic, rgb(60, 40, 86), "pixels", rgb(255, 120, 150) },
		{ M.SmoothPlastic, rgb(255, 170, 120), rgb(255, 92, 150), "sunset" },
		{ "tiles", rgb(120, 70, 150) },
		2
	),
	theme(
		"Quantum Bricks",
		{ M.Brick, rgb(70, 84, 84), "bricks", rgb(120, 220, 150) },
		{ M.Concrete, rgb(206, 214, 208), rgb(84, 170, 110), "blocks" },
		{ "cubes", rgb(150, 190, 164) },
		3
	),
	theme(
		"Neon Arcade",
		{ M.Carpet, rgb(28, 22, 48), "carpet", rgb(255, 176, 60) },
		{ M.SmoothPlastic, rgb(30, 26, 44), rgb(255, 90, 180), "tubes" },
		{ "zigzag", rgb(90, 220, 255) },
		0
	),
	theme(
		"Skyline Games",
		{ M.Glass, rgb(46, 58, 92), "city", rgb(170, 190, 255) },
		{ M.Metal, rgb(196, 204, 226), rgb(120, 104, 210), "blades" },
		{ "sky", rgb(150, 190, 250) },
		2
	),
	theme(
		"Byte Titans",
		{ M.DiamondPlate, rgb(74, 74, 82), "plates", rgb(214, 90, 80) },
		{ M.Metal, rgb(118, 120, 130), rgb(196, 70, 64), "arches" },
		{ "girders", rgb(96, 98, 108) },
		0
	),
	theme(
		"Echo Labs",
		{ M.WoodPlanks, rgb(64, 70, 76), "rings", rgb(70, 230, 205) },
		{ M.Fabric, rgb(70, 108, 112), rgb(120, 236, 214), "waves" },
		{ "baffles", rgb(92, 134, 136) },
		3
	),
	theme(
		"Lumen Works",
		{ M.Marble, rgb(234, 226, 208), "rays", rgb(255, 214, 110) },
		{ M.Limestone, rgb(240, 232, 214), rgb(226, 184, 96), "niches" },
		{ "petals", rgb(255, 236, 190) },
		4
	),
	theme(
		"Orbit Studio",
		{ M.Granite, rgb(20, 22, 40), "stars", rgb(220, 230, 255) },
		{ M.SmoothPlastic, rgb(210, 216, 232), rgb(80, 130, 230), "portholes" },
		{ "dome", rgb(34, 40, 78) },
		1
	),
	theme(
		"Vertex Dynamics",
		{ M.Concrete, rgb(66, 60, 62), "triangles", rgb(255, 130, 70) },
		{ M.Plaster, rgb(232, 222, 214), rgb(240, 116, 64), "facets" },
		{ "folds", rgb(236, 206, 190) },
		2
	),
	theme(
		"Cyber Nest",
		{ M.Wood, rgb(196, 160, 118), "moss", rgb(98, 146, 80) },
		{ M.WoodPlanks, rgb(174, 134, 96), rgb(188, 110, 240), "weave" },
		{ "slats", rgb(200, 164, 122) },
		8
	),
	theme(
		"Prism Interactive",
		{ M.Pavement, rgb(214, 224, 222), "terrazzo", rgb(110, 240, 180) },
		{ M.Glass, rgb(190, 226, 226), rgb(120, 200, 255), "dichroic" },
		{ "shards", rgb(210, 236, 240) },
		3
	),
} :: { Theme }

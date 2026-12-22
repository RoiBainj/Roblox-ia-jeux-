--!nonstrict
--[[
	MiniGames — terrains et règles propres à un genre de mini-jeu (version 0.5.18).
	Les terrains (Maze, Race, Relief) n'ont pas de mots-clés : c'est la recette (Engines/Recipes)
	qui les choisit, pour que deux terrains ne se superposent jamais.
]]

local function p(min, max, default)
	return { type = "number", min = min, max = max, default = default, integer = true }
end

local function def(id, name, description, params, keywords, events)
	return {
		id = id,
		name = name,
		description = description,
		version = "1.0.0",
		params = params,
		dependencies = { "Exploration" },
		builder = "Builders." .. id,
		events = events or {},
		tests = { id .. ":Structure" },
		status = "Implemented",
		keywords = keywords or {},
	}
end

return {
	def("Maze", "Labyrinthe", "Couloirs tirés au hasard, toujours une sortie.", { size = p(5, 11, 8) }),
	def(
		"Race",
		"Piste de course",
		"Piste à virages : haies, obstacles mobiles, éclairs de vitesse et portes.",
		{ lanes = p(2, 5, 4), obstacleCount = p(4, 24, 14) }
	),
	def("Relief", "Collines", "Collines à grimper, trésors au sommet.", { count = p(3, 14, 9) }),
	def(
		"RisingLava",
		"Lave qui monte",
		"La lave monte : il faut grimper plus vite qu'elle.",
		{ speed = p(4, 20, 8) }, -- dixièmes de stud par seconde
		{
			"lave qui monte",
			"lave monte",
			"eau qui monte",
			"qui monte",
			"rising lava",
			"rising",
			"inondation",
			"tsunami",
			"flood",
		}
	),
}

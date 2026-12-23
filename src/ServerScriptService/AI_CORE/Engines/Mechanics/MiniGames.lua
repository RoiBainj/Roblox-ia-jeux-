--!nonstrict
--[[
	MiniGames — terrains et règles propres à un genre de mini-jeu (versions 0.5.18 et 0.5.20).
	Les terrains n'ont pas de mots-clés : c'est la recette (Engines/Recipes)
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
	-- terrains réservés (règles : Runtime/Modes)
	def("ColorParty", "Damier de couleurs", "Une couleur est annoncée, les autres dalles tombent.", {
		rounds = p(2, 12, 5),
	}),
	def("Crumble", "Sol qui s'effondre", "Une dalle touchée tombe, puis revient.", {
		layers = p(1, 3, 2),
		back = p(4, 30, 12),
	}),
	def("GlassBridge", "Pont de verre", "Une vitre sur deux casse.", { rows = p(4, 10, 8) }),
	def("RedLight", "1, 2, 3 soleil", "On avance au vert, on s'arrête au rouge.", { pace = p(1, 3, 2) }),
	def("Sweeper", "Balai tournant", "Disque balayé par des barres.", {
		bars = p(1, 3, 2),
		speed = p(5, 20, 10),
	}),
	def("Disasters", "Catastrophes", "Météores, foudre, inondation et pluie acide.", { power = p(1, 3, 2) }),
	def("Defense", "Chemin et tourelles", "Un cristal à protéger, des tourelles à acheter.", {
		health = p(4, 30, 10),
	}),
	def("Quiz", "Quiz", "Des affirmations, deux plateaux : vrai ou faux.", { answers = p(2, 10, 5) }),
	def("Delivery", "Livraison", "Des colis à porter à la bonne maison.", {
		parcels = p(2, 12, 5),
		cars = p(0, 8, 5),
		speed = p(5, 16, 10),
	}),
	def("Stealth", "Infiltration", "Des gardiens qui font leur ronde.", {
		guards = p(1, 10, 5),
		speed = p(25, 70, 42),
	}),
	def("Football", "Football", "Un ballon, un gardien, des buts à marquer.", {
		goals = p(1, 10, 3),
		defenders = p(0, 3, 2),
		keeper = p(5, 20, 10),
	}),
	def("Rooms", "Chambres hantées", "Des clés à trouver, une créature à éviter.", { rooms = p(3, 5, 4) }),
}

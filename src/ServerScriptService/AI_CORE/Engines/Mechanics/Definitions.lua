--!nonstrict
--[[
	Definitions — mécaniques de base.

	Les statuts ci-dessous sont les statuts DÉCLARÉS. À l'initialisation, GameBuilder:SyncStatuses()
	rétrograde en "Planned" toute mécanique déclarée "Implemented" sans builder enregistré, et
	promeut en "Implemented" celles qui en ont un. Restent "Planned" (planifiées mais PAS
	construites) : Missions, Vehicles et Construction.

	Un nouveau réglage a toujours un défaut « comme avant » (0 = désactivé) : les jeux sauvegardés
	sans ce réglage se reconstruisent à l'identique.

	Pour ajouter une mécanique : créer un nouveau ModuleScript dans Engines/Mechanics/ qui retourne
	une liste de définitions ; Bootstrap les charge automatiquement.
	Mots-clés : normalisés sans accents ; "stem*" = préfixe ; sinon mot entier (pluriel s/x/es toléré).
]]

local function p(min, max, default)
	return { type = "number", min = min, max = max, default = default, integer = true }
end

local function def(id, name, description, deps, params, keywords, status, builder, events)
	return {
		id = id,
		name = name,
		description = description,
		version = "1.0.0",
		params = params,
		dependencies = deps,
		builder = builder or ("Builders." .. id),
		events = events or {},
		tests = { id .. ":Structure" },
		status = status,
		keywords = keywords,
	}
end

return {
	def(
		"Exploration",
		"Exploration",
		"Carte de base avec point d'apparition et zone d'arrivée.",
		{},
		{ mapSize = p(64, 512, 128) },
		{
			"exploration",
			"explor*",
			"aventure",
			"adventure",
			"carte",
			"map",
			"monde ouvert",
			"open world",
			"decouv*",
			"discover*",
		},
		"Implemented",
		nil,
		{ "SpawnReady" }
	),
	def(
		"Parkour",
		"Parkour / obstacles",
		"Plateformes à franchir et zones dangereuses.",
		{ "Exploration" },
		{
			platformCount = p(3, 30, 10),
			maxGap = p(2, 6, 4),
			hazardCount = p(0, 15, 3),
			layout = p(0, 2, 0), -- 0 ligne droite, 1 parcours à virages, 2 tour en spirale
			vanishCount = p(0, 8, 0), -- plateformes qui disparaissent (layout 1 et 2)
			deadly = p(0, 1, 0), -- 1 : toucher le sol est mortel (layout 1 et 2)
		},
		{ "parkour", "obby", "obstacle", "plateforme", "platform", "saut", "jump*" },
		"Implemented",
		nil,
		{ "HazardTouched" }
	),
	def(
		"Collectibles",
		"Objets à récupérer",
		"Objets ramassables comptés côté serveur.",
		{ "Exploration" },
		{ count = p(3, 50, 10), spread = p(0, 1, 0) }, -- spread 1 : sur toute la carte
		{
			"collect*",
			"ramass*",
			"recuper*",
			"piece",
			"coin",
			"objet",
			"item",
			"gemme",
			"gem",
			"tresor",
			"treasure",
			"etoile",
			"star",
		},
		"Implemented",
		nil,
		{ "ItemCollected" }
	),
	def(
		"Progression",
		"Progression et victoire",
		"Objectif, compteur et condition de victoire.",
		{ "Exploration" },
		{ requiredPercent = p(50, 100, 100), goalZone = p(0, 1, 1) }, -- goalZone 0 : pas d'arrivée
		{
			"progression",
			"niveau",
			"level",
			"xp",
			"experience",
			"ameliorat*",
			"upgrade*",
			"evolu*",
			"objectif",
			"objective",
			"goal",
			"victoire",
			"victory",
			"arrivee",
			"finish",
		},
		"Implemented",
		nil,
		{ "ObjectiveUpdated", "GameWon" }
	),
	def(
		"Missions",
		"Missions",
		"Quêtes et objectifs à accomplir.",
		{ "Progression" },
		{ count = p(1, 20, 3) },
		{ "mission", "quete", "quest", "tache", "task" },
		"Planned"
	),
	def("Vehicles", "Véhicules", "Véhicules conduisibles.", { "Exploration" }, { count = p(1, 10, 2) }, {
		"voiture",
		"car",
		"vehicul*",
		"moto",
		"bike",
		"kart",
		"camion",
		"truck",
		"avion",
		"plane",
		"bateau",
		"boat",
		"conduire",
		"drive",
		"driving",
	}, "Planned"),
	def(
		"Combat",
		"Combat",
		"Dégâts, armes et validations serveur.",
		{ "Exploration" },
		{ damage = p(1, 100, 20), armed = p(0, 1, 1), ranged = p(0, 1, 0) }, -- ranged : blaster
		{
			"combat*",
			"battle",
			"fight*",
			"bagarre",
			"arme",
			"weapon",
			"epee",
			"sword",
			"gun",
			"fusil",
			"tirer",
			"shoot*",
			"pvp",
			"guerre",
			"arene",
			"arena",
		},
		"Implemented"
	),
	def("Enemies", "Ennemis", "Ennemis contrôlés par le serveur.", { "Combat" }, {
		count = p(1, 50, 5),
		waves = p(1, 6, 1),
		boss = p(0, 1, 0),
		power = p(1, 3, 2), -- 1 faibles, 2 normaux, 3 redoutables
		mustKill = p(0, 1, 1), -- 1 : il faut tous les éliminer pour gagner
	}, {
		"ennemi",
		"vague*",
		"wave*",
		"enemy",
		"enemies",
		"monstre",
		"monster",
		"boss",
		"adversaire",
		"fantome",
		"ghost",
		"dragon",
		"robot",
		"alien",
		"extraterrestre",
		"dinosaure",
	}, "Implemented"),
	def(
		"Zombies",
		"Zombies",
		"Ennemis de type zombie.",
		{ "Enemies" },
		{ count = p(1, 50, 10) },
		{ "zombie", "mort vivant", "undead" },
		"Implemented"
	),
	def(
		"Survival",
		"Survie",
		"Tenir jusqu'à la fin du compte à rebours sans mourir.",
		{ "Exploration" },
		{ seconds = p(20, 300, 75) },
		{ "survie", "survival", "survi*" },
		"Implemented"
	),
	def(
		"Economy",
		"Économie",
		"Les pièces ramassées deviennent de l'argent ; elles reviennent avec le temps.",
		{ "Collectibles" },
		{ startingMoney = p(0, 100000, 0), goalPrice = p(50, 5000, 250) },
		{ "economie", "economy", "argent", "money", "monnaie", "currency", "cash", "gold" },
		"Implemented"
	),
	def(
		"Shops",
		"Boutiques",
		"Dalles d'amélioration : vitesse, machine à pièces, aimant, pièces en or.",
		{ "Economy" },
		{ itemCount = p(1, 5, 5) },
		{ "boutique", "magasin", "shop", "store", "marchand", "merchant", "acheter", "buy" },
		"Implemented"
	),
	def(
		"Construction",
		"Construction",
		"Placement de structures par le joueur.",
		{ "Exploration" },
		{ maxBlocks = p(10, 5000, 500) },
		{ "construction", "construire", "batiment", "building", "batir", "base building" },
		"Planned"
	),
	def(
		"Pets",
		"Compagnons",
		"Œufs à ouvrir : les animaux suivent le joueur et multiplient ses pièces.",
		{ "Shops", "Progression" },
		{ maxPets = p(1, 10, 5) },
		{ "pet", "animal", "animaux", "compagnon", "companion", "familier", "oeuf*" },
		"Implemented"
	),
	def(
		"Farming",
		"Agriculture",
		"Potager : planter, récolter, acheter de meilleures graines.",
		{ "Exploration", "Collectibles" },
		{ plots = p(3, 15, 9), goalPrice = p(50, 5000, 220) },
		{ "ferme", "farm*", "agricul*", "culture", "plant*", "recolt*", "harvest*", "crop" },
		"Implemented"
	),
}

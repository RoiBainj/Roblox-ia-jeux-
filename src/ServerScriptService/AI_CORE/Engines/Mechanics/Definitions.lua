--!nonstrict
--[[
	Definitions — mécaniques de base.

	Les statuts ci-dessous sont les statuts DÉCLARÉS. À l'initialisation, GameBuilder:SyncStatuses()
	rétrograde en "Planned" toute mécanique déclarée "Implemented" sans builder enregistré, et
	promeut en "Implemented" celles qui en ont un. Seules Exploration, Parkour, Collectibles et
	Progression ont un builder dans cette version. Le reste est "Planned" : planifié mais PAS construit.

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
		{ platformCount = p(3, 30, 10), maxGap = p(2, 6, 4), hazardCount = p(0, 15, 3) },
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
		{ count = p(3, 50, 10) },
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
		{ requiredPercent = p(50, 100, 100) },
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
	def("Combat", "Combat", "Dégâts, armes et validations serveur.", { "Exploration" }, { damage = p(1, 100, 10) }, {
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
	}, "Planned"),
	def(
		"Enemies",
		"Ennemis",
		"Ennemis contrôlés par le serveur.",
		{ "Combat" },
		{ count = p(1, 50, 5) },
		{ "ennemi", "enemy", "enemies", "monstre", "monster", "boss", "adversaire" },
		"Planned"
	),
	def(
		"Zombies",
		"Zombies",
		"Ennemis de type zombie.",
		{ "Enemies" },
		{ count = p(1, 100, 10) },
		{ "zombie", "mort vivant", "undead" },
		"Planned"
	),
	def(
		"Survival",
		"Survie",
		"Besoins vitaux et ressources.",
		{ "Exploration" },
		{ hungerRate = p(1, 10, 3) },
		{ "survie", "survival", "survi*", "faim", "hunger", "soif", "thirst" },
		"Planned"
	),
	def(
		"Economy",
		"Économie",
		"Monnaie, transactions et contrôles serveur.",
		{},
		{ startingMoney = p(0, 100000, 100) },
		{ "economie", "economy", "argent", "money", "monnaie", "currency", "cash", "gold" },
		"Planned"
	),
	def(
		"Shops",
		"Boutiques",
		"Achat et vente d'objets.",
		{ "Economy" },
		{ itemCount = p(1, 50, 5) },
		{ "boutique", "magasin", "shop", "store", "marchand", "merchant", "acheter", "buy" },
		"Planned"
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
		"Animaux de compagnie qui suivent le joueur.",
		{ "Progression" },
		{ maxPets = p(1, 10, 3) },
		{ "pet", "animal de compagnie", "compagnon", "companion", "familier" },
		"Planned"
	),
	def(
		"Farming",
		"Agriculture",
		"Cultures, récoltes et ventes.",
		{ "Economy", "Exploration" },
		{ plots = p(1, 50, 6) },
		{ "ferme", "farm*", "agricul*", "culture", "plant*", "recolt*", "harvest*", "crop" },
		"Planned"
	),
}

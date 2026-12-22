--!nonstrict
--[[
	Recipes — de quelques mots à un mini-jeu complet (données et fonctions pures).

	Une recette = un genre de mini-jeu équilibré : mécaniques, réglages, décors possibles, noms.
	  strong : mots qui nomment le genre (« tour », « labyrinthe ») ; le dernier cité gagne
	  weak   : mots qui le suggèrent (« zombies », « pièces ») ; utilisés sans mot fort seulement
	  closed : le terrain est occupé par la recette, un parcours de plateformes n'y tient pas
	Mots-clés : même écriture que les définitions de mécaniques (sans accents, « stem* » = préfixe).

	Ajouter un genre : une entrée dans LIST. Les décors cités ici doivent être gratuits (ThemeGate).
]]

local Recipes = {}

local LIST = {
	{
		id = "obby",
		label = "parcours",
		strong = { "obby", "parkour", "parcours", "plateforme", "platform*", "sol est de la lave", "floor is lava" },
		weak = { "obstacle", "saut", "saute*", "jump*", "ninja", "checkpoint*", "piege", "trap" },
		mechanics = { "Parkour", "Checkpoints", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Parkour = { layout = 1, platformCount = 22, maxGap = 4, hazardCount = 4, vanishCount = 3, deadly = 1 },
			Checkpoints = { count = 4 },
			Collectibles = { count = 8 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "La Course du Vide", "Saut Périlleux", "Le Grand Parcours", "Pas à Côté" },
		pitch = "saute de plateforme en plateforme, évite les barres qui tournent et ne touche pas le sol",
	},
	{
		id = "tower",
		label = "tour",
		strong = {
			"tour",
			"tower",
			"escalad*",
			"grimpe*",
			"climb*",
			"montagne",
			"mountain",
			"gratte ciel",
			"qui monte",
			"rising",
			"inondation",
			"tsunami",
			"flood",
		},
		weak = {},
		mechanics = { "Parkour", "Checkpoints", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 120 },
			Parkour = { layout = 2, platformCount = 24, maxGap = 4, hazardCount = 3, vanishCount = 3, deadly = 1 },
			Checkpoints = { count = 5 },
			Collectibles = { count = 6 },
			Progression = { requiredPercent = 50 },
		},
		themes = { "Night", "Ice", "Jungle" },
		names = { "La Tour Infinie", "Toujours Plus Haut", "Le Sommet", "La Grande Montée" },
		pitch = "grimpe jusqu'au sommet sans tomber",
	},
	{
		id = "arena",
		label = "arène",
		strong = { "arene", "arena", "combat*", "battle", "bagarre", "guerre", "war", "gladiateur", "fight*" },
		weak = {
			"zombie",
			"monstre",
			"monster",
			"ennemi",
			"enem*",
			"boss",
			"epee",
			"sword",
			"dragon",
			"chevalier",
			"knight",
			"tuer",
			"kill",
			"dinosaure",
			"robot",
			"alien",
			"extraterrestre",
			"pvp",
		},
		mechanics = { "Combat", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 110 },
			Enemies = { count = 14, waves = 3, boss = 1 },
			Zombies = { count = 14 },
			Progression = { goalZone = 0 },
		},
		themes = { "Night", "Jungle", "Ice" },
		names = { "La Dernière Vague", "L'Arène Maudite", "Seul Contre Tous", "Le Boss Final" },
		pitch = "attrape ton épée, élimine les vagues d'ennemis puis bats le boss",
	},
	{
		id = "survival",
		label = "survie",
		strong = { "survie", "survival", "survi*", "tenir le plus" },
		weak = { "apocalypse", "invasion" },
		mechanics = { "Survival", "Combat", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 110 },
			Survival = { seconds = 75 },
			Enemies = { count = 12, waves = 1, boss = 0 },
			Zombies = { count = 12 },
			Progression = { goalZone = 0 },
		},
		themes = { "Night", "Jungle", "Ice" },
		names = { "Tiens Bon !", "La Nuit la Plus Longue", "Jusqu'à l'Aube", "Dernier Debout" },
		pitch = "tiens jusqu'à la fin du compte à rebours : les ennemis arrivent de plus en plus vite",
	},
	{
		id = "maze",
		label = "labyrinthe",
		strong = {
			"labyrinthe",
			"maze",
			"dedale",
			"horreur",
			"horror",
			"effrayant",
			"scary",
			"peur",
			"hante",
			"hantee",
			"haunted",
			"backroom*",
		},
		weak = { "fantome", "ghost", "echap*", "evade*", "escape", "prison" },
		mechanics = { "Maze", "Collectibles", "Enemies", "Progression" },
		params = {
			Exploration = { mapSize = 130 },
			Maze = { size = 8 },
			Collectibles = { count = 5 },
			Combat = { armed = 0 },
			Enemies = { count = 4, waves = 1, boss = 0, mustKill = 0 },
			Zombies = { count = 4 },
		},
		themes = { "Night", "Jungle" },
		names = { "Le Labyrinthe Oublié", "Perdu dans le Noir", "Aucune Sortie", "Les Couloirs Hantés" },
		pitch = "retrouve les objets, fuis les fantômes qui traversent les murs et trouve la sortie",
		closed = true,
	},
	{
		id = "race",
		label = "course",
		strong = { "course", "race", "racing", "circuit", "sprint", "rallye", "marathon", "kart" },
		weak = { "voiture", "moto", "glissade", "ski", "speedrun*", "vitesse", "speed", "contre la montre" },
		mechanics = { "Race", "Timer", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Race = { lanes = 4, obstacleCount = 14 },
			Timer = { parSeconds = 60 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "Turbo Sprint", "Le Grand Circuit", "À Fond !", "Dernier Virage" },
		pitch = "fonce jusqu'à l'arrivée : saute les haies, attrape les éclairs et bats le chrono",
		closed = true,
	},
	{
		id = "simulator",
		label = "simulateur",
		strong = { "simulat*", "tycoon", "usine", "factory", "clicker", "idle" },
		weak = {
			"argent",
			"money",
			"riche",
			"rich",
			"economie",
			"economy",
			"boutique",
			"magasin",
			"shop",
			"ferme",
			"farm*",
			"mine",
			"mineur",
			"cash",
			"ameliorat*",
			"upgrade*",
		},
		mechanics = { "Economy", "Shops", "Collectibles", "Progression" },
		params = {
			Exploration = { mapSize = 120 },
			Economy = { startingMoney = 0, goalPrice = 250 },
			Collectibles = { count = 30 },
			Progression = { goalZone = 0 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "De Zéro à Millionnaire", "L'Empire des Pièces", "Pluie d'Or", "Mon Premier Million" },
		pitch = "ramasse des pièces, achète des améliorations et construis le monument",
		closed = true,
	},
	{
		id = "treasure",
		label = "chasse au trésor",
		strong = { "chasse", "tresor", "treasure", "aventure", "adventure", "explor*", "quete", "quest", "pirate" },
		weak = {
			"collect*",
			"ramass*",
			"recuper*",
			"piece",
			"coin",
			"objet",
			"item",
			"gemme",
			"gem",
			"diamant",
			"etoile",
			"star",
			"ile",
			"island",
			"decouv*",
		},
		mechanics = { "Relief", "Collectibles", "Timer", "Progression" },
		params = {
			Exploration = { mapSize = 140 },
			Relief = { count = 9 },
			Collectibles = { count = 15, spread = 1 },
			Progression = { requiredPercent = 80 },
			Timer = { parSeconds = 120 },
		},
		themes = { "Jungle", "Ice", "Night" },
		names = { "L'Île aux Trésors", "La Chasse est Ouverte", "Le Trésor Perdu", "Les Collines d'Or" },
		pitch = "grimpe sur les collines, trouve les trésors cachés et file à l'arrivée",
	},
}

local BY_ID = {}
for _, recipe in ipairs(LIST) do
	BY_ID[recipe.id] = recipe
end

local THEME_SUFFIX = {
	Lava = "Édition Volcan",
	Ice = "Édition Glaciale",
	Jungle = "Édition Jungle",
	Space = "Édition Galaxie",
	Candy = "Édition Bonbon",
	Night = "Édition Nocturne",
}

-- idées de la « surprise » : genre + décor gratuit + piment
local SURPRISE_IDEAS = {
	"une tour avec de la lave qui monte",
	"un parcours difficile avec un chrono",
	"une arène de zombies avec un boss",
	"une survie contre des monstres",
	"un labyrinthe hanté",
	"une course contre la montre",
	"un simulateur de pièces",
	"une chasse au trésor avec des monstres",
	"un parcours avec 3 vies",
	"une tour difficile",
}
local SURPRISE_THEMES = { "dans la jungle", "dans la glace", "dans la nuit" }

local function hash(text)
	local h = 5381
	for i = 1, #text do
		h = (h * 33 + text:byte(i)) % 2147483647
	end
	return h
end

function Recipes.List()
	return LIST
end

function Recipes.Get(id)
	return BY_ID[id]
end

-- idée sans genre reconnu : un genre quand même, toujours le même pour la même idée
function Recipes.Fallback(seedText)
	return LIST[hash(seedText or "") % #LIST + 1]
end

function Recipes.Theme(recipe, seedText)
	return recipe.themes[hash("decor " .. (seedText or "")) % #recipe.themes + 1]
end

function Recipes.Title(recipe, theme, seedText)
	local name = recipe.names[hash("nom " .. (seedText or "")) % #recipe.names + 1]
	local suffix = theme and THEME_SUFFIX[theme]
	return suffix and (name .. " — " .. suffix) or name
end

-- random : objet Random (injectable pour les tests)
function Recipes.Surprise(random)
	local idea = SURPRISE_IDEAS[random:NextInteger(1, #SURPRISE_IDEAS)]
	return idea .. " " .. SURPRISE_THEMES[random:NextInteger(1, #SURPRISE_THEMES)]
end

return Recipes

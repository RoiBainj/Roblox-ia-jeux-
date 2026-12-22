--!strict
--[[
	CityCatalog — catalogue partagé (serveur + client) de Developer City.

	Source unique des articles du AI CORE MARKET : la map les affiche (étapes 3-4), les boutiques
	et l'économie les vendent (étapes 6-7, prix vérifiés côté serveur). Aucune valeur n'est
	dupliquée ailleurs.

	unlock = "purchase" : achat avec la monnaie du jeu (DevBux)
	unlock = "level"    : débloqué gratuitement au niveau de studio indiqué
]]

export type Tool = {
	id: string,
	name: string,
	category: string,
	level: number,
	price: number,
	unlock: string,
	description: string,
	demo: string,
	features: { string },
}

export type Hardware = {
	id: string,
	name: string,
	kind: string,
	tier: number,
	price: number,
	description: string,
	effects: { generationSpeed: number?, parallelTasks: number?, capacity: number?, unlocks: string? },
}

local Catalog = {}

-- une seule monnaie dans le jeu : gagnée avec les jeux publiés sur BloxHub (BloxHubRules)
Catalog.Currency = { id = "DevBux", symbol = "DevBux", name = "DevBux" }

-- Décors de l'Assistant IA (ids = clés de Engines/Themes.lua). Les décors « starter » sont
-- débloqués d'office ; les autres s'achètent en Boutique, à partir du niveau de studio indiqué.
Catalog.Themes = {
	{ id = "Jungle", name = "Jungle", price = 0, level = 1, starter = true },
	{ id = "Ice", name = "Glace", price = 0, level = 1, starter = true },
	{ id = "Night", name = "Nuit", price = 0, level = 1, starter = true },
	{ id = "Lava", name = "Volcan", price = 150, level = 2 },
	{ id = "Candy", name = "Bonbons", price = 250, level = 3 },
	{ id = "Space", name = "Espace", price = 400, level = 4 },
}

-- Campagnes de publicité BloxHub : multiplient les visites d'un jeu pendant quelques minutes
-- (une campagne à la fois par jeu)
Catalog.Ads = {
	{ id = "Ad10", name = "Pub 10 min", minutes = 10, mult = 2, price = 100 },
	{ id = "Ad30", name = "Pub 30 min", minutes = 30, mult = 3, price = 400 },
}

Catalog.Tools = {
	{
		id = "AIBuilder",
		name = "AI Builder",
		category = "Construction",
		level = 1,
		price = 0,
		unlock = "level",
		description = "Construit un jeu jouable à partir d'une description.",
		demo = "« Un obby facile avec 8 pièces » → parcours, pièces et arrivée construits.",
		features = { "Plateformes et parcours", "Objets à collecter", "Points de contrôle", "Arrivée" },
	},
	{
		id = "AIMapGenerator",
		name = "AI Map Generator",
		category = "Monde",
		level = 2,
		price = 0,
		unlock = "level",
		description = "Génère une carte d'exploration à la taille de ta zone de jeux.",
		demo = "Carte 150×150 avec relief et zones à découvrir.",
		features = { "Taille réglable", "Zones à explorer", "Adapté à la zone du studio" },
	},
	{
		id = "AITerrainCreator",
		name = "AI Terrain Creator",
		category = "Monde",
		level = 3,
		price = 750,
		unlock = "purchase",
		description = "Façonne le sol : collines, plateaux et chemins.",
		demo = "Plaine → collines douces avec un chemin principal.",
		features = { "Collines et plateaux", "Chemins", "Matériaux du sol" },
	},
	{
		id = "AIScriptAssistant",
		name = "AI Script Assistant",
		category = "Code",
		level = 3,
		price = 1200,
		unlock = "purchase",
		description = "Ajoute des comportements préprogrammés et vérifiés (aucun code généré à la volée).",
		demo = "« Ajoute un chronomètre » → mécanique Timer branchée au jeu.",
		features = { "Mécaniques vérifiées", "Chronomètre", "Vies", "Progression" },
	},
	{
		id = "AINPCCreator",
		name = "AI NPC Creator",
		category = "Personnages",
		level = 4,
		price = 1800,
		unlock = "purchase",
		description = "Place des personnages non joueurs avec des rôles simples.",
		demo = "Un guide à l'entrée et deux gardes sur le parcours.",
		features = { "Guides", "Vendeurs", "Gardes", "Dialogues courts" },
	},
	{
		id = "AIAnimationStudio",
		name = "AI Animation Studio",
		category = "Animation",
		level = 5,
		price = 2400,
		unlock = "purchase",
		description = "Anime le décor : plateformes mobiles, rotations, lumières.",
		demo = "Plateformes qui montent et descendent en rythme.",
		features = { "Plateformes mobiles", "Rotations", "Lumières animées" },
	},
	{
		id = "AIUIDesigner",
		name = "AI UI Designer",
		category = "Interface",
		level = 5,
		price = 2000,
		unlock = "purchase",
		description = "Habille l'interface du jeu : titre, objectifs, écran de victoire.",
		demo = "HUD aux couleurs du studio avec objectif et chronomètre.",
		features = { "Thèmes de couleurs", "Écran de victoire", "Objectifs affichés" },
	},
	{
		id = "AIGameOptimizer",
		name = "AI Game Optimizer",
		category = "Qualité",
		level = 6,
		price = 3000,
		unlock = "purchase",
		description = "Analyse le jeu et corrige automatiquement les problèmes détectés.",
		demo = "Plateforme trop éloignée → rapprochée, contrôle qualité relancé.",
		features = { "Contrôles qualité", "Corrections automatiques", "Rapport détaillé" },
	},
	{
		id = "AI3DModelGenerator",
		name = "AI 3D Model Generator",
		category = "Modèles",
		level = 8,
		price = 5000,
		unlock = "purchase",
		description = "Assemble des modèles à partir de pièces (bâtiments, véhicules, accessoires).",
		demo = "« Une petite maison futuriste » → modèle assemblé et réutilisable.",
		features = { "Bâtiments", "Véhicules", "Accessoires", "Réutilisable dans tous les jeux" },
	},
} :: { Tool }

Catalog.Hardware = {
	{
		id = "PCStarter",
		name = "PC Starter",
		kind = "PC",
		tier = 1,
		price = 0,
		description = "Équipement débutant.",
		effects = { generationSpeed = 1, parallelTasks = 1, capacity = 1 },
	},
	{
		id = "PCAdvanced",
		name = "PC Advanced",
		kind = "PC",
		tier = 2,
		price = 1500,
		description = "Équipement intermédiaire.",
		effects = { generationSpeed = 1.25, parallelTasks = 1, capacity = 2 },
	},
	{
		id = "PCProfessional",
		name = "PC Professional",
		kind = "PC",
		tier = 3,
		price = 4000,
		description = "Équipement avancé.",
		effects = { generationSpeed = 1.5, parallelTasks = 2, capacity = 3 },
	},
	{
		id = "PCUltimate",
		name = "PC Ultimate",
		kind = "PC",
		tier = 4,
		price = 9000,
		description = "Équipement haut de gamme.",
		effects = { generationSpeed = 1.8, parallelTasks = 2, capacity = 4, unlocks = "Projets complexes" },
	},
	{
		id = "AISupercomputer",
		name = "AI Supercomputer",
		kind = "PC",
		tier = 5,
		price = 20000,
		description = "Équipement ultime.",
		effects = {
			generationSpeed = 2.5,
			parallelTasks = 3,
			capacity = 6,
			unlocks = "Toutes les fonctionnalités avancées",
		},
	},
	{
		id = "Monitor4K",
		name = "Écran 4K",
		kind = "Monitor",
		tier = 2,
		price = 400,
		description = "Plus d'espace de travail.",
		effects = { capacity = 1 },
	},
	{
		id = "MechKeyboard",
		name = "Clavier mécanique",
		kind = "Keyboard",
		tier = 1,
		price = 150,
		description = "Saisie rapide.",
		effects = { generationSpeed = 0.05 },
	},
	{
		id = "ProMouse",
		name = "Souris pro",
		kind = "Mouse",
		tier = 1,
		price = 120,
		description = "Précision accrue.",
		effects = { generationSpeed = 0.05 },
	},
	{
		id = "GPUNova",
		name = "Carte graphique Nova",
		kind = "GPU",
		tier = 3,
		price = 2500,
		description = "Génération accélérée.",
		effects = { generationSpeed = 0.3 },
	},
	{
		id = "CPUQuantum",
		name = "Processeur Quantum",
		kind = "CPU",
		tier = 3,
		price = 2200,
		description = "Plus de tâches simultanées.",
		effects = { parallelTasks = 1 },
	},
	{
		id = "ServerRack",
		name = "Serveur de studio",
		kind = "Server",
		tier = 4,
		price = 6000,
		description = "Héberge plus de projets.",
		effects = { capacity = 3 },
	},
	{
		id = "LiquidCooling",
		name = "Refroidissement liquide",
		kind = "Cooling",
		tier = 2,
		price = 800,
		description = "Maintient les performances au maximum.",
		effects = { generationSpeed = 0.1 },
	},
} :: { Hardware }

-- Catégories du Model Market (le contenu vient des studios : modèles publiés et vendus)
Catalog.ModelCategories = {
	"Bâtiments",
	"Véhicules",
	"Personnages",
	"Accessoires",
	"Animations",
	"Décors",
	"Objets interactifs",
	"Systèmes de gameplay",
	"Interfaces",
	"Scripts",
}

-- Départements du AI CORE MARKET : présentation, répliques du vendeur, rôle des stands.
-- (Les achats sont branchés à l'étape 6 ; ces textes décrivent ce qui existe déjà.)
Catalog.Departments = {
	GameMarket = {
		vendor = "ARIA",
		summary = "Découvre les jeux publiés par les studios de la ville : nouveautés, populaires, classements, recommandés, pages des studios et favoris.",
		lines = {
			"Bienvenue au Game Market ! Ici s'affichent les jeux publiés par les 12 studios.",
			"Pour l'instant, aucun jeu n'est publié : sois le premier en passant par le Publish Center.",
			"Les bornes d'arcade lanceront les jeux dès qu'ils seront publiés.",
		},
	},
	PublishCenter = {
		vendor = "PIXEL",
		summary = "Publie un jeu créé dans ton studio : description, miniature, paramètres, versions et statistiques, avec validation et modération.",
		lines = {
			"Le Publish Center transforme le jeu de ton studio en jeu public de la ville.",
			"Chaque publication passe une validation automatique puis une modération.",
			"Tu pourras ensuite publier des mises à jour et suivre tes statistiques.",
		},
	},
	AIToolShop = {
		vendor = "NEXUS",
		summary = "Les outils IA du AI CORE : certains se débloquent avec le niveau du studio, les autres s'achètent en DevBux.",
		lines = {
			"Chaque socle présente un outil IA : approche-toi et consulte sa fiche.",
			"AI Builder et AI Map Generator se débloquent avec le niveau de ton studio.",
			"Les autres outils s'achètent avec des DevBux gagnés grâce à tes jeux publiés.",
		},
	},
	ModelMarket = {
		vendor = "MODELA",
		summary = "Modèles 3D et ressources : bâtiments, véhicules, personnages, accessoires, animations, décors, objets interactifs, systèmes, interfaces, scripts.",
		lines = {
			"Les plateaux tournants montrent un aperçu 3D de chaque catégorie.",
			"Les bornes de recherche permettront de filtrer par catégorie et par studio.",
			"Les studios pourront aussi vendre leurs propres modèles ici.",
		},
	},
	HardwareShop = {
		vendor = "VOLT",
		summary = "Matériel informatique virtuel : du PC Starter à l'AI Supercomputer, plus écrans, claviers, souris, cartes graphiques, processeurs, serveurs et refroidissement.",
		lines = {
			"Un meilleur matériel accélère la génération et permet plus de tâches simultanées.",
			"Chaque studio commence avec un PC Starter.",
			"Consulte un PC pour voir exactement ce qu'il améliore.",
		},
	},
	MissionCenter = {
		vendor = "ATLAS",
		summary = "Missions du jour, événements entre studios et classement de la ville.",
		lines = {
			"Les missions rapporteront des DevBux et de l'expérience à ton studio.",
			"Les événements opposent les studios autour de concours de création.",
			"Le classement suit les jeux publiés, les joueurs accueillis et les missions.",
		},
	},
}

function Catalog.findTool(id: string): Tool?
	for _, t in ipairs(Catalog.Tools) do
		if t.id == id then
			return t
		end
	end
	return nil
end

function Catalog.findHardware(id: string): Hardware?
	for _, h in ipairs(Catalog.Hardware) do
		if h.id == id then
			return h
		end
	end
	return nil
end

return Catalog

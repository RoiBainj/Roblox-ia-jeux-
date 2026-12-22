--!strict
--[[
	CityCatalog — catalogue partagé (serveur + client) de Developer City.

	Source unique des articles du AI CORE MARKET : la map les affiche (étapes 3-4), les boutiques
	et l'économie les vendent (étapes 6-7, prix vérifiés côté serveur). Aucune valeur n'est
	dupliquée ailleurs.

	Chaque article a un effet réel : modèle IA (Engines/ModelBoost), matériel (BloxHubRules,
	BloxHubService), décor (ThemeGate), pub (BloxHubRules).
]]

export type Model = {
	id: string,
	name: string,
	tier: number,
	price: number,
	level: number,
	description: string,
	perks: { string },
	boost: { rich: number, surprises: number, decor: number, mapSize: number?, mechanics: { string }? },
}

export type Hardware = {
	id: string,
	name: string,
	kind: string,
	tier: number,
	price: number,
	description: string,
	effects: { visits: number?, offlineHours: number? },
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

-- Modèles IA : un seul est équipé à la fois ; il enrichit les jeux créés par l'Assistant.
--   rich      : multiplie les plateformes et les objets (dans les limites de MechanicRegistry)
--   surprises : pouvoirs en plus, chacun au-dessus d'un trampoline
--   decor     : densité du décor autour du parcours (0 = aucun)
--   mechanics : mécaniques ajoutées quand le jeu s'y prête
Catalog.Models = {
	{
		id = "ModelPixie",
		name = "Pixie",
		tier = 1,
		price = 0,
		level = 1,
		description = "L'IA de départ : simple et efficace.",
		perks = { "Jeux de base" },
		boost = { rich = 1, surprises = 0, decor = 0 },
	},
	{
		id = "ModelNova",
		name = "Nova",
		tier = 2,
		price = 300,
		level = 1,
		description = "Des jeux plus longs, avec un premier décor.",
		perks = { "+30 % d'objets", "Carte plus longue", "1 bonus surprise", "Décor léger" },
		boost = { rich = 1.3, surprises = 1, decor = 1, mapSize = 150 },
	},
	{
		id = "ModelAtlas",
		name = "Atlas",
		tier = 3,
		price = 1500,
		level = 2,
		description = "Pense aux joueurs : le parcours a ses points de contrôle.",
		perks = { "+60 % d'objets", "Points de contrôle", "2 bonus surprises", "Décor soigné" },
		boost = { rich = 1.6, surprises = 2, decor = 2, mapSize = 150, mechanics = { "Checkpoints" } },
	},
	{
		id = "ModelOrion",
		name = "Orion",
		tier = 4,
		price = 6000,
		level = 4,
		description = "Des jeux à rejouer pour battre son record.",
		perks = { "Objets ×2", "Points de contrôle et chrono", "3 bonus surprises", "Décor riche" },
		boost = { rich = 2, surprises = 3, decor = 3, mapSize = 150, mechanics = { "Checkpoints", "Timer" } },
	},
	{
		id = "ModelZenith",
		name = "Zénith",
		tier = 5,
		price = 18000,
		level = 6,
		description = "La meilleure IA de la ville.",
		perks = { "Objets ×2,5", "Points de contrôle et chrono", "4 bonus surprises", "Décor spectaculaire" },
		boost = { rich = 2.5, surprises = 4, decor = 4, mapSize = 150, mechanics = { "Checkpoints", "Timer" } },
	},
} :: { Model }

-- Matériel : effets.visits s'ajoute aux visites de tous les jeux du studio (le meilleur PC compte,
-- les composants s'additionnent) ; effets.offlineHours allonge les gains pendant l'absence.
Catalog.Hardware = {
	{
		id = "PCStarter",
		name = "PC Starter",
		kind = "PC",
		tier = 1,
		price = 0,
		description = "Équipement débutant.",
		effects = { visits = 0 },
	},
	{
		id = "PCAdvanced",
		name = "PC Advanced",
		kind = "PC",
		tier = 2,
		price = 1500,
		description = "Équipement intermédiaire.",
		effects = { visits = 0.05 },
	},
	{
		id = "PCProfessional",
		name = "PC Professional",
		kind = "PC",
		tier = 3,
		price = 4000,
		description = "Équipement avancé.",
		effects = { visits = 0.10 },
	},
	{
		id = "PCUltimate",
		name = "PC Ultimate",
		kind = "PC",
		tier = 4,
		price = 9000,
		description = "Équipement haut de gamme.",
		effects = { visits = 0.15 },
	},
	{
		id = "AISupercomputer",
		name = "AI Supercomputer",
		kind = "PC",
		tier = 5,
		price = 20000,
		description = "Équipement ultime.",
		effects = { visits = 0.20 },
	},
	{
		id = "ProMouse",
		name = "Souris pro",
		kind = "Mouse",
		tier = 1,
		price = 120,
		description = "Précision accrue.",
		effects = { visits = 0.01 },
	},
	{
		id = "MechKeyboard",
		name = "Clavier mécanique",
		kind = "Keyboard",
		tier = 1,
		price = 150,
		description = "Frappe rapide.",
		effects = { visits = 0.01 },
	},
	{
		id = "Monitor4K",
		name = "Écran 4K",
		kind = "Monitor",
		tier = 2,
		price = 400,
		description = "Des jeux plus nets.",
		effects = { visits = 0.02 },
	},
	{
		id = "LiquidCooling",
		name = "Refroidissement liquide",
		kind = "Cooling",
		tier = 2,
		price = 800,
		description = "Le PC reste au frais.",
		effects = { visits = 0.03 },
	},
	{
		id = "CPUQuantum",
		name = "Processeur Quantum",
		kind = "CPU",
		tier = 3,
		price = 2200,
		description = "Des parties plus fluides.",
		effects = { visits = 0.05 },
	},
	{
		id = "GPUNova",
		name = "Carte graphique Volta",
		kind = "GPU",
		tier = 3,
		price = 2500,
		description = "De plus belles images.",
		effects = { visits = 0.06 },
	},
	{
		id = "ServerRack",
		name = "Serveur de studio",
		kind = "Server",
		tier = 4,
		price = 6000,
		description = "Tes jeux tournent même sans toi.",
		effects = { offlineHours = 4 },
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

-- Menus des stands (AI_CORE_Stands). `vendor` : vendeur du Market, `line` : ce qu'il dit.
-- `app` : le stand ouvre directement cette application (AppRegistry).
Catalog.Stands = {
	models = {
		title = "Modèles IA",
		vendor = "NEXUS",
		line = "Une meilleure IA crée des jeux plus riches. Équipe-la, puis va créer au PC !",
	},
	hardware = {
		title = "Matériel",
		vendor = "VOLT",
		line = "Un bon équipement attire plus de visites sur tous les jeux du studio.",
	},
	themes = {
		title = "Décors",
		vendor = "MODELA",
		line = "Achète un décor, puis demande-le à l'Assistant quand tu crées un jeu au PC.",
	},
	business = {
		title = "Business Center",
		vendor = "OTTO",
		line = "Choisis un jeu, regarde ses chiffres et lance une pub.",
	},
	store = { title = "Jeux", vendor = "ARIA", app = "store" },
	publish = { title = "BloxHub", vendor = "PIXEL", app = "bloxhub" },
	missions = { title = "Progrès", vendor = "ATLAS", app = "progres" },
}

function Catalog.findModel(id: string?): Model?
	for _, m in ipairs(Catalog.Models) do
		if m.id == id then
			return m
		end
	end
	return nil
end

-- modèle équipé d'un profil ; Pixie si aucun, inconnu ou pas acheté
function Catalog.modelOf(profile: any): Model
	local model = type(profile) == "table" and Catalog.findModel(profile.model)
	if model and (model.price == 0 or (type(profile.purchases) == "table" and profile.purchases[model.id] == true)) then
		return model
	end
	return Catalog.Models[1]
end

-- bonus des composants achetés (sans le PC, compté à part) : visites en plus, heures hors ligne en plus
function Catalog.componentBonus(purchases: any): (number, number)
	local visits, hours = 0, 0
	for _, h in ipairs(Catalog.Hardware) do
		if h.kind ~= "PC" and type(purchases) == "table" and purchases[h.id] == true then
			visits += h.effects.visits or 0
			hours += h.effects.offlineHours or 0
		end
	end
	return visits, hours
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

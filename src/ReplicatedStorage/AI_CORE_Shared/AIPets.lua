--!strict
--[[
	AIPets — compagnons des modèles IA : l'IA équipée suit le joueur, avec des effets selon son rang.

		AIPets.of(modelId)  -> Pet? (clé du modèle 3D, couleurs, effets, textes)
		AIPets.icon(modelId) -> nom du logo (UITheme.Logos)
	Formes 3D : AIPetParts (Blender). Affichage : AI_CORE_Pets.client. Le serveur publie seulement
	l'IA équipée dans l'attribut ATTRIBUTE du joueur (BloxHubService).
]]

export type Fx = {
	glow: number, -- diamètre de l'aura, en studs
	light: number, -- portée de la lumière
	sparkles: number, -- étincelles par seconde
	codeEvery: number, -- secondes entre deux lignes de code
	tokenEvery: number, -- secondes entre deux gerbes de tokens
	tokens: number, -- tokens par gerbe
	orbit: number, -- tokens qui tournent autour
	rings: number, -- anneaux de code
	trail: boolean, -- traînée lumineuse
	pillar: boolean, -- colonne de lumière et ondes de choc
}
export type Pet = {
	key: string,
	scale: number,
	color: Color3,
	color2: Color3,
	fx: Fx,
	code: { string },
	tokens: { string },
}

local AIPets = {}

AIPets.ATTRIBUTE = "AIC_Model"
AIPets.FOLDER = "AI_CORE_Pets" -- ReplicatedStorage : modèles 3D chargés par le serveur

local PETS: { [string]: Pet } = {
	ModelPixie = {
		key = "pixie",
		scale = 0.62,
		color = Color3.fromRGB(60, 220, 255),
		color2 = Color3.fromRGB(170, 245, 255),
		fx = {
			glow = 3.2,
			light = 7,
			sparkles = 3,
			codeEvery = 4,
			tokenEvery = 5,
			tokens = 1,
			orbit = 0,
			rings = 0,
			trail = false,
			pillar = false,
		},
		code = { 'print("salut")', "x = 1", "0101", "-- je débute" },
		tokens = { "0", "1", "ok", "a" },
	},
	ModelNova = {
		key = "nova",
		scale = 0.68,
		color = Color3.fromRGB(255, 150, 30),
		color2 = Color3.fromRGB(255, 225, 90),
		fx = {
			glow = 3.8,
			light = 9,
			sparkles = 8,
			codeEvery = 2.4,
			tokenEvery = 2.8,
			tokens = 2,
			orbit = 0,
			rings = 0,
			trail = true,
			pillar = false,
		},
		code = { "vitesse = 2", "créer(étoile)", "for i = 1, 10 do", "bonus += 1", "go()" },
		tokens = { "no", "va", "+1", "jeu", "go" },
	},
	ModelAtlas = {
		key = "atlas",
		scale = 0.74,
		color = Color3.fromRGB(50, 140, 255),
		color2 = Color3.fromRGB(110, 235, 255),
		fx = {
			glow = 4.4,
			light = 11,
			sparkles = 12,
			codeEvery = 1.5,
			tokenEvery = 2,
			tokens = 3,
			orbit = 3,
			rings = 1,
			trail = true,
			pillar = false,
		},
		code = {
			"monde = carte(150)",
			"if joueur.tombe then",
			"point_de_contrôle(3)",
			"local ia = Atlas",
			"while vrai do",
			"terrain:générer()",
		},
		tokens = { "mon", "de", "{ }", "map", "xyz", "if" },
	},
	ModelOrion = {
		key = "orion",
		scale = 0.78,
		color = Color3.fromRGB(255, 70, 190),
		color2 = Color3.fromRGB(190, 120, 255),
		fx = {
			glow = 5,
			light = 13,
			sparkles = 18,
			codeEvery = 0.9,
			tokenEvery = 1.4,
			tokens = 4,
			orbit = 5,
			rings = 2,
			trail = true,
			pillar = false,
		},
		code = {
			"étoiles = 3",
			"chrono:battre(record)",
			"return idée * 2",
			"galaxie[i] = planète",
			"async créer(jeu)",
			"score = max(score, 999)",
			"local plan = penser(9)",
		},
		tokens = { "or", "ion", "=>", "async", "★", "x2", "λ" },
	},
	ModelZenith = {
		key = "zenith",
		scale = 0.84,
		color = Color3.fromRGB(255, 196, 50),
		color2 = Color3.fromRGB(255, 248, 210),
		fx = {
			glow = 5.6,
			light = 16,
			sparkles = 26,
			codeEvery = 0.55,
			tokenEvery = 0.9,
			tokens = 6,
			orbit = 8,
			rings = 3,
			trail = true,
			pillar = true,
		},
		code = {
			"univers = créer(∞)",
			"ia.niveau = MAX",
			"légende:éveiller()",
			"for monde in mondes do",
			"return chef_d_œuvre",
			"couronne.brille = vrai",
			"jeu = parfait(idée)",
			"tokens += 1 000 000",
		},
		tokens = { "zé", "nith", "∞", "MAX", "{ia}", "x2,5", "★", "GG" },
	},
}

function AIPets.of(modelId: any): Pet?
	return type(modelId) == "string" and PETS[modelId] or nil
end

function AIPets.icon(modelId: any): string?
	local pet = AIPets.of(modelId)
	return pet and "ia_" .. pet.key or nil
end

return AIPets

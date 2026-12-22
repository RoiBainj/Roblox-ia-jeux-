--!strict
--[[
	AIProfiles — données statiques des profils IA.

	IMPORTANT : tous ces profils sont SIMULÉS (simulated = true). Ce sont des jeux de statistiques
	et de spécialités utilisés pour choisir une stratégie de planification. Aucun modèle GPT,
	Claude, Gemini ou Grok n'est appelé. Un profil n'est "connecté" que si ProviderManager a un
	fournisseur réel enregistré et activé pour son id.
]]

local profiles = {
	{
		id = "gpt",
		name = "GPT (simulé)",
		description = "Profil simulé orienté programmation, logique et analyse.",
		specialties = { "Programming", "Analysis" },
		stats = { Programming = 9, Creativity = 6, GameDesign = 6, Analysis = 8, Innovation = 5, Randomness = 3 },
		level = 1,
		experience = 0,
		skills = { "logic", "scripting", "analysis" },
		evolutions = {},
		simulated = true,
	},
	{
		id = "claude",
		name = "Claude (simulé)",
		description = "Profil simulé orienté architecture, cohérence et conception logicielle.",
		specialties = { "Analysis", "GameDesign" },
		stats = { Programming = 8, Creativity = 6, GameDesign = 8, Analysis = 9, Innovation = 5, Randomness = 2 },
		level = 1,
		experience = 0,
		skills = { "architecture", "consistency", "design" },
		evolutions = {},
		simulated = true,
	},
	{
		id = "gemini",
		name = "Gemini (simulé)",
		description = "Profil simulé polyvalent, conception et analyse.",
		specialties = { "GameDesign", "Analysis" },
		stats = { Programming = 7, Creativity = 7, GameDesign = 8, Analysis = 7, Innovation = 6, Randomness = 4 },
		level = 1,
		experience = 0,
		skills = { "versatility", "design", "analysis" },
		evolutions = {},
		simulated = true,
	},
	{
		id = "grok",
		name = "Grok (simulé)",
		description = "Profil simulé orienté créativité, idées originales et expérimentation.",
		specialties = { "Creativity", "Innovation" },
		stats = { Programming = 6, Creativity = 9, GameDesign = 7, Analysis = 5, Innovation = 9, Randomness = 7 },
		level = 1,
		experience = 0,
		skills = { "ideation", "originality" },
		evolutions = {},
		simulated = true,
	},
	{
		id = "nova",
		name = "Nova AI (simulé)",
		description = "Profil interne simulé dédié à l'expérimentation et à l'évolution.",
		specialties = { "Innovation", "Randomness" },
		stats = { Programming = 6, Creativity = 8, GameDesign = 6, Analysis = 6, Innovation = 8, Randomness = 9 },
		level = 1,
		experience = 0,
		skills = { "experimentation" },
		evolutions = {},
		simulated = true,
	},
}

return profiles

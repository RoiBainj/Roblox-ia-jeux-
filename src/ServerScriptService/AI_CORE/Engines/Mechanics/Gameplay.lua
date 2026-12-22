--!nonstrict
--[[
	Gameplay — mécaniques de rythme de partie (version 0.3.0).

	Toutes trois ont un builder (Engines/Builders/<id>) et des règles dans le runtime pré-écrit
	(Runtime/AdventureRuntime) : elles sont donc réellement construites et jouables.
	  - Checkpoints : points de contrôle posés sur les plateformes ; après une mort, le joueur
	                  réapparaît sur le dernier atteint.
	  - Timer       : chrono de la partie (départ -> arrivée), meilleur temps de la session,
	                  temps cible optionnel (parSeconds, 0 = aucun).
	  - Lives       : nombre de vies ; à zéro, la partie recommence depuis le départ.
]]

local function p(min, max, default)
	return { type = "number", min = min, max = max, default = default, integer = true }
end

local function def(id, name, description, deps, params, keywords, events)
	return {
		id = id,
		name = name,
		description = description,
		version = "1.0.0",
		params = params,
		dependencies = deps,
		builder = "Builders." .. id,
		events = events,
		tests = { id .. ":Structure" },
		status = "Implemented",
		keywords = keywords,
	}
end

return {
	def(
		"Checkpoints",
		"Points de contrôle",
		"Réapparition sur le dernier point de contrôle atteint.",
		{ "Parkour" },
		{ count = p(1, 10, 3) },
		{ "checkpoint*", "point de controle", "points de controle", "drapeau", "flag", "respawn" },
		{ "CheckpointReached" }
	),
	def(
		"Timer",
		"Chrono",
		"Chronomètre la partie et garde le meilleur temps.",
		{ "Progression" },
		{ parSeconds = p(0, 900, 0) },
		{ "chrono*", "timer", "speedrun*", "minuteur", "contre la montre", "meilleur temps", "record" },
		{ "RunFinished" }
	),
	def(
		"Lives",
		"Vies",
		"Nombre de vies limité ; à zéro, retour au départ.",
		{ "Progression" },
		{ lives = p(1, 10, 3) },
		{ "vie", "lives", "life", "coeur", "heart" },
		{ "LifeLost", "RunReset" }
	),
}

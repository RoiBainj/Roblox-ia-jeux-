--!strict
--[[
	Config — réglages par défaut. Aucun secret, aucune clé d'API.
	Core.new(dependencies, config) fusionne une table partielle par-dessus ces valeurs.
]]

local Config = {
	-- Demandes
	MinPromptLength = 3,
	MaxPromptLength = 1000,
	MaxActiveRequestsPerUser = 1,
	DuplicateWindowSeconds = 15,
	MaxRequestDurationSeconds = 120, -- au-delà, une demande Running est marquée Failed (TIMEOUT)
	FinishedRequestTTLSeconds = 600, -- durée de conservation en mémoire des demandes terminées
	MaxStoredRequests = 200,

	-- Réseau
	RemoteRateLimit = { Capacity = 5, RefillPerSecond = 0.5 },
	RestrictToAllowList = false, -- tout le monde crée ; si true : créateur du jeu / Studio / AllowedUserIds seulement
	AllowedUserIds = {} :: { number },

	-- Génération
	MaxMechanicsPerPlan = 12,
	GeneratedContainerName = "AI_CORE_Generated",

	-- Sauvegarde
	DataStoreName = "AI_CORE_Projects_v1",
	MaxSaveBytes = 3000000, -- marge sous la limite de 4 Mo par clé
	MaxStoredVersions = 10,
	SaveRetries = 3,
	SaveRetryDelaySeconds = 1,

	-- Conversations (une conversation = un jeu)
	MaxConversations = 20, -- par joueur ; les plus anciennes sont supprimées
	MaxConversationTurns = 60, -- messages affichés conservés par conversation
	MaxBriefMessages = 30, -- messages du joueur utilisés pour reconstruire la demande

	-- Hub : place centrale + une base (studio + terrain de jeu) par joueur
	HubEnabled = true,
	HubBaseCount = 12, -- nombre de bases (donc de créateurs simultanés) sur un serveur
	HubPlotSize = 160, -- côté du terrain où le jeu du joueur est construit (studs)
	HubMaxMapSize = 150, -- taille de carte maximale dans une base (marge de 5 studs de chaque côté)
	HubAutoAssign = false, -- true : base attribuée d'office à l'arrivée (sinon : fonder / rejoindre)
	StudioMaxMembers = 4, -- personnes par studio, directeur compris

	-- BloxHub : visites simulées des jeux publiés et DevBux (BloxHubRules)
	EconomyTickSeconds = 60, -- intervalle de simulation (mettre 10 pour tester, puis remettre 60)

	-- Store de jeux
	StoreZoneCount = 8, -- jeux du store ouverts en même temps sur un serveur
	StoreRefreshSeconds = 60, -- envoi et relecture du catalogue commun

	-- Jeux générés : guidage et retours (côté client, local au joueur)
	BriefSeconds = 3, -- carte du but à l'entrée d'un jeu : ni danger ni chrono pendant ce temps
	GuideBeamEnabled = true, -- trait lumineux vers le prochain objectif ; false pour le test d'onboarding à l'aveugle
	GameFXEnabled = true, -- objets qui flottent, éclats au ramassage, flash de point de contrôle, sons de jeu

	-- Profils : si true, un petit bruit lié à la stat Randomness est ajouté (non déterministe)
	ProfileJitter = false,

	-- Outils
	RunTestsOnStart = false, -- à activer manuellement dans Studio
}

return Config

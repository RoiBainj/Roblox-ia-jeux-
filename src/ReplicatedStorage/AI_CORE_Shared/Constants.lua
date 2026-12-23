--!strict
--[[
	Constants — valeurs fixes partagées client/serveur (aucun secret ici).
]]

local Constants = {
	ENGINE_NAME = "AI_CORE",
	ENGINE_VERSION = "0.4.0",

	Modes = {
		CompleteGame = "CompleteGame",
		CustomMechanic = "CustomMechanic",
	},

	RequestState = {
		Pending = "Pending",
		Running = "Running",
		Completed = "Completed",
		Failed = "Failed",
		NeedsReview = "NeedsReview",
		Cancelled = "Cancelled",
	},

	StepStatus = {
		Pending = "Pending",
		Running = "Running",
		Completed = "Completed",
		Failed = "Failed",
		NeedsReview = "NeedsReview",
	},

	MechanicStatus = {
		Implemented = "Implemented", -- un builder réel existe et est enregistré
		Experimental = "Experimental", -- proposé par l'InnovationEngine, non construit
		Planned = "Planned", -- défini mais pas encore programmé
		Disabled = "Disabled",
	},

	Complexity = {
		Simple = "Simple",
		Medium = "Medium",
		Complex = "Complex",
	},

	ErrorCode = {
		InvalidPlayer = "INVALID_PLAYER",
		InvalidPrompt = "INVALID_PROMPT",
		PromptEmpty = "PROMPT_EMPTY",
		PromptTooLong = "PROMPT_TOO_LONG",
		InvalidMode = "INVALID_MODE",
		DuplicateRequest = "DUPLICATE_REQUEST",
		TooManyRequests = "TOO_MANY_REQUESTS",
		NotAuthorized = "NOT_AUTHORIZED",
		RequestNotFound = "REQUEST_NOT_FOUND",
		InvalidTransition = "INVALID_TRANSITION",
		NotInitialized = "NOT_INITIALIZED",
		ModuleMissing = "MODULE_MISSING",
		ModuleInvalid = "MODULE_INVALID",
		DependencyMissing = "DEPENDENCY_MISSING",
		DependencyCycle = "DEPENDENCY_CYCLE",
		StepFailed = "STEP_FAILED",
		StepException = "STEP_EXCEPTION",
		StepInvalidResult = "STEP_INVALID_RESULT",
		Timeout = "TIMEOUT",
		Cancelled = "CANCELLED",
		ResumeUnsafe = "RESUME_UNSAFE",
		MechanicInvalid = "MECHANIC_INVALID",
		MechanicDuplicate = "MECHANIC_DUPLICATE",
		ParamInvalid = "PARAM_INVALID",
		BuildFailed = "BUILD_FAILED",
		QualityFailed = "QUALITY_FAILED",
		RepairFailed = "REPAIR_FAILED",
		SaveFailed = "SAVE_FAILED",
		SaveQuota = "SAVE_QUOTA",
		SaveTooLarge = "SAVE_TOO_LARGE",
		LoadFailed = "LOAD_FAILED",
		ConversationNotFound = "CONVERSATION_NOT_FOUND",
		RateLimited = "RATE_LIMITED",
		Malformed = "MALFORMED_REQUEST",
		Internal = "INTERNAL",
	},

	-- Noms des objets réseau (créés par RemoteManager côté serveur).
	Remotes = {
		Folder = "AI_CORE_Remotes",
		Request = "AI_Request", -- client -> serveur
		Update = "AI_Update", -- serveur -> client
	},

	Tags = {
		Hazard = "AIC_Hazard",
		Platform = "AIC_Platform",
		Collectible = "AIC_Collectible",
		Goal = "AIC_Goal",
		Checkpoint = "AIC_Checkpoint",
		Bonus = "AIC_Bonus", -- étoiles bonus (Engines/Extras)
		PowerUp = "AIC_PowerUp",
		JumpPad = "AIC_JumpPad",
	},

	-- Noms d'attributs posés sur les joueurs par le runtime d'aventure (lus par le HUD).
	PlayerAttr = {
		Collected = "AIC_Collected",
		Required = "AIC_Required",
		Won = "AIC_Won",
		Objective = "AIC_Objective",
		Taken = "AIC_Taken", -- indices des objets déjà ramassés par CE joueur ("1,4,7")
		Checkpoint = "AIC_Checkpoint", -- numéro du dernier point de contrôle atteint (0 = aucun)
		CheckpointTotal = "AIC_CheckpointTotal",
		Lives = "AIC_Lives", -- vies restantes (absent = vies illimitées)
		MaxLives = "AIC_MaxLives",
		RunStart = "AIC_RunStart", -- workspace:GetServerTimeNow() au début de la partie (chrono)
		FinishTime = "AIC_FinishTime", -- secondes, posé à la victoire si le chrono est actif
		BestTime = "AIC_BestTime",
		ParSeconds = "AIC_ParSeconds", -- temps cible (0 = aucun)
		Theme = "AIC_Theme",
		Title = "AIC_Title", -- nom du jeu en cours
		Brief = "AIC_Brief", -- carte du but : heure du serveur où elle se ferme seule (absent = fermée)
		Own = "AIC_Own", -- true : ce joueur est le créateur du jeu en cours
		Editing = "AIC_Editing", -- true : le créateur modifie son jeu, il est à l'abri au départ
		Score = "AIC_Score",
		Combo = "AIC_Combo", -- multiplicateur en cours (1 = aucun)
		Bonus = "AIC_BonusTaken", -- étoiles bonus trouvées ("1,3")
		BonusTotal = "AIC_BonusTotal",
		Powers = "AIC_Powers", -- pouvoirs actifs ("Speed=1234.5;Shield=0") : fin, 0 = sans durée
		PowersTaken = "AIC_PowersTaken", -- pouvoirs déjà pris, en attente de retour ("2")
		Status = "AIC_Status", -- suivi du genre (« Vague 2 / 3   ⚔️ 4 / 14 »), écrit par GameModes
		Lava = "AIC_Lava", -- lave qui monte : "début;vitesse;base;montée;x;z;taille"
		Game = "AIC_Game", -- nom du conteneur du jeu en cours
		Money = "AIC_Money",
		Owned = "AIC_Owned", -- améliorations achetées dans ce jeu ("1,3")
		Banner = "AIC_Banner", -- consigne du moment ("genre|texte"), écrite par Runtime/Modes
		Target = "AIC_Target", -- Vector3 : où le guide lumineux doit mener (prioritaire)
		Plots = "AIC_Plots", -- potager : "parcelle:planté à:durée:niveau;..."
		Pets = "AIC_Pets", -- animaux qui suivent le joueur ("Dragon,Chat")
		Toast = "AIC_Toast", -- court message affiché par le HUD ("texte|horodatage")
	},
}

return Constants

--!nonstrict
--[[
	RemoteManager — seule porte d'entrée réseau du AI CORE.

	Principes :
	  - le serveur décide : le client envoie une ACTION et des paramètres simples, jamais de code ;
	  - chaque appel est validé (type, taille, format) puis limité en fréquence par joueur ;
	  - la propriété d'une demande est vérifiée par le Core (GetOwned) ;
	  - le client ne reçoit que des vues publiques (jamais de contexte d'erreur ni de données internes).

	Protocole (RemoteEvent "AI_Request", client -> serveur) : FireServer(action, payload)
		"Generate" { prompt = string, mode = string }
		"Cancel"   { requestId = string }
		"Status"   { requestId = string }
		"Resume"   { requestId = string }
		"Chat"      { message = string, mode = string, conversationId? = string }   conversation par jeu
		"ListChats" {}
		"LoadChat"  { conversationId = string }
		"Catalog"   {}                       mécaniques (statut réel) et décors
		"Restart"   {}                       « Rejouer » : relance SA partie (tout joueur, pas d'accès au AI CORE requis)
		"LeaveGame" {}                       quitte le jeu en cours, retour devant son studio (tout joueur)
	Réponses (RemoteEvent "AI_Update", serveur -> client) : une table
		{ type = "Accepted" | "Status" | "Error" | "ChatReply" | "ChatList" | "ChatHistory" | "Catalog" | "Restarted", ... }
		Le résumé de fin de génération arrive en direct : ChatReply { action = "result", added = { turn } }.

	API :
		RemoteManager.new({ config, errors, core, parent?, players?, clock?, canUse? })
		:Init()
		:Handle(player, action, payload) -> (true) | (false, ErrorRecord)    (testable sans réseau)
		:Destroy()
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode

local ACTIONS = {
	Generate = true,
	Cancel = true,
	Status = true,
	Resume = true,
	Chat = true,
	ListChats = true,
	LoadChat = true,
	Catalog = true,
	Restart = true,
	LeaveGame = true,
}

local RemoteManager = {}
RemoteManager.__index = RemoteManager

function RemoteManager.new(deps)
	assert(
		type(deps) == "table" and deps.config and deps.errors and deps.core,
		"RemoteManager.new: dépendances manquantes"
	)
	return setmetatable({
		_config = deps.config,
		_errors = deps.errors,
		_core = deps.core,
		_parent = deps.parent or ReplicatedStorage,
		_clock = deps.clock or os.clock,
		_canUse = deps.canUse,
		_isStudio = deps.isStudio == nil and RunService:IsStudio() or deps.isStudio == true,
		_buckets = {}, -- [userId] = { tokens, last }
		_connections = {},
		_remotes = nil,
		_players = {}, -- [userId] = Player (pour répondre)
	}, RemoteManager)
end

function RemoteManager:_err(code, message)
	return self._errors:Create(code, message, "RemoteManager")
end

-- Autorisation d'usage : Studio, créateur du jeu, ou liste blanche (si RestrictToAllowList).
function RemoteManager:CanUse(player)
	if self._canUse then
		return self._canUse(player) == true
	end
	if not self._config.RestrictToAllowList then
		return true
	end
	if self._isStudio then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	return table.find(self._config.AllowedUserIds, player.UserId) ~= nil
end

-- Seau à jetons par joueur.
function RemoteManager:_allow(userId)
	local rl = self._config.RemoteRateLimit
	local now = self._clock()
	local b = self._buckets[userId]
	if not b then
		b = { tokens = rl.Capacity, last = now }
		self._buckets[userId] = b
	end
	b.tokens = math.min(rl.Capacity, b.tokens + (now - b.last) * rl.RefillPerSecond)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local function validChatId(id)
	return type(id) == "string" and #id >= 4 and #id <= 64 and id:match("^[%w%-_]+$") ~= nil
end

local function validRequestId(id)
	return type(id) == "string" and #id >= 8 and #id <= 64 and id:match("^[%w%-]+$") ~= nil
end

function RemoteManager:_send(player, data)
	if self._remotes and self._remotes.update and player and player.Parent then
		self._remotes.update:FireClient(player, data)
	end
end

function RemoteManager:_startAsync(player, requestId)
	task.spawn(function()
		local _, runErr = self._core:StartRequest(requestId, player)
		if runErr then
			self:_send(player, { type = "Error", code = runErr.code, message = runErr.message })
		end
	end)
end

function RemoteManager:Handle(player, action, payload)
	if typeof(player) ~= "Instance" and type(player) ~= "table" then
		return false, self:_err(Code.InvalidPlayer, "Joueur invalide.")
	end
	if type(player.UserId) ~= "number" then
		return false, self:_err(Code.InvalidPlayer, "Joueur invalide.")
	end
	if not self:_allow(player.UserId) then
		return false, self:_err(Code.RateLimited, "Trop de requêtes, patiente un instant.")
	end
	if type(action) ~= "string" or not ACTIONS[action] then
		return false, self:_err(Code.Malformed, "Action inconnue.")
	end
	if type(payload) ~= "table" then
		return false, self:_err(Code.Malformed, "Charge utile invalide.")
	end
	-- « Rejouer » est une action de JEU : elle ne touche que la partie du joueur qui la demande
	if action == "Restart" then
		local count, err = self._core:RestartRun(player)
		if count == nil then
			return false, err
		end
		self:_send(player, { type = "Restarted", ok = count > 0 })
		return true
	end
	if action == "LeaveGame" then
		local ok, err = self._core:LeaveGame(player)
		if not ok then
			return false, err
		end
		self:_send(player, { type = "LeftGame" })
		return true
	end
	if not self:CanUse(player) then
		return false, self:_err(Code.NotAuthorized, "Tu n'as pas accès au AI CORE.")
	end

	if action == "Catalog" then
		local catalog, err = self._core:GetCatalog()
		if not catalog then
			return false, err
		end
		self:_send(player, { type = "Catalog", catalog = catalog })
		return true
	end

	if action == "Generate" then
		local prompt, mode = payload.prompt, payload.mode
		if type(prompt) ~= "string" or #prompt > self._config.MaxPromptLength * 4 then
			return false, self:_err(Code.InvalidPrompt, "Prompt invalide.")
		end
		if type(mode) ~= "string" or #mode > 32 then
			return false, self:_err(Code.InvalidMode, "Mode invalide.")
		end
		local created, err = self._core:CreateRequest(player, prompt, mode)
		if not created then
			return false, err
		end
		self._players[player.UserId] = player
		self:_send(player, { type = "Accepted", requestId = created.id })
		self:_startAsync(player, created.id)
		return true
	end

	if action == "Chat" then
		local message, mode, chatId = payload.message, payload.mode, payload.conversationId
		if type(message) ~= "string" or #message > self._config.MaxPromptLength * 4 then
			return false, self:_err(Code.InvalidPrompt, "Message invalide.")
		end
		if type(mode) ~= "string" or #mode > 32 then
			return false, self:_err(Code.InvalidMode, "Mode invalide.")
		end
		if chatId ~= nil and not validChatId(chatId) then
			return false, self:_err(Code.Malformed, "conversationId invalide.")
		end
		local reply, err = self._core:Chat(player, message, chatId, mode)
		if not reply then
			return false, err
		end
		self._players[player.UserId] = player
		self:_send(player, {
			type = "ChatReply",
			conversationId = reply.conversationId,
			title = reply.title,
			added = reply.added,
			action = reply.action,
			error = reply.error,
		})
		if reply.requestId then
			self:_send(player, { type = "Accepted", requestId = reply.requestId })
			self:_startAsync(player, reply.requestId)
		end
		return true
	elseif action == "ListChats" then
		local chats, err = self._core:GetChats(player)
		if not chats then
			return false, err
		end
		self:_send(player, { type = "ChatList", chats = chats })
		return true
	elseif action == "LoadChat" then
		if not validChatId(payload.conversationId) then
			return false, self:_err(Code.Malformed, "conversationId invalide.")
		end
		local chat, err = self._core:GetChat(player, payload.conversationId)
		if not chat then
			return false, err
		end
		self:_send(player, { type = "ChatHistory", chat = chat })
		return true
	end

	-- Cancel / Status / Resume : requestId obligatoire
	if not validRequestId(payload.requestId) then
		return false, self:_err(Code.Malformed, "requestId invalide.")
	end
	if action == "Cancel" then
		local ok, err = self._core:CancelRequest(payload.requestId, player)
		if not ok then
			return false, err
		end
		return true
	elseif action == "Status" then
		local status, err = self._core:GetStatus(payload.requestId, player)
		if not status then
			return false, err
		end
		self:_send(player, { type = "Status", status = status })
		return true
	else -- Resume
		task.spawn(function()
			local _, runErr = self._core:ResumeRequest(payload.requestId, player)
			if runErr then
				self:_send(player, { type = "Error", code = runErr.code, message = runErr.message })
			end
		end)
		return true
	end
end

function RemoteManager:Init()
	local folder = self._parent:FindFirstChild(Constants.Remotes.Folder)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = Constants.Remotes.Folder
		folder.Parent = self._parent
	end
	local function getOrCreate(name)
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			return existing
		end
		if existing then
			existing:Destroy()
		end
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = folder
		return ev
	end
	self._remotes = {
		folder = folder,
		request = getOrCreate(Constants.Remotes.Request),
		update = getOrCreate(Constants.Remotes.Update),
	}

	table.insert(
		self._connections,
		self._remotes.request.OnServerEvent:Connect(function(player, action, payload)
			local ok, err = self:Handle(player, action, payload)
			if not ok and err then
				self:_send(player, { type = "Error", code = err.code, message = err.message })
			end
		end)
	)

	-- progression poussée vers le propriétaire de la demande
	local players = Players
	local disconnect = self._core:OnProgress(function(userId, status)
		local player = players:GetPlayerByUserId(userId)
		if player then
			self:_send(player, { type = "Status", status = status })
		end
	end)
	table.insert(self._connections, { Disconnect = disconnect })

	-- résumé de fin de génération : ajouté à la conversation et envoyé en direct
	if type(self._core.OnConversation) == "function" then
		local disconnectChat = self._core:OnConversation(function(userId, conversationId, turn)
			local player = players:GetPlayerByUserId(userId)
			if player then
				self:_send(
					player,
					{ type = "ChatReply", conversationId = conversationId, added = { turn }, action = "result" }
				)
			end
		end)
		table.insert(self._connections, { Disconnect = disconnectChat })
	end

	table.insert(
		self._connections,
		Players.PlayerRemoving:Connect(function(player)
			self._buckets[player.UserId] = nil
			self._players[player.UserId] = nil
		end)
	)
end

function RemoteManager:Destroy()
	for _, c in ipairs(self._connections) do
		c:Disconnect()
	end
	table.clear(self._connections)
end

return RemoteManager

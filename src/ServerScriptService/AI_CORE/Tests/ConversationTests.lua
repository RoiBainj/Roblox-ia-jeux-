--!nonstrict
--[[
	ConversationTests — conversation par jeu : lancement immédiat, surprise, modifications, réglages,
	sauvegarde/rechargement, propriété, échec de sauvegarde, validation réseau.
	Exécution : voir docs/AI_CORE_TESTING.md (Tests.RunAll). Faux DataStore en mémoire (aucun accès réel).
]]

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local RemoteManager = require(script.Parent.Parent.Networking.RemoteManager)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local Code = Constants.ErrorCode
local Modes = Constants.Modes
local HAPPY = "Crée un jeu d'aventure avec des plateformes, des pièces à ramasser et une zone d'arrivée"

local function lastAssistant(chat)
	for i = #chat.turns, 1, -1 do
		if chat.turns[i].role == "assistant" then
			return chat.turns[i].text
		end
	end
	return ""
end

return function()
	local h = TestHarness.new("ConversationTests")

	h:test("C1. Une idée vague suffit : la génération part sans question", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2001)
			for _, idea in ipairs({ "un jeu", "zombies", "je ne sais pas trop" }) do
				local reply = env.core:Chat(p, idea, nil, Modes.CompleteGame)
				h.ok(reply, "réponse attendue")
				h.eq(reply.action, "build", idea)
				h.eq(#reply.added, 2, "tour du joueur + annonce du jeu")
				h.ok(reply.requestId, "demande créée")
				env.core:CancelRequest(reply.requestId, p)
			end
		end)
	end)

	h:test("C2. Le bilan et le projet sont liés à la conversation ; « go » refait une version", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2002)
			local first = env.core:Chat(p, HAPPY, nil, Modes.CompleteGame)
			h.eq(first.action, "build")
			h.ok(env.core:StartRequest(first.requestId, p), "pipeline exécuté")
			local chat = env.core:GetChat(p, first.conversationId)
			h.ok(lastAssistant(chat):find("Construit", 1, true), "résumé de construction ajouté à la conversation")
			h.eq(chat.builds, 1)
			h.ok(chat.projectId, "projet lié à la conversation")
			env.advance(60)
			local second = env.core:Chat(p, "go", first.conversationId, Modes.CompleteGame)
			h.eq(second.action, "build")
			h.eq(second.prompt, HAPPY, "le « go » n'entre pas dans la demande")
			env.core:CancelRequest(second.requestId, p)
		end)
	end)

	h:test("C3. « Surprends-moi » : l'idée est inventée, montrée et construite", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2003)
			local r = env.core:Chat(p, "Surprends-moi !", nil, Modes.CompleteGame)
			h.eq(r.action, "build")
			h.no(r.prompt:lower():find("surpr", 1, true), "la demande est l'idée inventée : " .. r.prompt)
			h.ok(r.added[2].text:find(r.prompt, 1, true), "l'idée est montrée au joueur")
			h.eq(r.title, r.prompt:sub(1, 40), "titre de la conversation")
			env.core:CancelRequest(r.requestId, p)
		end)
	end)

	h:test("C3b. Retirer un élément : « sans pièces » est compris et annoncé", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2013)
			local r = env.core:Chat(p, "labyrinthe", nil, Modes.CompleteGame)
			env.core:StartRequest(r.requestId, p)
			env.advance(60)
			local m = env.core:Chat(p, "sans pièces", r.conversationId, Modes.CompleteGame)
			h.ok(m.added[2].text:find("Retrait", 1, true), m.added[2].text)
			local request = env.core:StartRequest(m.requestId, p)
			h.no(table.find(request.result.built, "Collectibles"), "objets retirés")
		end)
	end)

	h:test("C4. Modification : nouvelle version du MÊME projet, demande cumulée", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2004)
			local a = env.core:Chat(p, HAPPY .. ", facile et court", nil, Modes.CompleteGame)
			h.eq(a.action, "build", "demande complète : pas de question")
			h.ok(env.core:StartRequest(a.requestId, p))
			local chat1 = env.core:GetChat(p, a.conversationId)
			local projectId = chat1.projectId
			h.ok(projectId)

			env.advance(60)
			local b = env.core:Chat(p, "ajoute 20 pièces en plus", a.conversationId, Modes.CompleteGame)
			h.eq(b.action, "build", "une modification ne déclenche pas de questions")
			h.ok(b.prompt:find(HAPPY, 1, true), "demande précédente conservée")
			h.ok(b.prompt:find("20 pièces", 1, true), "nouveau message ajouté")
			h.ok(env.core:StartRequest(b.requestId, p))
			local chat2 = env.core:GetChat(p, a.conversationId)
			h.eq(chat2.projectId, projectId, "même projet")
			h.eq(chat2.builds, 2)
			local rec = env.deps.SaveManager:LoadProject(2004, projectId)
			h.eq(rec.version, 2, "seconde version du projet")
		end)
	end)

	h:test("C5. Difficulté, durée et quantités changent réellement les réglages", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2005)
			local r =
				env.core:Chat(p, HAPPY .. ", difficile, avec 15 plateformes et 7 pièces", nil, Modes.CompleteGame)
			h.eq(r.action, "build")
			local request = env.core:StartRequest(r.requestId, p)
			h.ok(request)
			local settings = request.result.settings
			h.ok(settings, "réglages exposés dans le résultat")
			h.eq(settings.Parkour.platformCount, 15)
			h.eq(settings.Parkour.maxGap, 6, "difficile = écarts maximum")
			h.eq(settings.Collectibles.count, 7)
			local hazards = 0
			for _, inst in ipairs(env.parent:GetDescendants()) do
				if inst:IsA("BasePart") and inst.Name:sub(1, 7) == "Hazard_" then
					hazards += 1
				end
			end
			h.eq(hazards, 6, "un piège sur deux plateformes au plus : jamais deux de suite")
		end)
	end)

	h:test("C6. Sauvegarde et rechargement d'une conversation passée", function()
		local env1 = TestEnv.new()
		local p = env1.player(2006)
		local a = env1.core:Chat(p, HAPPY .. ", facile", nil, Modes.CompleteGame)
		env1.core:StartRequest(a.requestId, p)
		local store = env1.datastore
		env1.cleanup()

		-- « nouvelle session serveur » : même DataStore, mémoire vide
		TestEnv.with({ dataStoreService = store }, function(env2)
			local list = env2.core:GetChats(p)
			h.eq(#list, 1)
			h.eq(list[1].id, a.conversationId)
			local chat = env2.core:GetChat(p, a.conversationId)
			h.ok(chat and #chat.turns >= 3, "tours rechargés")
			h.ok(chat.projectId)
			local b = env2.core:Chat(p, "ajoute des plateformes", a.conversationId, Modes.CompleteGame)
			h.eq(b.action, "build", "on peut continuer une conversation rechargée")
			h.ok(b.prompt:find(HAPPY, 1, true), "demande reconstruite depuis la sauvegarde")
			env2.core:CancelRequest(b.requestId, p)
		end)
	end)

	h:test("C7. Une conversation n'est visible que par son propriétaire", function()
		TestEnv.with(nil, function(env)
			local a = env.core:Chat(env.player(2007), HAPPY, nil, Modes.CompleteGame)
			local chat, err = env.core:GetChat(env.player(2008), a.conversationId)
			h.eq(chat, nil)
			h.hasCode(err, Code.ConversationNotFound)
			local reply, err2 = env.core:Chat(env.player(2008), "go", a.conversationId, Modes.CompleteGame)
			h.eq(reply, nil)
			h.hasCode(err2, Code.ConversationNotFound)
			h.eq(#env.core:GetChats(env.player(2008)), 0)
		end)
	end)

	h:test("C8. Échec de sauvegarde : la conversation continue et l'erreur est exposée", function()
		local service = TestEnv.fakeDataStoreService({ failSet = true, failUpdate = true })
		TestEnv.with({ dataStoreService = service }, function(env)
			local p = env.player(2009)
			local a = env.core:Chat(p, HAPPY, nil, Modes.CompleteGame)
			h.ok(a, "la conversation fonctionne sans DataStore")
			local ok, err = env.deps.ConversationManager:Persist(2009, a.conversationId)
			h.eq(ok, false)
			h.hasCode(err, Code.SaveFailed)
			local chat = env.core:GetChat(p, a.conversationId)
			h.ok(chat.saveError, "saveError exposé, jamais masqué")
			h.eq(a.action, "build", "la génération part quand même")
			env.core:CancelRequest(a.requestId, p)
		end)
	end)

	h:test("C9. Limite du nombre de conversations conservées", function()
		TestEnv.with(
			{ config = { DuplicateWindowSeconds = 0, SaveRetryDelaySeconds = 0, MaxConversations = 3 } },
			function(env)
				local p = env.player(2010)
				for i = 1, 5 do
					env.advance(10)
					env.core:Chat(p, "jeu numero " .. i .. " avec des plateformes", nil, Modes.CompleteGame)
				end
				h.eq(#env.core:GetChats(p), 3, "au plus MaxConversations")
			end
		)
	end)

	h:test("C10. Réseau : Chat/ListChats/LoadChat validés", function()
		TestEnv.with(nil, function(env)
			local remotes = RemoteManager.new({
				config = env.config,
				errors = env.errors,
				core = env.core,
				canUse = function()
					return true
				end,
				clock = function()
					return 0
				end,
			})
			local p = env.player(2011)
			local ok, err = remotes:Handle(p, "Chat", { message = 42, mode = Modes.CompleteGame })
			h.eq(ok, false)
			h.hasCode(err, Code.InvalidPrompt)
			ok, err =
				remotes:Handle(p, "Chat", { message = "un jeu", mode = Modes.CompleteGame, conversationId = "../x" })
			h.eq(ok, false)
			h.hasCode(err, Code.Malformed)
			ok, err = remotes:Handle(p, "LoadChat", { conversationId = 5 })
			h.eq(ok, false)
			h.hasCode(err, Code.Malformed)
			ok = remotes:Handle(p, "Chat", { message = "un jeu", mode = Modes.CompleteGame })
			h.eq(ok, true)
			ok = remotes:Handle(p, "ListChats", {})
			h.eq(ok, true)
		end)
	end)

	h:test("C11. Message « go » seul sans description : l'assistant choisit une idée", function()
		TestEnv.with(nil, function(env)
			local p = env.player(2012)
			local r = env.core:Chat(p, "go", nil, Modes.CompleteGame)
			h.eq(r.action, "build")
			h.ok(r.added[2].text:find("Mon idée", 1, true), "idée annoncée")
			env.core:CancelRequest(r.requestId, p)
		end)
	end)

	h:test("C12. Identifiants longs (GUID) : clés DataStore ≤ 50 caractères, sauvegarde et rechargement", function()
		TestEnv.with(nil, function(env)
			local guid = "0f8fad5b-d9cb-469f-a165-70867728950e"
			local save = env.deps.SaveManager
			local version, err = save:SaveProject(1234567890, guid, { hello = "monde" }, "Titre")
			h.ok(version, "SaveProject avec un GUID : " .. tostring(err and err.message))
			local rec = save:LoadProject(1234567890, guid)
			h.ok(rec, "LoadProject avec le même GUID")
			local ok, cerr = save:SaveConversation(
				1234567890,
				guid,
				{ title = "t", turns = {}, brief = {}, rounds = 0, builds = 0, createdAt = 1, updatedAt = 1 }
			)
			h.ok(ok, "SaveConversation avec un GUID : " .. tostring(cerr and cerr.message))
			h.ok(save:LoadConversation(1234567890, guid), "LoadConversation avec le même GUID")
		end)
	end)

	h:test("C14. Beaucoup de retouches : la première phrase reste (même nom, même genre)", function()
		TestEnv.with(nil, function(env)
			local conversations = env.deps.ConversationManager
			local first = conversations:Message(2050, "Une tour dans la jungle", nil)
			local reply
			for i = 1, 45 do
				local text = i % 2 == 0 and "plus facile" or ("plus difficile, avec beaucoup d'obstacles numéro " .. i)
				reply = conversations:Message(2050, text, first.conversationId)
			end
			h.eq(reply.prompt:sub(1, 23), "Une tour dans la jungle")
			h.ok(#reply.prompt <= env.config.MaxPromptLength)
			h.ok(reply.prompt:find("numéro 45", 1, true), "la dernière demande aussi")
		end)
	end)

	return h
end

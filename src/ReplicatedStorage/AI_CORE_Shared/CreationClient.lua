--!nonstrict
--[[
	CreationClient — la création vue du client : un seul abonnement au serveur, partagé par tous les
	écrans (arrivée, projets, robot, ville). Le client demande, le serveur décide (CreationNet).

		CreationClient.send(action, payload?)     "Create", "Continue", "Open", "Modify", "Ready", "Edit"…
		CreationClient.publish(page, projectId)   page = { name, icon, description } ; un envoi à la fois
		CreationClient.on(kind, fn)               "State", "Projects", "Building", "Built", "Result",
		                                          "Status" (étapes de la construction, AI_Update),
		                                          "Published" { ok, text? } (réponse à publish)
		                                          "State" est rejoué tout de suite s'il est déjà connu
		CreationClient.state                      dernier état reçu, ou nil
		CreationClient.connected                  le serveur est prêt (une demande faite avant attend son tour)
		CreationClient.last                       { action, payload } : dernière demande de construction
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Constants = require(script.Parent:WaitForChild("Constants"))

local BUILDS = { Create = true, Continue = true, Open = true }

local CreationClient = { state = nil, last = nil, connected = false }

local listeners = {} -- [kind] = { fn }
local remote = nil
local waiting = {} -- demandes faites avant que le serveur soit prêt

local function emit(kind, data)
	if kind == "State" then
		CreationClient.state = data
	end
	for _, fn in ipairs(listeners[kind] or {}) do
		task.spawn(fn, data)
	end
end

function CreationClient.on(kind, fn)
	listeners[kind] = listeners[kind] or {}
	table.insert(listeners[kind], fn)
	if kind == "State" and CreationClient.state then
		task.spawn(fn, CreationClient.state)
	end
end

function CreationClient.send(action, payload)
	if BUILDS[action] then
		CreationClient.last = { action = action, payload = payload or {} }
	end
	if CreationClient.connected then
		remote:FireServer(action, payload)
	else
		table.insert(waiting, { action, payload })
	end
end

-- ------------------------------------------------------------------ publier

local PUBLISH_TIMEOUT = 12 -- secondes : passé ce délai, le joueur peut réessayer
local economy = nil
local publishing = false
local attempt = 0

local function published(ok, text)
	publishing = false
	emit("Published", { ok = ok, text = text })
end

-- renvoie true si une publication est en cours ; "Published" répond toujours
function CreationClient.publish(page, projectId)
	if not publishing and type(page) == "table" then
		publishing = true
		attempt += 1
		local mine = attempt
		if economy then
			economy:FireServer("Publish", {
				name = page.name,
				icon = page.icon,
				description = page.description,
				projectId = projectId,
			})
		end
		task.delay(PUBLISH_TIMEOUT, function()
			if publishing and attempt == mine then
				published(false, "Pas de réponse. Réessaie.")
			end
		end)
	end
	return publishing
end

task.spawn(function()
	economy = ReplicatedStorage:WaitForChild("AI_CORE_Economy", 60)
	if economy then
		economy.OnClientEvent:Connect(function(kind, action, ok, text)
			if kind == "Result" and action == "Publish" then
				published(ok == true, text)
			end
		end)
	end
end)

-- ------------------------------------------------------------------ réseau

task.spawn(function()
	remote = ReplicatedStorage:WaitForChild("AI_CORE_Creation", 60)
	if remote then
		remote.OnClientEvent:Connect(emit)
		CreationClient.connected = true
		remote:FireServer("GetState")
		for _, request in ipairs(waiting) do
			remote:FireServer(request[1], request[2])
		end
	end
end)

task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild(Constants.Remotes.Folder, 60)
	local update = folder and folder:WaitForChild(Constants.Remotes.Update, 60)
	if update then
		update.OnClientEvent:Connect(function(message)
			if type(message) == "table" and message.type == "Status" and type(message.status) == "table" then
				emit("Status", message.status)
			end
		end)
	end
end)

return CreationClient

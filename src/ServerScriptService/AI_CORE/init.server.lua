--!nonstrict
--[[
	AI_CORE — point d'entrée serveur. Assemble, initialise et expose le réseau.
	Ne contient aucune logique métier (voir Core et les moteurs).

	Installation et tests : voir docs/AI_CORE_README.md et docs/AI_CORE_TESTING.md.
]]

local Bootstrap = require(script.Bootstrap)
local RemoteManager = require(script.Networking.RemoteManager)
local Constants = require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("Constants"))

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("Config"))
local HubManager = require(script.World.HubManager)
local PCService = require(script.World.PC.PCService)
local PCNet = require(script.World.PC.PCNet)

-- Hub : place centrale + une base (studio + terrain) par joueur. Chaque jeu est construit dans
-- la base de son créateur.
local hub = Config.HubEnabled and HubManager.new({ config = Config, parent = workspace }) or nil

local built = Bootstrap.build({ hub = hub })
local core = built.core

local ok, errs = core:Initialize()
if not ok then
	for _, e in ipairs(errs) do
		warn(("[AI_CORE] Initialisation impossible : %s — %s"):format(tostring(e.code), tostring(e.message)))
	end
	return
end

-- Sans hub : sol de sécurité (avant la première génération le monde est vide et les joueurs
-- tomberaient dans le vide en boucle). Il est placé sous le sol généré (dessus à y = -0.5).
local Workspace = game:GetService("Workspace")
if hub then
	hub:Start()
	hub.onPlay = function(player, ownerUserId)
		local joined, err = core:JoinGame(player, ownerUserId)
		if not joined and err then
			player:SetAttribute("AIC_Toast", tostring(err.message) .. "|" .. tostring(os.clock()))
		end
	end
	-- PC DevOS : s'asseoir au poste de son studio, tester son jeu, revenir au PC
	local pc = PCService.new({ studios = hub.studios, core = core })
	PCNet.new({ pc = pc }):Init()
elseif not Workspace:FindFirstChild("AI_CORE_Lobby") then
	local lobby = Instance.new("Part")
	lobby.Name = "AI_CORE_Lobby"
	lobby.Anchored = true
	lobby.Size = Vector3.new(200, 1, 200)
	lobby.Position = Vector3.new(0, -1, 0)
	lobby.Color = Color3.fromRGB(120, 120, 130)
	lobby.Material = Enum.Material.Concrete
	lobby.Parent = Workspace
end

local remotes = RemoteManager.new({ config = built.config, errors = built.errors, core = core })
remotes:Init()
print(("[AI_CORE] Prêt (version %s)."):format(Constants.ENGINE_VERSION))

if built.config.RunTestsOnStart and game:GetService("RunService"):IsStudio() then
	task.spawn(function()
		local runner = require(script.Tests.RunAll)
		runner.run()
	end)
end

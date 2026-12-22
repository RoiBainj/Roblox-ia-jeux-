--!nonstrict
--[[
	AdventureRuntime — comportement de jeu PRÉ-ÉCRIT, piloté par les données du jeu généré.

	Le AI CORE ne crée jamais de Script à l'exécution : ce module lit les objets taggés et les
	attributs du container, et applique les règles côté serveur. Le client ne décide de rien.

	Règles (chaque joueur a SA partie) :
	  - Collectible : compté une fois PAR JOUEUR. L'objet reste visible pour les autres ; le HUD du
	                  joueur masque localement ceux qu'il a déjà pris (attribut AIC_Taken).
	  - Hazard      : toucher fait mourir le joueur.
	  - Checkpoint  : mémorise le point de contrôle le plus avancé ; après une mort, le joueur
	                  réapparaît dessus.
	  - Lives       : (si AIC_Lives) chaque mort coûte une vie ; à zéro, la partie recommence
	                  (objets, point de contrôle, chrono) et les vies sont rendues.
	  - Timer       : (si AIC_TimerEnabled) temps entre le début de la partie et la victoire ;
	                  meilleur temps gardé pour la session ; temps cible AIC_ParSeconds (0 = aucun).
	  - Goal        : victoire si collecté >= requis. Sinon, le joueur est informé.
	  - Rejouer     : ResetPlayer(player) relance la partie du joueur et le replace au départ.
	  - Rejoindre / quitter : un joueur joue à UN jeu à la fois. Le créateur (AIC_UserId) rejoint son
	                  jeu au démarrage ; les autres le rejoignent par la dalle « Jouer » de la base
	                  (JoinPlayer) et le quittent avec « Quitter » (LeavePlayer). Sans AIC_UserId
	                  (ancien mode, un seul jeu), tous les joueurs le rejoignent.
	  - Réapparition : après une mort, le joueur revient sur son point de contrôle, sinon sur le
	                  départ du jeu (le point d'apparition Roblox est la place centrale du hub).
	  - Bonus       : 3 étoiles en hauteur ; Pouvoirs : vitesse, aimant, bouclier (Engines/Extras).
	                  Un pouvoir pris revient pour ce joueur après POWER_RETURN secondes.
	  - Score       : chaque objet vaut 10 × le multiplicateur (ramassages rapprochés).
	  - AdventureRuntime.onWin(player, run) : facultatif, appelé à chaque victoire (ProgressService).
	Les compteurs sont exposés en attributs du Player (lus par le HUD).

	API :
		AdventureRuntime.Start(container) -> (stopFunction) | (nil, message)
		AdventureRuntime.ResetPlayer(player) -> nombre de parties relancées
		AdventureRuntime.JoinPlayer(container, player) -> (true) | (false, message)
		AdventureRuntime.LeavePlayer(player) -> boolean
		AdventureRuntime.PlayersIn(container) -> { player }
		AdventureRuntime.GetController(container) -> controller?   (tests : appels directs des règles,
			avec un « joueur » simulé qui n'a besoin que de SetAttribute/GetAttribute)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameFeel = require(Shared:WaitForChild("GameFeel"))
local Rules = require(Shared:WaitForChild("ProgressRules"))
local Attr = Constants.PlayerAttr
local Tags = Constants.Tags

local AdventureRuntime = {}

local active = {} -- liste des contrôleurs démarrés (le plus récent en dernier)
local currentOf = {} -- [player] = contrôleur du jeu auquel il joue (un seul à la fois)

local MAGNET_RADIUS = 5 -- studs : un objet frôlé est ramassé
local MAGNET_BOOST_RADIUS = 16 -- avec le pouvoir Aimant
local POWER_RETURN = 20 -- secondes avant le retour d'un pouvoir déjà pris
local SPEED_FACTOR = 1.6
local SHIELD_GRACE = 2.5 -- secondes sans danger après un choc absorbé
local POWER_RADIUS = 4
local ITEM_SCORE, BONUS_SCORE = 10, 50

local function now()
	return workspace:GetServerTimeNow()
end

local function playerFromHit(hit)
	local character = hit:FindFirstAncestorOfClass("Model")
	if not character then
		return nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	return Players:GetPlayerFromCharacter(character), humanoid
end

local function isRealPlayer(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function round1(x)
	return math.floor(x * 10 + 0.5) / 10
end

function AdventureRuntime.Start(container)
	if typeof(container) ~= "Instance" then
		return nil, "container invalide"
	end

	local connections = {}
	local collectibles, hazards, goals, checkpoints = {}, {}, {}, {}
	local bonuses, powerUps = {}, {}
	for _, inst in ipairs(container:GetDescendants()) do
		if inst:IsA("BasePart") then
			if CollectionService:HasTag(inst, Tags.Collectible) then
				table.insert(collectibles, inst)
			elseif CollectionService:HasTag(inst, Tags.Hazard) then
				table.insert(hazards, inst)
			elseif CollectionService:HasTag(inst, Tags.Goal) then
				table.insert(goals, inst)
			elseif CollectionService:HasTag(inst, Tags.Checkpoint) then
				table.insert(checkpoints, inst)
			elseif CollectionService:HasTag(inst, Tags.Bonus) then
				table.insert(bonuses, inst)
			elseif CollectionService:HasTag(inst, Tags.PowerUp) then
				table.insert(powerUps, inst)
			end
		end
	end
	for i, part in ipairs(collectibles) do
		if part:GetAttribute("AIC_Index") == nil then
			part:SetAttribute("AIC_Index", i)
		end
	end

	local percent = container:GetAttribute("AIC_RequiredPercent") or 100
	local required = math.ceil(#collectibles * percent / 100)
	local maxLives = container:GetAttribute("AIC_Lives")
	local timerEnabled = container:GetAttribute("AIC_TimerEnabled") == true
	local parSeconds = container:GetAttribute("AIC_ParSeconds") or 0
	local theme = container:GetAttribute("AIC_Theme")
	local spawn = container:FindFirstChildWhichIsA("SpawnLocation", true)

	local objective = required > 0 and ("Récupère %d objet(s), puis atteins l'arrivée."):format(required)
		or "Atteins l'arrivée."
	if timerEnabled and parSeconds > 0 then
		objective ..= (" Objectif chrono : %d s."):format(parSeconds)
	end
	container:SetAttribute("AIC_Required", required)

	local states = {} -- [player] = état de SA partie
	local goalCooldowns = {} -- anti-rebond de chaque arrivée, vidé quand un joueur quitte le jeu
	local toastCounter = 0

	local controller = { container = container }

	local function toast(player, text)
		toastCounter += 1
		player:SetAttribute(Attr.Toast, text .. "|" .. toastCounter)
	end

	local function joinKeys(set)
		local list = {}
		for index in pairs(set) do
			table.insert(list, index)
		end
		table.sort(list)
		return table.concat(list, ",")
	end

	local function publishTaken(player, s)
		player:SetAttribute(Attr.Taken, joinKeys(s.taken))
	end

	local function publishPowers(player, s)
		local list = {}
		for _, kind in ipairs(Rules.POWER_ORDER) do
			if s.powers[kind] then
				table.insert(list, ("%s=%.1f"):format(kind, s.powers[kind]))
			end
		end
		player:SetAttribute(Attr.Powers, table.concat(list, ";"))
		player:SetAttribute(Attr.PowersTaken, joinKeys(s.powersTaken))
	end

	-- vitesse : le personnage qui a reçu le bonus est mémorisé pour être remis comme avant
	local function endSpeed(s)
		if s.fast then
			if s.fast.humanoid.Parent then
				s.fast.humanoid.WalkSpeed = s.fast.walk
			end
			s.fast = nil
		end
	end

	local function startSpeed(player, s)
		local character = isRealPlayer(player) and player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and not s.fast then
			s.fast = { humanoid = humanoid, walk = humanoid.WalkSpeed }
			humanoid.WalkSpeed *= SPEED_FACTOR
		end
	end

	local function clearPowers(player, s)
		endSpeed(s)
		s.powers = {}
		publishPowers(player, s)
	end

	local function checkpointPart(order)
		for _, cp in ipairs(checkpoints) do
			if cp:GetAttribute("AIC_Order") == order then
				return cp
			end
		end
		return nil
	end

	local function teleport(player, target)
		if not isRealPlayer(player) or not target then
			return
		end
		local character = player.Character
		if character and character.Parent then
			character:PivotTo(target.CFrame + Vector3.new(0, 4, 0))
		end
	end

	-- remet la partie du joueur à zéro (sans toucher au meilleur temps)
	-- keepItems (plus de vies) : objets et chrono conservés, sinon mourir exprès améliorerait le temps
	local function resetRun(player, s, keepItems)
		if not keepItems then
			s.collected = 0
			s.taken = {}
			s.startedAt = now()
			s.runDeaths = 0
			s.score, s.streak, s.lastPickup = 0, 0, -math.huge
			s.bonus, s.bonusCount = {}, 0
			s.powersTaken, s.powersUsed = {}, 0
		end
		s.won = false
		s.checkpoint = 0
		s.lives = maxLives
		player:SetAttribute(Attr.Collected, s.collected)
		player:SetAttribute(Attr.Won, false)
		player:SetAttribute(Attr.Checkpoint, 0)
		player:SetAttribute(Attr.Lives, maxLives)
		player:SetAttribute(Attr.FinishTime, nil)
		player:SetAttribute(Attr.RunStart, timerEnabled and s.startedAt or nil)
		publishTaken(player, s)
		player:SetAttribute(Attr.Score, s.score)
		player:SetAttribute(Attr.Combo, 1)
		player:SetAttribute(Attr.Bonus, joinKeys(s.bonus))
		clearPowers(player, s)
	end

	function controller.stateOf(player)
		return states[player]
	end

	function controller.died(player)
		local s = states[player]
		if not s or s.won then
			return
		end
		s.deaths += 1
		s.runDeaths += 1
		s.streak = 0
		player:SetAttribute(Attr.Combo, 1)
		clearPowers(player, s)
		if maxLives then
			s.lives -= 1
			if s.lives <= 0 then
				resetRun(player, s, true)
				toast(player, "Plus de vies : retour au départ, tu gardes tes objets.")
				return
			end
			player:SetAttribute(Attr.Lives, s.lives)
			toast(player, ("Aïe ! Il te reste %d vie(s)."):format(s.lives))
		end
	end

	local function watchCharacter(player, character)
		local s = states[player]
		if not s then
			return
		end
		task.spawn(function()
			local humanoid = character:WaitForChild("Humanoid", 10)
			local root = character:WaitForChild("HumanoidRootPart", 10)
			if not humanoid or not root or states[player] ~= s then
				return
			end
			-- une seule connexion Died active (celle du personnage courant) : sans ça, la liste
			-- s.connections grossissait d'une entrée à chaque mort pendant toute la partie
			if s.diedConnection then
				s.diedConnection:Disconnect()
			end
			s.diedConnection = humanoid.Died:Connect(function()
				controller.died(player)
			end)
			-- réapparition sur le dernier point de contrôle atteint, sinon au départ du jeu
			task.wait() -- laisse Roblox finir de placer le personnage au spawn
			if states[player] == s then
				teleport(player, s.checkpoint > 0 and checkpointPart(s.checkpoint) or spawn)
			end
		end)
	end

	function controller.initPlayer(player)
		-- un seul jeu à la fois : quitter l'autre jeu d'abord
		local other = currentOf[player]
		if other and other ~= controller then
			other.removePlayer(player)
		end
		currentOf[player] = controller
		local s = { deaths = 0, best = nil, connections = {}, taken = {}, powers = {}, powersTaken = {}, safeUntil = 0 }
		states[player] = s
		resetRun(player, s)
		player:SetAttribute(Attr.Required, required)
		player:SetAttribute(Attr.Objective, objective)
		player:SetAttribute(Attr.CheckpointTotal, #checkpoints)
		player:SetAttribute(Attr.BonusTotal, #bonuses)
		player:SetAttribute(Attr.MaxLives, maxLives)
		player:SetAttribute(Attr.ParSeconds, timerEnabled and parSeconds or nil)
		player:SetAttribute(Attr.BestTime, nil)
		player:SetAttribute(Attr.Theme, theme)
		if isRealPlayer(player) then
			table.insert(
				s.connections,
				player.CharacterAdded:Connect(function(character)
					watchCharacter(player, character)
				end)
			)
			if player.Character then
				watchCharacter(player, player.Character)
			end
		end
		return s
	end

	function controller.removePlayer(player)
		local s = states[player]
		if not s then
			return false
		end
		for _, c in ipairs(s.connections) do
			c:Disconnect()
		end
		if s.diedConnection then
			s.diedConnection:Disconnect()
		end
		endSpeed(s)
		for _, cooldown in ipairs(goalCooldowns) do
			cooldown[player] = nil
		end
		states[player] = nil
		if currentOf[player] == controller then
			currentOf[player] = nil
		end
		-- le HUD se masque quand l'objectif disparaît
		for _, name in pairs(Attr) do
			player:SetAttribute(name, nil)
		end
		return true
	end

	function controller.players()
		local list = {}
		for player in pairs(states) do
			table.insert(list, player)
		end
		return list
	end

	function controller.join(player)
		controller.initPlayer(player)
		teleport(player, spawn)
		toast(player, "Bienvenue dans le jeu ! " .. objective)
		return true
	end

	function controller.collect(player, part)
		local s = states[player]
		local index = part:GetAttribute("AIC_Index")
		if not s or index == nil or s.taken[index] then
			return false
		end
		s.taken[index] = true
		s.collected += part:GetAttribute("Value") or 1
		local t = now()
		s.streak = t - s.lastPickup <= GameFeel.ComboWindowSeconds and s.streak + 1 or 1
		s.lastPickup = t
		local multiplier = Rules.comboMultiplier(s.streak)
		s.score += ITEM_SCORE * multiplier
		player:SetAttribute(Attr.Score, s.score)
		player:SetAttribute(Attr.Combo, multiplier)
		player:SetAttribute(Attr.Collected, s.collected)
		publishTaken(player, s)
		if s.collected == required and required > 0 then
			toast(player, "Tous les objets nécessaires sont récupérés : file à l'arrivée !")
		end
		return true
	end

	-- ramasse les objets proches de `position` ; renvoie leur nombre
	function controller.magnet(player, position)
		local count = 0
		local s = states[player]
		local radius = s and s.powers.Magnet and MAGNET_BOOST_RADIUS or MAGNET_RADIUS
		for _, part in ipairs(collectibles) do
			if (part.Position - position).Magnitude <= radius and controller.collect(player, part) then
				count += 1
			end
		end
		return count
	end

	function controller.takeBonus(player, part)
		local s = states[player]
		local index = part:GetAttribute("AIC_Index")
		if not s or s.won or index == nil or s.bonus[index] then
			return false
		end
		s.bonus[index] = true
		s.bonusCount += 1
		s.score += BONUS_SCORE
		player:SetAttribute(Attr.Score, s.score)
		player:SetAttribute(Attr.Bonus, joinKeys(s.bonus))
		toast(player, ("Étoile bonus %d / %d !"):format(s.bonusCount, #bonuses))
		return true
	end

	function controller.takePower(player, part)
		local s = states[player]
		local index, kind = part:GetAttribute("AIC_Index"), part:GetAttribute("AIC_Kind")
		local power = Rules.POWERS[kind]
		if not s or s.won or not power or index == nil or s.powersTaken[index] then
			return false
		end
		s.powersTaken[index] = now() + POWER_RETURN
		s.powersUsed += 1
		s.powers[kind] = power.seconds and now() + power.seconds or 0
		if kind == "Speed" then
			startSpeed(player, s)
		end
		publishPowers(player, s)
		return true
	end

	-- fin des pouvoirs, retour de ceux déjà pris, fin du combo
	function controller.update(player)
		local s = states[player]
		if not s then
			return
		end
		local t, changed = now(), false
		for kind, untilTime in pairs(s.powers) do
			if untilTime > 0 and t >= untilTime then
				s.powers[kind] = nil
				changed = true
				if kind == "Speed" then
					endSpeed(s)
				end
			end
		end
		for index, back in pairs(s.powersTaken) do
			if t >= back then
				s.powersTaken[index] = nil
				changed = true
			end
		end
		if changed then
			publishPowers(player, s)
		end
		if s.streak > 0 and t - s.lastPickup > GameFeel.ComboWindowSeconds then
			s.streak = 0
			player:SetAttribute(Attr.Combo, 1)
		end
	end

	-- true : le danger doit tuer ; false : bouclier (ou court répit juste après un choc)
	function controller.hitHazard(player)
		local s = states[player]
		if not s then
			return true
		end
		if now() < s.safeUntil then
			return false
		end
		if s.powers.Shield then
			s.powers.Shield = nil
			s.safeUntil = now() + SHIELD_GRACE
			publishPowers(player, s)
			toast(player, "Bouclier brisé : tu es sauvé !")
			return false
		end
		return true
	end

	function controller.reachCheckpoint(player, part)
		local s = states[player]
		local order = part:GetAttribute("AIC_Order") or 0
		if not s or s.won or order <= s.checkpoint then
			return false
		end
		s.checkpoint = order
		player:SetAttribute(Attr.Checkpoint, order)
		toast(player, ("Point de contrôle %d / %d"):format(order, #checkpoints))
		return true
	end

	function controller.reachGoal(player)
		local s = states[player]
		if not s or s.won then
			return false
		end
		if s.collected < required then
			toast(player, ("Il te manque %d objet(s) avant l'arrivée."):format(required - s.collected))
			return false
		end
		s.won = true
		player:SetAttribute(Attr.Won, true)
		clearPowers(player, s)
		local seconds, isRecord = round1(now() - s.startedAt), false
		if timerEnabled then
			local elapsed = seconds
			player:SetAttribute(Attr.FinishTime, elapsed)
			local record = s.best == nil or elapsed < s.best
			isRecord = record
			if record then
				s.best = elapsed
				player:SetAttribute(Attr.BestTime, elapsed)
			end
			local text = ("Victoire en %.1f s"):format(elapsed)
			if parSeconds > 0 then
				text ..= elapsed <= parSeconds and " — objectif chrono réussi !" or (" — objectif : %d s"):format(
					parSeconds
				)
			end
			toast(player, text .. (record and " (record)" or ""))
		else
			toast(player, "Victoire !")
		end
		if AdventureRuntime.onWin then
			local ok, err = pcall(AdventureRuntime.onWin, player, {
				gameKey = container:GetAttribute("AIC_GameKey") or container.Name,
				items = s.collected,
				itemTotal = #collectibles,
				bonus = s.bonusCount,
				bonusTotal = #bonuses,
				checkpoints = s.checkpoint,
				deaths = s.runDeaths,
				score = s.score,
				powers = s.powersUsed,
				seconds = seconds,
				record = isRecord,
			})
			if not ok then
				warn("[AI_CORE] Progression : " .. tostring(err))
			end
		end
		return true
	end

	function controller.reset(player)
		local s = states[player]
		if not s then
			return false
		end
		resetRun(player, s)
		teleport(player, spawn)
		toast(player, "Nouvelle partie !")
		return true
	end

	-- Joueurs : le créateur rejoint son jeu (et est placé au départ, sinon il peut se retrouver
	-- dans une plateforme construite autour de lui). Ancien mode sans créateur : tout le monde.
	local ownerId = container:GetAttribute("AIC_UserId")
	if ownerId then
		local owner = Players:GetPlayerByUserId(ownerId)
		if owner then
			controller.initPlayer(owner)
			teleport(owner, spawn)
		end
	else
		for _, player in ipairs(Players:GetPlayers()) do
			controller.initPlayer(player)
			teleport(player, spawn)
		end
		table.insert(connections, Players.PlayerAdded:Connect(controller.initPlayer))
	end
	table.insert(connections, Players.PlayerRemoving:Connect(controller.removePlayer))

	for _, part in ipairs(collectibles) do
		table.insert(
			connections,
			part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if player and states[player] then
					controller.collect(player, part)
				end
			end)
		)
	end

	local magnetClock = 0
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt)
			magnetClock += dt
			if magnetClock < 0.1 then
				return
			end
			magnetClock = 0
			for player in pairs(states) do
				controller.update(player)
				if isRealPlayer(player) and player.Character then
					local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
					local root = humanoid and humanoid.RootPart
					if root and humanoid.Health > 0 then
						controller.magnet(player, root.Position)
						for _, part in ipairs(bonuses) do
							if (part.Position - root.Position).Magnitude <= MAGNET_RADIUS then
								controller.takeBonus(player, part)
							end
						end
						for _, part in ipairs(powerUps) do
							if (part.Position - root.Position).Magnitude <= POWER_RADIUS then
								controller.takePower(player, part)
							end
						end
					end
				end
			end
		end)
	)

	for _, part in ipairs(hazards) do
		table.insert(
			connections,
			part.Touched:Connect(function(hit)
				local player, humanoid = playerFromHit(hit)
				if humanoid and (not player or controller.hitHazard(player)) then
					humanoid.Health = 0
				end
			end)
		)
	end

	for _, part in ipairs(checkpoints) do
		table.insert(
			connections,
			part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if player then
					controller.reachCheckpoint(player, part)
				end
			end)
		)
	end

	for _, part in ipairs(goals) do
		local cooldown = {}
		table.insert(goalCooldowns, cooldown)
		table.insert(
			connections,
			part.Touched:Connect(function(hit)
				local player = playerFromHit(hit)
				if not player or (cooldown[player] and os.clock() - cooldown[player] < 2) then
					return
				end
				cooldown[player] = os.clock()
				controller.reachGoal(player)
			end)
		)
	end

	container:SetAttribute("AIC_RuntimeStarted", true)
	table.insert(active, controller)

	return function()
		for _, c in ipairs(connections) do
			c:Disconnect()
		end
		table.clear(connections)
		for player in pairs(states) do
			controller.removePlayer(player)
		end
		local i = table.find(active, controller)
		if i then
			table.remove(active, i)
		end
		container:SetAttribute("AIC_RuntimeStarted", false)
	end
end

function AdventureRuntime.GetController(container)
	for i = #active, 1, -1 do
		if active[i].container == container then
			return active[i]
		end
	end
	return nil
end

-- « Rejouer » : relance la partie du joueur dans le jeu auquel il joue.
function AdventureRuntime.ResetPlayer(player)
	local controller = currentOf[player]
	if controller and controller.reset(player) then
		return 1
	end
	return 0
end

function AdventureRuntime.JoinPlayer(container, player)
	local controller = AdventureRuntime.GetController(container)
	if not controller then
		return false, "Ce jeu n'est pas démarré."
	end
	return controller.join(player)
end

function AdventureRuntime.LeavePlayer(player)
	local controller = currentOf[player]
	if not controller then
		return false
	end
	return controller.removePlayer(player)
end

function AdventureRuntime.PlayersIn(container)
	local controller = AdventureRuntime.GetController(container)
	return controller and controller.players() or {}
end

return AdventureRuntime

--!nonstrict
--[[
	GameModes — règles propres aux genres de mini-jeux, branchées sur AdventureRuntime :
	ennemis et épée, survie, lave qui monte, obstacles mobiles, argent et améliorations.
	Tout est décidé ici, côté serveur ; le client ne fait que dessiner.

	GameModes.attach(container, api) -> mode
		api = { toast(player, text), addScore(player, n), kill(player), hurt(player, damage),
		        check(player) (victoire sans arrivée ?), players() -> { player },
		        release(player, index) (un objet ramassé revient), setSpeed(player, facteur) }
	mode.objectives      textes courts pour l'objectif affiché
	mode.state(player)   état du joueur dans ce genre (tests)
	mode.missing(player) ce qui manque pour gagner, ou nil
	mode.start / spawned / died / collected / removed / step / stop
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Movers = require(Shared:WaitForChild("Movers"))
local EnemyRuntime = require(script.Parent.EnemyRuntime)
local Attr = Constants.PlayerAttr

local GameModes = {}

local LAVA_DELAY = 8 -- secondes avant que la lave ne monte
local LAVA_MARGIN = 14 -- studs d'avance rendus après une mort
local SWING_EVERY = 0.4
local COIN_RETURN = 7
local KILL_SCORE = 15
local SWORD = "Épée"

local function now()
	return workspace:GetServerTimeNow()
end

function GameModes.attach(container, api)
	local mode: any = { objectives = {}, api = api }
	local states = {} -- [player] = état propre aux genres

	local origin = container:GetAttribute("AIC_Origin") or Vector3.zero
	local ground = container:FindFirstChild("Ground")
	local mapSize = ground and ground.Size.X or 0
	local surviveSeconds = container:GetAttribute("AIC_SurviveSeconds")
	local lavaSpeed = container:GetAttribute("AIC_LavaSpeed")
	local lavaRise = container:GetAttribute("AIC_LavaRise") or 0
	local damage = container:GetAttribute("AIC_Damage") or 0
	local economy = container:GetAttribute("AIC_Economy") == true
	local coinsReturn = container:GetAttribute("AIC_CoinsReturn") == true

	local movers, pads = {}, {}
	local monument: any = nil
	for _, part in ipairs(container:GetDescendants()) do
		if part:IsA("BasePart") then
			if part:GetAttribute("AIC_Mover") then
				part:SetAttribute("AIC_Base", part.CFrame)
				if part:GetAttribute("AIC_Mover") ~= "Blink" then
					part.CanTouch = false -- contact calculé ci-dessous, là où la pièce est vraiment
					table.insert(movers, part)
				end
			elseif CollectionService:HasTag(part, "AIC_Pad") then
				table.insert(pads, part)
				if part:GetAttribute("AIC_Kind") == "Monument" then
					monument = part
				end
			end
		end
	end

	local mustKill = container:GetAttribute("AIC_EnemyMustKill") == true and not surviveSeconds
	local enemies = EnemyRuntime.new(container, {
		endless = not mustKill,
		hit = function(player, amount)
			api.hurt(player, amount)
		end,
		announce = function(text)
			for _, player in ipairs(api.players()) do
				api.toast(player, text)
			end
		end,
		cleared = function()
			for _, player in ipairs(api.players()) do
				api.check(player)
			end
		end,
	})
	mode.enemies = enemies

	if surviveSeconds then
		table.insert(mode.objectives, ("survis %d secondes"):format(surviveSeconds))
	end
	if enemies and mustKill then
		table.insert(
			mode.objectives,
			("élimine %d %s%s%s"):format(
				enemies.count,
				enemies:name(),
				enemies.count > 1 and "s" or "",
				enemies.boss and " et le boss" or ""
			)
		)
	end
	if monument then
		table.insert(mode.objectives, ("achète le monument (%d pièces)"):format(monument:GetAttribute("AIC_Price")))
	end

	-- -------------------------------------------------------------- épée

	local function giveSword(player, character)
		if damage <= 0 or not enemies then
			return
		end
		local old = character:FindFirstChild(SWORD)
			or (player:FindFirstChild("Backpack") and player.Backpack:FindFirstChild(SWORD))
		if old then
			return
		end
		local tool = Instance.new("Tool")
		tool.Name = SWORD
		tool.CanBeDropped = false
		tool.ToolTip = "Clique pour frapper"
		tool.Grip = CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, 0)
		tool:SetAttribute("AIC_Sword", true)
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Size = Vector3.new(0.35, 4.2, 0.6)
		handle.Color = Color3.fromRGB(215, 225, 240)
		handle.Material = Enum.Material.Metal
		handle.CanCollide, handle.Massless = false, true
		handle.Parent = tool
		local guard = Instance.new("Part")
		guard.Name = "Guard"
		guard.Size = Vector3.new(0.5, 0.35, 1.8)
		guard.Color = Color3.fromRGB(255, 190, 60)
		guard.Material = Enum.Material.Metal
		guard.CanCollide, guard.Massless = false, true
		guard.CFrame = handle.CFrame * CFrame.new(0, -1.1, 0)
		guard.Parent = tool
		local weld = Instance.new("WeldConstraint")
		weld.Part0, weld.Part1 = handle, guard
		weld.Parent = handle
		local lastSwing = 0
		tool.Activated:Connect(function()
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = humanoid and humanoid.RootPart
			if not states[player] or not root or humanoid.Health <= 0 or os.clock() - lastSwing < SWING_EVERY then
				return
			end
			lastSwing = os.clock()
			local slash = Instance.new("StringValue") -- compris par le script d'animation de Roblox
			slash.Name, slash.Value = "toolanim", "Slash"
			slash.Parent = tool
			Debris:AddItem(slash, 0.5)
			mode.attack(player, root.Position, root.CFrame.LookVector)
		end)
		tool.Parent = player:FindFirstChild("Backpack") or character
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:EquipTool(tool)
		end
	end

	local function takeSword(player)
		if typeof(player) ~= "Instance" then
			return
		end
		for _, holder in ipairs({ player.Character or false, player:FindFirstChild("Backpack") or false }) do
			local tool = holder and holder:FindFirstChild(SWORD)
			if tool then
				tool:Destroy()
			end
		end
	end

	function mode.attack(player, position, look)
		if not enemies or not states[player] then
			return 0, 0
		end
		local hits, kills = enemies:attack(position, look, damage)
		if kills > 0 then
			states[player].kills += kills
			api.addScore(player, KILL_SCORE * kills)
		end
		return hits, kills
	end

	function mode.state(player)
		return states[player]
	end

	-- -------------------------------------------------------------- argent

	local function publishMoney(player, s)
		if not economy then
			return
		end
		player:SetAttribute(Attr.Money, math.floor(s.money))
		local owned = {}
		for index in pairs(s.owned) do
			table.insert(owned, index)
		end
		table.sort(owned)
		player:SetAttribute(Attr.Owned, table.concat(owned, ","))
	end

	function mode.buy(player, pad)
		local s = states[player]
		local index, price = pad:GetAttribute("AIC_Index"), pad:GetAttribute("AIC_Price")
		if not s or s.owned[index] or s.money < price then
			return false
		end
		s.money -= price
		s.owned[index] = true
		local kind, value = pad:GetAttribute("AIC_Kind"), pad:GetAttribute("AIC_Value")
		if kind == "Speed" then
			api.setSpeed(player, value)
		elseif kind == "Income" then
			s.income += value
		elseif kind == "Magnet" then
			s.magnet = value
		elseif kind == "Gold" then
			s.gold = value
		end
		publishMoney(player, s)
		api.toast(player, pad:GetAttribute("AIC_Text") .. " : c'est à toi !")
		if kind == "Monument" then
			api.check(player)
		end
		return true
	end

	function mode.magnetRadius(player)
		local s = states[player]
		return s and s.magnet or 0
	end

	function mode.collected(player, part)
		local s = states[player]
		if not s or not economy then
			return
		end
		s.money += (part:GetAttribute("Value") or 1) * s.gold
		if coinsReturn then
			s.returning[part:GetAttribute("AIC_Index")] = now() + COIN_RETURN
		end
		publishMoney(player, s)
	end

	-- -------------------------------------------------------------- lave

	local lavaBase = origin.Y + 0.5
	local function lavaHeight(s, t)
		return lavaBase + math.clamp((t - s.lavaAt) * lavaSpeed, 0, lavaRise)
	end

	local function startLava(player, s, fromY)
		if not lavaSpeed then
			return
		end
		-- fromY : hauteur de réapparition ; la lave repart en dessous
		local behind = fromY and math.max(0, fromY - LAVA_MARGIN - lavaBase) / lavaSpeed or 0
		-- réapparition tout en bas : autant de temps qu'au premier départ
		s.lavaAt = now() + (behind > 0 and 3 or LAVA_DELAY) - behind
		player:SetAttribute(
			Attr.Lava,
			("%.2f;%.2f;%.2f;%.2f;%.1f;%.1f;%.1f"):format(
				s.lavaAt,
				lavaSpeed,
				lavaBase,
				lavaRise,
				origin.X,
				origin.Z,
				mapSize
			)
		)
	end

	-- -------------------------------------------------------------- cycle de vie

	-- nouvelle partie du joueur
	function mode.start(player)
		local s = {
			kills = 0,
			money = container:GetAttribute("AIC_StartingMoney") or 0,
			owned = {},
			returning = {},
			income = 0,
			gold = 1,
			magnet = 0,
			since = now(),
			lavaAt = math.huge,
		}
		states[player] = s
		api.setSpeed(player, 1)
		publishMoney(player, s)
		startLava(player, s)
		local character = typeof(player) == "Instance" and player.Character
		if character then
			giveSword(player, character)
		end
		-- les vagues repartent si personne d'autre n'est en train de se battre
		if enemies then
			local busy = false
			for other in pairs(states) do
				busy = busy or other ~= player
			end
			if enemies.done or not busy then
				enemies:restart()
			end
		end
		return s
	end

	function mode.spawned(player, character, position)
		local s = states[player]
		if not s then
			return
		end
		s.since = now()
		giveSword(player, character)
		startLava(player, s, s.deaths and position and position.Y or nil)
	end

	function mode.died(player)
		local s = states[player]
		if s then
			s.deaths = (s.deaths or 0) + 1
			s.since = math.huge -- le compte à rebours repart à la réapparition
			s.lavaAt = math.huge
		end
	end

	function mode.removed(player)
		if states[player] then
			states[player] = nil
			takeSword(player)
		end
	end

	-- après une victoire : plus rien n'attaque
	function mode.won(player)
		local s = states[player]
		if s then
			s.lavaAt = math.huge
			player:SetAttribute(Attr.Lava, nil)
		end
	end

	-- survie : temps restant
	local function remaining(s)
		return math.max(0, surviveSeconds - math.max(0, now() - s.since))
	end

	function mode.missing(player)
		local s = states[player]
		if not s then
			return nil
		end
		if surviveSeconds and remaining(s) > 0 then
			return ("Tiens encore ! Temps restant : %d s."):format(math.ceil(remaining(s)))
		end
		if enemies and mustKill and not enemies.done then
			return ("Ennemis encore à éliminer : %d."):format(enemies.total - enemies.killed)
		end
		if monument and not s.owned[monument:GetAttribute("AIC_Index")] then
			return ("Achète d'abord le monument (%d pièces)."):format(monument:GetAttribute("AIC_Price"))
		end
		return nil
	end

	local function statusOf(s)
		local parts = {}
		if surviveSeconds then
			table.insert(parts, ("⏳ %d s"):format(math.ceil(remaining(s))))
		end
		if enemies and mustKill then
			if enemies.waves > 1 and enemies.wave > 0 then
				table.insert(parts, ("Vague %d / %d"):format(enemies.wave, enemies.waves))
			end
			table.insert(parts, ("⚔️ %d / %d"):format(enemies.killed, enemies.total))
		end
		if economy then
			table.insert(parts, ("💰 %d"):format(math.floor(s.money)))
		end
		return #parts > 0 and table.concat(parts, "     ") or nil
	end

	-- actors : { { player, position, humanoid? } } — joueurs vivants, partie non gagnée
	function mode.step(dt, actors)
		local t = now()
		if enemies then
			enemies:step(dt, actors)
		end
		for _, actor in ipairs(actors) do
			local player, position = actor.player, actor.position
			local s = states[player]
			if not s then
				continue
			end
			if lavaSpeed and position.Y - 3 < lavaHeight(s, t) and t > s.lavaAt then
				s.lavaAt = math.huge
				api.kill(player)
				continue
			end
			for _, part in ipairs(movers) do
				if
					(part.Position - position).Magnitude < 20
					and Movers.touches(Movers.of(part, t), part.Size, position)
				then
					api.kill(player)
					break
				end
			end
			if economy then
				if s.income > 0 then
					s.money += s.income * dt
				end
				for index, back in pairs(s.returning) do
					if t >= back then
						s.returning[index] = nil
						api.release(player, index)
					end
				end
				for _, pad in ipairs(pads) do
					local offset = position - pad.Position
					if
						math.abs(offset.X) < pad.Size.X / 2
						and math.abs(offset.Z) < pad.Size.Z / 2
						and math.abs(offset.Y) < 6
					then
						mode.buy(player, pad)
					end
				end
				if s.income > 0 then
					publishMoney(player, s)
				end
			end
			player:SetAttribute(Attr.Status, statusOf(s))
			if surviveSeconds and remaining(s) <= 0 then
				api.check(player)
			end
		end
	end

	function mode.stop()
		if enemies then
			enemies:stop()
		end
	end

	return mode
end

return GameModes

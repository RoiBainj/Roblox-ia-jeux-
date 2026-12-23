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

	Un genre de plus : un module dans Runtime/Modes (attaché s'il renvoie une table). Il reçoit ctx :
		container, origin, api, enemies, hooks (EnemyRuntime), RUSH_SPEED
		named(préfixe)      pièces « Préfixe_1 », « Préfixe_2 »... dans l'ordre
		over(pièce, position, marge, hauteur?)   le joueur est-il sur la pièce ?
		alone(player)       personne d'autre dans ce jeu : le terrain commun peut repartir de zéro
		banner(texte?, "info"|"ok"|"danger")     consigne du moment, pour tous
		target(player, position?)                où mène le guide lumineux
		addMoney / own / canBuy / coinBonus      argent du mini-jeu
	et renvoie, au choix : objective, start, spawned, died, removed, won, bought(player, genre,
	valeur), missing, status, step(dt, actors), stop.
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
local SWORD, BLASTER = "Épée", "Blaster"
local SHOT_EVERY = 0.28
local GRACE = 2 -- secondes sans contact mortel après une apparition

local MODES = {}
for _, child in ipairs(script.Parent.Modes:GetChildren()) do
	table.insert(MODES, require(child))
end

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
	local ranged = container:GetAttribute("AIC_Ranged") == true
	local weapon = ranged and BLASTER or SWORD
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
					if not part:GetAttribute("AIC_Harmless") then
						table.insert(movers, part)
					end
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
	local hooks: any = {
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
	}
	local enemies = EnemyRuntime.new(container, hooks)
	mode.enemies = enemies
	local modules = {} -- genres de Runtime/Modes attachés à ce jeu
	mode.modules = modules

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
		local name = monument:GetAttribute("AIC_Text") -- « Le monument » → « achète le monument »
		table.insert(
			mode.objectives,
			("achète %s (%d pièces)"):format(
				name:sub(1, 1):lower() .. name:sub(2),
				monument:GetAttribute("AIC_Price")
			)
		)
	end

	-- -------------------------------------------------------------- épée ou blaster

	-- modèle tenu en main ; le blaster porte aussi le tag des tourelles : le client dessine ses tirs
	local function buildWeapon()
		local tool = Instance.new("Tool")
		tool.Name = weapon
		tool.CanBeDropped = false
		tool.ToolTip = ranged and "Clique pour tirer" or "Clique pour frapper"
		tool.Grip = ranged and CFrame.new(0, -0.3, 0.6) or CFrame.new(0, -1.6, 0)
		tool:SetAttribute("AIC_Sword", not ranged)
		local function piece(name, size, color, offset, handle)
			local part = Instance.new("Part")
			part.Name = name
			part.Size = size
			part.Color = color
			part.Material = Enum.Material.Metal
			part.CanCollide, part.Massless = false, true
			if handle then
				part.CFrame = handle.CFrame * offset
				local weld = Instance.new("WeldConstraint")
				weld.Part0, weld.Part1 = handle, part
				weld.Parent = handle
			end
			part.Parent = tool
			return part
		end
		if ranged then
			local handle = piece("Handle", Vector3.new(0.5, 0.7, 2.4), Color3.fromRGB(60, 70, 95))
			piece("Grip", Vector3.new(0.4, 0.9, 0.5), Color3.fromRGB(40, 45, 60), CFrame.new(0, -0.6, 0.7), handle)
			local glow = Color3.fromRGB(90, 230, 255)
			piece("Muzzle", Vector3.new(0.35, 0.35, 0.5), glow, CFrame.new(0, 0, -1.4), handle).Material =
				Enum.Material.Neon
			CollectionService:AddTag(handle, "AIC_Turret")
		else
			local handle = piece("Handle", Vector3.new(0.35, 4.2, 0.6), Color3.fromRGB(215, 225, 240))
			local gold = Color3.fromRGB(255, 190, 60)
			piece("Guard", Vector3.new(0.5, 0.35, 1.8), gold, CFrame.new(0, -1.1, 0), handle)
		end
		return tool
	end

	local function giveSword(player, character)
		if damage <= 0 or not enemies then
			return
		end
		local old = character:FindFirstChild(weapon)
			or (player:FindFirstChild("Backpack") and player.Backpack:FindFirstChild(weapon))
		if old then
			return
		end
		local tool = buildWeapon()
		local every = ranged and SHOT_EVERY or SWING_EVERY
		local lastSwing, shots = 0, 0
		tool.Activated:Connect(function()
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local root = humanoid and humanoid.RootPart
			if not states[player] or not root or humanoid.Health <= 0 or os.clock() - lastSwing < every then
				return
			end
			lastSwing = os.clock()
			if ranged then
				local look = root.CFrame.LookVector
				local _, _, impact = mode.attack(player, root.Position, look)
				shots += 1
				tool.Handle:SetAttribute("AIC_ShotAt", impact or root.Position + look * 60)
				tool.Handle:SetAttribute("AIC_Shot", shots)
				return
			end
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
			local tool = holder and holder:FindFirstChild(weapon)
			if tool then
				tool:Destroy()
			end
		end
	end

	function mode.attack(player, position, look)
		if not enemies or not states[player] then
			return 0, 0, nil
		end
		local hits, kills, impact
		if ranged then
			hits, kills, impact = enemies:shoot(position, look, damage)
		else
			hits, kills = enemies:attack(position, look, damage)
		end
		if kills > 0 then
			states[player].kills += kills
			api.addScore(player, KILL_SCORE * kills)
		end
		return hits, kills, impact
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
		local kind, value = pad:GetAttribute("AIC_Kind"), pad:GetAttribute("AIC_Value")
		s.money -= price
		if kind ~= "Egg" then -- un œuf s'achète autant de fois qu'on veut
			s.owned[index] = true
		end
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
		if kind ~= "Egg" then
			api.toast(player, pad:GetAttribute("AIC_Text") .. " : c'est à toi !")
		end
		for _, m in ipairs(modules) do
			if m.bought then
				m.bought(player, kind, value)
			end
		end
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
		s.money += ((part:GetAttribute("Value") or 1) + s.coinBonus) * s.gold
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
			coinBonus = 0,
			magnet = 0,
			since = now(),
			safeUntil = now() + GRACE,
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
		for _, m in ipairs(modules) do
			if m.start then
				m.start(player)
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
		s.safeUntil = now() + GRACE
		giveSword(player, character)
		startLava(player, s, s.deaths and position and position.Y or nil)
		for _, m in ipairs(modules) do
			if m.spawned then
				m.spawned(player)
			end
		end
	end

	function mode.died(player)
		local s = states[player]
		if s then
			s.deaths = (s.deaths or 0) + 1
			s.since = math.huge -- le compte à rebours repart à la réapparition
			s.lavaAt = math.huge
			for _, m in ipairs(modules) do
				if m.died then
					m.died(player)
				end
			end
		end
	end

	function mode.removed(player)
		if states[player] then
			for _, m in ipairs(modules) do
				if m.removed then
					m.removed(player)
				end
			end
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
			player:SetAttribute(Attr.Target, nil)
			for _, m in ipairs(modules) do
				if m.won then
					m.won(player)
				end
			end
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
		for _, m in ipairs(modules) do
			local reason = m.missing and m.missing(player)
			if reason then
				return reason
			end
		end
		return nil
	end

	local function statusOf(player, s)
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
		for _, m in ipairs(modules) do
			local text = m.status and m.status(player)
			if text then
				table.insert(parts, text)
			end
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
			for _, part in ipairs(t >= s.safeUntil and movers or {}) do
				local at = Movers.of(part, t)
				if
					(at.Position - position).Magnitude < part.Size.Magnitude / 2 + 6
					and Movers.touches(at, part.Size, position)
				then
					local text = part:GetAttribute("AIC_Toast")
					if text then
						api.toast(player, text)
					end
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
				local onPad = nil
				for _, pad in ipairs(pads) do
					local offset = position - pad.Position
					if
						math.abs(offset.X) < pad.Size.X / 2
						and math.abs(offset.Z) < pad.Size.Z / 2
						and math.abs(offset.Y) < 6
					then
						onPad = pad
						-- un achat par passage : un œuf de plus demande de revenir sur son socle
						if s.onPad ~= pad and mode.buy(player, pad) then
							s.onPad = pad
						end
					end
				end
				if s.onPad ~= onPad then
					s.onPad = nil
				end
				if s.income > 0 then
					publishMoney(player, s)
				end
			end
			player:SetAttribute(Attr.Status, statusOf(player, s))
			if surviveSeconds and remaining(s) <= 0 then
				api.check(player)
			end
		end
		for _, m in ipairs(modules) do
			if m.step then
				m.step(dt, actors)
			end
		end
	end

	function mode.stop()
		if enemies then
			enemies:stop()
		end
		for _, m in ipairs(modules) do
			if m.stop then
				m.stop()
			end
		end
	end

	-- -------------------------------------------------------------- genres de Runtime/Modes

	local ctx: any = {
		container = container,
		origin = origin,
		api = api,
		enemies = enemies,
		hooks = hooks,
		RUSH_SPEED = Movers.RUSH_SPEED,
	}

	function ctx.named(prefix)
		local list = {}
		for _, part in ipairs(container:GetChildren()) do
			local number = part:IsA("BasePart")
				and part.Name:sub(1, #prefix) == prefix
				and tonumber(part.Name:sub(#prefix + 1))
			if number then
				table.insert(list, { part = part, number = number })
			end
		end
		table.sort(list, function(a, b)
			return a.number < b.number
		end)
		for i, entry in ipairs(list) do
			list[i] = entry.part
		end
		return list
	end

	-- position : centre du personnage, trois studs au-dessus de ses pieds
	function ctx.over(part, position, margin, height)
		local offset = position - part.Position
		return math.abs(offset.X) <= part.Size.X / 2 + margin
			and math.abs(offset.Z) <= part.Size.Z / 2 + margin
			and offset.Y > 0
			and offset.Y <= part.Size.Y / 2 + (height or 4)
	end

	function ctx.alone(player)
		for other in pairs(states) do
			if other ~= player then
				return false
			end
		end
		return true
	end

	function ctx.banner(text, kind)
		local value = text and (kind or "info") .. "|" .. text or nil
		for _, player in ipairs(api.players()) do
			if player:GetAttribute(Attr.Banner) ~= value then
				player:SetAttribute(Attr.Banner, value)
			end
		end
	end

	function ctx.target(player, position)
		if player:GetAttribute(Attr.Target) ~= position then
			player:SetAttribute(Attr.Target, position)
		end
	end

	function ctx.addMoney(player, amount)
		local s = states[player]
		if s then
			s.money += amount
			publishMoney(player, s)
		end
	end

	function ctx.own(player, index)
		local s = states[player]
		if s and not s.owned[index] then
			s.owned[index] = true
			publishMoney(player, s)
		end
	end

	function ctx.canBuy(player)
		local s = states[player]
		for _, pad in ipairs(pads) do
			if s and not s.owned[pad:GetAttribute("AIC_Index")] and s.money >= pad:GetAttribute("AIC_Price") then
				return true
			end
		end
		return false
	end

	function ctx.coinBonus(player, bonus)
		local s = states[player]
		if s then
			s.coinBonus = bonus
		end
	end

	for _, module in ipairs(MODES) do
		local m = module(ctx)
		if m then
			table.insert(modules, m)
			if m.objective then
				table.insert(mode.objectives, 1, m.objective)
			end
		end
	end

	return mode
end

return GameModes

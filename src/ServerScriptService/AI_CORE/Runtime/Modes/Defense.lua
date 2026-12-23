--!nonstrict
--[[
	Defense — les ennemis suivent le chemin ; ceux qui arrivent abîment le cristal. Chaque ennemi
	éliminé rapporte de quoi acheter des tourelles, communes à tous les joueurs du jeu.
	Cristal détruit : les vagues recommencent, les tourelles restent.
]]

local KILL_MONEY, BOSS_DAMAGE = 10, 5
local RANGE = 27

return function(ctx)
	local maxHP = ctx.container:GetAttribute("AIC_BaseHP")
	local enemies = ctx.enemies
	if not maxHP or not enemies then
		return nil
	end
	local crystal = ctx.container:FindFirstChild("Crystal")
	local turrets = {}
	for i, head in ipairs(ctx.named("Turret_")) do
		turrets[i] = {
			head = head,
			power = head:GetAttribute("AIC_Power"),
			every = head:GetAttribute("AIC_Every"),
			wait = 0,
			bought = false,
		}
	end
	local hp, shots = maxHP, 0
	local mode = { objective = "protège le cristal" }

	ctx.hooks.killed = function()
		for _, player in ipairs(ctx.api.players()) do
			ctx.addMoney(player, KILL_MONEY)
		end
	end
	ctx.hooks.leaked = function(boss)
		hp -= boss and BOSS_DAMAGE or 1
	end

	function mode.start(player)
		if ctx.alone(player) then
			hp = maxHP
			for _, turret in ipairs(turrets) do
				turret.bought = false
			end
		end
		for i, turret in ipairs(turrets) do
			if turret.bought then
				ctx.own(player, i)
			end
		end
	end

	function mode.bought(_, kind, value)
		if kind == "Turret" and turrets[value] then
			turrets[value].bought = true
			for _, player in ipairs(ctx.api.players()) do
				ctx.own(player, value)
			end
		end
	end

	function mode.status()
		return ("💎 %d / %d"):format(math.max(hp, 0), maxHP)
	end

	function mode.hp() -- tests
		return hp
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		if hp <= 0 then
			hp = maxHP
			enemies:restart()
			for _, player in ipairs(ctx.api.players()) do
				ctx.api.toast(player, "Le cristal est détruit ! Les vagues recommencent, tes tourelles restent.")
			end
		end
		if crystal then
			crystal.Transparency = 0.6 * (1 - hp / maxHP)
		end
		for _, turret in ipairs(turrets) do
			turret.wait -= dt
			if turret.bought and turret.wait <= 0 then
				-- le plus avancé sur le chemin parmi ceux à portée
				local best, index = nil, nil
				for i, enemy in ipairs(enemies.list) do
					local offset = enemy.part.Position - turret.head.Position
					if
						Vector2.new(offset.X, offset.Z).Magnitude <= RANGE
						and (not best or enemy.travelled > best.travelled)
					then
						best, index = enemy, i
					end
				end
				if best then
					turret.wait = turret.every
					shots += 1
					turret.head:SetAttribute("AIC_ShotAt", best.part.Position)
					turret.head:SetAttribute("AIC_Shot", shots) -- le client dessine le tir
					enemies:hurt(index, turret.power)
				end
			end
		end
	end

	return mode
end

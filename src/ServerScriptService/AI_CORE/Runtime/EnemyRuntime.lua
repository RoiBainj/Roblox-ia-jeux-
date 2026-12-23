--!nonstrict
--[[
	EnemyRuntime — ennemis d'un jeu généré : vagues, poursuite, coups, boss.

	Un ennemi = UNE pièce invisible ancrée, déplacée par le serveur dix fois par seconde ; chaque
	client dessine le personnage par-dessus et lisse le mouvement (AI_CORE_GameWorld).
	Les vagues sont communes à tous les joueurs présents : on se bat ensemble.

	EnemyRuntime.new(container, hooks) -> enemies | nil (jeu sans ennemis)
		hooks = { hit(player, damage), announce(text), cleared(), endless : boolean,
		          killed(boss)?, leaked(boss)? }
	Avec des repères AIC_PathPoint (défense) : les ennemis suivent le chemin sans s'occuper des
	joueurs ; un ennemi arrivé au bout disparaît (leaked) et compte comme passé.
	enemies:step(dt, actors)          actors = { { player, position }, ... }
	enemies:attack(position, look, damage) -> touchés, éliminés          (épée)
	enemies:shoot(position, look, damage) -> touchés, éliminés, impact?   (tir)
	enemies:hurt(index, damage) -> éliminé ?
	enemies:restart()  enemies:stop()
	enemies.total, .killed, .wave, .waves, .done
]]

local CollectionService = game:GetService("CollectionService")

local EnemyRuntime = {}
EnemyRuntime.__index = EnemyRuntime

local TAG = "AIC_Enemy"
local KINDS = {
	Monster = { hp = 40, speed = 9, damage = 12, name = "monstre" },
	Zombie = { hp = 40, speed = 8, damage = 14, name = "zombie" },
	Ghost = { hp = 40, speed = 6.5, damage = 22, name = "fantôme" },
}
-- variantes : tout le monde ne se bat pas pareil
local VARIANTS = {
	{ id = "Normal", hp = 1, speed = 1, damage = 1, scale = 1 },
	{ id = "Fast", hp = 0.5, speed = 1.55, damage = 0.7, scale = 0.8 },
	{ id = "Tank", hp = 2.5, speed = 0.7, damage = 1.5, scale = 1.4 },
}
local BOSS = { id = "Boss", hp = 9, speed = 0.95, damage = 2, scale = 2.6 }
local POWER = { { 0.7, 0.85 }, { 1, 1 }, { 1.35, 1.15 } } -- { vie et dégâts, vitesse }

local MAX_ALIVE = 14
local WAVE_PAUSE = 3
local SPAWN_EVERY = 0.7
local HIT_EVERY = 1.1
local REACH = 9 -- portée de l'épée
local SHOT_REACH = 75
local SHOT_NEAR = 18 -- en dessous, le blaster vise tout seul, où que regarde le joueur
local SHOT_CONE = 0.93 -- visée assistée : environ 20° de chaque côté
local SIGHT = 45 -- dans un labyrinthe, un fantôme ne sent que les joueurs proches

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

function EnemyRuntime.new(container, hooks)
	local count = container:GetAttribute("AIC_EnemyCount")
	if type(count) ~= "number" or count < 1 then
		return nil
	end
	-- restes d'une copie (réparation : le jeu est cloné avec ses ennemis)
	for _, child in ipairs(container:GetChildren()) do
		if CollectionService:HasTag(child, TAG) then
			child:Destroy()
		end
	end
	local spawns, obstacles, path = {}, {}, {}
	for _, part in ipairs(container:GetChildren()) do
		if CollectionService:HasTag(part, "AIC_EnemySpawn") then
			table.insert(spawns, part.Position)
		elseif CollectionService:HasTag(part, "AIC_PathPoint") then
			path[part:GetAttribute("AIC_Order")] = part.Position
		elseif part:IsA("BasePart") then
			local role = part:GetAttribute("AIC_Role")
			if role == "Cover" or role == "Hill" or CollectionService:HasTag(part, "AIC_Platform") then
				table.insert(obstacles, { position = part.Position, radius = part.Size.X / 2 + 1.5 })
			end
		end
	end
	if #spawns == 0 then
		return nil
	end
	local kind = container:GetAttribute("AIC_EnemyKind")
	local boss = container:GetAttribute("AIC_EnemyBoss") == true
	local self = setmetatable({
		container = container,
		hooks = hooks,
		spawns = spawns,
		obstacles = obstacles,
		path = #path > 1 and path or nil,
		kindId = KINDS[kind] and kind or "Monster",
		endless = hooks.endless == true,
		phase = container:GetAttribute("AIC_EnemyPhase") == true,
		count = count,
		boss = boss,
		waves = math.clamp(container:GetAttribute("AIC_EnemyWaves") or 1, 1, count),
		power = POWER[container:GetAttribute("AIC_EnemyPower") or 2] or POWER[2],
		total = count + (boss and 1 or 0),
		list = {},
	}, EnemyRuntime)
	self:restart()
	return self
end

function EnemyRuntime:name()
	return KINDS[self.kindId].name
end

function EnemyRuntime:restart()
	for _, enemy in ipairs(self.list) do
		enemy.part:Destroy()
	end
	table.clear(self.list)
	self.clock, self.killed, self.spawned, self.wave = 0, 0, 0, 0
	self.queue, self.nextSpawn, self.nextWave = 0, 0, 1.5
	self.bossSent, self.done = false, false
end

function EnemyRuntime:stop()
	self:restart()
	self.stopped = true
end

function EnemyRuntime:_spawn(variant, actors)
	-- le point d'apparition le moins proche d'un joueur parmi trois tirés au hasard
	local best, bestDistance = nil, -1
	for _ = 1, 3 do
		local spot = self.spawns[math.random(1, #self.spawns)]
		local nearest = math.huge
		for _, actor in ipairs(actors) do
			nearest = math.min(nearest, (actor.position - spot).Magnitude)
		end
		if nearest > bestDistance then
			best, bestDistance = spot, nearest
		end
	end
	local kind = KINDS[self.kindId]
	local size = Vector3.new(3, 5, 3) * variant.scale
	local part = Instance.new("Part")
	part.Name = "Enemy"
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	part.Transparency = 1
	part.Size = size
	part.CFrame = CFrame.new(best + Vector3.new(math.random(-3, 3), size.Y / 2 - 0.5, math.random(-3, 3)))
	local hp = math.floor(kind.hp * variant.hp * self.power[1] + 0.5)
	part:SetAttribute("AIC_Kind", self.kindId)
	part:SetAttribute("AIC_Variant", variant.id)
	part:SetAttribute("AIC_Scale", variant.scale)
	part:SetAttribute("AIC_HP", hp)
	part:SetAttribute("AIC_MaxHP", hp)
	CollectionService:AddTag(part, TAG)
	part.Parent = self.container
	table.insert(self.list, {
		part = part,
		hp = hp,
		speed = kind.speed * variant.speed * self.power[2],
		damage = math.floor(kind.damage * variant.damage * self.power[1] + 0.5),
		height = size.Y / 2,
		radius = size.X / 2,
		groundY = best.Y - 0.5,
		readyAt = 0,
		push = Vector3.zero,
		boss = variant == BOSS,
		travelled = 0,
		nextPoint = 2,
	})
end

function EnemyRuntime:_nextVariant()
	self.spawned += 1
	if self.spawned % 5 == 0 then
		return VARIANTS[3]
	elseif self.spawned % 3 == 0 then
		return VARIANTS[2]
	end
	return VARIANTS[1]
end

-- vagues : la dernière est suivie du boss ; sans fin : de plus en plus d'ennemis à la fois
function EnemyRuntime:_schedule(dt, actors)
	if self.done then
		return
	end
	self.nextSpawn -= dt
	if self.endless then
		local allowed = math.min(self.count, MAX_ALIVE, 3 + math.floor(self.clock / 10))
		if self.phase then
			allowed = math.min(self.count, MAX_ALIVE) -- labyrinthe : nombre constant
		end
		if self.boss and not self.bossSent and self.clock > 20 then
			self.bossSent = true
			self.hooks.announce("Le boss arrive !")
			self:_spawn(BOSS, actors)
		elseif #self.list < allowed and self.nextSpawn <= 0 then
			self.nextSpawn = 1.2
			self:_spawn(self:_nextVariant(), actors)
		end
		return
	end
	if self.queue > 0 then
		if self.nextSpawn <= 0 and #self.list < MAX_ALIVE then
			self.nextSpawn = SPAWN_EVERY
			self.queue -= 1
			self:_spawn(self:_nextVariant(), actors)
		end
		return
	end
	if #self.list > 0 then
		return
	end
	if self.killed >= self.total then
		self.done = true
		self.hooks.cleared()
		return
	end
	self.nextWave -= dt
	if self.nextWave > 0 then
		return
	end
	self.nextWave = WAVE_PAUSE
	if self.wave < self.waves then
		self.wave += 1
		-- part de cette vague : les restes vont aux dernières
		self.queue = math.floor(self.count * self.wave / self.waves)
			- math.floor(self.count * (self.wave - 1) / self.waves)
		self.hooks.announce(self.waves > 1 and ("Vague %d / %d !"):format(self.wave, self.waves) or "Ils arrivent !")
	elseif self.boss and not self.bossSent then
		self.bossSent = true
		self.hooks.announce("LE BOSS ARRIVE !")
		self:_spawn(BOSS, actors)
	end
end

-- le long du chemin ; vrai une fois au bout
function EnemyRuntime:_follow(enemy, dt)
	local target = self.path[enemy.nextPoint]
	local offset = flat(target - enemy.part.Position)
	local step = enemy.speed * dt
	enemy.travelled += step
	if offset.Magnitude <= step + 0.5 then
		enemy.nextPoint += 1
		return self.path[enemy.nextPoint] == nil
	end
	local at = enemy.part.Position + offset.Unit * step
	at = Vector3.new(at.X, enemy.groundY + enemy.height, at.Z)
	enemy.part.CFrame = CFrame.lookAt(at, at + offset)
	return false
end

function EnemyRuntime:_move(enemy, dt, actors)
	local position = enemy.part.Position
	local target, distance = nil, self.phase and SIGHT or math.huge
	for _, actor in ipairs(actors) do
		local d = flat(actor.position - position).Magnitude
		if d < distance then
			target, distance = actor, d
		end
	end
	local velocity = enemy.push
	enemy.push *= math.max(0, 1 - 6 * dt)
	local look = nil
	if target then
		look = flat(target.position - position)
		local reach = enemy.radius + 2.2
		if distance > reach * 0.8 then
			velocity += look.Unit * enemy.speed
		end
		-- frappe : à portée, et le joueur n'est pas perché
		if
			distance <= reach + 0.8
			and math.abs(target.position.Y - position.Y) < enemy.height + 3
			and self.clock >= enemy.readyAt
		then
			enemy.readyAt = self.clock + HIT_EVERY
			enemy.part:SetAttribute("AIC_Hit", self.clock) -- le client joue le coup
			self.hooks.hit(target.player, enemy.damage)
		end
	end
	local nextPosition = position + velocity * dt
	-- on ne se marche pas dessus
	for _, other in ipairs(self.list) do
		if other ~= enemy then
			local away = flat(nextPosition - other.part.Position)
			local minimum = enemy.radius + other.radius
			if away.Magnitude < minimum and away.Magnitude > 0.01 then
				nextPosition += away.Unit * (minimum - away.Magnitude) * 0.5
			end
		end
	end
	if not self.phase then
		for _, obstacle in ipairs(self.obstacles) do
			local away = flat(nextPosition - obstacle.position)
			if away.Magnitude < obstacle.radius and away.Magnitude > 0.01 then
				-- ressort de l'abri et glisse le long, pour le contourner
				local slide = Vector3.new(-away.Z, 0, away.X).Unit * enemy.speed * dt
				nextPosition += away.Unit * (obstacle.radius - away.Magnitude) + slide
			end
		end
	end
	local at = Vector3.new(nextPosition.X, enemy.groundY + enemy.height, nextPosition.Z)
	if look and look.Magnitude > 0.1 then
		enemy.part.CFrame = CFrame.lookAt(at, at + look)
	else
		enemy.part.CFrame = enemy.part.CFrame.Rotation + at
	end
end

function EnemyRuntime:step(dt, actors)
	if self.stopped or #actors == 0 then
		return -- personne dans le jeu : tout attend
	end
	self.clock += dt
	self:_schedule(dt, actors)
	if self.path then
		for i = #self.list, 1, -1 do
			local enemy = self.list[i]
			if self:_follow(enemy, dt) then
				table.remove(self.list, i)
				self.killed += 1
				enemy.part:Destroy()
				if self.hooks.leaked then
					self.hooks.leaked(enemy.boss)
				end
			end
		end
		return
	end
	for _, enemy in ipairs(self.list) do
		self:_move(enemy, dt, actors)
	end
end

function EnemyRuntime:hurt(index, damage)
	local enemy = self.list[index]
	enemy.hp -= damage
	enemy.part:SetAttribute("AIC_HP", math.max(0, enemy.hp))
	if enemy.hp > 0 then
		return false
	end
	self.killed += 1
	enemy.part:Destroy()
	table.remove(self.list, index)
	if self.hooks.killed then
		self.hooks.killed(enemy.boss)
	end
	return true
end

function EnemyRuntime:shoot(position, look, damage)
	look = flat(look)
	local best, bestDistance = nil, SHOT_REACH
	for i, enemy in ipairs(self.list) do
		local offset = flat(enemy.part.Position - position)
		local distance = offset.Magnitude
		local aimed = distance < SHOT_NEAR or (look.Magnitude > 0 and offset.Unit:Dot(look.Unit) > SHOT_CONE)
		if aimed and distance < bestDistance then
			best, bestDistance = i, distance
		end
	end
	if not best then
		return 0, 0, nil
	end
	local enemy = self.list[best]
	local impact = enemy.part.Position
	if bestDistance > 0.01 then -- recule un peu : de quoi se dégager quand on est entouré
		enemy.push = flat(impact - position).Unit * (enemy.boss and 4 or 20)
	end
	return 1, self:hurt(best, damage) and 1 or 0, impact
end

function EnemyRuntime:attack(position, look, damage)
	local hits, kills = 0, 0
	look = flat(look)
	for i = #self.list, 1, -1 do
		local enemy = self.list[i]
		local offset = enemy.part.Position - position
		local distance = flat(offset).Magnitude
		local facing = distance < 4 or (look.Magnitude > 0 and flat(offset).Unit:Dot(look.Unit) > 0.2)
		if distance <= REACH + enemy.radius and math.abs(offset.Y) < enemy.height + 6 and facing then
			hits += 1
			if distance > 0.01 then
				enemy.push = flat(offset).Unit * (enemy.boss and 6 or 26)
			end
			if self:hurt(i, damage) then
				kills += 1
			end
		end
	end
	return hits, kills
end

return EnemyRuntime

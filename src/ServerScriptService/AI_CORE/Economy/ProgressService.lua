--!nonstrict
--[[
	ProgressService — progression du joueur : XP, niveaux, étoiles par jeu, quêtes du jour, cadeau
	quotidien, traînée. Rangée dans profile.progress (PlayerProfile), sauvegardée par BloxHubService.

	ProgressService.new({ bloxhub, clock? })
		:OnJoin(player) / :OnLeave(player)
		:Win(player, run) -> résumé pour l'écran de fin, ou nil sans profil
			run = { gameKey, items, itemTotal, bonus, bonusTotal, checkpoints, deaths, score, powers, seconds?, record }
		:ClaimDaily(player) / :ClaimQuest(player, questId) / :EquipTrail(player, id | "") -> ok, message
		:Snapshot(userId) -> état pour le client
		.changed(player)   facultatif : appelé après chaque changement (ProgressNet)

	L'XP n'est donnée qu'à la victoire : relancer une partie sans la finir ne rapporte rien.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Rules = require(Shared:WaitForChild("ProgressRules"))

local MAX_GAMES = 200 -- étoiles gardées pour ce nombre de jeux

local ProgressService = {}
ProgressService.__index = ProgressService

function ProgressService.new(deps)
	assert(type(deps) == "table" and deps.bloxhub, "ProgressService.new : bloxhub requis")
	return setmetatable({
		_hub = deps.bloxhub,
		_clock = deps.clock or os.time,
		_connections = {}, -- player -> connexion CharacterAdded
	}, ProgressService)
end

-- progression du joueur, avec les quêtes du jour à jour (nil sans profil chargé)
function ProgressService:_progress(userId)
	local profile = self._hub:GetProfile(userId)
	if not profile then
		return nil
	end
	profile.progress = profile.progress or {}
	local p = profile.progress
	p.xp = p.xp or 0
	p.wins = p.wins or 0
	p.stars = p.stars or {}
	p.streak = p.streak or 0
	p.lastDaily = p.lastDaily or 0
	local today = Rules.day(self._clock())
	if p.day ~= today or not p.quests then
		p.day = today
		p.played = {} -- gameKey -> victoires du jour
		p.quests = {}
		for _, id in ipairs(Rules.questsFor(userId, today)) do
			table.insert(p.quests, { id = id, value = 0, claimed = false })
		end
	end
	return p, profile, today
end

local function totalStars(p)
	local n = 0
	for _, s in pairs(p.stars) do
		n += s
	end
	return n
end

local function claimable(p, today)
	local n = p.lastDaily < today and 1 or 0
	for _, q in ipairs(p.quests) do
		local def = Rules.quest(q.id)
		if def and not q.claimed and q.value >= def.goal then
			n += 1
		end
	end
	return n
end

local function setStat(player, name, value)
	if typeof(player) ~= "Instance" then
		return
	end
	local folder = player:FindFirstChild("leaderstats")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "leaderstats"
		folder.Parent = player
	end
	local v = folder:FindFirstChild(name)
	if not v then
		v = Instance.new("IntValue")
		v.Name = name
		v.Parent = folder
	end
	v.Value = value
end

function ProgressService:_refresh(player)
	local p, _, today = self:_progress(player.UserId)
	if not p then
		return
	end
	local level = Rules.levelFor(p.xp)
	player:SetAttribute("AIC_Level", level)
	player:SetAttribute("AIC_Claimable", claimable(p, today))
	setStat(player, "Niveau", level)
	setStat(player, "Étoiles", totalStars(p))
	if self.changed then
		self.changed(player)
	end
end

-- ajoute de l'XP ; retourne le niveau avant / après et les DevBux des niveaux passés
local function addXP(p, profile, amount)
	local before = Rules.levelFor(p.xp)
	p.xp += amount
	local after = Rules.levelFor(p.xp)
	local devbux, unlocks = 0, {}
	for level = before + 1, after do
		devbux += Rules.levelReward(level)
		for _, text in ipairs(Rules.unlocksAt(level)) do
			table.insert(unlocks, text)
		end
	end
	profile.devbux += devbux
	return before, after, devbux, unlocks
end

-- ------------------------------------------------------------------ traînée (visible par tous)

function ProgressService:_applyTrail(player)
	local character = typeof(player) == "Instance" and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	for _, name in ipairs({ "AIC_Trail", "AIC_TrailTop", "AIC_TrailBottom" }) do
		local old = root:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local p = self:_progress(player.UserId)
	local def = p and p.trail and Rules.trail(p.trail)
	if not def then
		return
	end
	local function attachment(name, y)
		local a = Instance.new("Attachment")
		a.Name = name
		a.Position = Vector3.new(0, y, 0.4)
		a.Parent = root
		return a
	end
	local keys = {}
	for i, color in ipairs(def.colors) do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#def.colors - 1), color))
	end
	local trail = Instance.new("Trail")
	trail.Name = "AIC_Trail"
	trail.Attachment0 = attachment("AIC_TrailTop", 0.9)
	trail.Attachment1 = attachment("AIC_TrailBottom", -1.4)
	trail.Color = ColorSequence.new(keys)
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.WidthScale = NumberSequence.new(1, 0.2)
	trail.LightEmission = 0.7
	trail.Lifetime = 0.55
	trail.Parent = root
end

-- ------------------------------------------------------------------ arrivée / départ

function ProgressService:OnJoin(player)
	if not self:_progress(player.UserId) then
		return
	end
	if typeof(player) == "Instance" and not self._connections[player] then
		self._connections[player] = player.CharacterAdded:Connect(function(character)
			if character:WaitForChild("HumanoidRootPart", 10) then
				self:_applyTrail(player)
			end
		end)
		self:_applyTrail(player)
	end
	self:_refresh(player)
end

function ProgressService:OnLeave(player)
	if self._connections[player] then
		self._connections[player]:Disconnect()
		self._connections[player] = nil
	end
end

-- ------------------------------------------------------------------ victoire

function ProgressService:Win(player, run)
	local p, profile = self:_progress(player.UserId)
	if not p then
		return nil
	end
	local key = tostring(run.gameKey)
	local stars, goals = Rules.stars(run)
	local repeats = p.played[key] or 0
	local gained = Rules.winXP(run, stars, repeats)
	p.played[key] = repeats + 1
	p.wins += 1

	local previous = p.stars[key] or 0
	if stars > previous then
		if previous == 0 then
			local n, any = 0, nil
			for k in pairs(p.stars) do
				n += 1
				any = k
			end
			if n >= MAX_GAMES then
				p.stars[any] = nil
			end
		end
		p.stars[key] = stars
	end

	local add = {
		items = run.items,
		wins = 1,
		bonus = run.bonus,
		stars = stars,
		flawless = run.deaths == 0 and 1 or 0,
		score = run.score,
		powers = run.powers,
	}
	local finished = {}
	for _, q in ipairs(p.quests) do
		local def = Rules.quest(q.id)
		if def and q.value < def.goal then
			q.value = math.min(def.goal, q.value + (add[def.stat] or 0))
			if q.value >= def.goal then
				table.insert(finished, def.text:format(def.goal))
			end
		end
	end

	local _, fromXP, fromNeed = Rules.levelFor(p.xp)
	local before, after, devbux, unlocks = addXP(p, profile, gained)
	local _, intoXP, need = Rules.levelFor(p.xp)
	self._hub:Commit(player.UserId)
	self:_refresh(player)
	return {
		stars = stars,
		goals = goals,
		hasBonus = (run.bonusTotal or 0) > 0,
		bestStars = math.max(previous, stars),
		score = run.score,
		seconds = run.seconds,
		record = run.record,
		xp = gained,
		levelBefore = before,
		levelAfter = after,
		ratioBefore = fromNeed and fromXP / fromNeed or 1,
		ratioAfter = need and intoXP / need or 1,
		devbux = devbux,
		unlocks = unlocks,
		quests = finished,
	}
end

-- ------------------------------------------------------------------ demandes du joueur

function ProgressService:ClaimDaily(player)
	local p, profile, today = self:_progress(player.UserId)
	if not p then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	if p.lastDaily >= today then
		return false, "Cadeau déjà récupéré : reviens demain !"
	end
	p.streak = p.lastDaily == today - 1 and p.streak + 1 or 1
	p.lastDaily = today
	local reward = Rules.dailyReward(p.streak)
	profile.devbux += reward
	self._hub:Commit(player.UserId)
	self:_refresh(player)
	return true, ("Cadeau du jour : +%d DevBux"):format(reward)
end

function ProgressService:ClaimQuest(player, questId)
	local p, profile = self:_progress(player.UserId)
	if not p then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	for _, q in ipairs(p.quests) do
		local def = Rules.quest(q.id)
		if q.id == questId and def then
			if q.claimed then
				return false, "Récompense déjà récupérée."
			end
			if q.value < def.goal then
				return false, "Cette quête n'est pas terminée."
			end
			q.claimed = true
			profile.devbux += def.devbux
			local before, after, devbux = addXP(p, profile, def.xp)
			self._hub:Commit(player.UserId)
			self:_refresh(player)
			local text = ("Quête : +%d DevBux, +%d XP"):format(def.devbux, def.xp)
			if after > before then
				text = ("Niveau %d ! +%d DevBux"):format(after, def.devbux + devbux)
			end
			return true, text
		end
	end
	return false, "Quête introuvable."
end

function ProgressService:EquipTrail(player, id)
	local p = self:_progress(player.UserId)
	if not p then
		return false, "Profil pas encore chargé : réessaie dans un instant."
	end
	if id == "" then
		p.trail = nil
	else
		local def = Rules.trail(id)
		if not def then
			return false, "Traînée inconnue."
		end
		if Rules.levelFor(p.xp) < def.level then
			return false, ("Niveau %d requis."):format(def.level)
		end
		p.trail = id
	end
	self._hub:Commit(player.UserId)
	self:_applyTrail(player)
	self:_refresh(player)
	return true
end

function ProgressService:Snapshot(userId)
	local p, _, today = self:_progress(userId)
	if not p then
		return nil
	end
	local level, into, need = Rules.levelFor(p.xp)
	local quests = {}
	for _, q in ipairs(p.quests) do
		table.insert(quests, { id = q.id, value = q.value, claimed = q.claimed })
	end
	-- série affichée : celle qu'aura le prochain cadeau
	local ready = p.lastDaily < today
	local nextStreak = (ready and p.lastDaily < today - 1) and 1 or p.streak + 1
	return {
		level = level,
		xp = into,
		need = need,
		wins = p.wins,
		stars = totalStars(p),
		quests = quests,
		dailyReady = ready,
		dailyStreak = nextStreak,
		dailyReward = Rules.dailyReward(nextStreak),
		trail = p.trail,
	}
end

return ProgressService

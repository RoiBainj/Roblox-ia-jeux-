--!nonstrict
--[[
	StudioService — les entreprises de Developer City : fonder, rejoindre, inviter, renommer, quitter.
	Toutes les décisions sont prises ici, côté serveur ; le client ne fait qu'envoyer une demande.

	Règles :
		- un joueur appartient à au plus un studio (directeur OU membre) ;
		- un studio libre peut être fondé par n'importe quel joueur sans studio ;
		- un studio compte au plus `maxMembers` personnes, directeur compris ;
		- on rejoint un studio sur invitation du directeur, ou après une demande acceptée par lui ;
		- seul le directeur invite, accepte, exclut et renomme ;
		- le nom est filtré par TextService (obligation Roblox) avant d'être affiché ;
		- quand le directeur quitte le serveur ou le studio, le studio redevient libre et ses membres
		  sont prévenus.

	API (toutes renvoient (true, info?) ou (false, raison)) :
		StudioService.new({ hub, maxMembers?, filter?, notify?, clock?, players? })
		:Claim(player, index)            :Leave(player)
		:Invite(owner, targetUserId)     :RespondInvite(player, accept)
		:RequestJoin(player, index)      :AnswerRequest(owner, userId, accept)
		:Kick(owner, userId)             :Rename(owner, name)
		:RoleOf(userId) -> (index, "owner" | "member") | nil
		:Crew(index) -> { owner = userId?, seats = { [1..7] = { userId, name } } }
			(1 = directeur ; un membre garde sa place tant qu'il reste dans le studio)
		:CanEnter(userId, index) -> boolean      (portes des studios)
		:Snapshot(userId) -> table               (état envoyé au client)
		:OnPlayerRemoving(player)
		studios.changed = function() end         (branché par CityNet : renvoie l'état aux clients)
]]

local NAME_MIN, NAME_MAX = 3, 24
local INVITE_TTL = 120 -- secondes
local DESKS = 7 -- bureaux par studio (InteriorLayout.DESKS)

local StudioService = {}
StudioService.__index = StudioService

local function defaultFilter(text, userId)
	local TextService = game:GetService("TextService")
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return nil, "Le filtre de texte Roblox est indisponible, réessaie plus tard."
	end
	return result
end

local function defaultNotify(player, text)
	if typeof(player) == "Instance" then
		player:SetAttribute("AIC_Toast", text .. "|" .. tostring(os.clock()))
	elseif type(player) == "table" and player.SetAttribute then
		player:SetAttribute("AIC_Toast", text)
	end
end

function StudioService.new(deps)
	assert(type(deps) == "table" and deps.hub, "StudioService.new: hub requis")
	return setmetatable({
		_hub = deps.hub,
		_max = deps.maxMembers or 4,
		_filter = deps.filter or defaultFilter,
		_notify = deps.notify or defaultNotify,
		_clock = deps.clock or os.clock,
		_findPlayer = deps.findPlayer or function(userId)
			return game:GetService("Players"):GetPlayerByUserId(userId)
		end,
		_members = {}, -- [index] = { [userId] = displayName }
		_seats = {}, -- [index] = { [2..7] = userId } ; une place sans membre actuel est libre
		_invites = {}, -- [userId] = { index, from, at }
		_requests = {}, -- [index] = { [userId] = { name, at } }
		changed = nil,
	}, StudioService)
end

local function nameOf(player)
	return player.DisplayName or player.Name or ("Joueur " .. tostring(player.UserId))
end

function StudioService:_changed(index)
	if index then
		local names = {}
		for _, n in pairs(self._members[index] or {}) do
			names[#names + 1] = n
		end
		table.sort(names)
		self._hub:SetMembers(index, names)
	end
	if self.changed then
		self.changed()
	end
end

function StudioService:RoleOf(userId)
	local owned = self._hub:GetBaseIndex(userId)
	if owned then
		return owned, "owner"
	end
	for index, members in pairs(self._members) do
		if members[userId] then
			return index, "member"
		end
	end
	return nil
end

function StudioService:_size(index)
	local n = self._hub:GetOwner(index) and 1 or 0
	for _ in pairs(self._members[index] or {}) do
		n += 1
	end
	return n
end

function StudioService:CanEnter(userId, index)
	if not self._hub:GetOwner(index) then
		return true -- studio libre : visite ouverte
	end
	local mine = self:RoleOf(userId)
	return mine == index
end

function StudioService:Claim(player, index)
	if type(index) ~= "number" or index % 1 ~= 0 then
		return false, "Studio inconnu."
	end
	if self:RoleOf(player.UserId) then
		return false, "Tu fais déjà partie d'un studio. Quitte-le d'abord."
	end
	if self._hub:GetOwner(index) then
		return false, "Ce studio a déjà un directeur."
	end
	local got = self._hub:Assign(player, index)
	if got ~= index then
		return false, "Ce studio n'est pas disponible."
	end
	self._invites[player.UserId] = nil
	self:_clearRequestsFrom(player.UserId)
	self._notify(player, ("Tu as fondé le studio %s !"):format(self._hub:GetStudioName(index)))
	self:_changed(index)
	return true, index
end

-- Studio d'office pour créer un jeu : le sien, sinon le premier libre.
-- leave = true : quitte d'abord le studio dont il est membre. -> index | (nil, raison, code)
function StudioService:ClaimFree(player, leave)
	local mine, role = self:RoleOf(player.UserId)
	if role == "owner" then
		return mine
	end
	local free
	for index = 1, self._hub:GetStudioCount() do
		if not self._hub:GetOwner(index) then
			free = index
			break
		end
	end
	if not free then
		return nil, "Tous les studios sont pris sur ce serveur. Joue aux jeux des autres en attendant !", "full"
	end
	if role == "member" then
		if not leave then
			return nil, "Tu fais partie d'un autre studio. Le quitter pour créer le tien ?", "member"
		end
		self:Leave(player)
	end
	local claimed, why = self:Claim(player, free)
	if not claimed then
		return nil, why
	end
	return free
end

function StudioService:_clearRequestsFrom(userId)
	for _, list in pairs(self._requests) do
		list[userId] = nil
	end
end

function StudioService:_dissolve(index, reason)
	for userId in pairs(self._members[index] or {}) do
		local p = self._findPlayer(userId)
		if p then
			self._notify(p, reason)
		end
	end
	self._members[index] = nil
	self._requests[index] = nil
	for userId, inv in pairs(self._invites) do
		if inv.index == index then
			self._invites[userId] = nil
		end
	end
end

function StudioService:Leave(player)
	local index, role = self:RoleOf(player.UserId)
	if not index then
		return false, "Tu n'appartiens à aucun studio."
	end
	if role == "owner" then
		local name = self._hub:GetStudioName(index)
		self:_dissolve(index, ("Le directeur a fermé le studio %s."):format(name))
		self._hub:Release(player)
		self._notify(player, ("Tu as quitté la direction de %s : le studio est de nouveau libre."):format(name))
	else
		self._members[index][player.UserId] = nil
		local owner = self._findPlayer(self._hub:GetOwner(index))
		if owner then
			self._notify(owner, ("%s a quitté ton studio."):format(nameOf(player)))
		end
		self._notify(player, "Tu as quitté le studio.")
	end
	self:_changed(index)
	return true
end

function StudioService:Invite(owner, targetUserId)
	local index, role = self:RoleOf(owner.UserId)
	if role ~= "owner" then
		return false, "Seul le directeur d'un studio peut inviter."
	end
	if type(targetUserId) ~= "number" or targetUserId == owner.UserId then
		return false, "Joueur invalide."
	end
	local target = self._findPlayer(targetUserId)
	if not target then
		return false, "Ce joueur n'est pas sur le serveur."
	end
	if self:RoleOf(targetUserId) then
		return false, "Ce joueur fait déjà partie d'un studio."
	end
	if self:_size(index) >= self._max then
		return false, ("Ton studio est complet (%d personnes maximum)."):format(self._max)
	end
	self._invites[targetUserId] = { index = index, from = owner.UserId, at = self._clock() }
	self._notify(
		target,
		("%s t'invite à rejoindre le studio %s (panneau Studios)."):format(
			nameOf(owner),
			self._hub:GetStudioName(index)
		)
	)
	self._notify(owner, ("Invitation envoyée à %s."):format(nameOf(target)))
	self:_changed(nil)
	return true
end

-- la plus petite place libre : les autres membres ne changent jamais de bureau
function StudioService:_takeSeat(index, userId)
	local seats, members = self._seats[index] or {}, self._members[index]
	self._seats[index] = seats
	for seat = 2, DESKS do
		if seats[seat] == userId then
			seats[seat] = nil
		end
	end
	for seat = 2, DESKS do
		if not members[seats[seat]] then
			seats[seat] = userId
			return
		end
	end
end

function StudioService:Count()
	return self._hub:GetStudioCount()
end

function StudioService:Crew(index)
	local owner = self._hub:GetOwner(index)
	local members, seats = self._members[index] or {}, {}
	if owner then
		seats[1] = { userId = owner, name = self._hub:GetOwnerName(index) }
	end
	for seat, userId in pairs(self._seats[index] or {}) do
		if members[userId] then
			seats[seat] = { userId = userId, name = members[userId] }
		end
	end
	return { owner = owner, seats = seats }
end

function StudioService:_addMember(index, player)
	self._members[index] = self._members[index] or {}
	self:_takeSeat(index, player.UserId)
	self._members[index][player.UserId] = nameOf(player)
	self._invites[player.UserId] = nil
	self:_clearRequestsFrom(player.UserId)
	self:_changed(index)
end

function StudioService:RespondInvite(player, accept)
	local inv = self._invites[player.UserId]
	if not inv then
		return false, "Aucune invitation en attente."
	end
	self._invites[player.UserId] = nil
	if self._clock() - inv.at > INVITE_TTL then
		self:_changed(nil)
		return false, "L'invitation a expiré."
	end
	local owner = self._hub:GetOwner(inv.index)
	if owner ~= inv.from then
		self:_changed(nil)
		return false, "Ce studio a changé de directeur : l'invitation n'est plus valable."
	end
	local ownerPlayer = self._findPlayer(owner)
	if not accept then
		if ownerPlayer then
			self._notify(ownerPlayer, ("%s a refusé ton invitation."):format(nameOf(player)))
		end
		self:_changed(nil)
		return true, "refusée"
	end
	if self:RoleOf(player.UserId) then
		return false, "Tu fais déjà partie d'un studio."
	end
	if self:_size(inv.index) >= self._max then
		return false, "Le studio est complet."
	end
	self:_addMember(inv.index, player)
	self._notify(player, ("Bienvenue chez %s !"):format(self._hub:GetStudioName(inv.index)))
	if ownerPlayer then
		self._notify(ownerPlayer, ("%s a rejoint ton studio."):format(nameOf(player)))
	end
	return true, inv.index
end

function StudioService:RequestJoin(player, index)
	if type(index) ~= "number" then
		return false, "Studio inconnu."
	end
	local owner = self._hub:GetOwner(index)
	if not owner then
		return false, "Ce studio est libre : tu peux le fonder."
	end
	if self:RoleOf(player.UserId) then
		return false, "Tu fais déjà partie d'un studio."
	end
	if self:_size(index) >= self._max then
		return false, "Ce studio est complet."
	end
	self._requests[index] = self._requests[index] or {}
	self._requests[index][player.UserId] = { name = nameOf(player), at = self._clock() }
	local ownerPlayer = self._findPlayer(owner)
	if ownerPlayer then
		self._notify(ownerPlayer, ("%s demande à rejoindre ton studio (panneau Studios)."):format(nameOf(player)))
	end
	self._notify(player, "Demande envoyée au directeur.")
	self:_changed(nil)
	return true
end

function StudioService:AnswerRequest(owner, userId, accept)
	local index, role = self:RoleOf(owner.UserId)
	if role ~= "owner" then
		return false, "Seul le directeur peut répondre aux demandes."
	end
	local list = self._requests[index]
	if not list or not list[userId] then
		return false, "Demande introuvable."
	end
	list[userId] = nil
	local player = self._findPlayer(userId)
	if not accept then
		if player then
			self._notify(player, ("Ta demande pour %s a été refusée."):format(self._hub:GetStudioName(index)))
		end
		self:_changed(nil)
		return true, "refusée"
	end
	if not player then
		self:_changed(nil)
		return false, "Ce joueur n'est plus sur le serveur."
	end
	if self:RoleOf(userId) then
		self:_changed(nil)
		return false, "Ce joueur a déjà rejoint un autre studio."
	end
	if self:_size(index) >= self._max then
		return false, "Ton studio est complet."
	end
	self:_addMember(index, player)
	self._notify(player, ("Ta demande est acceptée : bienvenue chez %s !"):format(self._hub:GetStudioName(index)))
	return true, index
end

function StudioService:Kick(owner, userId)
	local index, role = self:RoleOf(owner.UserId)
	if role ~= "owner" then
		return false, "Seul le directeur peut exclure un membre."
	end
	local members = self._members[index]
	if not members or not members[userId] then
		return false, "Ce joueur n'est pas membre de ton studio."
	end
	members[userId] = nil
	local p = self._findPlayer(userId)
	if p then
		self._notify(p, ("Tu ne fais plus partie de %s."):format(self._hub:GetStudioName(index)))
	end
	self:_changed(index)
	return true
end

function StudioService:Rename(owner, name)
	local index, role = self:RoleOf(owner.UserId)
	if role ~= "owner" then
		return false, "Seul le directeur peut renommer le studio."
	end
	if type(name) ~= "string" then
		return false, "Nom invalide."
	end
	name = name:gsub("[%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if utf8.len(name) == nil or utf8.len(name) < NAME_MIN or utf8.len(name) > NAME_MAX then
		return false, ("Le nom doit faire entre %d et %d caractères."):format(NAME_MIN, NAME_MAX)
	end
	local filtered, why = self._filter(name, owner.UserId)
	if not filtered then
		return false, why or "Nom refusé."
	end
	local visible = string.gsub(tostring(filtered), "#", "")
	if visible == "" then
		return false, "Ce nom a été filtré par Roblox : choisis-en un autre."
	end
	filtered = tostring(filtered)
	self._hub:SetStudioName(index, filtered)
	self._notify(owner, ("Ton studio s'appelle maintenant %s."):format(filtered))
	self:_changed(index)
	return true, filtered
end

function StudioService:OnPlayerRemoving(player)
	local index, role = self:RoleOf(player.UserId)
	self._invites[player.UserId] = nil
	self:_clearRequestsFrom(player.UserId)
	if role == "owner" then
		self:_dissolve(
			index,
			("Le directeur de %s s'est déconnecté : le studio est de nouveau libre."):format(
				self._hub:GetStudioName(index)
			)
		)
		self._hub:Release(player)
		self:_changed(index)
	elseif role == "member" then
		self._members[index][player.UserId] = nil
		self:_changed(index)
	end
end

-- État lisible par le client (aucune donnée privée : noms affichés et compteurs).
function StudioService:Snapshot(userId)
	local studios = {}
	for index = 1, self._hub:GetStudioCount() do
		local owner = self._hub:GetOwner(index)
		local members = {}
		for id, n in pairs(self._members[index] or {}) do
			members[#members + 1] = { userId = id, name = n }
		end
		table.sort(members, function(a, b)
			return a.name < b.name
		end)
		studios[index] = {
			index = index,
			name = self._hub:GetStudioName(index),
			owner = owner and self._hub:GetOwnerName(index) or nil,
			ownerId = owner,
			members = members,
			size = self:_size(index),
			max = self._max,
		}
	end
	local myIndex, role = self:RoleOf(userId)
	local requests = {}
	if role == "owner" then
		for id, r in pairs(self._requests[myIndex] or {}) do
			requests[#requests + 1] = { userId = id, name = r.name }
		end
	end
	local inv = self._invites[userId]
	local invite = nil
	if inv and self._clock() - inv.at <= INVITE_TTL then
		invite =
			{ index = inv.index, name = self._hub:GetStudioName(inv.index), from = self._hub:GetOwnerName(inv.index) }
	end
	return { studios = studios, mine = myIndex, role = role, requests = requests, invite = invite, max = self._max }
end

return StudioService

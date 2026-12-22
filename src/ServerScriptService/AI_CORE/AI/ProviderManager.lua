--!nonstrict
--[[
	ProviderManager — fournisseurs d'IA externes FACULTATIFS.

	Aucun fournisseur n'est enregistré par défaut : le AI CORE fonctionne sans. Un profil n'est
	considéré "connecté" que si un fournisseur réel est enregistré ET activé pour lui.
	Aucune clé d'API ne doit jamais se trouver dans un LocalScript ni dans ce dépôt.

	Contrat d'un fournisseur :
		{ id = "string", profileId = "gpt", Complete = function(self, prompt) -> (string?, string?) }

	API :
		ProviderManager.new(errorManager)
		:Register(provider)        -> (true) | (false, ErrorRecord)
		:SetEnabled(id, enabled)
		:GetForProfile(profileId)  -> provider? (activé uniquement)
		:IsConnected(profileId)    -> boolean
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local ProviderManager = {}
ProviderManager.__index = ProviderManager

function ProviderManager.new(errorManager)
	return setmetatable({ _errors = errorManager, _providers = {}, _enabled = {} }, ProviderManager)
end

function ProviderManager:Register(provider)
	if
		type(provider) ~= "table"
		or type(provider.id) ~= "string"
		or type(provider.profileId) ~= "string"
		or type(provider.Complete) ~= "function"
	then
		return false, self._errors:Create(Constants.ErrorCode.ModuleInvalid, "Fournisseur invalide.", "ProviderManager")
	end
	if self._providers[provider.id] then
		return false,
			self._errors:Create(
				Constants.ErrorCode.ModuleInvalid,
				"Fournisseur déjà enregistré : " .. provider.id,
				"ProviderManager"
			)
	end
	self._providers[provider.id] = provider
	self._enabled[provider.id] = false -- désactivé tant que l'administrateur ne l'active pas
	return true
end

function ProviderManager:SetEnabled(id, enabled)
	if self._providers[id] then
		self._enabled[id] = enabled == true
		return true
	end
	return false
end

function ProviderManager:GetForProfile(profileId)
	for id, provider in pairs(self._providers) do
		if provider.profileId == profileId and self._enabled[id] then
			return provider
		end
	end
	return nil
end

function ProviderManager:IsConnected(profileId)
	return self:GetForProfile(profileId) ~= nil
end

return ProviderManager

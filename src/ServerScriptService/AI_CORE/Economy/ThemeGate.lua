--!nonstrict
--[[
	ThemeGate — quels décors un joueur peut utiliser dans l'Assistant IA.

	Un décor est débloqué s'il est « starter » dans CityCatalog.Themes (Jungle, Glace, Nuit) ou
	s'il a été acheté (profile.purchases[themeId] = true). Un décor verrouillé est remplacé par le
	décor de repli (Jungle) et signalé, pour que l'Assistant le dise au joueur.

		ThemeGate.isUnlocked(themeId, profile) -> boolean
		ThemeGate.resolve(themeId?, profile?) -> (themeId?, lockedId?)
		ThemeGate.fallback() -> "Jungle"
		ThemeGate.get(themeId) -> entrée du catalogue ou nil
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Catalog = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("CityCatalog"))

local FALLBACK = "Jungle"

local ThemeGate = {}

function ThemeGate.get(themeId)
	for _, t in ipairs(Catalog.Themes) do
		if t.id == themeId then
			return t
		end
	end
	return nil
end

function ThemeGate.fallback()
	return FALLBACK
end

function ThemeGate.isUnlocked(themeId, profile)
	local entry = ThemeGate.get(themeId)
	if not entry then
		return false
	end
	if entry.starter then
		return true
	end
	local purchases = type(profile) == "table" and profile.purchases
	return type(purchases) == "table" and purchases[themeId] == true
end

function ThemeGate.resolve(themeId, profile)
	if type(themeId) ~= "string" or not ThemeGate.get(themeId) then
		return nil, nil -- pas de décor demandé (ou inconnu) : le générateur garde son défaut
	end
	if ThemeGate.isUnlocked(themeId, profile) then
		return themeId, nil
	end
	return FALLBACK, themeId
end

return ThemeGate

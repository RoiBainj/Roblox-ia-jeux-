--!nonstrict
--[[
	PetRules — animaux des mini-jeux « Animaux » : bonus et chances de chaque œuf (fonctions pures).
	Les œufs se paient uniquement avec les pièces du mini-jeu en cours.
]]

local PetRules = {}

PetRules.Pets = { -- bonus : pièces en plus par pièce ramassée
	Chien = { name = "Chien", emoji = "🐶", bonus = 1, color = Color3.fromRGB(190, 135, 85) },
	Chat = { name = "Chat", emoji = "🐱", bonus = 1, color = Color3.fromRGB(245, 165, 80) },
	Lapin = { name = "Lapin", emoji = "🐰", bonus = 2, color = Color3.fromRGB(240, 235, 235) },
	Panda = { name = "Panda", emoji = "🐼", bonus = 3, color = Color3.fromRGB(235, 235, 240) },
	Tigre = { name = "Tigre", emoji = "🐯", bonus = 4, color = Color3.fromRGB(255, 150, 50) },
	Licorne = { name = "Licorne", emoji = "🦄", bonus = 7, color = Color3.fromRGB(235, 170, 255) },
	Dragon = { name = "Dragon", emoji = "🐲", bonus = 12, color = Color3.fromRGB(90, 210, 120) },
}

-- { animal, chances en % } ; chaque œuf totalise 100
PetRules.Eggs = {
	{ { "Chien", 45 }, { "Chat", 45 }, { "Lapin", 10 } },
	{ { "Lapin", 50 }, { "Panda", 35 }, { "Tigre", 15 } },
	{ { "Tigre", 55 }, { "Licorne", 33 }, { "Dragon", 12 } },
}

-- number : 1..100
function PetRules.roll(egg, number)
	local total = 0
	for _, entry in ipairs(PetRules.Eggs[egg]) do
		total += entry[2]
		if number <= total then
			return entry[1]
		end
	end
	return PetRules.Eggs[egg][1][1]
end

-- « 🐶 45 %  🐱 45 %  🐰 10 % »
function PetRules.odds(egg)
	local list = {}
	for _, entry in ipairs(PetRules.Eggs[egg] or {}) do
		table.insert(list, ("%s %d %%"):format(PetRules.Pets[entry[1]].emoji, entry[2]))
	end
	return table.concat(list, "  ")
end

return PetRules

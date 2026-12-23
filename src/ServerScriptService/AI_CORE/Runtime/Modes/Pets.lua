--!nonstrict
--[[
	Pets — un œuf donne un animal au hasard qui suit le joueur et multiplie ses pièces. Les chances
	sont affichées sur le socle (AI_CORE_GameWorld). Attribut AIC_Pets = "Chat,Dragon".
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Attr = require(Shared:WaitForChild("Constants")).PlayerAttr
local PetRules = require(Shared:WaitForChild("PetRules"))

return function(ctx)
	if not ctx.container:GetAttribute("AIC_Pets") then
		return nil
	end
	local owned = {}
	local limit = ctx.container:GetAttribute("AIC_Pets") -- taille de l'équipe
	local mode = {}

	local function publish(player)
		local names, bonus = {}, 0
		for _, id in ipairs(owned[player]) do
			table.insert(names, id)
			bonus += PetRules.Pets[id].bonus
		end
		player:SetAttribute(Attr.Pets, table.concat(names, ","))
		ctx.coinBonus(player, bonus)
	end

	function mode.start(player)
		owned[player] = {}
		publish(player)
	end

	function mode.removed(player)
		owned[player] = nil
	end

	function mode.bought(player, kind, value)
		local mine = owned[player]
		if kind ~= "Egg" or not mine then
			return
		end
		local id = PetRules.roll(value, math.random(1, 100))
		table.insert(mine, id)
		table.sort(mine, function(a, b)
			return PetRules.Pets[a].bonus > PetRules.Pets[b].bonus
		end)
		while #mine > limit do -- l'équipe garde les meilleurs
			table.remove(mine)
		end
		publish(player)
		local pet = PetRules.Pets[id]
		ctx.api.toast(player, ("%s %s ! +%d par pièce"):format(pet.emoji, pet.name, pet.bonus))
	end

	function mode.status(player)
		return owned[player] and ("🐶 %d / %d"):format(#owned[player], limit) or nil
	end

	return mode
end

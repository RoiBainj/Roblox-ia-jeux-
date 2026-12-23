--!nonstrict
--[[
	Farming — passer sur une parcelle récolte si c'est mûr, puis replante aussitôt. Chaque joueur a son
	potager : attribut AIC_Plots = "parcelle:planté à:durée:niveau;..." (dessin : AI_CORE_GameWorld).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Attr = require(Shared:WaitForChild("Constants")).PlayerAttr

local GROW = 7
local VALUES = { 2, 5, 12, 30 } -- carotte, fraise, citrouille, plante dorée

return function(ctx)
	local plots = ctx.named("Plot_")
	if not ctx.container:GetAttribute("AIC_Farm") or #plots == 0 then
		return nil
	end
	local farms = {}
	local mode = {}

	local function publish(player, farm)
		local list = {}
		for i = 1, #plots do
			local crop = farm.crops[i]
			if crop then
				table.insert(list, ("%d:%.1f:%.1f:%d"):format(i, crop.at, crop.grow, crop.level))
			end
		end
		player:SetAttribute(Attr.Plots, table.concat(list, ";"))
	end

	function mode.start(player)
		farms[player] = { crops = {}, level = 1, grow = GROW, harvested = 0 }
		publish(player, farms[player])
	end

	function mode.removed(player)
		farms[player] = nil
	end

	function mode.bought(player, kind, value)
		local farm = farms[player]
		if farm and kind == "Seed" then
			farm.level = math.max(farm.level, value)
		elseif farm and kind == "Water" then
			farm.grow = GROW * value
		end
	end

	function mode.status(player)
		local farm = farms[player]
		return farm and ("🥕 %d"):format(farm.harvested) or nil
	end

	function mode.step(_, actors)
		local t = workspace:GetServerTimeNow()
		for _, actor in ipairs(actors) do
			local farm = farms[actor.player]
			if not farm then
				continue
			end
			local changed, target = false, nil
			for i, plot in ipairs(plots) do
				local crop = farm.crops[i]
				local ripe = crop and t - crop.at >= crop.grow
				if (not crop or ripe) and ctx.over(plot, actor.position, 0.5) then
					if ripe then
						farm.harvested += 1
						ctx.addMoney(actor.player, VALUES[crop.level])
						ctx.api.addScore(actor.player, VALUES[crop.level])
					end
					farm.crops[i] = { at = t, grow = farm.grow, level = farm.level }
					changed = true
				elseif not crop or ripe then
					local distance = (plot.Position - actor.position).Magnitude
					if not target or distance < target.distance then
						target = { plot = plot, distance = distance }
					end
				end
			end
			if changed then
				publish(actor.player, farm)
			end
			-- le guide montre la prochaine parcelle à visiter, sauf si un étal est abordable
			ctx.target(actor.player, target and not ctx.canBuy(actor.player) and target.plot.Position or nil)
		end
	end

	return mode
end

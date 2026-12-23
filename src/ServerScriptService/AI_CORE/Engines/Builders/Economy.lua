--!nonstrict
--[[
	Builder Economy — les pièces deviennent de l'argent (règle : Runtime/GameModes).
	Seul sur le terrain : simulateur (pièces partout, elles reviennent, monument à acheter).
	Avec un autre terrain : l'argent s'ajoute au jeu sans changer son but.
]]

return {
	phase = 2,
	Build = function(ctx, params)
		local state, random = ctx.state, ctx.random
		ctx.container:SetAttribute("AIC_Economy", true)
		ctx.container:SetAttribute("AIC_StartingMoney", params.startingMoney)
		if state.platforms or state.maze or state.track or state.hills or state.board then
			return true
		end
		ctx.container:SetAttribute("AIC_CoinsReturn", true)
		state.economy = { goalPrice = params.goalPrice }
		local reach = state.mapSize / 2 - 8
		local spots = {}
		for _ = 1, 400 do
			local position = Vector3.new(random:NextNumber(-reach + 26, reach), 0, random:NextNumber(-reach, reach))
			local clear = true
			for _, other in ipairs(spots) do
				if (other - position).Magnitude < 9 then
					clear = false
					break
				end
			end
			if clear then
				table.insert(spots, position)
			end
		end
		state.itemSpots = {}
		for _, spot in ipairs(spots) do
			table.insert(state.itemSpots, spot + Vector3.new(0, state.groundTop + 2.5, 0))
		end
		return true
	end,
}

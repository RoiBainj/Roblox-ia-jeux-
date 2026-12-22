--!nonstrict
--[[
	Builder RisingLava — réglages de la lave qui monte (règle : Runtime/GameModes ; aucune pièce :
	la lave est propre à chaque joueur, dessinée chez lui par AI_CORE_GameWorld).
	Elle s'arrête sous l'arrivée : le sommet est toujours un refuge.
]]

return {
	phase = 4,
	Build = function(ctx, params)
		local state = ctx.state
		ctx.container:SetAttribute("AIC_LavaSpeed", params.speed / 10)
		local top = state.towerTop or (state.endPosition and state.endPosition.Y) or 1
		ctx.container:SetAttribute("AIC_LavaRise", math.max(0, top - state.groundTop - 3))
		return true
	end,
}

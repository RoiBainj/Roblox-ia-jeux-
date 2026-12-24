--!nonstrict
--[[
	Builder Combat — dégâts de l'épée (donnée au joueur par Runtime/GameModes ; armed = 0 : sans arme).
]]

return {
	phase = 2,
	Build = function(ctx, params)
		ctx.container:SetAttribute("AIC_Damage", params.armed ~= 0 and params.damage or 0)
		ctx.container:SetAttribute("AIC_Ranged", params.ranged == 1)
		return true
	end,
}

--!nonstrict
--[[
	Builder Lives — fixe le nombre de vies (règle appliquée par le runtime : à zéro, retour au départ).
	Attribut du container : AIC_Lives.
]]

return {
	phase = 4,
	Build = function(ctx, params)
		ctx.container:SetAttribute("AIC_Lives", params.lives)
		return true
	end,
}

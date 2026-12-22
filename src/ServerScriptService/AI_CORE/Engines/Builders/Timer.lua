--!nonstrict
--[[
	Builder Timer — active le chrono de la partie (aucune pièce créée : la règle est dans le runtime).
	Attributs du container : AIC_TimerEnabled = true, AIC_ParSeconds = temps cible (0 = aucun).
]]

return {
	phase = 4,
	Build = function(ctx, params)
		ctx.container:SetAttribute("AIC_TimerEnabled", true)
		ctx.container:SetAttribute("AIC_ParSeconds", params.parSeconds)
		return true
	end,
}

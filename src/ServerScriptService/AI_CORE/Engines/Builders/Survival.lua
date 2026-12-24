--!nonstrict
-- Builder Survival — durée à tenir sans mourir (règle : Runtime/GameModes).

return {
	phase = 4,
	Build = function(ctx, params)
		ctx.container:SetAttribute("AIC_SurviveSeconds", params.seconds or 75)
		return true
	end,
}

--!nonstrict
-- Builder Zombies — les ennemis posés par Enemies deviennent des zombies.

return {
	phase = 4,
	Build = function(ctx, params)
		ctx.container:SetAttribute("AIC_EnemyKind", "Zombie")
		ctx.container:SetAttribute("AIC_EnemyCount", params.count)
		return true
	end,
}

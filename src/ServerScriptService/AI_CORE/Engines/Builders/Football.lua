--!nonstrict
-- Builder Football — terrain, but, gardien et défenseurs mobiles, ballon (règles : Runtime/Modes).

local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local HALF_X, HALF_Z, MOUTH = 50, 30, 11 -- demi-terrain, demi-largeur du but

return {
	phase = 2,
	Build = function(ctx, params)
		local ground = ctx.state.groundTop
		local part = Board.maker(ctx, "Football")
		local function wall(name, size, position)
			part(name, size, position, nil, "Wall")
		end
		local h = 9
		wall("FenceBack", Vector3.new(1.5, h, 2 * HALF_Z), Vector3.new(-HALF_X, ground + h / 2, 0))
		for i, sign in ipairs({ -1, 1 }) do
			wall("FenceSide_" .. i, Vector3.new(2 * HALF_X, h, 1.5), Vector3.new(0, ground + h / 2, sign * HALF_Z))
			local width = HALF_Z - MOUTH
			wall(
				"FenceGoal_" .. i,
				Vector3.new(1.5, h, width),
				Vector3.new(HALF_X, ground + h / 2, sign * (MOUTH + width / 2))
			)
			wall("Net_" .. i, Vector3.new(9, h, 0.6), Vector3.new(HALF_X + 4.5, ground + h / 2, sign * MOUTH))
		end
		local white = Color3.new(1, 1, 1)
		wall("NetBack", Vector3.new(0.6, h, 2 * MOUTH), Vector3.new(HALF_X + 9, ground + h / 2, 0))
		local bar = part("Crossbar", Vector3.new(1.6, 1.2, 2 * MOUTH + 2), Vector3.new(HALF_X, ground + h, 0), white)
		bar.Material = Enum.Material.Neon
		for i, x in ipairs({ -HALF_X + 1, 0, 32 }) do
			local line =
				part("Line_" .. i, Vector3.new(0.7, 0.1, 2 * HALF_Z - 2), Vector3.new(x, ground + 0.05, 0), white)
			line.CanCollide = false
		end
		-- joueurs adverses : le ballon rebondit dessus, eux ne font mal à personne
		local function opponent(name, x, amp, speed, phase, color)
			for _, spec in ipairs({
				{ "", Vector3.new(2, 5, 5), 2.5, color },
				{ "Head", Vector3.new(2, 2, 2), 6, Color3.fromRGB(240, 200, 165) },
			}) do
				local p = part(name .. spec[1], spec[2], Vector3.new(x, ground + spec[3], 0), spec[4])
				p.CanCollide = false
				p:SetAttribute("AIC_Harmless", true)
				Util.mover(p, "Slide", speed, phase, amp)
			end
		end
		opponent("Keeper", HALF_X - 4, MOUTH - 3, params.keeper / 10, 0, Color3.fromRGB(255, 200, 60))
		for k = 1, params.defenders do
			opponent("Defender_" .. k, 34 - k * 11, 20, 0.6 + k * 0.12, k * 2, Color3.fromRGB(225, 75, 80))
		end
		local ball = part("Ball", Vector3.new(4, 4, 4), Vector3.new(-14, ground + 2.1, 0), white)
		ball.Shape = Enum.PartType.Ball
		ball.CustomPhysicalProperties = PhysicalProperties.new(0.25, 0.5, 0.65)
		Util.moveSpawn(ctx, Vector3.new(-32, 1, 0), Vector3.new(0, 1, 0))
		Board.claim(ctx, {
			Vector3.new(-30, ground + 2.5, 18),
			Vector3.new(-30, ground + 2.5, -18),
			Vector3.new(5, ground + 2.5, 22),
			Vector3.new(5, ground + 2.5, -22),
		})
		Board.objective(ctx)
		ctx.container:SetAttribute("AIC_FootballGoals", params.goals)
		return true
	end,
}

--!nonstrict
-- Builder Quiz — deux plateaux VRAI / FAUX au-dessus du vide (questions et règles : Runtime/Modes).

local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local TOP = 14

return {
	phase = 2,
	Build = function(ctx, params)
		local part = Board.maker(ctx, "Quiz")
		local spots = {}
		for i, answer in ipairs({ "VRAI", "FAUX" }) do
			local z = i == 1 and -14 or 14
			local color = i == 1 and Color3.fromRGB(70, 200, 110) or Color3.fromRGB(225, 75, 80)
			local plate = part("Answer_" .. i, Vector3.new(24, 1, 23), Vector3.new(6, TOP - 0.5, z), color)
			plate:SetAttribute("AIC_Index", i)
			local sign = part("AnswerSign_" .. i, Vector3.new(1, 8, 18), Vector3.new(20, TOP + 5, z), color)
			Board.ghost(sign, Enum.Material.Neon)
			Board.label(sign, answer, 0)
			table.insert(spots, Vector3.new(6, TOP + 2.5, z))
		end
		part("Balcony", Vector3.new(14, 1, 44), Vector3.new(-13.2, TOP - 0.5, 0), nil, "Platform")
		Util.moveSpawn(ctx, Vector3.new(-15, TOP + 0.5, 0), Vector3.new(6, TOP, 0))
		Board.deadlyFloor(ctx, "Quiz")
		Board.claim(ctx, spots)
		Board.objective(ctx)
		ctx.container:SetAttribute("AIC_QuizGoal", params.answers)
		return true
	end,
}

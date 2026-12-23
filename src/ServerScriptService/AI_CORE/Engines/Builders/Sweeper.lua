--!nonstrict
-- Builder Sweeper — disque au-dessus du vide balayé par des barres (mouvement et contact : Shared/Movers).

local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local RADIUS, TOP = 26, 14
-- hauteur au-dessus du disque, vitesse : les deux premières se sautent, la troisième passe au-dessus des têtes
local BARS = { { 0.9, 0.85 }, { 0.9, -0.5 }, { 7.2, 1.3 } }

return {
	phase = 2,
	Build = function(ctx, params)
		local part = Board.maker(ctx, "Sweeper")
		local disc = part("Disc", Vector3.new(2, 2 * RADIUS, 2 * RADIUS), Vector3.new(0, TOP - 1, 0), nil, "Platform")
		disc.Shape = Enum.PartType.Cylinder
		disc.CFrame = CFrame.new(0, TOP - 1, 0) * CFrame.Angles(0, 0, math.pi / 2)
		local pole = part("Pole", Vector3.new(10, 5, 5), Vector3.new(0, TOP + 5, 0), nil, "Wall")
		pole.Shape = Enum.PartType.Cylinder
		pole.CFrame = CFrame.new(0, TOP + 5, 0) * CFrame.Angles(0, 0, math.pi / 2)
		for k = 1, math.min(params.bars, #BARS) do
			local bar = part(
				"Bar_" .. k,
				Vector3.new(2 * RADIUS - 1, 1.2, 1.2),
				Vector3.new(0, TOP + BARS[k][1], 0),
				Color3.fromRGB(255, 70, 80),
				"Hazard"
			)
			bar.CanCollide = false
			bar.Material = Enum.Material.Neon
			bar:SetAttribute("AIC_Toast", "Balayé !")
			Util.mover(bar, "Spin", BARS[k][2] * params.speed / 10, k * 1.1, 0)
		end
		local spots = {}
		for k = 1, 8 do
			local a = k * math.pi / 4
			table.insert(spots, Vector3.new(math.cos(a) * 17, TOP + 2.5, math.sin(a) * 17))
		end
		Board.hiddenSpawn(ctx, Vector3.new(-16, TOP + 0.5, 0), Vector3.new(0, TOP, 0))
		Board.deadlyFloor(ctx, "Sweeper")
		Board.claim(ctx, spots)
		return true
	end,
}

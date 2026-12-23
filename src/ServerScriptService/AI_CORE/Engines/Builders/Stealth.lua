--!nonstrict
--[[
	Builder Stealth — prison en lacets : dans chaque couloir, des gardiens font leur ronde. La zone
	lumineuse devant eux est exactement ce qu'ils voient (Shared/Movers « Patrol », contact serveur).
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Board = require(script.Parent._Board)
local Util = require(script.Parent._Util)

local LANES, WIDTH, HALF, GAP, HEIGHT = 6, 20, 48, 12, 12

local function laneX(lane)
	return (lane - (LANES + 1) / 2) * WIDTH
end

return {
	phase = 2,
	Build = function(ctx, params)
		local ground, random = ctx.state.groundTop, ctx.random
		local part = Board.maker(ctx, "Stealth")
		local halfX = LANES * WIDTH / 2
		Board.fence(part, halfX, HALF, HEIGHT, ground)
		local order = 0
		for wall = 1, LANES - 1 do
			local x = laneX(wall) + WIDTH / 2
			local open = wall % 2 == 1 and 1 or -1 -- côté du passage
			part(
				"Wall_" .. wall,
				Vector3.new(1.5, HEIGHT, 2 * HALF - GAP),
				Vector3.new(x, ground + HEIGHT / 2, -open * GAP / 2),
				nil,
				"Wall"
			)
			if wall % 2 == 0 then
				order += 1
				local pad = part(
					"Checkpoint_" .. order,
					Vector3.new(5, 0.2, 9),
					Vector3.new(x, ground + 0.1, open * (HALF - GAP / 2)),
					Color3.fromRGB(70, 160, 255),
					nil,
					Constants.Tags.Checkpoint
				)
				pad.CanCollide = false
				pad.Material = Enum.Material.Neon
				pad:SetAttribute("AIC_Order", order)
			end
		end
		local uniform = Color3.fromRGB(45, 65, 120)
		for k = 1, params.guards do
			local lane = (k - 1) % (LANES - 1) + 2 -- jamais dans le couloir de départ
			local at = Vector3.new(laneX(lane), ground, 0)
			local phase = lane * 1.3 + (k > LANES - 1 and math.pi or 0)
			local pieces = {
				{ "Guard", Vector3.new(2.4, 4, 1.6), Vector3.new(0, 2.6, 0), uniform },
				{ "GuardHead", Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 5.5, 0), Color3.fromRGB(240, 200, 165) },
				{ "GuardHat", Vector3.new(2.2, 0.7, 2.6), Vector3.new(0, 6.7, -0.3), Color3.fromRGB(30, 40, 80) },
				{ "Sight", Vector3.new(10, 5, 17), Vector3.new(0, 2.6, -10), Color3.fromRGB(255, 225, 90) },
			}
			for _, spec in ipairs(pieces) do
				local p = part(spec[1] .. "_" .. k, spec[2], at, spec[4])
				p.CanCollide = false
				p.CanQuery = false
				p:SetAttribute("AIC_Shift", spec[3])
				p:SetAttribute("AIC_Toast", "Repéré !")
				if spec[1] == "Sight" then
					p.Material = Enum.Material.Neon
					p.Transparency = 0.72
					p.CastShadow = false
				end
				Util.mover(p, "Patrol", params.speed / 100, phase, HALF - 14)
			end
		end
		-- les clés sont au milieu des couloirs : il faut passer là où l'on est vu
		local spots = {}
		for _, lane in ipairs({ 2, 4, 5, 3, 6 }) do
			table.insert(spots, Vector3.new(laneX(lane), ground + 2.5, random:NextInteger(-18, 18)))
		end
		Util.moveSpawn(ctx, Vector3.new(laneX(1), 1, -HALF + 8), Vector3.new(laneX(1), 1, 0))
		ctx.state.endPosition = Vector3.new(laneX(LANES), 1, -HALF + 8)
		Board.claim(ctx, spots)
		return true
	end,
}

--!nonstrict
--[[
	GlassBridge — à chaque rangée, une vitre tient et l'autre casse. Tirage gardé ici, côté serveur.
	Les vitres cassées restent cassées et les bonnes verdissent : on progresse à chaque essai.
]]

local GOOD = Color3.fromRGB(110, 235, 140)

return function(ctx)
	local rows = ctx.container:GetAttribute("AIC_GlassRows")
	local panes = ctx.named("Pane_")
	if not rows or #panes < 2 * rows then
		return nil
	end
	local safe, seen, best = {}, {}, {}
	local original = panes[1].Color
	local mode = {}

	local function reset()
		table.clear(seen)
		for row = 1, rows do
			safe[row] = math.random(1, 2)
		end
		for _, pane in ipairs(panes) do
			pane.Color, pane.Transparency, pane.CanCollide = original, 0.35, true
		end
	end
	reset()

	function mode.start(player)
		best[player] = 0
		if ctx.alone(player) then
			reset()
		end
	end

	function mode.removed(player)
		best[player] = nil
	end

	function mode.status(player)
		return ("🧊 %d / %d"):format(best[player] or 0, rows)
	end

	function mode.isSafe(index) -- tests
		return safe[math.ceil(index / 2)] == (index - 1) % 2 + 1
	end

	function mode.step(_, actors)
		for _, actor in ipairs(actors) do
			for index, pane in ipairs(panes) do
				if pane.CanCollide and ctx.over(pane, actor.position, 0.6) then
					if mode.isSafe(index) then
						if not seen[index] then
							seen[index] = true
							pane.Color = GOOD
						end
						best[actor.player] = math.max(best[actor.player] or 0, math.ceil(index / 2))
					else
						pane.CanCollide, pane.Transparency = false, 1
						ctx.api.toast(actor.player, "Crac ! Ce n'était pas la bonne vitre.")
					end
				end
			end
		end
	end

	return mode
end

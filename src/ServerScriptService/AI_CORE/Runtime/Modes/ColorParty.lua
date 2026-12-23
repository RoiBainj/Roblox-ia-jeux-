--!nonstrict
--[[
	ColorParty — une couleur est annoncée, toutes les autres dalles tombent. Une manche compte pour
	ceux qui sont encore sur le damier à la fin. Manches communes, score par joueur.
]]

local PALETTE = {
	{ "ROUGE", "🟥", Color3.fromRGB(230, 60, 65) },
	{ "BLEU", "🟦", Color3.fromRGB(60, 120, 235) },
	{ "VERT", "🟩", Color3.fromRGB(70, 195, 95) },
	{ "JAUNE", "🟨", Color3.fromRGB(250, 215, 70) },
	{ "VIOLET", "🟪", Color3.fromRGB(160, 85, 215) },
	{ "ORANGE", "🟧", Color3.fromRGB(245, 140, 50) },
}
local REST, DROP = 1.6, 2.2

return function(ctx)
	local goal = ctx.container:GetAttribute("AIC_ColorRounds")
	local tiles = ctx.named("Tile_")
	if not goal or #tiles == 0 then
		return nil
	end
	local sign = ctx.container:FindFirstChild("ColorSign")
	local colorOf, done = {}, {}
	local phase, left, round, wanted = "rest", REST, 0, 1
	local mode = { objective = ("réussis %d manches de couleurs"):format(goal) }

	local function paint()
		-- autant de dalles de chaque couleur, mélangées
		local list = {}
		for i = 1, #tiles do
			list[i] = (i - 1) % #PALETTE + 1
		end
		for i = #list, 2, -1 do
			local j = math.random(1, i)
			list[i], list[j] = list[j], list[i]
		end
		for i, tile in ipairs(tiles) do
			colorOf[tile] = list[i]
			tile.Color = PALETTE[list[i]][3]
			tile.Transparency, tile.CanCollide = 0, true
		end
	end

	local function onBoard(position)
		for _, tile in ipairs(tiles) do
			if ctx.over(tile, position, 0.5) then
				return true
			end
		end
		return false
	end

	function mode.start(player)
		done[player] = 0
		if ctx.alone(player) then
			phase, left, round = "rest", REST, 0
			paint()
		end
	end

	function mode.removed(player)
		done[player] = nil
	end

	function mode.missing(player)
		local n = done[player] or 0
		return n < goal and ("Manches encore à réussir : %d."):format(goal - n) or nil
	end

	function mode.status(player)
		return ("🎨 %d / %d"):format(done[player] or 0, goal)
	end

	function mode.phase() -- tests
		return phase, wanted, colorOf
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		left -= dt
		if left <= 0 then
			if phase == "rest" then
				phase, round = "call", round + 1
				wanted = math.random(1, #PALETTE)
				left = math.max(3, 6.5 - 0.4 * round)
				if sign then
					sign.Color = PALETTE[wanted][3]
				end
			elseif phase == "call" then
				phase, left = "drop", DROP
				for _, tile in ipairs(tiles) do
					if colorOf[tile] ~= wanted then
						tile.Transparency, tile.CanCollide = 1, false
					end
				end
			else
				phase, left = "rest", REST
				local winners = {}
				for _, actor in ipairs(actors) do
					if done[actor.player] and onBoard(actor.position) then
						done[actor.player] += 1
						ctx.api.addScore(actor.player, 25)
						table.insert(winners, actor.player)
					end
				end
				paint()
				for _, player in ipairs(winners) do
					ctx.api.check(player)
				end
			end
		end
		local color = PALETTE[wanted]
		local text = nil
		if phase == "call" then
			text = ("%s  Va sur le %s !  %d"):format(color[2], color[1], math.ceil(left))
		elseif phase == "drop" then
			text = ("%s  Ne bouge plus !"):format(color[2])
		end
		ctx.banner(text, phase == "drop" and "danger" or "info")
	end

	return mode
end

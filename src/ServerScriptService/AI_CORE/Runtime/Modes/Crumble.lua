--!nonstrict
-- Crumble — une dalle touchée s'effondre, puis revient plus tard. La durée à tenir vient de Survival.

local DELAY = 0.55
local GRACE = 2.5 -- secondes sur place après une apparition, le temps de regarder autour de soi
local WARN = Color3.fromRGB(255, 120, 60)

return function(ctx)
	local back = ctx.container:GetAttribute("AIC_CrumbleBack")
	local tiles = ctx.named("Tile_")
	if not back or #tiles == 0 then
		return nil
	end
	local falling = {} -- [dalle] = { left, gone, color }
	local spawn = ctx.container:FindFirstChildOfClass("SpawnLocation")
	local mode = {}
	local clock, safe = 0, {} -- [joueur] = fin du répit

	local function restore(tile)
		local entry = falling[tile]
		if entry then
			tile.Color = entry.color
			tile.Transparency, tile.CanCollide = 0, true
			falling[tile] = nil
		end
	end

	function mode.start(player)
		if ctx.alone(player) then
			for tile in pairs(falling) do
				restore(tile)
			end
		end
		mode.spawned(player)
	end

	function mode.removed(player)
		safe[player] = nil
	end

	-- personne ne réapparaît au-dessus d'un trou
	function mode.spawned(player)
		safe[player] = clock + GRACE
		for _, tile in ipairs(tiles) do
			local offset = tile.Position - (spawn and spawn.Position or ctx.origin)
			if math.abs(offset.Y) < 6 and Vector2.new(offset.X, offset.Z).Magnitude < 10 then
				restore(tile)
			end
		end
	end

	function mode.step(dt, actors)
		clock += dt
		for _, actor in ipairs(actors) do
			if clock < (safe[actor.player] or 0) then
				continue
			end
			for _, tile in ipairs(tiles) do
				if not falling[tile] and ctx.over(tile, actor.position, 0.7) then
					falling[tile] = { left = DELAY, gone = false, color = tile.Color }
					tile.Color = WARN
					tile.Transparency = 0.35
				end
			end
		end
		for tile, entry in pairs(falling) do
			entry.left -= dt
			if entry.left <= 0 then
				if entry.gone then
					restore(tile)
				else
					entry.gone, entry.left = true, back
					tile.Transparency, tile.CanCollide = 1, false
				end
			end
		end
	end

	return mode
end

--!nonstrict
--[[
	Rooms — trouver la clé de chaque chambre pour ouvrir la suivante. De temps en temps, une créature
	traverse tout le couloir : seuls ceux qui sont dans une armoire survivent. Portes communes.
	AIC_RushAt (heure du passage) sur le jeu : la créature est dessinée par AI_CORE_GameWorld.
]]

local WARN = 5
local CALM = { 17, 26 }
local KEY_REACH = 5

return function(ctx)
	local count = ctx.container:GetAttribute("AIC_Rooms")
	local span = ctx.container:GetAttribute("AIC_RoomsSpan")
	local doors, keys, closets = ctx.named("Door_"), ctx.named("Key_"), ctx.named("Closet_")
	if not count or #doors == 0 or #keys < #doors then
		return nil
	end
	local opened, clock, rushAt, last = 0, 0, 0, nil
	local safe = {}
	local mode = { objective = ("ouvre les %d portes"):format(#doors) }

	local function rushIn(seconds)
		rushAt, last = clock + seconds, nil
	end

	local function setDoor(i, open)
		doors[i].CanCollide, doors[i].Transparency = not open, open and 0.85 or 0
		keys[i].Transparency = open and 1 or 0
	end

	local function reset()
		opened = 0
		for i = 1, #doors do
			setDoor(i, false)
		end
		rushIn(18)
		ctx.container:SetAttribute("AIC_RushAt", nil)
	end
	reset()

	local function hidden(position)
		for _, closet in ipairs(closets) do
			local offset = position - closet.Position
			if math.abs(offset.X) < 2.8 and math.abs(offset.Z) < 3 and math.abs(offset.Y) < 7 then
				return true
			end
		end
		return false
	end
	mode.hidden = hidden

	function mode.start(player)
		safe[player] = clock + 3
		if ctx.alone(player) then
			reset()
		end
		ctx.target(player, nil)
	end
	function mode.spawned(player)
		safe[player] = clock + 3
	end
	function mode.removed(player)
		safe[player] = nil
	end
	function mode.missing()
		return opened < #doors and ("Portes encore à ouvrir : %d."):format(#doors - opened) or nil
	end
	function mode.status()
		return ("🚪 %d / %d"):format(opened, #doors)
	end
	function mode.rush() -- tests : la créature passe maintenant
		rushIn(0)
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		clock += dt
		local i = opened + 1
		if keys[i] then
			for _, actor in ipairs(actors) do
				if (keys[i].Position - actor.position).Magnitude < KEY_REACH then
					opened = i
					setDoor(i, true)
					for _, player in ipairs(ctx.api.players()) do
						ctx.api.toast(player, ("Clé trouvée : porte %d ouverte !"):format(i))
						ctx.api.addScore(player, 30)
					end
					break
				end
			end
		end

		if clock >= rushAt then
			if not last then
				last = -span / 2 - 10
				ctx.container:SetAttribute("AIC_RushAt", workspace:GetServerTimeNow())
			end
			local x = -span / 2 - 10 + (clock - rushAt) * ctx.RUSH_SPEED
			for _, actor in ipairs(actors) do
				local at = actor.position.X - ctx.origin.X
				if
					at > last - 3
					and at <= x + 3
					and clock > (safe[actor.player] or 0)
					and not hidden(actor.position)
				then
					ctx.api.toast(actor.player, "La créature t'a attrapé ! Cache-toi dans une armoire.")
					safe[actor.player] = clock + 3 -- un seul coup par passage
					ctx.api.kill(actor.player)
				end
			end
			last = x
			if x > span / 2 + 10 then
				rushIn(math.random(CALM[1], CALM[2]))
				ctx.container:SetAttribute("AIC_RushAt", nil)
			end
			ctx.banner("👁️  Elle passe...", "danger")
		elseif rushAt - clock < WARN then
			ctx.banner(("🚨  Cache-toi dans une armoire !  %d"):format(math.ceil(rushAt - clock)), "danger")
		else
			ctx.banner(nil)
		end
	end

	return mode
end

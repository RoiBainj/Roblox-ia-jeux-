--!nonstrict
-- RedLight — 1, 2, 3 soleil : on avance quand la poupée a le dos tourné, on ne bouge plus au rouge.

local GRACE = 0.5 -- s : le temps que l'arrêt du joueur arrive au serveur
local MOVE = 3 -- studs par seconde : au-dessus, le joueur bouge
local SAFE = 2 -- s après une apparition
local COLORS = {
	green = Color3.fromRGB(70, 220, 110),
	warn = Color3.fromRGB(255, 190, 60),
	red = Color3.fromRGB(240, 50, 60),
}

return function(ctx)
	local pace = ctx.container:GetAttribute("AIC_RedLight")
	if not pace then
		return nil
	end
	local signal = ctx.container:FindFirstChild("DollSignal")
	local face = ctx.container:FindFirstChild("DollFace")
	local head = ctx.container:FindFirstChild("DollHead")
	local side = face and head and face.Position - head.Position
	local last, safe = {}, {}
	local phase, left, since, clock = "green", 4, 0, 0
	local mode = {}

	local function set(name, seconds)
		phase, left, since = name, seconds, 0
		if signal then
			signal.Color = COLORS[name]
		end
		if side then -- de face au rouge, de dos sinon
			local x = name == "red" and side.X or -side.X
			face.Position = head.Position + Vector3.new(x, side.Y, side.Z)
		end
	end
	set("green", 4)

	function mode.start(player)
		safe[player], last[player] = clock + SAFE, nil
		if ctx.alone(player) then
			set("green", 4)
		end
	end
	function mode.spawned(player)
		safe[player], last[player] = clock + SAFE, nil
	end
	function mode.removed(player)
		safe[player], last[player] = nil, nil
	end
	function mode.setPhase(name) -- tests
		set(name, 3)
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		clock += dt
		left -= dt
		since += dt
		if left <= 0 then
			if phase == "green" then
				set("warn", math.max(0.6, 1.1 - 0.15 * pace))
			elseif phase == "warn" then
				set("red", 1.6 + math.random() * 1.2)
			else
				set("green", (4.6 - 0.7 * pace) * (0.7 + 0.6 * math.random()))
			end
		end
		for _, actor in ipairs(actors) do
			local player, position = actor.player, actor.position
			local before = last[player]
			last[player] = position
			if phase == "red" and since > GRACE and before and clock > (safe[player] or 0) then
				local moved = Vector2.new(position.X - before.X, position.Z - before.Z).Magnitude
				if moved > MOVE * dt and moved < 20 then
					ctx.api.toast(player, "Tu as bougé !")
					ctx.api.kill(player)
					last[player], safe[player] = nil, clock + SAFE
				end
			end
		end
		ctx.banner(
			phase == "green" and "🟢  Avance !" or phase == "warn" and "🟠  Attention..." or "🔴  Ne bouge plus !",
			phase == "red" and "danger" or phase == "green" and "ok" or "info"
		)
	end

	return mode
end

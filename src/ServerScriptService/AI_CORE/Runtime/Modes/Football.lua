--!nonstrict
--[[
	Football — le ballon est une vraie pièce physique gardée par le serveur ; courir dedans le frappe
	devant soi. Le gardien et les défenseurs (Shared/Movers) le renvoient. Buts communs aux joueurs.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Movers = require(Shared:WaitForChild("Movers"))

local REACH, KICK_EVERY, POWER = 4.6, 0.35, 62
local PAUSE = 2 -- s après un but

return function(ctx)
	local goal = ctx.container:GetAttribute("AIC_FootballGoals")
	local ball = ctx.container:FindFirstChild("Ball")
	if not goal or not ball then
		return nil
	end
	local home = ball.CFrame
	local blockers = {}
	for _, part in ipairs(ctx.container:GetChildren()) do
		if part:IsA("BasePart") and part:GetAttribute("AIC_Harmless") then
			table.insert(blockers, part)
		end
	end
	local scored, clock, stuck, pause = 0, 0, 0, 0
	local kicked, bounced = {}, 0
	local mode = { objective = ("marque %d but%s"):format(goal, goal > 1 and "s" or "") }

	local function center()
		ball.AssemblyLinearVelocity, ball.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
		ball.CFrame = home
		stuck = 0
	end

	function mode.start(player)
		if ctx.alone(player) then
			scored = 0
			center()
		end
	end
	function mode.removed(player)
		kicked[player] = nil
	end
	function mode.missing()
		return scored < goal and ("Buts encore à marquer : %d."):format(goal - scored) or nil
	end
	function mode.status()
		return ("⚽ %d / %d"):format(math.min(scored, goal), goal)
	end
	function mode.stop()
		ball.Anchored = true
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		if ball.Anchored then
			ball.Anchored = false
			pcall(function()
				ball:SetNetworkOwner(nil) -- le serveur seul fait bouger le ballon
			end)
		end
		clock += dt
		if pause > 0 then
			pause -= dt
			if pause <= 0 then
				center()
				ctx.banner(nil)
			end
			return
		end
		local position = ball.Position - ctx.origin
		if position.X > 51.5 and math.abs(position.Z) < 11 then
			scored += 1
			pause = PAUSE
			ctx.banner("⚽  BUT !", "ok")
			for _, player in ipairs(ctx.api.players()) do
				ctx.api.addScore(player, 100)
				ctx.api.check(player)
			end
			return
		end
		if math.abs(position.X) > 62 or math.abs(position.Z) > 32 or position.Y < -4 or position.Y > 45 then
			center()
			return
		end
		-- coincé contre un mur : remis au centre
		local slow = ball.AssemblyLinearVelocity.Magnitude < 3
		local edge = math.abs(position.Z) > 26 or math.abs(position.X) > 46
		stuck = slow and edge and stuck + dt or 0
		if stuck > 5 then
			center()
			return
		end
		local t = workspace:GetServerTimeNow()
		if clock >= bounced then
			for _, part in ipairs(blockers) do
				local offset = Movers.of(part, t):PointToObjectSpace(ball.Position)
				local half = part.Size / 2 + Vector3.one * 2
				if math.abs(offset.X) < half.X and math.abs(offset.Y) < half.Y and math.abs(offset.Z) < half.Z then
					bounced = clock + 0.4
					ball.AssemblyLinearVelocity = Vector3.new(-34, 14, (math.random() - 0.5) * 50)
					return
				end
			end
		end
		for _, actor in ipairs(actors) do
			local offset = ball.Position - actor.position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude < REACH and math.abs(offset.Y) < 6 and clock >= (kicked[actor.player] or 0) then
				kicked[actor.player] = clock + KICK_EVERY
				-- entre la direction du joueur et celle du ballon : on vise en se plaçant
				local look = actor.humanoid and actor.humanoid.RootPart and actor.humanoid.RootPart.CFrame.LookVector
				local direction = (look and Vector3.new(look.X, 0, look.Z) * 1.5 or Vector3.zero)
					+ (flat.Magnitude > 0.1 and flat.Unit or Vector3.xAxis)
				if direction.Magnitude > 0.1 then
					ball.AssemblyLinearVelocity = direction.Unit * POWER + Vector3.new(0, 15, 0)
				end
			end
		end
	end

	return mode
end

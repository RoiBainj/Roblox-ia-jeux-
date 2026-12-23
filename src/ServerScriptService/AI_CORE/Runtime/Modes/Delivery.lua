--!nonstrict
-- Delivery — prendre un colis au dépôt, le porter à la maison tirée au sort, recommencer.

local BOX = "AIC_Parcel"

return function(ctx)
	local goal = ctx.container:GetAttribute("AIC_Deliveries")
	local mats = ctx.named("DoorMat_")
	local depot = ctx.container:FindFirstChild("Depot")
	if not goal or #mats == 0 or not depot then
		return nil
	end
	local jobs = {}
	local mode = { objective = ("livre %d colis"):format(goal) }

	-- le colis se voit sur la tête du joueur
	local function carry(player, color)
		local character = typeof(player) == "Instance" and player.Character
		local old = character and character:FindFirstChild(BOX)
		if old then
			old:Destroy()
		end
		local head = character and character:FindFirstChild("Head")
		if head and color then
			local box = Instance.new("Part")
			box.Name = BOX
			box.Size = Vector3.new(2, 2, 2)
			box.Color = color
			box.CanCollide, box.CanTouch, box.CanQuery, box.Massless = false, false, false, true
			box.CFrame = head.CFrame * CFrame.new(0, 2.2, 0)
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = head, box
			weld.Parent = box
			box.Parent = character
		end
	end

	local function toDepot(player, job)
		job.house = nil
		carry(player, nil)
		ctx.target(player, depot.Position)
	end

	function mode.start(player)
		jobs[player] = { done = 0 }
		toDepot(player, jobs[player])
	end
	function mode.died(player)
		if jobs[player] then
			toDepot(player, jobs[player]) -- colis perdu, livraisons gardées
		end
	end
	function mode.removed(player)
		if jobs[player] then
			carry(player, nil)
			jobs[player] = nil
		end
	end
	function mode.won(player)
		carry(player, nil)
	end
	function mode.missing(player)
		local job = jobs[player]
		local n = job and job.done or 0
		return n < goal and ("Colis encore à livrer : %d."):format(goal - n) or nil
	end
	function mode.status(player)
		local job = jobs[player]
		if not job then
			return nil
		end
		local where = job.house and "maison " .. mats[job.house]:GetAttribute("AIC_Text") or "retour au dépôt"
		return ("📦 %d / %d     %s"):format(job.done, goal, where)
	end
	function mode.job(player) -- tests
		return jobs[player]
	end

	function mode.step(_, actors)
		for _, actor in ipairs(actors) do
			local player, job = actor.player, jobs[actor.player]
			if job and not job.house and ctx.over(depot, actor.position, 1.5) then
				repeat
					job.house = math.random(1, #mats)
				until job.house ~= job.last or #mats == 1
				job.last = job.house
				local mat = mats[job.house]
				carry(player, mat.Color)
				ctx.target(player, mat.Position)
				ctx.api.toast(player, ("Colis pour la maison %s !"):format(mat:GetAttribute("AIC_Text")))
			elseif job and job.house and ctx.over(mats[job.house], actor.position, 1.5) then
				job.done += 1
				ctx.api.addScore(player, 40)
				toDepot(player, job)
				if job.done < goal then
					ctx.api.toast(player, "Livré ! Retourne chercher un colis.")
				end
				ctx.api.check(player)
			end
		end
	end

	return mode
end

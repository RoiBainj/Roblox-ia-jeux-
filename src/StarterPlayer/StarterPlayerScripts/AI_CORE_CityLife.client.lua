--!nonstrict
--[[
	AI_CORE_CityLife — tout ce qui bouge dans la ville, joué côté client (aucun trafic réseau).

	Tramways suspendus, voitures en lévitation, trafic aérien, drones, oiseaux, baleine
	holographique, passants, pétales de cerisier et lucioles, lotus qui se referme la nuit,
	faisceaux lumineux, horizon (villes lointaines et montagnes).

	Les gabarits viennent de ReplicatedStorage.AI_CORE_Neo (NeoMeshes.export, côté serveur). Les
	positions se déduisent de l'horloge du serveur : tous les joueurs voient la même chose au même
	endroit. Quantités réduites sur téléphone et avec « Réduire les animations ».
	Lighting : AIC_Night (0 → 1, posé par AI_CORE_Sky), AIC_ShowStart (spectacle, voir Attractions).
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Layout = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("CityLayout"))
local Neo = ReplicatedStorage:WaitForChild("AI_CORE_Neo", 60)
if not Neo then
	return -- décors indisponibles : la ville reste fixe
end

local player = Players.LocalPlayer
local lite = UserInputService.PreferredInput == Enum.PreferredInput.Touch
local calm = GuiService.ReducedMotionEnabled

local GLOW = "rbxassetid://72479148562852" -- assets/fx/glow.png
local SHOW_SECONDS = 36

local folder = Instance.new("Folder")
folder.Name = "AI_CORE_CityLife"
folder.Parent = workspace

local rng = Random.new(7)
local tau = 2 * math.pi

-- ------------------------------------------------------------------ outils

local moveParts, moveFrames = {}, {} -- déplacements de l'image en cours (BulkMoveTo)

-- Copie d'un gabarit : { pièces, décalages par rapport à l'origine du modèle }
local function rig(kind, opts)
	local source = Neo:FindFirstChild(kind)
	if not source then
		return nil
	end
	opts = opts or {}
	local scale = opts.scale or 1
	local r = { parts = {}, offsets = {}, names = {} }
	for _, src in ipairs(source:GetChildren()) do
		if src:IsA("BasePart") then
			local p = src:Clone()
			p.Size = src.Size * scale
			p.CastShadow = opts.shadow == true
			local look = src.Name:match("_(%w+)$")
			if opts.tint and opts.tint[look] then
				p.Color = opts.tint[look]
			end
			if opts.transparency and opts.transparency[look] then
				p.Transparency = opts.transparency[look]
			end
			p.Parent = folder
			table.insert(r.parts, p)
			table.insert(r.names, src.Name)
			table.insert(r.offsets, src.CFrame.Rotation + src.CFrame.Position * scale)
		end
	end
	return r
end

local function pose(r, cf)
	for i, p in ipairs(r.parts) do
		table.insert(moveParts, p)
		table.insert(moveFrames, cf * r.offsets[i])
	end
end

-- Repère tangent à un cercle : -Z dans le sens de la marche.
local function onRing(radius, angle, y, dir)
	local pos = Layout.polar(radius, angle, y)
	return CFrame.lookAt(pos, pos + Layout.polar(1, angle + math.pi / 2) * (dir or 1))
end

local function ease(t)
	return t * t * (3 - 2 * t)
end

local showTime = -1 -- secondes depuis le début du dernier spectacle
local steps = {} -- fonctions appelées à chaque image : f(temps serveur, dt, position caméra)

-- ------------------------------------------------------------------ lotus

local petals = {}
local function addPetal(model)
	if petals[model] then
		return
	end
	petals[model] = {
		base = model:GetPivot(),
		close = model:GetAttribute("AIC_PetalClose") or 20,
		phase = model:GetAttribute("AIC_PetalPhase") or 0,
	}
end
for _, m in ipairs(CollectionService:GetTagged("AIC_Petal")) do
	addPetal(m)
end
CollectionService:GetInstanceAddedSignal("AIC_Petal"):Connect(addPetal)
CollectionService:GetInstanceRemovedSignal("AIC_Petal"):Connect(function(m)
	petals[m] = nil
end)

local petalClock = 0
table.insert(steps, function(t, dt)
	petalClock += dt
	if petalClock < (lite and 0.1 or 0.033) then
		return
	end
	petalClock = 0
	local night = Lighting:GetAttribute("AIC_Night") or 0
	local show = showTime
	for model, e in pairs(petals) do
		-- fermeture au crépuscule, en vague autour de la tour, plus une respiration lente
		local k = ease(math.clamp(night * 1.5 - e.phase * 0.5, 0, 1))
		if show >= 0 and show < SHOW_SECONDS then
			local fade = math.min(1, show / 2, (SHOW_SECONDS - show) / 3)
			k += (0.5 + 0.5 * math.sin(show * 1.7 + e.phase * tau) - k) * fade
		end
		local breath = calm and 0 or 1.1 * math.sin(t * 0.55 + e.phase * tau)
		local angle = e.close * k + breath
		if math.abs(angle - (e.shown or 1e9)) > 0.02 then
			e.shown = angle
			model:PivotTo(e.base * CFrame.Angles(math.rad(angle), 0, 0))
		end
	end
end)

-- ------------------------------------------------------------------ tramways

local RAIL_RADIUS, DWELL, TRAVEL = 214, 6, 15
do
	local trains = {}
	for k = 0, lite and 0 or 1 do
		local cars = {}
		for i = -1, 1 do
			local car = rig("TrainCar", { shadow = not lite })
			if car then
				table.insert(cars, { r = car, at = i * 14 })
			end
		end
		local front, back = rig("TrainNose"), rig("TrainNose")
		if front and back then
			table.insert(cars, { r = front, at = 21 })
			table.insert(cars, { r = back, at = -21, flip = true })
		end
		table.insert(trains, { cars = cars, start = k * 2 })
	end
	-- quatre gares tous les 90° (parcs 1, 4, 7 et 10)
	local first = Layout.parkAngle(1, Layout.MAX_STUDIOS)
	table.insert(steps, function(t)
		local leg = t / (DWELL + TRAVEL)
		local n = math.floor(leg)
		local into = (leg - n) * (DWELL + TRAVEL)
		local move = ease(math.clamp((into - DWELL) / TRAVEL, 0, 1))
		for _, train in ipairs(trains) do
			local a = first + (n % 4 + move + train.start) * math.pi / 2
			local lean = math.sin(move * math.pi) * 0.05 -- balancement vers l'extérieur
			for _, c in ipairs(train.cars) do
				local ca = a + c.at / RAIL_RADIUS
				local cf = CFrame.lookAt(Layout.polar(RAIL_RADIUS, ca), Vector3.zero)
				-- l'axe X du modèle suit la marche ; la nacelle pend sous le rail (y = 14,2)
				cf = cf * CFrame.new(0, 14.2, 0) * CFrame.Angles(lean, math.pi, 0) * CFrame.new(0, -14.2, 0)
				if c.flip then
					cf = cf * CFrame.Angles(0, math.pi, 0)
				end
				pose(c.r, cf)
			end
		end
	end)
end

-- ------------------------------------------------------------------ voitures

local PAINTS = {
	Color3.fromRGB(232, 236, 244),
	Color3.fromRGB(80, 190, 235),
	Color3.fromRGB(150, 118, 236),
	Color3.fromRGB(255, 142, 110),
	Color3.fromRGB(58, 64, 82),
	Color3.fromRGB(120, 214, 176),
	Color3.fromRGB(255, 200, 92),
}

do
	local lanes = {
		{ r = Layout.ROAD_RADIUS - 6.5, dir = 1, speed = 24 },
		{ r = Layout.ROAD_RADIUS + 6.5, dir = -1, speed = 28 },
	}
	local cars = {}
	local count = lite and 3 or 6
	for l, lane in ipairs(lanes) do
		for i = 1, count do
			local r = rig("HoverCar", { tint = { body = PAINTS[(i * 3 + l * 2) % #PAINTS + 1] }, shadow = not lite })
			if r then
				table.insert(
					cars,
					{ r = r, lane = lane, offset = i / count * tau + l, lag = 0, v = 1, phase = rng:NextNumber() * tau }
				)
			end
		end
	end
	table.insert(steps, function(t, dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local me = root and root.Position
		for _, c in ipairs(cars) do
			local w = c.lane.speed / c.lane.r
			local a = c.offset + c.lane.dir * (t * w % tau) - c.lane.dir * c.lag
			local cf = onRing(c.lane.r, a, 0.9 + (calm and 0 or 0.18 * math.sin(t * 1.9 + c.phase)), c.lane.dir)
			-- la voiture freine si le joueur est juste devant, puis rattrape son retard
			local stop = false
			if me and me.Y < 14 then
				local l = cf:PointToObjectSpace(me)
				stop = l.Z < 3 and l.Z > -20 and math.abs(l.X) < 5
			end
			c.v += ((stop and 0 or 1) - c.v) * math.min(1, dt * (stop and 7 or 2))
			c.lag += (1 - c.v) * w * dt
			if not stop and c.lag > 0 then
				c.lag = math.max(0, c.lag - w * 0.25 * dt)
			end
			pose(c.r, cf * CFrame.Angles(math.rad((1 - c.v) * -2), 0, 0))
		end
	end)

	-- trafic aérien entre les couronnes des studios
	local flyers = {}
	if not lite then
		for i = 1, 9 do
			local high = i % 3
			local r = rig("HoverCar", { tint = { body = PAINTS[i % #PAINTS + 1] }, scale = 1.25 })
			if r then
				table.insert(flyers, {
					r = r,
					radius = 172 + high * 96,
					y = 104 + high * 34,
					dir = high == 1 and -1 or 1,
					offset = i / 9 * tau,
					speed = 38 + high * 9,
				})
			end
		end
	end
	table.insert(steps, function(t)
		for _, f in ipairs(flyers) do
			local a = f.offset + f.dir * (t * f.speed / f.radius % tau)
			local y = f.y + 7 * math.sin(a * 3 + f.offset)
			pose(f.r, onRing(f.radius, a, y, f.dir) * CFrame.Angles(0, 0, math.rad(-9 * f.dir)))
		end
	end)
end

-- ------------------------------------------------------------------ drones

do
	local drones = {}
	for i = 1, lite and 4 or 12 do
		local r = rig("Drone")
		if r then
			table.insert(drones, { r = r, seed = i * 1.7, i = i })
		end
	end
	table.insert(steps, function(t)
		local show = showTime
		local k = show >= 0 and show < SHOW_SECONDS and ease(math.min(1, show / 4, (SHOW_SECONDS - show) / 4)) or 0
		for _, d in ipairs(drones) do
			local s = d.seed
			local pos = Vector3.new(
				math.sin(t * 0.11 + s) * (120 + 40 * math.sin(s * 3)),
				36 + 12 * math.sin(t * 0.23 + s * 2),
				math.cos(t * 0.13 + s * 1.3) * (120 + 40 * math.cos(s * 5))
			)
			if k > 0 then
				-- pendant le spectacle : ronde serrée qui monte autour de la tour
				local a = d.i / #drones * tau + show * 0.9
				pos = pos:Lerp(Layout.polar(78, a, 120 + 70 * math.sin(show * 0.35 + d.i * 0.5)), k)
			end
			pose(
				d.r,
				CFrame.new(pos) * CFrame.Angles(math.sin(t + s) * 0.12, t * 0.5 + s, math.cos(t * 0.9 + s) * 0.12)
			)
		end
	end)
end

-- ------------------------------------------------------------------ oiseaux

if not calm then
	local flocks = {}
	for f = 1, lite and 1 or 3 do
		local flock = { birds = {}, radius = 150 + f * 85, y = 70 + f * 26, offset = f * 2.1, speed = 19 + f * 2 }
		for i = 1, 7 do
			local r = rig("Bird", { scale = 1.15 })
			if r then
				local side = i % 2 == 0 and 1 or -1
				local row = math.floor(i / 2)
				table.insert(
					flock.birds,
					{ r = r, at = Vector3.new(side * row * 4.4, row * 0.5, row * 4), phase = i * 0.8 }
				)
			end
		end
		table.insert(flocks, flock)
	end
	table.insert(steps, function(t)
		for _, flock in ipairs(flocks) do
			local a = flock.offset + (t * flock.speed / flock.radius) % tau
			local wide = flock.radius + 45 * math.sin(a * 2 + flock.offset)
			local cf = onRing(wide, a, flock.y + 14 * math.sin(a * 3), 1)
			for _, b in ipairs(flock.birds) do
				-- battements par rafales, puis vol plané
				local beat = math.clamp(math.sin(t * 0.6 + b.phase * 0.4) * 2 + 0.8, 0, 1)
				local flap = math.sin(t * 11 + b.phase) * 0.7 * beat + 0.12
				local body = cf * CFrame.new(b.at + Vector3.new(0, math.sin(t * 1.3 + b.phase) * 0.8, 0))
				for i, p in ipairs(b.r.parts) do
					local name = b.r.names[i]
					local hinge = name == "bird_wingl" and CFrame.Angles(0, 0, -flap)
						or name == "bird_wingr" and CFrame.Angles(0, 0, flap)
						or CFrame.identity
					table.insert(moveParts, p)
					table.insert(moveFrames, body * hinge * b.r.offsets[i])
				end
			end
		end
	end)
end

-- ------------------------------------------------------------------ baleine holographique

do
	local whale = rig("Whale", { scale = 1.5 })
	if whale then
		local JOINTS = { b2 = 8 * 1.5, b3 = 19 * 1.5, b4 = 28 * 1.5 }
		local shown
		table.insert(steps, function(t)
			local a = t * 0.045 % tau
			local r = 176 + 24 * math.sin(a * 2)
			local y = 188 + 26 * math.sin(a * 3 + 0.6)
			local ahead = Layout.polar(r, a + 0.02, 188 + 26 * math.sin((a + 0.02) * 3 + 0.6))
			local cf = CFrame.lookAt(Layout.polar(r, a, y), ahead) * CFrame.Angles(0, 0, math.rad(-14))
			-- la colonne ondule : chaque segment hérite du précédent
			local wave = calm and 0 or 1
			local seg = { b1 = cf }
			local b2 = cf
				* CFrame.new(0, 0, JOINTS.b2)
				* CFrame.Angles(math.sin(t * 0.9) * 0.1 * wave, 0, 0)
				* CFrame.new(0, 0, -JOINTS.b2)
			local b3 = b2
				* CFrame.new(0, 0, JOINTS.b3)
				* CFrame.Angles(math.sin(t * 0.9 - 0.7) * 0.16 * wave, 0, 0)
				* CFrame.new(0, 0, -JOINTS.b3)
			local b4 = b3
				* CFrame.new(0, 0, JOINTS.b4)
				* CFrame.Angles(math.sin(t * 0.9 - 1.4) * 0.26 * wave, 0, 0)
				* CFrame.new(0, 0, -JOINTS.b4)
			seg.b2, seg.b3, seg.b4 = b2, b3, b4
			local fin = math.sin(t * 0.8 + 0.5) * 0.28 * wave
			seg.finl = cf * CFrame.new(-7.8, -3.6, -13.5) * CFrame.Angles(0, 0, -fin) * CFrame.new(7.8, 3.6, 13.5)
			seg.finr = cf * CFrame.new(7.8, -3.6, -13.5) * CFrame.Angles(0, 0, fin) * CFrame.new(-7.8, 3.6, 13.5)
			for i, p in ipairs(whale.parts) do
				local key = whale.names[i]:match("^whale_(%w+)_")
				table.insert(moveParts, p)
				table.insert(moveFrames, (seg[key] or cf) * whale.offsets[i])
			end
			-- à peine visible le jour, lumineuse la nuit
			local night = Lighting:GetAttribute("AIC_Night") or 0
			local alpha = math.floor((0.72 - 0.5 * night) * 20) / 20
			if alpha ~= shown then
				shown = alpha
				for i, p in ipairs(whale.parts) do
					p.Transparency = whale.names[i]:find("glow") and math.max(0, alpha - 0.15) or alpha
				end
			end
		end)
	end
end

-- ------------------------------------------------------------------ passants

local SHIRTS = {
	Color3.fromRGB(236, 238, 244),
	Color3.fromRGB(92, 178, 224),
	Color3.fromRGB(150, 118, 226),
	Color3.fromRGB(246, 146, 120),
	Color3.fromRGB(250, 206, 110),
	Color3.fromRGB(110, 196, 160),
}
local SKINS = {
	Color3.fromRGB(255, 219, 188),
	Color3.fromRGB(224, 172, 128),
	Color3.fromRGB(150, 104, 74),
	Color3.fromRGB(98, 66, 48),
}
local HAIRS = {
	Color3.fromRGB(38, 30, 28),
	Color3.fromRGB(104, 68, 40),
	Color3.fromRGB(222, 184, 110),
	Color3.fromRGB(196, 92, 140),
}

local function walker(i)
	local w = { parts = {}, rest = {} }
	local function limb(name, size, at, color)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = name, size, color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Parent = folder
		w.parts[name] = p
		w.rest[name] = at
		return p
	end
	local skin = SKINS[i % #SKINS + 1]
	limb("Torso", Vector3.new(2, 2, 1), CFrame.new(0, 3, 0), SHIRTS[i % #SHIRTS + 1])
	local head = limb("Head", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 4.6, 0), skin)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
	mesh.Parent = head
	local face = Instance.new("Decal")
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	limb("Hair", Vector3.new(1.35, 0.5, 1.35), CFrame.new(0, 5.2, 0.08), HAIRS[i * 3 % #HAIRS + 1])
	for s, side in pairs({ [-1] = "L", [1] = "R" }) do
		limb("Arm" .. side, Vector3.new(0.95, 2, 0.95), CFrame.new(s * 1.5, 3.8, 0), skin)
		limb("Leg" .. side, Vector3.new(0.95, 2, 0.95), CFrame.new(s * 0.5, 2, 0), Color3.fromRGB(52, 58, 76))
	end
	return w
end

do
	local walkers = {}
	for i = 1, lite and 5 or 14 do
		local w = walker(i)
		w.dir = i % 2 == 0 and 1 or -1
		-- trottoirs intérieur et extérieur de la route, promenade de l'esplanade
		w.radius = ({ 220.5, 259.5, 127 })[i % 3 + 1]
		w.speed = 5 + i % 4 * 0.7
		w.angle = i / 14 * tau
		w.stride = rng:NextNumber() * tau
		w.greet = 0
		table.insert(walkers, w)
	end
	local LIMBS = { "Torso", "Head", "Hair" }
	table.insert(steps, function(t, dt, cam)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local me = root and root.Position
		for _, w in ipairs(walkers) do
			local pos = Layout.polar(w.radius, w.angle, 0.35)
			-- à l'approche du joueur : s'arrête, se tourne vers lui et salue
			local near = me and (me - pos).Magnitude < 11 and me.Y < 12
			w.greet = math.clamp(w.greet + (near and dt * 3 or -dt * 2), 0, 1)
			if w.greet < 0.5 then
				w.angle += w.dir * w.speed * dt / w.radius
				w.stride += dt * w.speed * 1.25
			end
			if (pos - cam).Magnitude < 420 then
				local cf = onRing(w.radius, w.angle, 0.35, w.dir)
				if w.greet > 0 and me then
					local flat = Vector3.new(me.X, pos.Y, me.Z)
					if (flat - pos).Magnitude > 1 then
						cf = cf:Lerp(CFrame.lookAt(pos, flat), ease(w.greet))
					end
				end
				local swing = math.sin(w.stride) * 0.6 * (1 - w.greet)
				cf += Vector3.new(0, math.abs(math.cos(w.stride)) * 0.12 * (1 - w.greet), 0)
				for _, name in ipairs(LIMBS) do
					table.insert(moveParts, w.parts[name])
					table.insert(moveFrames, cf * w.rest[name])
				end
				for s, side in pairs({ [-1] = "L", [1] = "R" }) do
					local arm = -swing * s
					local tilt = 0
					if side == "R" and w.greet > 0 then
						arm += (2.7 - arm) * ease(w.greet)
						tilt = math.sin(t * 9) * 0.28 * w.greet
					end
					table.insert(moveParts, w.parts["Arm" .. side])
					table.insert(
						moveFrames,
						cf * w.rest["Arm" .. side] * CFrame.Angles(arm, 0, tilt) * CFrame.new(0, -0.8, 0)
					)
					table.insert(moveParts, w.parts["Leg" .. side])
					table.insert(
						moveFrames,
						cf * w.rest["Leg" .. side] * CFrame.Angles(swing * s, 0, 0) * CFrame.new(0, -1, 0)
					)
				end
			end
		end
	end)
end

-- ------------------------------------------------------------------ pétales et lucioles

if not calm then
	local air = Instance.new("Part")
	air.Name = "Air"
	air.Size = Vector3.new(110, 1, 110)
	air.Anchored = true
	air.Transparency = 1
	air.CanCollide, air.CanTouch, air.CanQuery = false, false, false
	air.Parent = folder

	local blossom = Instance.new("ParticleEmitter")
	blossom.Name = "Blossom"
	blossom.Texture = GLOW
	blossom.Color = ColorSequence.new(Color3.fromRGB(255, 190, 214), Color3.fromRGB(255, 226, 236))
	blossom.Size = NumberSequence.new(0.34, 0.26)
	blossom.Squash = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.5, -0.6),
		NumberSequenceKeypoint.new(1, 1.1),
	})
	blossom.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.15),
		NumberSequenceKeypoint.new(0.85, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	blossom.EmissionDirection = Enum.NormalId.Bottom
	blossom.Speed = NumberRange.new(1.5, 3.5)
	blossom.SpreadAngle = Vector2.new(70, 70)
	blossom.Acceleration = Vector3.new(0.7, -0.5, 0.3)
	blossom.Rotation = NumberRange.new(0, 360)
	blossom.RotSpeed = NumberRange.new(-120, 120)
	blossom.Lifetime = NumberRange.new(8, 11)
	blossom.Rate = lite and 5 or 16
	blossom.LightInfluence = 1
	blossom.Parent = air

	local ground = air:Clone()
	ground.Name = "Fireflies"
	ground:ClearAllChildren()
	ground.Parent = folder
	local fly = Instance.new("ParticleEmitter")
	fly.Texture = GLOW
	fly.Color = ColorSequence.new(Color3.fromRGB(255, 226, 130), Color3.fromRGB(170, 255, 190))
	fly.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.42),
		NumberSequenceKeypoint.new(0.5, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.42),
		NumberSequenceKeypoint.new(1, 0),
	})
	fly.LightEmission = 1
	fly.LightInfluence = 0
	fly.Speed = NumberRange.new(0.4, 1.6)
	fly.SpreadAngle = Vector2.new(180, 180)
	fly.Lifetime = NumberRange.new(4, 7)
	fly.Rate = 0
	fly.Parent = ground

	table.insert(steps, function(_, _, cam)
		local night = Lighting:GetAttribute("AIC_Night") or 0
		local inCity = Vector2.new(cam.X, cam.Z).Magnitude < 640 and cam.Y < 90
		air.CFrame = CFrame.new(cam + Vector3.new(0, 24, 0))
		ground.CFrame = CFrame.new(cam.X, 3, cam.Z)
		blossom.Enabled = inCity
		fly.Rate = inCity and night > 0.6 and (lite and 8 or 26) or 0
	end)
end

-- ------------------------------------------------------------------ faisceaux de nuit

do
	local beams = {}
	for k = 0, 7 do
		local foot = Instance.new("Attachment")
		foot.Position = Layout.polar(126, math.rad(k * 45 + 22.5), 13.8)
		foot.Parent = workspace.Terrain
		local tip = Instance.new("Attachment")
		tip.Parent = workspace.Terrain
		local b = Instance.new("Beam")
		b.Attachment0, b.Attachment1 = foot, tip
		b.Width0, b.Width1 = 5, 74
		b.FaceCamera = true
		b.LightEmission = 1
		b.LightInfluence = 0
		b.Segments = 1
		b.Texture = GLOW -- halo étiré : bords fondus
		b.TextureMode = Enum.TextureMode.Stretch
		b.TextureLength = 1
		b.Color = ColorSequence.new(k % 2 == 0 and Color3.fromRGB(130, 206, 255) or Color3.fromRGB(196, 150, 255))
		b.Enabled = false
		b.Parent = folder
		table.insert(beams, { beam = b, foot = foot, tip = tip, k = k })
	end
	local shown = -1
	table.insert(steps, function(t)
		local night = Lighting:GetAttribute("AIC_Night") or 0
		local show = showTime
		local party = show >= 0 and show < SHOW_SECONDS and math.min(1, show / 2, (SHOW_SECONDS - show) / 3) or 0
		local level = math.max(math.clamp((night - 0.5) * 2, 0, 1) * 0.6, party)
		local step = math.floor(level * 12) / 12
		if step ~= shown then
			shown = step
			for _, b in ipairs(beams) do
				b.beam.Enabled = step > 0
				b.beam.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1 - 0.85 * step),
					NumberSequenceKeypoint.new(0.5, 1 - 0.45 * step),
					NumberSequenceKeypoint.new(1, 1),
				})
			end
		end
		if step > 0 then
			for _, b in ipairs(beams) do
				local s = calm and 0 or t * (0.16 + party * 0.7) + b.k * 0.8
				local out = Layout.polar(1, math.rad(b.k * 45 + 22.5))
				local side = Vector3.new(-out.Z, 0, out.X)
				local dir = (Vector3.yAxis * 1.6 + out * (0.35 + 0.5 * math.sin(s)) + side * 0.6 * math.cos(s * 0.8)).Unit
				b.tip.Position = b.foot.Position + dir * 330
			end
		end
	end)
end

-- ------------------------------------------------------------------ horizon

do
	-- océan jusqu'à l'horizon, sous l'eau du terrain, évidé sous la ville : à travers la dalle de
	-- l'esplanade on doit voir le ciel, pas la mer. Dalles de 2048 au plus (un BlockMesh étiré
	-- disparaît dès que sa vraie taille sort du champ).
	local oceans = {}
	local function slab(x, z, sx, sz)
		local p = Instance.new("Part")
		p.Name = "Ocean"
		p.Size = Vector3.new(sx, 1, sz)
		p.CFrame = CFrame.new(x, -7, z)
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Reflectance = 0.35
		p.Parent = folder
		table.insert(oceans, p)
	end
	local inner = 860
	for _ = 1, 2 do
		local outer, mid = inner + 2048, inner + 1024
		local n = math.ceil(outer * 2 / 2048)
		local w = outer * 2 / n
		for i = 0, n - 1 do
			slab(-outer + w * (i + 0.5), mid, w, 2048)
			slab(-outer + w * (i + 0.5), -mid, w, 2048)
		end
		n = math.ceil(inner * 2 / 2048)
		w = inner * 2 / n
		for i = 0, n - 1 do
			slab(mid, -inner + w * (i + 0.5), 2048, w)
			slab(-mid, -inner + w * (i + 0.5), 2048, w)
		end
		inner = outer
	end
	local seaNight
	table.insert(steps, function()
		local night = math.floor((Lighting:GetAttribute("AIC_Night") or 0) * 20) / 20
		if night ~= seaNight then
			seaNight = night
			local color = Color3.fromRGB(150, 214, 210):Lerp(Color3.fromRGB(34, 52, 86), night)
			for _, p in ipairs(oceans) do
				p.Color = color
			end
		end
	end)

	-- villes sœurs sur leurs îles et massifs montagneux, en silhouette dans la brume
	for i = 1, lite and 6 or 11 do
		local a = i / 11 * tau + rng:NextNumber(-0.12, 0.12)
		local city = rig("SkyCluster", { scale = rng:NextNumber(0.9, 1.7) })
		if city then
			pose(
				city,
				CFrame.new(Layout.polar(rng:NextNumber(1500, 2300), a, -6))
					* CFrame.Angles(0, rng:NextNumber() * tau, 0)
			)
		end
	end
	for i = 1, lite and 5 or 9 do
		local a = i / 9 * tau + rng:NextNumber(-0.15, 0.15)
		local pos = Layout.polar(rng:NextNumber(3000, 3700), a, -20)
		local ridge = rig("Ridge", { scale = rng:NextNumber(1.6, 2) })
		if ridge then
			pose(ridge, CFrame.lookAt(pos, Vector3.new(0, pos.Y, 0)))
		end
	end
	-- îlots de nénuphars au large de la plage
	for _ = 1, lite and 8 or 22 do
		local lily = rig("Lily", { scale = rng:NextNumber(1, 2.2) })
		if lily then
			local pos = Layout.polar(rng:NextNumber(668, 720), rng:NextNumber() * tau, -3.1)
			pose(lily, CFrame.new(pos) * CFrame.Angles(0, rng:NextNumber() * tau, 0))
		end
	end
end

-- ------------------------------------------------------------------ boucle

RunService.RenderStepped:Connect(function(dt)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = workspace:GetServerTimeNow()
	local t = now % 86400 -- garde la précision des sinus
	showTime = now - (Lighting:GetAttribute("AIC_ShowStart") or 0)
	local cam = camera.CFrame.Position
	for _, step in ipairs(steps) do
		step(t, dt, cam)
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
end)

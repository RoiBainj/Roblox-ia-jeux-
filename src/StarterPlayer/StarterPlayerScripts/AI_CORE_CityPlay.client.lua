--!nonstrict
--[[
	AI_CORE_CityPlay — interactions de la ville, côté client (décor posé par World/City/Attractions).

	Tremplins (tag AIC_CityPad)   : propulsent le joueur vers l'attribut AIC_To, avec une traînée.
	Spectacle (Lighting.AIC_ShowStart) : feux d'artifice, identiques pour tous (graine = départ).
	Visite aérienne (invite AIC_Action = "CityTour") : caméra seule, le personnage ne bouge pas ;
	        « Passer » ou un déplacement l'arrête.
	Sol de l'esplanade : une onde lumineuse suit les pas de chaque joueur ; cercles d'arrivée animés.
]]

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Layout = require(Shared:WaitForChild("CityLayout"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local player = Players.LocalPlayer
local GLOW = "rbxassetid://72479148562852" -- assets/fx/glow.png

local folder = Instance.new("Folder")
folder.Name = "AI_CORE_CityPlay"
folder.Parent = workspace

local function characterRoot()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil
end

-- ------------------------------------------------------------------ ondes au sol

local rings = {}
local nextRing = 1

local function ripple(position, color, size, duration)
	local ring = rings[nextRing]
	if not ring then
		ring = Instance.new("Part")
		ring.Name = "Ripple"
		ring.Shape = Enum.PartType.Cylinder
		ring.Anchored = true
		ring.CanCollide, ring.CanTouch, ring.CanQuery = false, false, false
		ring.CastShadow = false
		ring.Material = Enum.Material.Neon
		ring.Parent = folder
		rings[nextRing] = ring
	end
	nextRing = nextRing % 24 + 1
	ring.Color = color
	ring.Size = Vector3.new(0.05, 0.8, 0.8)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Transparency = 0.45
	TweenService:Create(ring, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.05, size, size),
		Transparency = 1,
	}):Play()
end

local STEP_COLORS = { Color3.fromRGB(96, 214, 255), Color3.fromRGB(176, 140, 255), Color3.fromRGB(255, 150, 214) }
local travelled = {} -- [joueur] = { dernière position, distance, pas }

local function footsteps()
	for _, other in ipairs(Players:GetPlayers()) do
		local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		local p = root and root.Position
		local r = p and Vector2.new(p.X, p.Z).Magnitude or 0
		if p and r > 93 and r < 129 and p.Y < 5.2 then
			local s = travelled[other] or { at = p, sum = 0, n = 0 }
			travelled[other] = s
			s.sum += (Vector3.new(p.X, 0, p.Z) - Vector3.new(s.at.X, 0, s.at.Z)).Magnitude
			s.at = p
			if s.sum > 5 then
				s.sum, s.n = 0, s.n + 1
				local side = root.CFrame.RightVector * (s.n % 2 == 0 and 0.7 or -0.7)
				ripple(Vector3.new(p.X + side.X, 0.3, p.Z + side.Z), STEP_COLORS[s.n % #STEP_COLORS + 1], 6.5, 0.9)
			end
		else
			travelled[other] = nil
		end
	end
end

-- ------------------------------------------------------------------ tremplins

local FLIGHT = 1.55 -- secondes de vol
local flying = false

local function launch(pad)
	local goal = pad:GetAttribute("AIC_To")
	local root, humanoid = characterRoot()
	if not root or flying or typeof(goal) ~= "Vector3" or humanoid.Sit then
		return
	end
	flying = true
	local color = pad.Parent:FindFirstChild("PadGlow") and pad.Parent.PadGlow.Color or STEP_COLORS[1]
	local delta = goal + Vector3.new(0, 3, 0) - root.Position
	local up = delta.Y / FLIGHT + workspace.Gravity * FLIGHT / 2
	local flat = Vector3.new(delta.X, 0, delta.Z) / FLIGHT
	humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	root.AssemblyLinearVelocity = flat + Vector3.new(0, up, 0)
	UITheme.playAt("GameStart", root.Position, { maxDistance = 120 })
	for i = 0, 2 do
		task.delay(i * 0.09, ripple, pad.Position + Vector3.new(0, 0.4, 0), color, 16 - i * 3, 0.7)
	end

	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Position, b.Position = Vector3.new(-0.9, -0.6, 0), Vector3.new(0.9, -0.6, 0)
	a.Parent, b.Parent = root, root
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a, b
	trail.Lifetime = 0.7
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.25, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = root

	-- le Humanoid freine en l'air : la vitesse horizontale est maintenue pendant le vol
	local started = os.clock()
	local connection
	connection = RunService.PreSimulation:Connect(function()
		local t = os.clock() - started
		local gone = not root.Parent or humanoid.Health <= 0
		if gone or t >= FLIGHT or (t > 0.4 and humanoid.FloorMaterial ~= Enum.Material.Air) then
			connection:Disconnect()
			flying = false
			if not gone then
				ripple(root.Position - Vector3.new(0, 2.6, 0), color, 14, 0.6)
			end
			task.delay(0.8, function()
				trail:Destroy()
				a:Destroy()
				b:Destroy()
			end)
			return
		end
		root.AssemblyLinearVelocity = Vector3.new(flat.X, root.AssemblyLinearVelocity.Y, flat.Z)
	end)
end

local function checkPads()
	local root = characterRoot()
	if not root or flying then
		return
	end
	local p = root.Position
	for _, pad in ipairs(CollectionService:GetTagged("AIC_CityPad")) do
		local d = p - pad.Position
		if d.Y > 0 and d.Y < 5 and Vector2.new(d.X, d.Z).Magnitude < 3.2 then
			launch(pad)
			return
		end
	end
end

-- Cercles du point d'arrivée : la lueur court le long du trait (seulement de près, un SurfaceGui
-- animé est redessiné à chaque changement).
local function spinRings(now)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local offset = workspace.CurrentCamera.CFrame.Position - Layout.SPAWN_POSITION
	if offset.Magnitude > 110 then
		return
	end
	for _, sweep in ipairs(CollectionService:GetTagged("AIC_RingSweep")) do
		sweep.Rotation = now * (sweep:GetAttribute("AIC_SweepSpeed") or 60) % 360
	end
end

local clock = 0
RunService.Heartbeat:Connect(function(dt)
	clock += dt
	if clock > 0.03 then
		clock = 0
		checkPads()
		footsteps()
		spinRings(os.clock())
	end
end)

-- ------------------------------------------------------------------ feux d'artifice

local BURST_COLORS = {
	Color3.fromRGB(110, 214, 255),
	Color3.fromRGB(255, 140, 208),
	Color3.fromRGB(255, 214, 110),
	Color3.fromRGB(170, 140, 255),
	Color3.fromRGB(140, 255, 196),
	Color3.fromRGB(255, 160, 110),
}

local function emitter(parent, props)
	local e = Instance.new("ParticleEmitter")
	e.Texture = GLOW
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Rate = 0
	for k, v in pairs(props) do
		e[k] = v
	end
	e.Parent = parent
	return e
end

local function firework(from, to, color, second)
	local rocket = Instance.new("Attachment")
	rocket.Position = from
	rocket.Parent = workspace.Terrain
	local tail = emitter(rocket, {
		Color = ColorSequence.new(Color3.fromRGB(255, 232, 190), color),
		Size = NumberSequence.new(1.6, 0),
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(180, 180),
		Lifetime = NumberRange.new(0.4, 0.8),
		Rate = 70,
	})
	local rise = TweenService:Create(
		rocket,
		TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = to }
	)
	rise.Completed:Once(function()
		tail.Rate = 0
		local fade = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.6, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		for i, tint in ipairs({ color, second }) do
			emitter(rocket, {
				Color = ColorSequence.new(tint:Lerp(Color3.new(1, 1, 1), 0.5), tint),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 3.4),
					NumberSequenceKeypoint.new(1, 0.6),
				}),
				Transparency = fade,
				Speed = i == 1 and NumberRange.new(74, 86) or NumberRange.new(30, 48),
				Drag = 1.7,
				Acceleration = Vector3.new(0, -13, 0),
				SpreadAngle = Vector2.new(180, 180),
				Lifetime = NumberRange.new(1.7, 2.7),
			}):Emit(i == 1 and 120 or 60)
		end
		task.delay(3, function()
			rocket:Destroy()
		end)
	end)
	rise:Play()
end

local function playShow(start)
	local elapsed = workspace:GetServerTimeNow() - start
	if elapsed > 33 or GuiService.ReducedMotionEnabled then
		return
	end
	local rng = Random.new(math.floor(start) % 100000)
	if elapsed < 3 then
		UITheme.playAt("Win", Vector3.new(0, 40, 0), { minDistance = 80, maxDistance = 700 })
	end
	for i = 1, 34 do
		-- salves de plus en plus serrées, bouquet final
		local at = i <= 22 and 1.5 + i * 1.05 or 25.5 + (i - 22) * 0.4
		local angle = rng:NextNumber() * 2 * math.pi
		local from = Layout.polar(132, angle, 4)
		local to = Layout.polar(rng:NextNumber(70, 170), angle + rng:NextNumber(-0.4, 0.4), rng:NextNumber(170, 330))
		local color = BURST_COLORS[rng:NextInteger(1, #BURST_COLORS)]
		local second = BURST_COLORS[rng:NextInteger(1, #BURST_COLORS)]
		if at > elapsed then
			task.delay(at - elapsed, firework, from, to, color, second)
		end
	end
end

local function onShow()
	local start = Lighting:GetAttribute("AIC_ShowStart")
	if start then
		playShow(start)
	end
end
Lighting:GetAttributeChangedSignal("AIC_ShowStart"):Connect(onShow)
onShow()

-- ------------------------------------------------------------------ visite aérienne

-- { position de la caméra, point regardé }
local TOUR = {
	{ Vector3.new(26, 14, 176), Vector3.new(0, 44, 0) },
	{ Vector3.new(104, 24, 158), Vector3.new(0, 70, 0) },
	{ Vector3.new(196, 66, 76), Vector3.new(60, 60, -40) },
	{ Vector3.new(238, 118, -90), Vector3.new(0, 130, -20) },
	{ Vector3.new(120, 196, -196), Vector3.new(0, 200, 0) },
	{ Vector3.new(-92, 236, -168), Vector3.new(0, 236, 20) },
	{ Vector3.new(-214, 150, -30), Vector3.new(-280, 40, 120) },
	{ Vector3.new(-356, 74, 128), Vector3.new(-560, 6, 190) },
	{ Vector3.new(-600, 22, 250), Vector3.new(-300, 60, 60) },
	{ Vector3.new(-430, 40, 420), Vector3.new(-120, 70, 80) },
	{ Vector3.new(-190, 64, 330), Vector3.new(0, 80, 0) },
	{ Vector3.new(0, 20, 190), Vector3.new(0, 48, 0) },
}
local TOUR_SECONDS = 44
local touring = false

local function spline(points, column, t)
	local n = #points
	local f = math.clamp(t, 0, 1) * (n - 1)
	local i = math.min(math.floor(f), n - 2)
	local u = f - i
	local function at(k)
		return points[math.clamp(k, 0, n - 1) + 1][column]
	end
	local a, b, c, d = at(i - 1), at(i), at(i + 1), at(i + 2)
	return 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u)
end

local function tour()
	local root, humanoid = characterRoot()
	local camera = workspace.CurrentCamera
	if touring or not root or not camera then
		return
	end
	touring = true
	local playerGui = player:WaitForChild("PlayerGui")
	local hidden = {}
	for _, gui in ipairs(playerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled then
			gui.Enabled = false
			table.insert(hidden, gui)
		end
	end

	local screen = Instance.new("ScreenGui")
	screen.Name = "AI_CORE_Tour"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 50
	for _, top in ipairs({ true, false }) do
		local bar = Instance.new("Frame")
		bar.BackgroundColor3 = Color3.new()
		bar.BorderSizePixel = 0
		bar.AnchorPoint = Vector2.new(0, top and 0 or 1)
		bar.Position = UDim2.fromScale(0, top and 0 or 1)
		bar.Size = UDim2.fromScale(1, 0)
		bar.Parent = screen
		TweenService:Create(bar, TweenInfo.new(0.8, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(1, 0.09) }):Play()
	end
	local stop = false
	local skip = UITheme.depthButton(screen, "Passer", UITheme.Colors.accent, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 0.91, -16),
		Size = UDim2.fromOffset(130, 46),
	})
	skip.Activated:Connect(function()
		stop = true
	end)
	screen.Parent = playerGui

	local depth = Instance.new("DepthOfFieldEffect")
	depth.FarIntensity = 0.12
	depth.NearIntensity = 0
	depth.FocusDistance = 160
	depth.InFocusRadius = 140
	depth.Parent = Lighting

	local before = camera.CFrame
	camera.CameraType = Enum.CameraType.Scriptable
	local started = os.clock()
	while not stop and root.Parent and humanoid.Health > 0 do
		local t = (os.clock() - started) / TOUR_SECONDS
		if t >= 1 or (t > 0.03 and humanoid.MoveDirection.Magnitude > 0.1) then
			break
		end
		local goal = CFrame.lookAt(spline(TOUR, 1, t), spline(TOUR, 2, t))
		local blend = math.min(1, t * TOUR_SECONDS / 1.6)
		camera.CFrame = before:Lerp(goal, blend * blend * (3 - 2 * blend))
		RunService.RenderStepped:Wait()
	end

	camera.CameraType = Enum.CameraType.Custom
	depth:Destroy()
	screen:Destroy()
	for _, gui in ipairs(hidden) do
		gui.Enabled = true
	end
	touring = false
end

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt:GetAttribute("AIC_Action") == "CityTour" then
		tour()
	end
end)

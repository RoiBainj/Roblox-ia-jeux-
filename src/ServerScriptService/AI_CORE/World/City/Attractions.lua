--!nonstrict
--[[
	Attractions — interactions de la ville : tremplins, borne du spectacle, borne de la visite aérienne.

	Attractions.build(folder)   pose le décor, dont le cercle d'arrivée (aucun script)
	Attractions.start(folder)   relie la borne du spectacle ; renvoie la connexion

	Tremplin  : tag AIC_CityPad, attribut AIC_To (Vector3). Le client du joueur se propulse lui-même.
	Spectacle : l'heure de départ est écrite dans Lighting.AIC_ShowStart ; chaque client joue la même
	            chorégraphie (feux d'artifice, faisceaux, drones) à partir de cette heure.
	Visite    : entièrement côté client (AI_CORE_CityPlay), seul celui qui appuie voit la caméra bouger.
]]

local Lighting = game:GetService("Lighting")

local Kit = require(script.Parent.CityKit)
local Layout = require(script.Parent.CityLayout)

local P = Kit.Palette
local Attractions = {}

Attractions.SHOW_SECONDS = 36
Attractions.SHOW_COOLDOWN = 90

-- { angle de départ, rayon de départ, rayon d'arrivée }
local PADS = {}
for _, deg in ipairs({ 5, 65, 125, 185, 245, 305 }) do
	table.insert(PADS, { deg, 200, 113, P.Cyan })
end
for _, deg in ipairs({ 35, 95, 150, 215, 275, 330 }) do
	table.insert(PADS, { deg, 121, 204, P.Magenta })
end

local function jumpPad(parent, deg, from, to, color)
	local a = math.rad(deg)
	local pos, goal = Layout.polar(from, a, 0.2), Layout.polar(to, a, 0.2)
	local m = Kit.model(parent, "JumpPad")
	Kit.cylinder(m, "PadBase", 8, 0.5, pos + Vector3.new(0, 0.2, 0), P.White, Enum.Material.SmoothPlastic)
	Kit.cylinder(
		m,
		"PadGlow",
		7.2,
		0.54,
		pos + Vector3.new(0, 0.2, 0),
		color,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	local plate =
		Kit.cylinder(m, "PadPlate", 6.4, 0.6, pos + Vector3.new(0, 0.2, 0), P.Dark, Enum.Material.SmoothPlastic, {
			CanCollide = false,
			Reflectance = 0.1,
		})
	Kit.tag(plate, "AIC_CityPad", { AIC_To = goal })
	-- trois chevrons dans le sens du saut
	local cf = CFrame.lookAt(pos, goal)
	for i = 0, 2 do
		for _, s in ipairs({ -1, 1 }) do
			local chevron = Kit.neon(
				m,
				"PadArrow",
				Vector3.new(1.9, 0.06, 0.42),
				cf * CFrame.new(s * 0.62, 0.53, 1.5 - i * 1.4) * CFrame.Angles(0, math.rad(s * -38), 0),
				color
			)
			Kit.tag(chevron, "AIC_Pulse", { AIC_PulsePhase = -i / 3, AIC_PulseMin = 0, AIC_PulseMax = 0.75 })
		end
	end
end

local function kiosk(parent, name, deg, color, title, prompt)
	local pos = Layout.polar(116, math.rad(deg), 0.25)
	local cf = CFrame.lookAt(pos, Layout.polar(150, math.rad(deg), 0.25)) -- écran vers l'extérieur
	local m = Kit.model(parent, name)
	Kit.cylinder(m, "KioskFoot", 5, 0.5, pos + Vector3.new(0, 0.25, 0), P.White, Enum.Material.SmoothPlastic)
	Kit.cylinder(
		m,
		"KioskGlow",
		5.2,
		0.16,
		pos + Vector3.new(0, 0.3, 0),
		color,
		Enum.Material.Neon,
		{ CanCollide = false }
	)
	local stem =
		Kit.cylinder(m, "KioskStem", 1.5, 3.4, pos + Vector3.new(0, 2, 0), P.White, Enum.Material.SmoothPlastic)
	Kit.cylinder(m, "KioskDish", 3.4, 0.3, pos + Vector3.new(0, 3.8, 0), P.MetalLight, Enum.Material.Metal)
	local core = Kit.ball(m, "KioskCore", 2.2, pos + Vector3.new(0, 6, 0), color, Enum.Material.Neon)
	Kit.tag(core, "AIC_Bob", { AIC_BobHeight = 0.35 })
	local shell = Kit.ball(m, "KioskShell", 3.6, pos + Vector3.new(0, 6, 0), color, Enum.Material.ForceField)
	Kit.tag(shell, "AIC_Bob", { AIC_BobHeight = 0.35 })
	local gui = Instance.new("BillboardGui")
	gui.Name = "KioskTitle"
	gui.Size = UDim2.fromScale(11, 1.7)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.2, 0)
	gui.MaxDistance = 90
	gui.LightInfluence = 0
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.5
	text.Text = title
	text.Parent = gui
	gui.Parent = core
	m.WorldPivot = cf
	return Kit.prompt(stem, prompt.action, prompt.object, prompt.attrs, { name = prompt.name, distance = 12 })
end

-- Point d'arrivée : cercles vectoriels posés sur la pierre (un cylindre montrerait ses facettes de près).
-- Une lueur court le long de chaque cercle : AI_CORE_CityPlay fait tourner les dégradés « AIC_RingSweep ».
local function arrival(parent)
	local plate = Kit.part(
		parent,
		"Arrival",
		Vector3.new(14, 0.05, 14),
		CFrame.new(Layout.SPAWN_POSITION + Vector3.new(0, 0.29, 0)),
		P.White,
		Enum.Material.SmoothPlastic,
		{ CanCollide = false, CastShadow = false, Transparency = 1 }
	)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Rings"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.Brightness = 2.4
	gui.MaxDistance = 260
	for _, ring in ipairs({ { 13, 14, 0.12, 50, P.Cyan }, { 9, 7, 0.3, -80, P.Magenta }, { 5.4, 5, 0.12, 110, P.Cyan } }) do
		local circle = Instance.new("Frame")
		circle.Name = "Ring"
		circle.AnchorPoint = Vector2.new(0.5, 0.5)
		circle.Position = UDim2.fromScale(0.5, 0.5)
		circle.Size = UDim2.fromOffset(ring[1] * 60, ring[1] * 60)
		circle.BackgroundColor3 = P.Cyan
		circle.BackgroundTransparency = 0.95
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(0.5, 0)
		round.Parent = circle
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = ring[2]
		stroke.Color = ring[5]
		stroke.Parent = circle
		local sweep = Instance.new("UIGradient")
		sweep.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.55, ring[3] + 0.3),
			NumberSequenceKeypoint.new(1, 0.85),
		})
		sweep.Parent = stroke
		Kit.tag(sweep, "AIC_RingSweep", { AIC_SweepSpeed = ring[4] })
		circle.Parent = gui
	end
	gui.Parent = plate
end

function Attractions.build(folder)
	local m = Kit.model(folder, "Attractions")
	arrival(m)
	for _, pad in ipairs(PADS) do
		jumpPad(m, pad[1], pad[2], pad[3], pad[4])
	end
	kiosk(m, "ShowKiosk", 208, P.Magenta, "SPECTACLE", {
		name = "ShowPrompt",
		action = "Lancer le spectacle",
		object = "Lumières et feux d'artifice",
		attrs = { AIC_Action = "LightShow" },
	})
	kiosk(m, "TourKiosk", 152, P.Cyan, "VISITE AÉRIENNE", {
		name = "TourPrompt",
		action = "Survoler la ville",
		object = "Visite aérienne",
		attrs = { AIC_Action = "CityTour" },
	})
	return m
end

-- Lance le spectacle si le précédent est terminé et le délai écoulé. Renvoie (true) ou (false, attente).
function Attractions.trigger(now, lighting)
	lighting = lighting or Lighting
	local last = lighting:GetAttribute("AIC_ShowStart")
	local wait = last and last + Attractions.SHOW_COOLDOWN - now or 0
	if wait > 0 then
		return false, math.ceil(wait)
	end
	lighting:SetAttribute("AIC_ShowStart", now)
	return true
end

function Attractions.start(folder)
	local prompt = folder.Attractions.ShowKiosk.KioskStem.ShowPrompt
	return prompt.Triggered:Connect(function()
		if Attractions.trigger(workspace:GetServerTimeNow()) then
			prompt.Enabled = false
			task.delay(Attractions.SHOW_COOLDOWN, function()
				prompt.Enabled = true
			end)
		end
	end)
end

return Attractions

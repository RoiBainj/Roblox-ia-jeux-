--!nonstrict
--[[
	Mascot — le robot corail en vraie 3D, articulé, dessiné avec des pièces Roblox (aucun modèle à charger).
	Même visage que les logos « robot ». Il vit dans un ViewportFrame.

		Mascot.new(world) -> m             world : ViewportFrame (ou modèle) qui reçoit les pièces
			m.cframe                       position des pieds ; il regarde vers l'avant du CFrame
			m.pose = "idle" | "wave" | "point" | "show" | "magic" | "cheer" | "jump"
			m:bounce(force)                écrasement élastique (atterrissage : 0.3)
			m:step(dt)                     à appeler à chaque image
		Mascot.portrait(parent, props) -> { frame, mascot, step(dt) }   le robot seul, fond transparent
		Mascot.rig(world) -> rig           pantin générique : rig:ball / box / rod / round, rig:place(cframe, échelle)
]]

local GuiService = game:GetService("GuiService")

local UITheme = require(script.Parent:WaitForChild("UITheme"))

local INK = UITheme.Colors.ink
local CORAL = Color3.fromRGB(244, 104, 66)
local CHEEK = Color3.fromRGB(255, 158, 116)
local METAL = Color3.fromRGB(112, 124, 142)
local GLOW = Color3.fromRGB(255, 214, 70)
local WHITE = Color3.new(1, 1, 1)
local AWAY = CFrame.new(0, -5000, 0)

local Mascot = {}

-- ------------------------------------------------------------------ pantin : pièces, os, étirement

local Rig = {}
Rig.__index = Rig

function Mascot.rig(world)
	return setmetatable({ world = world, items = {}, bones = {} }, Rig)
end

-- mesh : la forme s'étire librement (une Part ronde, elle, reste ronde)
function Rig:_add(mesh, size, offset, color, bone)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = color
	part.Size = size
	if mesh then
		local m = Instance.new("SpecialMesh")
		m.MeshType = mesh
		m.Parent = part
	end
	part.CFrame = AWAY
	part.Parent = self.world
	if typeof(offset) == "Vector3" then
		offset = CFrame.new(offset)
	end
	local item = { part = part, size = size, offset = offset, bone = bone, hidden = false, squash = 1 }
	table.insert(self.items, item)
	return item
end

function Rig:box(size, offset, color, bone)
	return self:_add(nil, size, offset, color, bone)
end

function Rig:ball(size, offset, color, bone)
	return self:_add(Enum.MeshType.Sphere, size, offset, color, bone)
end

-- cylindre debout : (diamètre, hauteur, diamètre)
function Rig:rod(size, offset, color, bone)
	if typeof(offset) == "Vector3" then
		offset = CFrame.new(offset)
	end
	local lying = Vector3.new(size.Y, size.X, size.Z)
	return self:_add(Enum.MeshType.Cylinder, lying, offset * CFrame.Angles(0, 0, math.pi / 2), color, bone)
end

-- boîte aux arêtes et coins arrondis
function Rig:round(size, center, radius, color, bone)
	local r2 = 2 * radius
	local inner = size - Vector3.one * r2
	self:box(Vector3.new(size.X, inner.Y, inner.Z), center, color, bone)
	self:box(Vector3.new(inner.X, size.Y, inner.Z), center, color, bone)
	self:box(Vector3.new(inner.X, inner.Y, size.Z), center, color, bone)
	local h = inner / 2
	for _, a in ipairs({ -1, 1 }) do
		for _, b in ipairs({ -1, 1 }) do
			self:rod(Vector3.new(r2, inner.Y, r2), center + Vector3.new(a * h.X, 0, b * h.Z), color, bone)
			self:rod(
				Vector3.new(r2, inner.X, r2),
				CFrame.new(center + Vector3.new(0, a * h.Y, b * h.Z)) * CFrame.Angles(0, 0, math.pi / 2),
				color,
				bone
			)
			self:rod(
				Vector3.new(r2, inner.Z, r2),
				CFrame.new(center + Vector3.new(a * h.X, b * h.Y, 0)) * CFrame.Angles(math.pi / 2, 0, 0),
				color,
				bone
			)
			for _, c in ipairs({ -1, 1 }) do
				self:ball(Vector3.one * r2, center + Vector3.new(a * h.X, b * h.Y, c * h.Z), color, bone)
			end
		end
	end
end

function Rig:place(cframe, scale)
	scale = scale or Vector3.one
	if typeof(scale) == "number" then
		scale = Vector3.one * scale
	end
	local gone = scale.X < 0.02 or scale.Y < 0.02
	for _, item in ipairs(self.items) do
		if gone or item.hidden then
			item.part.CFrame = AWAY
		else
			local bone = item.bone and self.bones[item.bone]
			local at = bone and bone * item.offset or item.offset
			local size = item.size
			item.part.Size = Vector3.new(
				size.X * (at.XVector * scale).Magnitude,
				size.Y * (at.YVector * scale).Magnitude * item.squash,
				size.Z * (at.ZVector * scale).Magnitude
			)
			item.part.CFrame = cframe * (at.Rotation + at.Position * scale)
		end
	end
end

-- ------------------------------------------------------------------ le robot

-- bras : écart sur le côté (0 = le long du corps, 180 = en l'air), puis avancée vers l'avant (degrés)
local POSES = {
	idle = { 38, 0, 38, 0 },
	wave = { 38, 0, 142, 0 },
	point = { 38, 0, 20, 82 },
	show = { 24, 48, 24, 48 }, -- les deux mains vers ce qui est dessous
	magic = { 118, 40, 118, 40 },
	cheer = { 146, 0, 146, 0 },
	jump = { 112, 0, 112, 0 },
}
local HAPPY = { cheer = true, jump = true }

local Robot = {}
Robot.__index = Robot

function Mascot.new(world)
	local rig = Mascot.rig(world)
	rig:round(Vector3.new(2.7, 2.35, 1.95), Vector3.new(0, 1.75, 0), 0.52, CORAL)
	rig:ball(Vector3.new(0.8, 0.24, 0.12), CFrame.new(-0.62, 2.72, -0.72) * CFrame.Angles(0.8, 0, 0.1), CHEEK) -- reflet

	local eyes, smiles = {}, {}
	for _, x in ipairs({ -0.58, 0.58 }) do
		table.insert(eyes, rig:ball(Vector3.new(0.5, 0.64, 0.16), Vector3.new(x, 1.98, -0.97), INK))
		table.insert(eyes, rig:ball(Vector3.new(0.2, 0.22, 0.08), Vector3.new(x + 0.09, 2.12, -1.04), WHITE))
		table.insert(eyes, rig:ball(Vector3.new(0.1, 0.11, 0.08), Vector3.new(x - 0.1, 1.84, -1.04), WHITE))
		for _, side in ipairs({ -1, 1 }) do -- yeux rieurs : ^ ^
			table.insert(
				smiles,
				rig:ball(
					Vector3.new(0.36, 0.13, 0.14),
					CFrame.new(x + side * 0.12, 1.98, -0.98) * CFrame.Angles(0, 0, -side * math.rad(42)),
					INK
				)
			)
		end
		rig:ball(Vector3.new(0.42, 0.26, 0.08), Vector3.new(x * 1.5, 1.52, -0.96), CHEEK)
	end
	rig:ball(Vector3.new(0.56, 0.42, 0.12), Vector3.new(0, 1.5, -0.97), INK)
	rig:ball(Vector3.new(0.34, 0.2, 0.1), Vector3.new(0, 1.4, -1.01), Color3.fromRGB(240, 82, 84))
	rig:ball(Vector3.new(0.95, 0.46, 0.95), Vector3.new(0, 2.95, 0), METAL)
	rig:rod(Vector3.new(0.13, 0.62, 0.13), Vector3.new(0, 0.3, 0), METAL, "antenna")
	rig:ball(Vector3.one * 0.44, Vector3.new(0, 0.74, 0), GLOW, "antenna")
	for side, name in pairs({ [-1] = "left", [1] = "right" }) do
		for i = 0, 2 do
			rig:ball(Vector3.new(0.44, 0.36, 0.44), Vector3.new(0, -0.12 - i * 0.27, 0), METAL, name)
		end
		rig:ball(Vector3.new(0.6, 0.66, 0.6), Vector3.new(0, -1.06, 0), CORAL, name)
		rig:ball(Vector3.new(0.24, 0.36, 0.26), Vector3.new(-side * 0.3, -0.98, 0), CORAL, name)
		rig:ball(Vector3.new(0.72, 0.86, 0.86), Vector3.new(0, 0.4, -0.05), CORAL, name .. "Foot")
	end
	return setmetatable({
		rig = rig,
		eyes = eyes,
		smiles = smiles,
		cframe = CFrame.identity,
		pose = "idle",
		scale = 1,
		time = 0,
		blinkAt = 1.6,
		squash = 0,
		speed = 0,
		arms = table.clone(POSES.idle),
	}, Robot)
end

function Robot:bounce(force)
	self.speed -= force * 14
end

function Robot:step(dt)
	dt = math.min(dt, 1 / 20)
	self.time += dt
	local t, calm = self.time, GuiService.ReducedMotionEnabled
	-- ressort de l'écrasement
	self.speed += (-190 * self.squash - 13 * self.speed) * dt
	self.squash = math.clamp(self.squash + self.speed * dt, -0.4, 0.4)
	local breath = calm and 0 or math.sin(t * 3.2) * 0.018
	local y = 1 + self.squash + breath

	local goal, k = POSES[self.pose] or POSES.idle, 1 - math.exp(-14 * dt)
	for i = 1, 4 do
		self.arms[i] += (goal[i] - self.arms[i]) * k
	end
	local sway = 0
	if self.pose == "wave" then
		sway = math.sin(t * 11) * 20
	elseif self.pose == "point" or self.pose == "show" then
		sway = math.sin(t * 8) * 7
	elseif self.pose == "magic" or self.pose == "cheer" then
		sway = math.sin(t * 13) * 12
	end
	if calm then
		sway = 0
	end

	local bones, arms = self.rig.bones, self.arms
	local function arm(x, out, forward)
		return CFrame.new(x * 1.33, 1.85, 0)
			* CFrame.Angles(math.rad(forward), 0, 0)
			* CFrame.Angles(0, 0, x * math.rad(out))
	end
	local both = self.pose == "cheer" or self.pose == "magic"
	local ahead = (self.pose == "point" or self.pose == "show") and sway or 0
	bones.left = arm(-1, arms[1] + (both and -sway or 0), arms[2] + (self.pose == "show" and sway or 0))
	bones.right = arm(1, arms[3] + sway - ahead, arms[4] + ahead)
	bones.antenna = CFrame.new(0, 3.1, 0) * CFrame.Angles(0, 0, calm and 0 or math.sin(t * 4.3) * 0.12 - self.squash)
	bones.leftFoot, bones.rightFoot = CFrame.new(-0.62, 0, 0), CFrame.new(0.62, 0, 0)

	local happy = HAPPY[self.pose] == true
	if t > self.blinkAt + 0.14 then
		self.blinkAt = t + 1.4 + math.random() * 2.4
	end
	for _, item in ipairs(self.eyes) do
		item.hidden = happy
		item.squash = t > self.blinkAt and 0.12 or 1
	end
	for _, item in ipairs(self.smiles) do
		item.hidden = not happy
	end
	local lean = (self.pose == "wave" and not calm) and math.sin(t * 5.5) * 0.06 or 0
	local wide = 1 - (y - 1) * 0.6
	self.rig:place(self.cframe * CFrame.Angles(0, 0, lean), Vector3.new(wide, y, wide) * self.scale)
end

-- ------------------------------------------------------------------ portrait

function Mascot.light(viewport)
	viewport.Ambient = Color3.fromRGB(168, 164, 186)
	viewport.LightColor = Color3.fromRGB(255, 246, 232)
	viewport.LightDirection = Vector3.new(-0.5, -1, -0.8)
end

function Mascot.portrait(parent, props)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Mascot"
	viewport.BackgroundTransparency = 1
	viewport.Active = false
	Mascot.light(viewport)
	for key, value in pairs(props or {}) do
		viewport[key] = value
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 3.1, 14), Vector3.new(0, 2.05, 0))
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	local mascot = Mascot.new(viewport)
	mascot.cframe = CFrame.Angles(0, math.pi, 0) -- face à la caméra
	return {
		frame = viewport,
		mascot = mascot,
		step = function(dt)
			mascot:step(dt)
		end,
	}
end

return Mascot

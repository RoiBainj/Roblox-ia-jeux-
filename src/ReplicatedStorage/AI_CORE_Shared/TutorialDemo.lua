--!nonstrict
--[[
	TutorialDemo — le tutoriel : le robot fait lui-même, en 3D, ce que le joueur va faire.
	Il crée un jeu, le finit, le publie, les autres arrivent… puis « À toi ! ». Une quinzaine de secondes.

		TutorialDemo.mount(parent, { onStart = () -> (), onSkip = () -> (), top? }) -> { first, destroy }
			top : hauteur prise par la barre de Roblox, en unités de `parent`
	Un appui n'importe où passe à la scène suivante.
	Tout est calculé à partir d'une seule horloge : sauter une scène ne laisse rien à moitié fait.
]]

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Mascot = require(script.Parent:WaitForChild("Mascot"))
local UITheme = require(script.Parent:WaitForChild("UITheme"))

local C = UITheme.Colors
local FOV = 40
local FACE = Vector3.zAxis -- vers la caméra

local GRASS = Color3.fromRGB(112, 214, 108)
local EARTH = Color3.fromRGB(176, 118, 84)
local STONES = {
	Color3.fromRGB(94, 196, 255),
	Color3.fromRGB(176, 136, 255),
	Color3.fromRGB(255, 142, 196),
}
local GOLD = Color3.fromRGB(255, 206, 64)

-- le parcours, de gauche à droite (dessus des plateformes)
local STOPS = {
	Vector3.new(0, 0, 0),
	Vector3.new(6.6, 0.9, 0),
	Vector3.new(12, 2.1, 0),
	Vector3.new(17.4, 3.3, 0),
	Vector3.new(24.6, 3.3, 0),
}
local GOAL = STOPS[5] + Vector3.new(-2, 0, 0)
local BUTTON = STOPS[5] + Vector3.new(1.9, 0, 0.4)
local BUTTON_TOP = 0.95

-- début de chaque scène (secondes), texte, numéro de l'étape
local SCENES = {
	{ at = 0, text = "Salut !" },
	{ at = 2.4, text = "Crée un jeu", number = "1" },
	{ at = 6.2, text = "Finis-le", number = "2" },
	{ at = 11, text = "Publie-le", number = "3" },
	{ at = 16, text = "À toi !" },
}
local LAND = 0.75
local BORN = { -1, 3.0, 3.45, 3.9, 4.35 } -- apparition des plateformes
local COIN_BORN, FLAG_BORN = 4.8, 5.3
local HOP_FROM, HOP_EVERY, HOP_TIME = 6.7, 0.78, 0.56
local BUTTON_BORN, PRESS_FROM, PRESS = 11.2, 12, 12.6
local GUESTS_FROM, GUEST_EVERY = 13, 0.32

local TutorialDemo = {}

local function make(class, parent, props): any
	local x = Instance.new(class) :: any
	for k, v in pairs(props) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

-- 0 -> 1 avec un petit dépassement
local function spring(t)
	if t <= 0 then
		return 0
	elseif t >= 1 then
		return 1
	end
	local k = t - 1
	return 1 + 2.9 * k * k * k + 1.9 * k * k
end

local function ratio(now, from, duration)
	return math.clamp((now - from) / duration, 0, 1)
end

local function arc(a, b, k, height)
	return a:Lerp(b, k) + Vector3.new(0, 4 * height * k * (1 - k), 0)
end

local function island(rig, diameter, top, soil)
	rig:rod(Vector3.new(diameter, 0.5, diameter), Vector3.new(0, -0.25, 0), top)
	rig:rod(Vector3.new(diameter * 0.88, 0.7, diameter * 0.88), Vector3.new(0, -0.8, 0), soil)
	rig:ball(Vector3.new(diameter * 0.74, 1.8, diameter * 0.74), Vector3.new(0, -1.1, 0), soil)
end

local function guest(world, color, skin)
	local rig = Mascot.rig(world)
	rig:round(Vector3.new(1.1, 1, 0.7), Vector3.new(0, 1.15, 0), 0.2, color)
	rig:ball(Vector3.new(1, 0.95, 0.95), Vector3.new(0, 2.1, 0), skin)
	for _, x in ipairs({ -1, 1 }) do
		rig:box(Vector3.new(0.42, 0.7, 0.5), Vector3.new(x * 0.27, 0.35, 0), UITheme.shade(color, 0.6))
		rig:ball(Vector3.new(0.38, 1, 0.42), CFrame.new(x * 0.78, 1.62, 0) * CFrame.Angles(0, 0, -x * 0.5), skin)
		rig:ball(Vector3.new(0.13, 0.2, 0.08), Vector3.new(x * 0.2, 2.18, -0.46), C.ink)
	end
	for _, x in ipairs({ -1, 1 }) do -- sourire
		rig:ball(Vector3.new(0.26, 0.1, 0.08), CFrame.new(x * 0.1, 1.9, -0.45) * CFrame.Angles(0, 0, x * 0.45), C.ink)
	end
	return rig
end

function TutorialDemo.mount(parent, options)
	local calm = GuiService.ReducedMotionEnabled
	local top = options.top or 0
	local root = make("Frame", parent, {
		Name = "Demo",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	})
	make("UIGradient", root, {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(70, 128, 240)),
			ColorSequenceKeypoint.new(0.6, Color3.fromRGB(134, 206, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 222, 196)),
		}),
	})
	local view = make("ViewportFrame", root, {
		Name = "World",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})
	Mascot.light(view)
	local camera = make("Camera", view, { FieldOfView = FOV })
	view.CurrentCamera = camera

	-- -------------------------------------------------------------- décor

	local clouds = {}
	for i, at in ipairs({
		Vector3.new(-12, 9, -26),
		Vector3.new(6, 13, -32),
		Vector3.new(24, 10, -27),
		Vector3.new(40, 6, -30),
		Vector3.new(14, -5, -24),
		Vector3.new(-6, -7, -28),
	}) do
		local cloud = Mascot.rig(view)
		for _, puff in ipairs({ { 0, 0, 5 }, { -2.8, -0.5, 3.6 }, { 2.9, -0.4, 4 } }) do
			cloud:ball(
				Vector3.new(puff[3] * 1.3, puff[3] * 0.8, puff[3]),
				Vector3.new(puff[1], puff[2], 0),
				Color3.new(1, 1, 1)
			)
		end
		clouds[i] = { rig = cloud, at = at }
	end

	local islands = {}
	for i in ipairs(STOPS) do
		local rig = Mascot.rig(view)
		if i == 1 or i == #STOPS then
			island(rig, i == 1 and 5.6 or 8.4, GRASS, EARTH)
		else
			island(rig, 3.9, STONES[i - 1], UITheme.shade(STONES[i - 1], 0.72))
		end
		islands[i] = rig
	end
	local coins = {}
	for i = 1, 3 do
		local rig = Mascot.rig(view)
		local flat = CFrame.Angles(math.pi / 2, 0, 0)
		rig:rod(Vector3.new(1.3, 0.24, 1.3), flat, GOLD)
		rig:rod(Vector3.new(0.9, 0.3, 0.9), flat, Color3.fromRGB(255, 232, 140))
		coins[i] = rig
	end
	local flag = Mascot.rig(view)
	flag:rod(Vector3.new(0.24, 5, 0.24), Vector3.new(0, 2.5, 0), Color3.new(1, 1, 1))
	flag:ball(Vector3.one * 0.5, Vector3.new(0, 5.1, 0), GOLD)
	for x = 0, 3 do
		for y = 0, 2 do
			local dark = (x + y) % 2 == 0
			flag:box(
				Vector3.new(0.6, 0.6, 0.12),
				Vector3.new(0.42 + x * 0.6, 4.6 - y * 0.6, 0),
				dark and C.ink or Color3.new(1, 1, 1)
			)
		end
	end
	local base, cap = Mascot.rig(view), Mascot.rig(view)
	base:rod(Vector3.new(4, 0.5, 4), Vector3.new(0, 0.25, 0), C.steel)
	cap:rod(Vector3.new(3.1, 0.6, 3.1), Vector3.new(0, 0.3, 0), Color3.fromRGB(240, 65, 79))
	cap:ball(Vector3.new(3.1, 0.34, 3.1), Vector3.new(0, 0.58, 0), Color3.fromRGB(255, 104, 110))

	local guests = {}
	for i, place in ipairs({
		{ STOPS[4], Color3.fromRGB(64, 156, 255) },
		{ STOPS[3], Color3.fromRGB(80, 200, 120) },
		{ STOPS[2], Color3.fromRGB(255, 186, 60) },
		{ STOPS[5] + Vector3.new(-2.6, 0, 1), Color3.fromRGB(190, 110, 250) },
		{ STOPS[1] + Vector3.new(-1.1, 0, 0), Color3.fromRGB(255, 110, 170) },
		{ STOPS[1] + Vector3.new(1.2, 0, 0.5), Color3.fromRGB(60, 200, 210) },
	}) do
		local skins = { Color3.fromRGB(255, 214, 170), Color3.fromRGB(150, 98, 66), Color3.fromRGB(226, 170, 124) }
		guests[i] =
			{ rig = guest(view, place[2], skins[i % 3 + 1]), at = place[1], lands = GUESTS_FROM + i * GUEST_EVERY }
	end

	local shadow = Mascot.rig(view)
	shadow:rod(Vector3.new(2.7, 0.04, 2.1), Vector3.zero, C.ink).part.Transparency = 0.72
	local robot = Mascot.new(view)

	-- -------------------------------------------------------------- textes et boutons

	local tap = make("TextButton", root, {
		Name = "Next",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Text = "",
		SelectionImageObject = make("Frame", nil, { BackgroundTransparency = 1 }),
	})
	local bars = make("Frame", root, {
		Name = "Progress",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, top + 14),
		Size = UDim2.new(0.42, 0, 0, 10),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", bars, {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalFlex = Enum.UIFlexAlignment.Fill,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 8),
	})
	local fills = {}
	for i = 1, #SCENES - 1 do
		local bar = make("Frame", bars, {
			LayoutOrder = i,
			BackgroundColor3 = C.ink,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0, 1),
		})
		UITheme.corner(bar, 5)
		fills[i] = make("Frame", bar, {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(0, 1),
		})
		UITheme.corner(fills[i], 5)
	end

	local caption = make("Frame", root, {
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.fromOffset(0, 84),
	})
	make("UIListLayout", caption, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 16),
	})
	local chip = make("TextLabel", caption, {
		Name = "Number",
		LayoutOrder = 1,
		BackgroundColor3 = C.accent,
		Font = UITheme.Font,
		Size = UDim2.fromOffset(72, 72),
		Text = "",
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 48,
	})
	UITheme.corner(chip, 36)
	make("UIStroke", chip, {
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Color = C.ink,
		Thickness = 5,
	})
	local words = make("TextLabel", caption, {
		Name = "Words",
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 84),
		Text = "",
		TextColor3 = C.text,
		TextSize = 66,
	})
	UITheme.gameText(words, 5)

	local start = UITheme.depthButton(root, "Créer mon jeu", C.accent, {
		Name = "Start",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(440, 96),
		TextSize = 42,
		Visible = false,
		ZIndex = 5,
	}, { icon = "baguette", iconSize = 56, depth = 7, radius = 20, outline = 3 })
	local skip = UITheme.depthButton(root, "Passer", C.steel, {
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -20, 0, top + 8),
		Size = UDim2.fromOffset(124, 50),
		TextSize = 22,
		ZIndex = 5,
	})

	-- point du décor -> place à l'écran (proportion de la vue)
	local function project(point)
		local p = camera.CFrame:PointToObjectSpace(point)
		local tall = -p.Z * math.tan(math.rad(FOV / 2))
		local size = view.AbsoluteSize
		return UDim2.fromScale(0.5 + p.X / tall / (size.X / math.max(1, size.Y)) / 2, 0.5 - p.Y / tall / 2)
	end
	local function confetti(point, count)
		local spot = make("Frame", root, {
			BackgroundTransparency = 1,
			Position = project(point),
			Size = UDim2.fromOffset(1, 1),
			ZIndex = 4,
		})
		UITheme.burst(spot, count)
		task.delay(1.3, spot.Destroy, spot)
	end
	local function heart(point)
		local place = project(point)
		local l = make("TextLabel", root, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Position = place,
			Size = UDim2.fromOffset(60, 60),
			Text = "❤️",
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 42,
			ZIndex = 4,
		})
		UITheme.pop(l, 0.2, 0.3)
		UITheme.tween(l, 1.1, { Position = place - UDim2.fromOffset(0, 90), TextTransparency = 1 })
		task.delay(1.15, l.Destroy, l)
	end

	-- -------------------------------------------------------------- le film

	local now, scene = 0, 0
	local events = {}
	local function at(time, fn)
		table.insert(events, { time = time, fn = fn })
	end
	at(LAND, function()
		robot:bounce(0.42)
		UITheme.play("Press", 0.8)
	end)
	for i = 2, #STOPS do
		at(BORN[i], function() -- une note plus haute à chaque plateforme
			robot:bounce(0.1)
			UITheme.play("Collect", 0.8 + i * 0.12)
			confetti(STOPS[i], 6)
		end)
	end
	at(FLAG_BORN, function()
		UITheme.play("Checkpoint")
	end)
	for i = 1, #STOPS - 1 do
		at(HOP_FROM + (i - 1) * HOP_EVERY, function()
			robot:bounce(-0.16)
		end)
		at(HOP_FROM + (i - 1) * HOP_EVERY + HOP_TIME, function()
			robot:bounce(0.3)
			if i < #STOPS - 1 then
				UITheme.play("Collect", 1 + i * 0.14)
				confetti(STOPS[i + 1] + Vector3.new(0, 3, 0), 9)
			else
				UITheme.play("Win")
				confetti(GOAL + Vector3.new(0, 3, 0), 40)
			end
		end)
	end
	at(BUTTON_BORN, function()
		UITheme.play("Open")
	end)
	at(PRESS_FROM, function()
		robot:bounce(-0.2)
	end)
	at(PRESS, function()
		robot:bounce(0.45)
		UITheme.play("Success")
		confetti(BUTTON + Vector3.new(0, 2, 0), 34)
	end)
	for i, g in ipairs(guests) do
		at(g.lands, function()
			UITheme.play("Press", 0.9 + i * 0.1)
			heart(g.at + Vector3.new(0, 3.2, 0))
		end)
		at(g.lands + 1, function()
			heart(g.at + Vector3.new(0.4, 3.2, 0))
		end)
	end

	local function robotAt()
		if now < LAND then
			local k = now / LAND
			return Vector3.new(0, 15 * (1 - k * k), 0), 0
		elseif now < HOP_FROM then
			return STOPS[1], 0
		elseif now < PRESS_FROM then
			local i = math.min(math.floor((now - HOP_FROM) / HOP_EVERY) + 1, #STOPS - 1)
			local from, to = STOPS[i], i == #STOPS - 1 and GOAL or STOPS[i + 1]
			local k = ratio(now, HOP_FROM + (i - 1) * HOP_EVERY, HOP_TIME)
			return arc(from, to, k, 2.6), k < 1 and to.Y or from.Y, k < 1, i == #STOPS - 1 and k == 1
		end
		local k = ratio(now, PRESS_FROM, PRESS - PRESS_FROM)
		local pressed = BUTTON + Vector3.new(0, BUTTON_TOP - 0.4, 0)
		return arc(GOAL, pressed, k, 3.4), pressed.Y, k < 1, false
	end

	local focus, distance = STOPS[1] + Vector3.new(0, 2, 0), 14
	local function show(index)
		scene = index
		local s = SCENES[index]
		words.Text = s.text
		chip.Text = s.number or ""
		chip.Visible = s.number ~= nil
		local last = index == #SCENES
		caption.Position = last and UDim2.new(0.5, 0, 1, -136) or UDim2.new(0.5, 0, 1, -34)
		UITheme.pop(caption, 0.5, 0.35)
		tap.Visible, skip.Visible, bars.Visible = not last, not last, not last
		if last then
			start.Visible = true
			UITheme.play("Notify")
			UITheme.selectOnGamepad(start)
		end
	end

	local connection
	connection = RunService.RenderStepped:Connect(function(dt)
		local before = now
		now += math.min(dt, 0.1)
		for i = #SCENES, 1, -1 do
			if now >= SCENES[i].at then
				if scene ~= i then
					show(i)
				end
				break
			end
		end
		for i, fill in ipairs(fills) do
			fill.Size = UDim2.fromScale(ratio(now, SCENES[i].at, SCENES[i + 1].at - SCENES[i].at), 1)
		end

		-- le robot
		local feet, _, flying, arrived = robotAt()
		robot.cframe = CFrame.lookAt(feet, feet + (flying and Vector3.new(1, 0, 0.9) or FACE))
		if now < LAND or flying then
			robot.pose = "jump"
		elseif scene == 1 then
			robot.pose = "wave"
		elseif scene == 2 then
			robot.pose = now < FLAG_BORN + 0.4 and "magic" or "cheer"
		elseif arrived and scene == 3 or scene == 4 and now > PRESS then
			robot.pose = "cheer"
		elseif scene == #SCENES then
			robot.pose = "show"
		else
			robot.pose = "idle"
		end
		robot:step(dt)

		-- le décor
		for i, rig in ipairs(islands) do
			rig:place(CFrame.new(STOPS[i]), spring(ratio(now, BORN[i], 0.45)))
		end
		for i, rig in ipairs(coins) do
			local taken = HOP_FROM + (i - 1) * HOP_EVERY + HOP_TIME - 0.12
			local size = spring(ratio(now, COIN_BORN + i * 0.12, 0.4)) * (1 - ratio(now, taken, 0.12))
			local lift = calm and 0 or math.sin(now * 3 + i) * 0.15
			rig:place(
				CFrame.new(STOPS[i + 1] + Vector3.new(0, 2 + lift, 0)) * CFrame.Angles(0, calm and 0.4 or now * 3, 0),
				size
			)
		end
		flag:place(
			CFrame.new(STOPS[5] + Vector3.new(-0.2, 0, -2.2))
				* CFrame.Angles(0, calm and 0 or math.sin(now * 2.4) * 0.12, 0),
			spring(ratio(now, FLAG_BORN, 0.5))
		)
		local button = spring(ratio(now, BUTTON_BORN, 0.5))
		base:place(CFrame.new(BUTTON), button)
		cap:place(CFrame.new(BUTTON + Vector3.new(0, now >= PRESS and -0.05 or 0.35, 0)), button)
		for i, g in ipairs(guests) do
			local k = ratio(now, g.lands - 0.45, 0.45)
			local height = 13 * (1 - k * k)
			local stretch = 1
			if k >= 1 and not calm then -- ils sautent de joie
				local phase = (now - g.lands) * 5 + i * 0.4
				height = math.abs(math.sin(phase)) * 0.75
				stretch = 0.86 + height * 0.26
			end
			local spot = g.at + Vector3.new(0, height, 0)
			local wide = 2 - stretch
			g.rig:place(CFrame.lookAt(spot, spot + FACE), k > 0 and Vector3.new(wide, stretch, wide) or 0)
		end
		for i, cloud in ipairs(clouds) do
			local drift = calm and 0 or math.sin(now * 0.12 + i) * 3
			cloud.rig:place(CFrame.new(cloud.at + Vector3.new(drift, 0, 0)))
		end
		shadow:place(CFrame.new(feet + Vector3.new(0, 0.03, 0)), (now < LAND or flying) and 0 or 1)

		-- la caméra
		local aim, far = STOPS[1] + Vector3.new(0, 1.9, 0), 14
		if scene == 2 then
			aim, far = Vector3.new(12.2, 1.9, 0), 33
		elseif scene == 3 then
			aim, far = Vector3.new(feet.X + 1.5, feet.Y * 0.4 + 2.2, 0), 18
		elseif scene == 4 then
			if now < GUESTS_FROM - 0.2 then
				aim, far = STOPS[5] + Vector3.new(0, 1.7, 0), 18
			else
				aim, far = Vector3.new(12.2, 2.2, 0), 33
			end
		elseif scene == #SCENES then
			aim, far = feet + Vector3.new(0, 0.2, 0), 13
		end
		local size = view.AbsoluteSize
		far *= math.max(1, 1.6 / math.max(0.3, size.X / math.max(1, size.Y))) -- écran étroit : plus loin
		local follow = (calm or before == 0) and 1 or 1 - math.exp(-4.5 * dt)
		focus = focus:Lerp(aim, follow)
		distance += (far - distance) * follow
		camera.CFrame = CFrame.lookAt(focus + Vector3.new(0, 0.24, 0.97) * distance, focus)

		-- sons et éclats : seulement ce que le joueur vient de voir
		for _, event in ipairs(events) do
			if event.time > before and event.time <= now then
				event.fn()
			end
		end
	end)
	root.Destroying:Connect(function()
		connection:Disconnect()
	end)

	tap.Activated:Connect(function()
		if scene > 0 and scene < #SCENES then
			UITheme.play("Hover")
			now = SCENES[scene + 1].at
		end
	end)
	start.Activated:Connect(options.onStart)
	skip.Activated:Connect(options.onSkip)

	return {
		first = tap,
		destroy = function()
			root:Destroy()
		end,
	}
end

return TutorialDemo

--!nonstrict
--[[
	AI_CORE_Start — l'arrivée et la création : un seul écran à la fois, par-dessus la ville floutée.

	  - démo (joueur sans jeu, ou bouton « Démo ») : le robot montre tout en 3D (TutorialDemo) ;
	  - arrivée (une fois par connexion) : pourquoi on est là, puis « Créer mon jeu » ou « Continuer » ;
	  - création : les images (CreateScreen), aussi ouverte par le PC (application « creer ») et par
	    la ville (BindableEvent CreateEvent du ScreenGui AI_CORE_Start) ;
	  - construction : la caméra survole le terrain, la barre suit les étapes du serveur ;
	  - questions : quitter le studio d'un autre, ou plus de studio libre.
	L'intro animée (ReplicatedFirst, AI_CORE_Intro) couvre le chargement : AIC_StartReady lui dit que tout
	est prêt, et cet écran ne s'ouvre qu'à sa fin (AIC_Intro).
	L'attribut local AIC_StartOpen masque le reste de l'interface tant qu'un de ces écrans est ouvert.
	Le client demande, le serveur décide (CreationNet).
]]

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local CreateScreen = require(Shared:WaitForChild("CreateScreen"))
local CreationClient = require(Shared:WaitForChild("CreationClient"))
local TutorialDemo = require(Shared:WaitForChild("TutorialDemo"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local C = UITheme.Colors
local WAIT_READY = 5 -- secondes pour charger l'appareil et les projets, sinon on montre quand même l'écran
local WAIT_SERVER = 15 -- le premier arrivé attend aussi que la ville soit construite
local CAMERA_STEP = "AI_CORE_BuildCamera"
local CAMERA_OFFSET = Vector3.new(110, 90, 110)
local BUILD_TIMEOUT = 60 -- la caméra est rendue quoi qu'il arrive
local BUILD_DELAY = 0.4 -- une construction plus courte ne montre pas la vue aérienne : ce serait un éclair
local FAILED_ACTION = { Create = true, Continue = true, Open = true }

local function make(class, parent, props): any
	local x = Instance.new(class) :: any
	for k, v in pairs(props) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

local function toast(text)
	player:SetAttribute("AIC_Toast", text .. "|" .. tostring(os.clock()))
end

-- ------------------------------------------------------------------ calque commun

local gui = make("ScreenGui", player:WaitForChild("PlayerGui"), {
	Name = "AI_CORE_Start",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 45,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Enabled = false,
})
-- arrête les clics destinés à la ville et libère la souris
local veil = make("TextButton", gui, {
	Name = "Veil",
	AutoButtonColor = false,
	BackgroundColor3 = C.bg,
	BorderSizePixel = 0,
	Modal = true,
	Selectable = false,
	Size = UDim2.fromScale(1, 1),
	Text = "",
})
local layer = make("Frame", gui, { Name = "Layer", BackgroundTransparency = 1 })
local scale = make("UIScale", layer, {})
local blur = make("BlurEffect", Lighting, { Name = "AI_CORE_StartBlur", Size = 24, Enabled = false })

local function fit()
	local camera = Workspace.CurrentCamera
	local view = camera and camera.ViewportSize or Vector2.new(1280, 720)
	if view.X > 1 then
		scale.Scale = math.clamp(math.min(view.Y / 600, view.X / 560), 0.5, 1)
		layer.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	end
end
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end
fit()

-- la croix et B ferment, sauf pendant la construction (Échap est réservé au menu de Roblox)
local context = make("InputContext", player, {
	Name = "AI_CORE_Start",
	Enabled = false,
	Priority = 2000,
	Sink = true,
})
local closeAction = make("InputAction", context, { Name = "Close", Type = Enum.InputActionType.Bool })
make("InputBinding", closeAction, { KeyCode = Enum.KeyCode.ButtonB })

local current = nil -- { name, frame, screen?, closable }
local pages = {} -- [nom] = (frame, data) -> { screen?, first? }
local token = 0

local function clear()
	token += 1
	if current then
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
		current.frame:Destroy()
		current = nil
	end
end

local function releaseCamera()
	RunService:UnbindFromRenderStep(CAMERA_STEP)
	local camera = Workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
		local character = player.Character
		camera.CameraSubject = character and character:FindFirstChildOfClass("Humanoid") or camera.CameraSubject
	end
end

local function close()
	if current and current.name == "building" then
		releaseCamera()
	end
	clear()
	gui.Enabled, blur.Enabled, context.Enabled = false, false, false
	ProximityPromptService.Enabled = true
	player:SetAttribute("AIC_StartOpen", nil)
end

local function open(name, data)
	if current and current.name == "building" and name ~= "building" then
		releaseCamera()
	end
	clear()
	local building = name == "building"
	local frame = make("Frame", layer, {
		Name = "Page_" .. name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		SelectionGroup = true,
		SelectionBehaviorUp = Enum.SelectionBehavior.Stop,
		SelectionBehaviorDown = Enum.SelectionBehavior.Stop,
		SelectionBehaviorLeft = Enum.SelectionBehavior.Stop,
		SelectionBehaviorRight = Enum.SelectionBehavior.Stop,
	})
	current = { name = name, frame = frame, closable = not building }
	veil.BackgroundTransparency = building and 1 or 0.35
	gui.Enabled, blur.Enabled, context.Enabled = true, not building, not building
	ProximityPromptService.Enabled = false -- pas d'invite « E » derrière l'écran
	player:SetAttribute("AIC_StartOpen", true)
	local page = pages[name](frame, data or {})
	current.screen = page.screen
	UITheme.selectOnGamepad(page.first)
end

closeAction.Pressed:Connect(function()
	if current and current.closable then
		UITheme.play("Close")
		close()
	end
end)

local function cornerClose(parent, props)
	local size = math.clamp(math.ceil(38 / scale.Scale), 46, 56) -- au doigt sur téléphone
	local b = UITheme.closeButton(parent, size, props)
	b.Activated:Connect(function()
		UITheme.play("Close")
		close()
	end)
	return b
end

local function playOthers()
	close()
	task.wait() -- la ville réaffiche ses boutons à l'image suivante
	if WindowManager.city then
		WindowManager.city("store")
	end
end

local function text(parent, props)
	local l = make("TextLabel", nil, {
		BackgroundTransparency = 1,
		Font = UITheme.MediumFont,
		TextColor3 = C.text,
		TextSize = 24,
		TextWrapped = true,
	})
	for k, v in pairs(props) do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- ------------------------------------------------------------------ arrivée

local STEPS = {
	{ "Crée", "baguette", "1", UITheme.Tints.projets },
	{ "Publie", "fusee", "2", UITheme.Tints.bloxhub },
	{ "Gagne des visites", "visites", "3", UITheme.Tints.stats },
}

local function button(parent, caption, color, order, width, height, textSize, options)
	return UITheme.depthButton(parent, caption, color, {
		LayoutOrder = order,
		Size = UDim2.fromOffset(width, height),
		TextSize = textSize,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, options or { depth = 7, radius = 18, outline = 3 })
end

pages.arrival = function(frame, data)
	local column = make("Frame", frame, {
		Name = "Column",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -40, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	})
	make("UIListLayout", column, {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 18),
	})
	local title = text(column, {
		Name = "Title",
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, 76),
		Text = "Crée ton jeu.",
		TextSize = 72,
	})
	UITheme.gameText(title, 4)
	local why = text(column, {
		Name = "Why",
		LayoutOrder = 2,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Text = "Fais-y jouer les autres et deviens le studio n°1 !",
		TextSize = 28,
	})
	UITheme.gameText(why, 2.5)

	local steps = make("Frame", column, {
		Name = "Steps",
		LayoutOrder = 3,
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 146),
	})
	make("UIListLayout", steps, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
	for i, step in ipairs(STEPS) do
		local cell = make("Frame", steps, {
			LayoutOrder = i * 2,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(150, 146),
		})
		local tile = UITheme.tile(cell, { color = step[4], size = 96, icon = step[2], letter = step[3] })
		tile.AnchorPoint = Vector2.new(0.5, 0)
		tile.Position = UDim2.new(0.5, 0, 0, 6)
		local caption = text(cell, {
			Position = UDim2.new(0, -10, 1, -36),
			Size = UDim2.new(1, 20, 0, 30),
			Text = step[1],
			TextSize = 21,
			TextWrapped = false,
		})
		UITheme.gameText(caption, 2)
		if i < #STEPS then
			local arrow = text(steps, {
				LayoutOrder = i * 2 + 1,
				Size = UDim2.fromOffset(30, 110),
				Text = "›",
				TextSize = 56,
				TextYAlignment = Enum.TextYAlignment.Top,
			})
			UITheme.gameText(arrow, 2)
		end
	end

	if data.message then
		text(column, {
			Name = "Message",
			LayoutOrder = 4,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = data.message,
			TextColor3 = C.warn,
			TextSize = 22,
		})
	end

	-- les boutons sont choisis une fois, à l'ouverture : ils ne changent pas sous le doigt
	local latest = CreationClient.state and CreationClient.state.latest
	local widest = layer.AbsoluteSize.X / scale.Scale - 80
	local main
	if latest then
		local caption = ("Continuer « %s »"):format(latest.name)
		local width = math.clamp(UITheme.textWidth(caption, 34) + 80, 420, math.max(420, math.min(880, widest)))
		main = button(column, caption, C.accent, 5, width, 96, 34)
	else
		main = button(column, "Créer mon jeu", C.accent, 5, math.min(460, widest), 96, 42)
	end
	main.Name = "Main"
	local row = make("Frame", column, {
		Name = "Others",
		LayoutOrder = 6,
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 62),
	})
	make("UIListLayout", row, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 16),
	})
	if latest then
		local new = button(row, "Nouveau jeu", C.steel, 1, 210, 62, 25)
		new.Name = "New"
		new.Activated:Connect(function()
			open("create")
		end)
	end
	local others = button(row, "Jouer", C.go, 2, 190, 62, 25)
	others.Name = "Play"
	others.Activated:Connect(playOthers)
	local demo = button(row, "Démo", UITheme.Tints.projets, 3, 150, 62, 25)
	demo.Name = "Demo"
	demo.Activated:Connect(function()
		open("demo")
	end)

	local sent = false
	main.Activated:Connect(function()
		if not latest then
			open("create")
		elseif not sent then
			sent = true
			main:SetAttribute("Disabled", true)
			CreationClient.send("Continue")
		end
	end)
	local x = cornerClose(frame)
	local top = (GuiService:GetGuiInset().Y + 6) / scale.Scale + x.Size.Y.Offset / 2 -- sous la barre de Roblox
	x.Position = UDim2.new(1, -20, 0, math.max(84, top))
	return { first = main }
end

-- ------------------------------------------------------------------ démo

pages.demo = function(frame)
	local state = CreationClient.state
	if state and not state.hasGame then
		player:SetAttribute("AIC_Coach", true) -- le robot l'accompagne ensuite (AI_CORE_Tutorial)
	end
	local demo = TutorialDemo.mount(frame, {
		top = GuiService:GetGuiInset().Y / scale.Scale,
		onStart = function()
			open("create")
		end,
		onSkip = function()
			open("arrival")
		end,
	})
	return { first = demo.first }
end

-- ------------------------------------------------------------------ création

local function pickFrom(screen)
	return function(wish)
		screen().setBusy(true)
		screen().message(nil)
		CreationClient.send("Create", wish)
	end
end

pages.create = function(frame, data)
	local panel = make("Frame", frame, {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 22),
		Size = UDim2.new(1, -56, 1, -92),
	})
	make("UISizeConstraint", panel, { MaxSize = Vector2.new(1040, 1300) })
	UITheme.stylePanel(panel, 22)
	local header = UITheme.windowHeader(panel, {
		title = "Quel jeu veux-tu créer ?",
		color = C.accent,
		icon = "baguette",
		height = 64,
		radius = 22,
		big = true,
	})
	cornerClose(header.bar, { Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 9 })
	local content = make("Frame", panel, {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(12, 74),
		Size = UDim2.new(1, -24, 1, -84),
		ZIndex = 3,
	})
	local screen
	screen = CreateScreen.mount(content, {
		panel = panel,
		onPick = pickFrom(function()
			return screen
		end),
	})
	screen.message(data.message)
	return { screen = screen, first = screen.first }
end

-- la même création dans une fenêtre du PC
local pcScreen = nil
AppRegistry.register({
	id = "creer",
	title = "Créer mon jeu",
	icon = "baguette",
	order = 1,
	size = UDim2.fromScale(0.62, 0.94),
	mount = function(container)
		local content = make("Frame", container, {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(10, 6),
			Size = UDim2.new(1, -20, 1, -12),
		})
		pcScreen = CreateScreen.mount(content, {
			onPick = pickFrom(function()
				return pcScreen
			end),
		})
	end,
	unmount = function()
		pcScreen = nil
	end,
})

-- ------------------------------------------------------------------ construction

local setStep = nil -- (nom de l'étape, proportion) pendant la construction

pages.building = function(frame, data)
	local panel = make("Frame", frame, {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -36),
		Size = UDim2.fromOffset(520, 124),
	})
	UITheme.stylePanel(panel, 20)
	local title = text(panel, {
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.new(1, -40, 0, 36),
		Text = "Ton jeu se construit…",
		TextSize = 30,
	})
	UITheme.gameText(title, 2)
	local step = text(panel, {
		Name = "Step",
		Position = UDim2.fromOffset(20, 50),
		Size = UDim2.new(1, -40, 0, 24),
		Text = "",
		TextColor3 = C.muted,
		TextSize = 19,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextWrapped = false,
	})
	local track, set = UITheme.progress(panel, C.accent2, 18)
	track.Position = UDim2.new(0, 24, 1, -36)
	track.Size = UDim2.new(1, -48, 0, 18)
	setStep = function(name, ratio)
		step.Text = name
		set(ratio)
	end
	set(0.04)

	local origin = data.origin
	if type(origin) == "table" and type(origin.x) == "number" then
		local center = Vector3.new(origin.x, 8, origin.z)
		local angle = 0
		-- chaque image : d'autres scripts rendent la caméra au personnage (départ du PC, réapparition)
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt)
			local camera = Workspace.CurrentCamera
			if camera then
				angle += GuiService.ReducedMotionEnabled and 0 or dt * 0.12
				camera.CameraType = Enum.CameraType.Scriptable
				camera.CFrame = CFrame.lookAt(center + CFrame.Angles(0, angle, 0) * CAMERA_OFFSET, center)
			end
		end)
	end
	local mine = token
	task.delay(BUILD_TIMEOUT, function()
		if token == mine then
			close()
		end
	end)
	return {}
end

CreationClient.on("Status", function(status)
	if not (current and current.name == "building" and setStep) then
		return
	end
	local done, total, name = 0, 0, nil
	for _, s in ipairs(status.steps or {}) do
		total += 1
		if s.status == "Completed" or s.status == "NeedsReview" then
			done += 1
		elseif s.id == status.currentStep then
			name = s.name
		end
	end
	if total > 0 then
		setStep(name and name .. "…" or "", math.max(0.04, done / total))
	end
end)

-- ------------------------------------------------------------------ questions

local function question(frame, message, choices)
	local panel = make("Frame", frame, {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(520, 236),
	})
	UITheme.stylePanel(panel, 22)
	text(panel, {
		Name = "Question",
		Position = UDim2.fromOffset(26, 18),
		Size = UDim2.new(1, -52, 0, 120),
		Text = message,
		TextSize = 25,
	})
	local row = make("Frame", panel, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 60),
		BackgroundTransparency = 1,
	})
	make("UIListLayout", row, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 14),
	})
	local first
	local answered = false -- un double appui ne répond qu'une fois
	for i, choice in ipairs(choices) do
		local b = button(row, choice[1], choice[2], i, choice[3], 60, 22, { depth = 5, radius = 14 })
		b.Name = "Choice" .. i
		b.Activated:Connect(function()
			if not answered then
				answered = true
				b:SetAttribute("Disabled", true)
				choice[4]()
			end
		end)
		first = first or b
	end
	return { first = first }
end

pages.member = function(frame, data)
	local last = CreationClient.last or { action = "Create", payload = {} }
	local create = last.action == "Create"
	return question(frame, data.message, {
		{
			create and "Quitter et créer" or "Quitter et ouvrir",
			C.accent,
			250,
			function()
				local payload = table.clone(last.payload)
				payload.leave = true
				CreationClient.send(last.action, payload)
			end,
		},
		{ "Annuler", C.steel, 180, close },
	})
end

pages.full = function(frame, data)
	return question(frame, data.message, {
		{ "Jouer", C.go, 200, playOthers },
		{ "Fermer", C.steel, 180, close },
	})
end

-- ------------------------------------------------------------------ réponses du serveur

-- Un refus ou un échec : on revient où la demande a été faite, avec la raison.
local function failed(action, message)
	local name = action == "Create" and "create" or "arrival"
	if current and current.name == "create" and name == "create" then
		current.screen.setBusy(false)
		current.screen.message(message)
	elseif current then
		open(name, { message = message })
	elseif pcScreen then
		pcScreen.message(message)
	else
		toast(message)
	end
	if pcScreen then
		pcScreen.setBusy(false)
	end
end

local building = 0 -- numéro de la construction en cours ; change quand elle se termine

CreationClient.on("Building", function(data)
	building += 1
	local mine = building
	task.delay(BUILD_DELAY, function()
		if building == mine then
			open("building", data)
		end
	end)
end)

CreationClient.on("Built", function(data)
	building += 1
	if data.ok then
		close()
		UITheme.play("Success")
		if data.text then
			toast(data.text)
		end
	else
		local last = CreationClient.last
		failed(last and last.action or "Create", data.text)
	end
end)

CreationClient.on("Result", function(r)
	if r.ok or not FAILED_ACTION[r.action] or type(r.text) ~= "string" then
		return
	end
	if r.code == "member" or r.code == "full" then
		if pcScreen then
			pcScreen.setBusy(false)
		end
		open(r.code, { message = r.text })
	elseif not (current and current.name == "building") then
		failed(r.action, r.text)
	end
end)

-- ouvert depuis la ville (bouton « Créer mon jeu »)
local createEvent = make("BindableEvent", gui, { Name = "CreateEvent" })
createEvent.Event:Connect(function()
	if not current then
		open("create")
	end
end)

-- ------------------------------------------------------------------ à la connexion

task.spawn(function()
	local limit = os.clock() + WAIT_SERVER
	while not CreationClient.connected and os.clock() < limit do
		task.wait(0.1)
	end
	limit = os.clock() + WAIT_READY
	local function ready()
		local state = CreationClient.state
		return player.Presence == Enum.PlayerPresence.Connected and state ~= nil and state.ready
	end
	while not ready() and os.clock() < limit do
		task.wait(0.1)
	end
	player:SetAttribute("AIC_StartReady", true)
	while player:GetAttribute("AIC_Intro") do
		player:GetAttributeChangedSignal("AIC_Intro"):Wait()
	end
	if current then
		return -- déjà occupé
	end
	if player:GetAttribute("AIC_AtPC") ~= nil or type(player:GetAttribute("AIC_Objective")) == "string" then
		player:SetAttribute("AIC_StartOpen", nil) -- posé par l'intro : l'interface revient
		return
	end
	local state = CreationClient.state
	open(state and state.ready and not state.hasGame and "demo" or "arrival")
end)

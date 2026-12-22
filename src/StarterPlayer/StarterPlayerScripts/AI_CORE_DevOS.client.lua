--!nonstrict
--[[
	AI_CORE_DevOS — bureau du PC de son studio.

	Quand le serveur assoit le joueur au PC (attribut AIC_AtPC), la caméra glisse vers l'écran
	du poste (PCScreen) puis le bureau apparaît en fondu : fond d'écran, fenêtres
	(WindowManager), dock flottant centré (Démarrer, une icône par app, horloge, solde
	DevBux) et menu Démarrer avec « Éteindre ». Quand AIC_AtPC disparaît (Éteindre, test,
	réapparition), le bureau se ferme et la caméra redevient normale.

	Les applications s'inscrivent dans DevOS/AppRegistry depuis leurs propres scripts.
	Réseau : RemoteEvent ReplicatedStorage.AI_CORE_PC (voir PCNet côté serveur).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local UITheme = require(Shared:WaitForChild("UITheme"))
local DevOS = Shared:WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))

local player = Players.LocalPlayer
local C = UITheme.Colors
local TASKBAR_H = 64
local CAMERA_TIME = 0.6

local remote -- RemoteEvent AI_CORE_PC (créé par le serveur)
task.spawn(function()
	remote = ReplicatedStorage:WaitForChild("AI_CORE_PC", 30)
	if remote then
		remote.OnClientEvent:Connect(function(kind, action, ok, message)
			if kind == "Result" and not ok and type(message) == "string" then
				player:SetAttribute("AIC_Toast", message .. "|" .. tostring(os.clock()))
			end
			if kind == "Result" and action == "Stand" and ok then
				UITheme.play("Close")
			end
		end)
	end
end)

local function send(action, payload)
	if remote then
		remote:FireServer(action, payload)
	end
end

-- ------------------------------------------------------------------ interface

local gui = Instance.new("ScreenGui")
gui.Name = "AI_CORE_DevOS"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 20
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

-- fond d'écran plein écran (pas de CanvasGroup : il assombrit et floute le rendu)
local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = Color3.new(1, 1, 1)
root.BorderSizePixel = 0
root.Parent = gui
local wallpaper = Instance.new("UIGradient")
wallpaper.Rotation = 90
wallpaper.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(20, 20, 46)),
	ColorSequenceKeypoint.new(0.55, Color3.fromRGB(64, 42, 104)),
	ColorSequenceKeypoint.new(0.85, Color3.fromRGB(176, 78, 104)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 134, 92)),
})
wallpaper.Parent = root

-- Developer City au crépuscule : silhouette de tours et fenêtres allumées (dessin fixe, même
-- tirage à chaque ouverture)
do
	local skyline = Instance.new("Frame")
	skyline.Name = "Skyline"
	skyline.BackgroundTransparency = 1
	skyline.Size = UDim2.fromScale(1, 1)
	skyline.ClipsDescendants = true
	skyline.Parent = root
	local random = Random.new(12)
	local lights = {
		Color3.fromRGB(255, 208, 128),
		Color3.fromRGB(104, 226, 255),
		Color3.fromRGB(255, 122, 206),
	}
	local function layer(count, color, minH, maxH, windows)
		for i = 0, count - 1 do
			local tower = Instance.new("Frame")
			tower.BorderSizePixel = 0
			tower.BackgroundColor3 = color
			tower.AnchorPoint = Vector2.new(0, 1)
			tower.Position = UDim2.fromScale(i / count, 1)
			tower.Size = UDim2.fromScale((0.75 + random:NextNumber() * 0.3) / count, random:NextNumber(minH, maxH))
			tower.Parent = skyline
			for _ = 1, windows do
				local w = Instance.new("Frame")
				w.BorderSizePixel = 0
				w.BackgroundColor3 = lights[random:NextInteger(1, #lights)]
				w.BackgroundTransparency = random:NextNumber(0.25, 0.7)
				w.Size = UDim2.fromOffset(4, 6)
				w.Position = UDim2.fromScale(random:NextInteger(1, 8) / 10, random:NextInteger(1, 14) / 16)
				w.Parent = tower
			end
		end
	end
	layer(17, Color3.fromRGB(66, 42, 92), 0.2, 0.46, 0)
	layer(13, Color3.fromRGB(28, 24, 52), 0.12, 0.34, 7)
end

-- téléphone en paysage (≈ 375 px de haut) : tout est réduit proportionnellement.
-- La UIScale réduit aussi son propre parent : le calque est agrandi d'autant (1 / échelle)
-- pour couvrir tout l'écran.
local layer = Instance.new("Frame")
layer.Name = "Layer"
layer.BackgroundTransparency = 1
layer.Size = UDim2.fromScale(1, 1)
layer.Parent = root
local scale = Instance.new("UIScale")
scale.Parent = layer
-- hauteur de l'écran : celle de la caméra, car un ScreenGui désactivé garde une taille périmée
local function screenHeight()
	local camera = Workspace.CurrentCamera
	return camera and camera.ViewportSize.Y or gui.AbsoluteSize.Y
end

local desktop -- zone des fenêtres (créée plus bas, placée par fit)
local function fit()
	local h = screenHeight()
	if h > 0 then
		scale.Scale = math.clamp(h / 720, 0.6, 1)
		layer.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
		-- les fenêtres restent sous la barre du haut de Roblox (menu, chat) : sinon leurs
		-- boutons ─ □ × passeraient dessous et ne seraient plus cliquables
		local top = GuiService:GetGuiInset().Y / scale.Scale
		desktop.Position = UDim2.fromOffset(0, top)
		desktop.Size = UDim2.new(1, 0, 1, -TASKBAR_H - top)
	end
end

-- logo discret au centre du fond d'écran
local brand = Instance.new("TextLabel")
brand.Name = "Brand"
brand.BackgroundTransparency = 1
brand.AnchorPoint = Vector2.new(0.5, 0.5)
brand.Position = UDim2.fromScale(0.5, 0.45)
brand.Size = UDim2.fromOffset(400, 80)
brand.Font = UITheme.Font
brand.TextSize = 56
brand.TextColor3 = C.text
brand.TextTransparency = 0.8
brand.Text = "DevOS"
brand.Parent = layer

desktop = Instance.new("Frame")
desktop.Name = "Desktop"
desktop.BackgroundTransparency = 1
desktop.Size = UDim2.new(1, 0, 1, -TASKBAR_H)
desktop.ClipsDescendants = true
desktop.Parent = layer

gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
if Workspace.CurrentCamera then
	Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
end
fit()

-- voile noir du fondu d'ouverture
local fade = Instance.new("Frame")
fade.Name = "Fade"
fade.BackgroundColor3 = Color3.new(0, 0, 0)
fade.BorderSizePixel = 0
fade.Size = UDim2.fromScale(1, 1)
fade.ZIndex = 5000
fade.Parent = root

local wm = WindowManager.new(desktop, {
	getScale = function()
		return scale.Scale
	end,
	compact = function()
		local h = screenHeight()
		return h > 0 and h < 500
	end,
})
WindowManager.main = wm

-- barre des tâches
local taskbar = Instance.new("Frame")
taskbar.Name = "Taskbar"
taskbar.AnchorPoint = Vector2.new(0, 1)
taskbar.Position = UDim2.fromScale(0, 1)
taskbar.Size = UDim2.new(1, 0, 0, TASKBAR_H)
taskbar.BackgroundTransparency = 1
taskbar.ZIndex = 1000
taskbar.Parent = layer

-- îlots flottants : applications au centre, solde et horloge à droite
local function island(name, anchorX, position, gap)
	local f = Instance.new("Frame")
	f.Name = name
	f.AnchorPoint = Vector2.new(anchorX, 0)
	f.Position = position
	f.AutomaticSize = Enum.AutomaticSize.X
	f.Size = UDim2.fromOffset(0, 54)
	UITheme.stylePanel(f, 16)
	f.BackgroundTransparency = 0.06
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	pad.Parent = f
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = f
	f.Parent = taskbar
	return f
end
local center = island("Apps", 0.5, UDim2.fromScale(0.5, 0), 4)

local function taskButton(name, order)
	local b = Instance.new("TextButton")
	b.Name = name
	b.AutoButtonColor = false
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Size = UDim2.fromOffset(46, 54)
	b.LayoutOrder = order
	b.Text = ""
	b.Parent = center
	local dot = Instance.new("Frame")
	dot.Name = "Indicator"
	dot.AnchorPoint = Vector2.new(0.5, 1)
	dot.Position = UDim2.new(0.5, 0, 1, -3)
	dot.Size = UDim2.fromOffset(6, 3)
	dot.BackgroundColor3 = C.muted
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.Parent = b
	UITheme.corner(dot, 2)
	return b, dot
end

-- la tuile grossit au survol, se tasse à l'appui et rebondit au relâchement
local function springy(button, tile)
	tile.AnchorPoint = Vector2.new(0.5, 0.5)
	tile.Position = UDim2.new(0.5, 0, 0.5, -2)
	local tileScale = Instance.new("UIScale")
	tileScale.Parent = tile
	local hovered = false
	local function to(value, duration, style)
		UITheme.tween(tileScale, duration, { Scale = value }, style)
	end
	button.MouseEnter:Connect(function()
		hovered = true
		to(1.14, 0.18, Enum.EasingStyle.Back)
		UITheme.play("Hover")
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		to(1, 0.15)
	end)
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			to(0.88, 0.06)
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			to(hovered and 1.14 or 1, 0.25, Enum.EasingStyle.Back)
		end
	end)
end

-- bouton Démarrer : quatre carreaux corail (aucun logo de marque)
local startButton = taskButton("Start", 0)
do
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.fromOffset(24, 24)
	grid.Parent = startButton
	for i = 0, 3 do
		local tile = Instance.new("Frame")
		tile.BorderSizePixel = 0
		tile.BackgroundColor3 = i == 0 and C.accent or C.accent2
		tile.Position = UDim2.fromOffset((i % 2) * 13, math.floor(i / 2) * 13)
		tile.Size = UDim2.fromOffset(11, 11)
		tile.Parent = grid
		UITheme.corner(tile, 3)
	end
	springy(startButton, grid)
end

-- zone de droite : solde DevBux et horloge
local right = island("Tray", 1, UDim2.new(1, -12, 0, 0), 10)
do -- pièce d'or devant le solde
	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.LayoutOrder = 0
	coin.Size = UDim2.fromOffset(18, 18)
	coin.BackgroundColor3 = C.accent2
	coin.BorderSizePixel = 0
	UITheme.corner(coin, 9)
	UITheme.sheen(coin, 0.75)
	coin.Parent = right
	local hole = Instance.new("Frame")
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromOffset(6, 6)
	hole.Rotation = 45
	hole.BackgroundColor3 = UITheme.shade(C.accent2, 0.6)
	hole.BorderSizePixel = 0
	hole.Parent = coin
end
local function trayLabel(name, order, font, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromOffset(0, 20)
	l.LayoutOrder = order
	l.Font = font
	l.TextSize = 16
	l.TextColor3 = color
	l.Parent = right
	return l
end
local balance = trayLabel("Balance", 1, UITheme.Font, C.accent2)
local clock = trayLabel("Clock", 2, UITheme.MediumFont, C.text)
local function refreshBalance()
	local value = player:GetAttribute("AIC_DevBux")
	if type(value) ~= "number" then
		balance.Text = "— DB"
		return
	end
	UITheme.countTo(balance, math.floor(value), function(n)
		return UITheme.number(n) .. " DB"
	end)
end
player:GetAttributeChangedSignal("AIC_DevBux"):Connect(refreshBalance)
refreshBalance()
task.spawn(function()
	while true do
		clock.Text = os.date("%H:%M")
		task.wait(15)
	end
end)

-- menu Démarrer
local menu = Instance.new("Frame")
menu.Name = "StartMenu"
menu.AnchorPoint = Vector2.new(0.5, 1)
menu.Position = UDim2.new(0.5, 0, 1, -TASKBAR_H - 10)
menu.Size = UDim2.fromOffset(340, 366)
menu.Visible = false
menu.ZIndex = 1001
menu.Parent = layer
UITheme.stylePanel(menu, 16)
UITheme.popOnShow(menu, 0.92)
local menuTitle = Instance.new("TextLabel")
menuTitle.BackgroundTransparency = 1
menuTitle.Position = UDim2.fromOffset(18, 12)
menuTitle.Size = UDim2.new(1, -36, 0, 22)
menuTitle.Font = UITheme.Font
menuTitle.TextSize = 18
menuTitle.TextColor3 = C.text
menuTitle.TextXAlignment = Enum.TextXAlignment.Left
menuTitle.Text = "Applications"
menuTitle.Parent = menu
local appList = Instance.new("ScrollingFrame")
appList.Name = "List"
appList.BackgroundTransparency = 1
appList.BorderSizePixel = 0
appList.Position = UDim2.fromOffset(10, 40)
appList.Size = UDim2.new(1, -20, 1, -100)
appList.AutomaticCanvasSize = Enum.AutomaticSize.Y
appList.CanvasSize = UDim2.new()
appList.ScrollBarThickness = 4
appList.Parent = menu
local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 2)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = appList
local footer = Instance.new("Frame")
footer.BackgroundColor3 = C.bg
footer.BorderSizePixel = 0
footer.AnchorPoint = Vector2.new(0, 1)
footer.Position = UDim2.fromScale(0, 1)
footer.Size = UDim2.new(1, 0, 0, 56)
footer.Parent = menu
UITheme.corner(footer, 16) -- coins bas arrondis comme le menu ; le haut reste droit
local footerTop = Instance.new("Frame")
footerTop.BackgroundColor3 = C.bg
footerTop.BorderSizePixel = 0
footerTop.Size = UDim2.fromScale(1, 0.5)
footerTop.Parent = footer
local power = UITheme.depthButton(footer, "Éteindre", C.steel, {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(120, 34),
}, { icon = "exit" })
local userLabel = Instance.new("TextLabel")
userLabel.BackgroundTransparency = 1
userLabel.Position = UDim2.fromOffset(18, 0)
userLabel.Size = UDim2.new(1, -150, 1, 0)
userLabel.Font = UITheme.MediumFont
userLabel.TextSize = 14
userLabel.TextColor3 = C.muted
userLabel.TextXAlignment = Enum.TextXAlignment.Left
userLabel.TextTruncate = Enum.TextTruncate.AtEnd
userLabel.Text = player.DisplayName
userLabel.Parent = footer

local function setMenu(open)
	if menu.Visible ~= open then
		menu.Visible = open
		UITheme.play(open and "Open" or "Close")
	end
end
startButton.Activated:Connect(function()
	setMenu(not menu.Visible)
end)
power.Activated:Connect(function()
	setMenu(false)
	send("Stand")
end)
desktop.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		setMenu(false)
	end
end)

-- icônes des apps (barre des tâches + menu), reconstruites à chaque inscription
local appButtons = {} -- id -> { button, dot }
local function openFromTaskbar(id)
	if wm:focused() == id then
		wm:minimize(id)
		UITheme.play("Close")
	else
		wm:open(id)
		UITheme.play("Open")
	end
end
local function rebuildApps()
	for _, entry in pairs(appButtons) do
		entry.button:Destroy()
	end
	table.clear(appButtons)
	for _, c in ipairs(appList:GetChildren()) do
		if c:IsA("GuiButton") then
			c:Destroy()
		end
	end
	for i, app in ipairs(AppRegistry.list()) do
		local id = app.id
		local button, dot = taskButton("App_" .. id, i)
		local letter = app.title:sub(1, 1)
		springy(
			button,
			UITheme.tile(button, { color = UITheme.Tints[id], size = 38, icon = app.icon, letter = letter })
		)
		button.Activated:Connect(function()
			setMenu(false)
			openFromTaskbar(id)
		end)
		appButtons[id] = { button = button, dot = dot }

		local row = Instance.new("TextButton")
		row.Name = id
		row.AutoButtonColor = false
		row.BackgroundColor3 = C.steel
		row.BackgroundTransparency = 1
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, -8, 0, 46)
		row.LayoutOrder = i
		row.Text = ""
		row.Parent = appList
		UITheme.corner(row, 10)
		local tile = UITheme.tile(row, { color = UITheme.Tints[id], size = 34, icon = app.icon, letter = letter })
		tile.Position = UDim2.fromOffset(6, 6)
		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(52, 0)
		name.Size = UDim2.new(1, -60, 1, 0)
		name.Font = UITheme.MediumFont
		name.TextSize = 16
		name.TextColor3 = C.text
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.Text = app.title
		name.Parent = row
		row.MouseEnter:Connect(function()
			UITheme.tween(row, 0.1, { BackgroundTransparency = 0.3 })
			UITheme.play("Hover")
		end)
		row.MouseLeave:Connect(function()
			UITheme.tween(row, 0.15, { BackgroundTransparency = 1 })
		end)
		row.Activated:Connect(function()
			setMenu(false)
			wm:open(id)
			UITheme.play("Open")
		end)
	end
end
local function refreshIndicators()
	local front = wm:focused()
	for id, entry in pairs(appButtons) do
		local open = wm:isOpen(id)
		entry.dot.Visible = open
		UITheme.tween(entry.dot, 0.18, {
			Size = UDim2.fromOffset(id == front and 18 or 6, 3),
			BackgroundColor3 = id == front and C.text or C.muted,
		})
	end
end
AppRegistry.changed.Event:Connect(function()
	rebuildApps()
	refreshIndicators()
end)
wm.changed.Event:Connect(refreshIndicators)
rebuildApps()

-- ------------------------------------------------------------------ caméra et ouverture

local hiddenGuis = {} -- ScreenGui -> état Enabled d'avant le bureau
local function hideOtherGuis(hide)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if hide and playerGui then
		for _, name in ipairs({ "AI_CORE_CityUI", "AI_CORE_HUD", "AI_CORE_Interface" }) do
			local other = playerGui:FindFirstChild(name)
			if other and other:IsA("ScreenGui") and other.Enabled then
				hiddenGuis[other] = true
				other.Enabled = false
			end
		end
	else
		for other in pairs(hiddenGuis) do
			if other.Parent then
				other.Enabled = true
			end
		end
		table.clear(hiddenGuis)
	end
end

-- écran du poste où le joueur est assis (le siège PCSeat et PCScreen sont rangés sous le bureau)
local function findScreen()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return nil
	end
	for _ = 1, 20 do
		local seat = humanoid.SeatPart
		if seat and seat.Parent then
			local screen = seat.Parent:FindFirstChild("PCScreen")
			if screen then
				return screen
			end
		end
		task.wait(0.1)
	end
	return nil
end

local session = 0
local tween
local function openDesktop()
	session += 1
	local mine = session
	local camera = Workspace.CurrentCamera
	local screen = findScreen()
	if mine ~= session or player:GetAttribute("AIC_AtPC") == nil then
		return
	end
	if screen and camera then
		local target = CFrame.lookAt(screen.Position + screen.CFrame.LookVector * 2.2, screen.Position)
		camera.CameraType = Enum.CameraType.Scriptable
		if tween then
			tween:Cancel()
		end
		tween = TweenService:Create(
			camera,
			TweenInfo.new(CAMERA_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
			{ CFrame = target }
		)
		tween:Play()
		task.wait(CAMERA_TIME)
		if mine ~= session then
			return
		end
	end
	fit() -- la barre du haut de Roblox (inset) n'est connue qu'après le démarrage
	fade.Visible = true
	fade.BackgroundTransparency = 0
	hideOtherGuis(true)
	gui.Enabled = true
	-- premier démarrage (ou tout fermé) : l'Assistant IA s'ouvre ; sinon on retrouve ses fenêtres
	if #wm:snapshot() == 0 and AppRegistry.get("assistant") then
		wm:open("assistant")
	end
	UITheme.play("Open")
	local fadeIn = TweenService:Create(fade, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
	fadeIn.Completed:Connect(function()
		if mine == session then
			fade.Visible = false
		end
	end)
	fadeIn:Play()
end

local function closeDesktop()
	session += 1
	setMenu(false)
	if tween then
		tween:Cancel()
		tween = nil
	end
	gui.Enabled = false
	hideOtherGuis(false)
	local camera = Workspace.CurrentCamera
	if camera and camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function onAtPC()
	if player:GetAttribute("AIC_AtPC") ~= nil then
		task.spawn(openDesktop)
	else
		closeDesktop()
	end
end
player:GetAttributeChangedSignal("AIC_AtPC"):Connect(onAtPC)
player.CharacterAdded:Connect(function()
	if player:GetAttribute("AIC_AtPC") == nil then
		closeDesktop()
	end
end)
onAtPC()

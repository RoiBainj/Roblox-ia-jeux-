--!nonstrict
--[[
	AI_CORE_DevOS — bureau du PC de son studio.

	Quand le serveur assoit le joueur au PC (attribut AIC_AtPC), la caméra glisse vers l'écran
	du poste (PCScreen) puis le bureau apparaît en fondu : fond d'écran, fenêtres
	(WindowManager), barre des tâches centrée (Démarrer, une icône par app, horloge, solde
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
local TASKBAR_H = 48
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
wallpaper.Rotation = 125
wallpaper.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(92, 52, 40)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(40, 38, 44)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(34, 52, 84)),
})
wallpaper.Parent = root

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
brand.TextTransparency = 0.88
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
taskbar.BackgroundColor3 = C.panel
taskbar.BackgroundTransparency = 0.08
taskbar.BorderSizePixel = 0
taskbar.ZIndex = 1000
taskbar.Parent = layer
local topLine = Instance.new("Frame")
topLine.BackgroundColor3 = C.border
topLine.BorderSizePixel = 0
topLine.Size = UDim2.new(1, 0, 0, 1)
topLine.Parent = taskbar

local center = Instance.new("Frame")
center.Name = "Apps"
center.BackgroundTransparency = 1
center.AnchorPoint = Vector2.new(0.5, 0)
center.Position = UDim2.fromScale(0.5, 0)
center.AutomaticSize = Enum.AutomaticSize.X
center.Size = UDim2.fromScale(0, 1)
center.Parent = taskbar
local centerLayout = Instance.new("UIListLayout")
centerLayout.FillDirection = Enum.FillDirection.Horizontal
centerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
centerLayout.SortOrder = Enum.SortOrder.LayoutOrder
centerLayout.Padding = UDim.new(0, 4)
centerLayout.Parent = center

local function taskButton(name, order)
	local b = Instance.new("TextButton")
	b.Name = name
	b.AutoButtonColor = false
	b.BackgroundColor3 = C.steel
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Size = UDim2.fromOffset(40, 40)
	b.LayoutOrder = order
	b.Text = ""
	b.Parent = center
	UITheme.corner(b, 6)
	local dot = Instance.new("Frame")
	dot.Name = "Indicator"
	dot.AnchorPoint = Vector2.new(0.5, 1)
	dot.Position = UDim2.new(0.5, 0, 1, -2)
	dot.Size = UDim2.fromOffset(6, 3)
	dot.BackgroundColor3 = C.muted
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.Parent = b
	UITheme.corner(dot, 2)
	b.MouseEnter:Connect(function()
		b.BackgroundTransparency = 0.4
		UITheme.play("Hover")
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundTransparency = b:GetAttribute("Active") and 0.6 or 1
	end)
	return b, dot
end

-- icône de l'app ; tant que l'image n'est pas chargée (ou si elle ne se charge pas), sa
-- première lettre la remplace pour que le bouton reste lisible
local function glyph(button, iconName, fallback)
	local letter = Instance.new("TextLabel")
	letter.Name = "Letter"
	letter.BackgroundTransparency = 1
	letter.Size = UDim2.fromScale(1, 1)
	letter.Font = UITheme.Font
	letter.TextSize = 18
	letter.TextColor3 = C.text
	letter.Text = fallback
	letter.Parent = button
	local icon = UITheme.icon(iconName, 22, C.text)
	if icon then
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Parent = button
		local function refresh()
			letter.Visible = not icon.IsLoaded
		end
		icon:GetPropertyChangedSignal("IsLoaded"):Connect(refresh)
		refresh()
	end
end

-- bouton Démarrer : quatre carreaux corail (aucun logo de marque)
local startButton = taskButton("Start", 0)
do
	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.AnchorPoint = Vector2.new(0.5, 0.5)
	grid.Position = UDim2.fromScale(0.5, 0.5)
	grid.Size = UDim2.fromOffset(18, 18)
	grid.Parent = startButton
	for i = 0, 3 do
		local tile = Instance.new("Frame")
		tile.BorderSizePixel = 0
		tile.BackgroundColor3 = i == 0 and C.accent or C.accent2
		tile.Position = UDim2.fromOffset((i % 2) * 10, math.floor(i / 2) * 10)
		tile.Size = UDim2.fromOffset(8, 8)
		tile.Parent = grid
		UITheme.corner(tile, 2)
	end
end

-- zone de droite : solde DevBux et horloge
local right = Instance.new("Frame")
right.Name = "Tray"
right.BackgroundTransparency = 1
right.AnchorPoint = Vector2.new(1, 0)
right.Position = UDim2.new(1, -14, 0, 0)
right.Size = UDim2.new(0, 220, 1, 0)
right.Parent = taskbar
local trayLayout = Instance.new("UIListLayout")
trayLayout.FillDirection = Enum.FillDirection.Horizontal
trayLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
trayLayout.VerticalAlignment = Enum.VerticalAlignment.Center
trayLayout.Padding = UDim.new(0, 14)
trayLayout.SortOrder = Enum.SortOrder.LayoutOrder
trayLayout.Parent = right
local function trayLabel(name, order, font, color)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromOffset(0, 20)
	l.LayoutOrder = order
	l.Font = font
	l.TextSize = 14
	l.TextColor3 = color
	l.Parent = right
	return l
end
local balance = trayLabel("Balance", 1, UITheme.MonoFont, C.accent2)
local clock = trayLabel("Clock", 2, UITheme.MediumFont, C.text)
local function refreshBalance()
	local value = player:GetAttribute("AIC_DevBux")
	balance.Text = type(value) == "number" and (tostring(math.floor(value)) .. " DB") or "— DB"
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
menu.Size = UDim2.fromOffset(340, 300)
menu.Visible = false
menu.ZIndex = 1001
menu.Parent = layer
UITheme.stylePanel(menu, 10)
local menuTitle = Instance.new("TextLabel")
menuTitle.BackgroundTransparency = 1
menuTitle.Position = UDim2.fromOffset(18, 12)
menuTitle.Size = UDim2.new(1, -36, 0, 22)
menuTitle.Font = UITheme.Font
menuTitle.TextSize = 15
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
footer.Size = UDim2.new(1, 0, 0, 52)
footer.Parent = menu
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
		glyph(button, app.icon, app.title:sub(1, 1))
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
		row.Size = UDim2.new(1, -6, 0, 40)
		row.LayoutOrder = i
		row.Font = UITheme.MediumFont
		row.TextSize = 14
		row.TextColor3 = C.text
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = "        " .. app.title
		row.Parent = appList
		UITheme.corner(row, 6)
		local icon = UITheme.icon(app.icon, 20, C.accent)
		if icon then
			icon.Position = UDim2.fromOffset(10, 10)
			icon.Parent = row
		end
		row.MouseEnter:Connect(function()
			row.BackgroundTransparency = 0.3
		end)
		row.MouseLeave:Connect(function()
			row.BackgroundTransparency = 1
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
		entry.dot.Size = UDim2.fromOffset(id == front and 16 or 6, 3)
		entry.dot.BackgroundColor3 = id == front and C.accent or C.muted
		entry.button:SetAttribute("Active", id == front)
		entry.button.BackgroundTransparency = id == front and 0.6 or 1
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

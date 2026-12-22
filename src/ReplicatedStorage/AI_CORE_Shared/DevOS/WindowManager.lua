--!nonstrict
--[[
	WindowManager — fenêtres du bureau DevOS (une seule fenêtre par application).

		WindowManager.new(desktop: Frame, options?) -> wm
			options.registry   registre d'apps (défaut : AppRegistry partagé)
			options.getScale   () -> number : échelle UIScale du bureau (glisser une fenêtre)
		options.compact    () -> boolean : petit écran (téléphone) → fenêtres ouvertes agrandies
		wm:open(appId) -> Frame?   crée la fenêtre, ou la rend visible et la ramène devant
		wm:minimize(appId)         la cache (elle reste ouverte dans la barre des tâches)
		wm:close(appId)            appelle app.unmount(content) puis détruit la fenêtre
		wm:focused() -> string?    app visible au premier plan
		wm:isOpen(appId), wm:isVisible(appId)
		wm:snapshot() -> { appId } fenêtres visibles, de l'arrière vers l'avant
		wm:restore(list)           rouvre ces apps dans cet ordre (la dernière devant)
		wm.changed : BindableEvent (barre des tâches)

	Taille : app.size (UDim2) si l'app en donne une, sinon 62 % × 76 % du bureau.
	Chaque fenêtre : Frame portant l'attribut AIC_AppId, barre de titre (glisser, ─ □ ✕) et
	un Frame « Content » donné à app.mount.
	WindowManager.main : le gestionnaire du bureau du joueur (défini par AI_CORE_DevOS).
]]

local UserInputService = game:GetService("UserInputService")

local Shared = script.Parent.Parent
local AppRegistry = require(script.Parent.AppRegistry)
local UITheme = require(Shared.UITheme)

local C = UITheme.Colors
local TITLE_H = 32

local WindowManager = {}
WindowManager.__index = WindowManager
WindowManager.main = nil

function WindowManager.new(desktop, options)
	options = options or {}
	return setmetatable({
		_desktop = desktop,
		_registry = options.registry or AppRegistry,
		_getScale = options.getScale or function()
			return 1
		end,
		_compact = options.compact or function()
			return false
		end,
		_windows = {}, -- appId -> { frame, content, maximized, saved }
		_z = 1,
		_cascade = 0,
		changed = Instance.new("BindableEvent"),
	}, WindowManager)
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function titleButton(parent, name, text, order, hoverColor)
	local b = Instance.new("TextButton")
	b.Name = name
	b.AutoButtonColor = false
	b.BackgroundColor3 = hoverColor
	b.BackgroundTransparency = 1
	b.BorderSizePixel = 0
	b.Size = UDim2.fromOffset(44, TITLE_H)
	b.LayoutOrder = order
	b.Font = UITheme.BodyFont
	b.TextSize = 16
	b.TextColor3 = C.muted
	b.Text = text
	b.Parent = parent
	b.MouseEnter:Connect(function()
		b.BackgroundTransparency = 0
		b.TextColor3 = C.text
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundTransparency = 1
		b.TextColor3 = C.muted
	end)
	return b
end

function WindowManager:_front(appId)
	local w = self._windows[appId]
	self._z += 1
	w.frame.ZIndex = self._z
end

function WindowManager:_build(app)
	local frame = Instance.new("Frame")
	frame.Name = "Window_" .. app.id
	frame:SetAttribute("AIC_AppId", app.id)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	local k = self._cascade % 5
	self._cascade += 1
	frame.Position = UDim2.new(0.5, (k - 2) * 26, 0.47, (k - 2) * 22)
	frame.Size = app.size or UDim2.fromScale(0.62, 0.76)
	frame.ClipsDescendants = true
	UITheme.stylePanel(frame, 8)
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(300, 200)
	limit.Parent = frame

	local bar = Instance.new("Frame")
	bar.Name = "TitleBar"
	bar.BackgroundColor3 = C.bg
	bar.BorderSizePixel = 0
	bar.Size = UDim2.new(1, 0, 0, TITLE_H)
	bar.Parent = frame
	local icon = UITheme.icon(app.icon, 16, C.accent)
	if icon then
		icon.Position = UDim2.fromOffset(12, (TITLE_H - 16) / 2)
		icon.Parent = bar
	end
	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(icon and 36 or 12, 0)
	title.Size = UDim2.new(1, -180, 1, 0)
	title.Font = UITheme.MediumFont
	title.TextSize = 14
	title.TextColor3 = C.text
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = app.title
	title.Parent = bar

	local buttons = Instance.new("Frame")
	buttons.Name = "Buttons"
	buttons.BackgroundTransparency = 1
	buttons.AnchorPoint = Vector2.new(1, 0)
	buttons.Position = UDim2.fromScale(1, 0)
	buttons.Size = UDim2.new(0, 132, 1, 0)
	buttons.Parent = bar
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = buttons
	local minimize = titleButton(buttons, "Minimize", "─", 1, C.steel)
	local maximize = titleButton(buttons, "Maximize", "□", 2, C.steel)
	local close = titleButton(buttons, "Close", "×", 3, C.danger)

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(0, TITLE_H)
	content.Size = UDim2.new(1, 0, 1, -TITLE_H)
	content.ClipsDescendants = true
	content.Parent = frame

	local id = app.id
	minimize.Activated:Connect(function()
		UITheme.play("Close")
		self:minimize(id)
	end)
	maximize.Activated:Connect(function()
		UITheme.play("Press")
		self:toggleMaximize(id)
	end)
	close.Activated:Connect(function()
		UITheme.play("Close")
		self:close(id)
	end)
	frame.InputBegan:Connect(function(input)
		if isPress(input) and self:focused() ~= id then
			self:_front(id)
			self.changed:Fire()
		end
	end)
	-- glisser par la barre de titre (pas quand la fenêtre est agrandie)
	bar.InputBegan:Connect(function(input)
		local w = self._windows[id]
		if not isPress(input) or not w or w.maximized then
			return
		end
		local start, origin = input.Position, frame.Position
		local move, finish
		move = UserInputService.InputChanged:Connect(function(changed)
			if
				changed.UserInputType == Enum.UserInputType.MouseMovement
				or changed.UserInputType == Enum.UserInputType.Touch
			then
				local d = (changed.Position - start) / math.max(self._getScale(), 0.01)
				frame.Position = origin + UDim2.fromOffset(d.X, d.Y)
			end
		end)
		finish = UserInputService.InputEnded:Connect(function(ended)
			if isPress(ended) then
				move:Disconnect()
				finish:Disconnect()
			end
		end)
	end)

	frame.Parent = self._desktop
	return frame, content
end

-- garde la fenêtre entière dans le bureau (barre de titre toujours atteignable)
function WindowManager:_clamp(frame)
	local d0, dSize = self._desktop.AbsolutePosition, self._desktop.AbsoluteSize
	local f0, fSize = frame.AbsolutePosition, frame.AbsoluteSize
	if dSize.X <= 0 or dSize.Y <= 0 then
		return -- bureau pas encore affiché (ou ScreenGui non parenté, dans les tests)
	end
	-- décalage pour rentrer dans le bureau : d'abord le bas / la droite, puis le haut / la
	-- gauche (prioritaires : la barre de titre doit rester visible)
	local function shift(start, size, areaStart, areaSize)
		local delta = math.min(0, (areaStart + areaSize) - (start + size))
		if start + delta < areaStart then
			delta = areaStart - start
		end
		return delta
	end
	local dx = shift(f0.X, fSize.X, d0.X, dSize.X)
	local dy = shift(f0.Y, fSize.Y, d0.Y, dSize.Y)
	if dx ~= 0 or dy ~= 0 then
		local s = math.max(self._getScale(), 0.01)
		frame.Position += UDim2.fromOffset(dx / s, dy / s)
	end
end

function WindowManager:open(appId)
	local w = self._windows[appId]
	if not w then
		local app = self._registry.get(appId)
		if not app then
			return nil
		end
		local frame, content = self:_build(app)
		w = { frame = frame, content = content, maximized = false }
		self._windows[appId] = w
		if self._compact() then
			self:toggleMaximize(appId) -- téléphone : une fenêtre à la fois, en plein bureau
		end
		local ok, err = pcall(app.mount, content)
		if not ok then
			warn("[DevOS] ouverture de " .. appId .. " : " .. tostring(err))
		end
	end
	w.frame.Visible = true
	self:_clamp(w.frame)
	self:_front(appId)
	self.changed:Fire()
	return w.frame
end

function WindowManager:minimize(appId)
	local w = self._windows[appId]
	if w then
		w.frame.Visible = false
		self.changed:Fire()
	end
end

function WindowManager:toggleMaximize(appId)
	local w = self._windows[appId]
	if not w then
		return
	end
	if w.maximized then
		w.frame.Position, w.frame.Size = w.saved[1], w.saved[2]
	else
		w.saved = { w.frame.Position, w.frame.Size }
		w.frame.Position, w.frame.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
	end
	w.maximized = not w.maximized
end

function WindowManager:close(appId)
	local w = self._windows[appId]
	if not w then
		return
	end
	self._windows[appId] = nil
	local app = self._registry.get(appId)
	if app and app.unmount then
		local ok, err = pcall(app.unmount, w.content)
		if not ok then
			warn("[DevOS] fermeture de " .. appId .. " : " .. tostring(err))
		end
	end
	w.frame:Destroy()
	self.changed:Fire()
end

function WindowManager:isOpen(appId)
	return self._windows[appId] ~= nil
end

function WindowManager:isVisible(appId)
	local w = self._windows[appId]
	return w ~= nil and w.frame.Visible
end

-- fenêtres visibles, de l'arrière vers l'avant
function WindowManager:_visibleSorted()
	local list = {}
	for id, w in pairs(self._windows) do
		if w.frame.Visible then
			table.insert(list, { id = id, z = w.frame.ZIndex })
		end
	end
	table.sort(list, function(a, b)
		return a.z < b.z
	end)
	return list
end

function WindowManager:focused()
	local list = self:_visibleSorted()
	return list[#list] and list[#list].id or nil
end

function WindowManager:snapshot()
	local ids = {}
	for _, entry in ipairs(self:_visibleSorted()) do
		table.insert(ids, entry.id)
	end
	return ids
end

function WindowManager:restore(list)
	for _, id in ipairs(list or {}) do
		self:open(id)
	end
end

return WindowManager

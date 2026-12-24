--!nonstrict
--[[
	WindowManager — fenêtres du bureau DevOS (une seule fenêtre par application).

		WindowManager.new(desktop: Frame, options?) -> wm
			options.registry   registre d'apps (défaut : AppRegistry partagé)
			options.getScale   () -> number : échelle UIScale du bureau (glisser une fenêtre)
			options.compact    () -> boolean : petit écran (téléphone) → fenêtres ouvertes agrandies
			options.big        true en ville : grand en-tête, gros logo qui déborde, seul bouton « X »
		wm:open(appId) -> Frame?   crée la fenêtre, ou la rend visible et la ramène devant
		wm:minimize(appId)         la cache (elle reste ouverte dans la barre des tâches)
		wm:close(appId)            appelle app.unmount(content) puis détruit la fenêtre
		wm:focused() -> string?    app visible au premier plan
		wm:isOpen(appId), wm:isVisible(appId)
		wm:snapshot() -> { appId } fenêtres visibles, de l'arrière vers l'avant
		wm:restore(list)           rouvre ces apps dans cet ordre (la dernière devant)
		wm.changed : BindableEvent (barre des tâches)

	Taille : app.size (UDim2) si l'app en donne une, sinon 62 % × 76 % du bureau.
	Couleur de l'en-tête : app.color, sinon UITheme.Tints[app.id].
	Chaque fenêtre : Frame portant l'attribut AIC_AppId, barre de titre (glisser, ─ □ X) et
	un Frame « Content » donné à app.mount.
	WindowManager.main : le gestionnaire du bureau du joueur (défini par AI_CORE_DevOS).
	WindowManager.city(appId) : ouvre une application en ville (défini par AI_CORE_CityHUD).
]]

local UserInputService = game:GetService("UserInputService")

local Shared = script.Parent.Parent
local AppRegistry = require(script.Parent.AppRegistry)
local UITheme = require(Shared.UITheme)

local C = UITheme.Colors
local TITLE_H, BIG_TITLE_H = 44, 66
-- place gardée autour d'une grande fenêtre : contour, tranche et logo qui dépasse
local MARGIN = { left = 18, top = 24, right = 6, bottom = 12 }

local WindowManager = {}
WindowManager.__index = WindowManager
WindowManager.main = nil
WindowManager.city = nil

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
		_big = options.big == true,
		_windows = {}, -- appId -> { frame, content, maximized, saved }
		_z = 1,
		_cascade = 0,
		changed = Instance.new("BindableEvent"),
	}, WindowManager)
end

local function isPress(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

function WindowManager:_front(appId)
	local w = self._windows[appId]
	self._z += 1
	w.frame.ZIndex = self._z
end

function WindowManager:_build(app)
	local big = self._big
	local height = big and BIG_TITLE_H or TITLE_H
	local radius = big and 22 or 16
	local frame = Instance.new("Frame")
	frame.Name = "Window_" .. app.id
	frame:SetAttribute("AIC_AppId", app.id)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.new(0.5, 6, 0.5, 8)
	if not big then
		local k = self._cascade % 5 -- au PC, plusieurs fenêtres ouvertes : décalées
		self._cascade += 1
		frame.Position = UDim2.new(0.5, (k - 2) * 26, 0.47, (k - 2) * 22)
	end
	frame.Size = app.size or UDim2.fromScale(0.62, 0.76)
	UITheme.stylePanel(frame, radius)
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(300, 200)
	limit.Parent = frame

	local header = UITheme.windowHeader(frame, {
		title = app.title,
		color = app.color or UITheme.Tints[app.id] or C.steel,
		icon = app.icon,
		height = height,
		radius = radius,
		big = big,
		reserve = big and 80 or 160,
	})
	local bar = header.bar
	local side = big and 46 or 30
	local close = UITheme.closeButton(bar, side, {
		Position = UDim2.new(1, big and -14 or -9, 0.5, 0),
		ZIndex = 3,
	})
	local minimize, maximize
	if not big then
		local function small(name, text, slot, color)
			local b = UITheme.depthButton(bar, text, color, {
				Name = name,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -9 - slot * (side + 12), 0.5, 0),
				Size = UDim2.fromOffset(side + 4, side),
				TextSize = 15,
				ZIndex = 3,
			}, { sound = false, radius = 8 })
			return b
		end
		minimize = small("Minimize", "─", 2, C.steel)
		maximize = small("Maximize", "□", 1, C.steel)
	end

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(0, height + 3)
	content.Size = UDim2.new(1, 0, 1, -height - 3)
	content.ClipsDescendants = true
	content.ZIndex = 3
	content.Parent = frame

	local id = app.id
	if minimize and maximize then
		minimize.Activated:Connect(function()
			UITheme.play("Close")
			self:minimize(id)
		end)
		maximize.Activated:Connect(function()
			UITheme.play("Press")
			self:toggleMaximize(id)
		end)
	end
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
	local s = math.max(self._getScale(), 0.01)
	local m = self._big and MARGIN or { left = 0, top = 0, right = 0, bottom = 0 }
	local dx = shift(f0.X, fSize.X, d0.X + m.left * s, dSize.X - (m.left + m.right) * s)
	local dy = shift(f0.Y, fSize.Y, d0.Y + m.top * s, dSize.Y - (m.top + m.bottom) * s)
	if dx ~= 0 or dy ~= 0 then
		frame.Position += UDim2.fromOffset(dx / s, dy / s)
	end
end

function WindowManager:open(appId)
	local w = self._windows[appId]
	local appearing = not w or not w.frame.Visible
	if not w then
		local app = self._registry.get(appId)
		if not app then
			return nil
		end
		local frame, content = self:_build(app)
		w = { frame = frame, content = content, maximized = false }
		self._windows[appId] = w
		if self._compact() then
			self:toggleMaximize(appId, true) -- téléphone : une fenêtre à la fois, en plein bureau
		end
		local ok, err = pcall(app.mount, content)
		if not ok then
			warn("[DevOS] ouverture de " .. appId .. " : " .. tostring(err))
		end
	end
	w.frame.Visible = true
	self:_clamp(w.frame) -- avant le rebond : la taille mesurée doit être la taille finale
	self:_front(appId)
	if appearing then
		UITheme.pop(w.frame, self._big and 0.6 or 0.82, self._big and 0.36 or nil)
		UITheme.cascade(w.content)
	end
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

function WindowManager:toggleMaximize(appId, instant)
	local w = self._windows[appId]
	if not w then
		return
	end
	local position, size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1)
	if self._big then
		local m = MARGIN
		position += UDim2.fromOffset((m.left - m.right) / 2, (m.top - m.bottom) / 2)
		size -= UDim2.fromOffset(m.left + m.right, m.top + m.bottom)
	end
	if w.maximized then
		position, size = w.saved[1], w.saved[2]
	else
		-- cible en cours si on reclique pendant l'animation, sinon place actuelle
		w.saved = w.moving and w.saved or { w.frame.Position, w.frame.Size }
	end
	if instant then
		w.frame.Position, w.frame.Size = position, size
	else
		local tween = UITheme.tween(w.frame, 0.2, { Position = position, Size = size }, Enum.EasingStyle.Quint)
		w.moving = tween
		if tween then
			tween.Completed:Once(function()
				if w.moving == tween then
					w.moving = nil
				end
			end)
		end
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

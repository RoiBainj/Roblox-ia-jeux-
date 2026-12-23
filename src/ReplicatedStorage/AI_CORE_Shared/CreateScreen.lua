--!nonstrict
--[[
	CreateScreen — « quel jeu veux-tu créer ? » : six grandes images, une surprise, une phrase libre.
	Le même écran sert à l'arrivée, en ville et au PC.

		CreateScreen.mount(parent, { onPick = (wish) -> (), panel? }) -> screen
			panel : ce qui monte quand on écrit au doigt (l'écran seul, sinon)
			wish = { id } | { surprise = true } | { text }      (envoyé tel quel à CreationNet "Create")
			screen.setBusy(on)       bloque tout pendant l'envoi
			screen.message(text?)    une ligne en haut (nil : rien)
			screen.showMore(on)      déplie les autres genres
			screen.first             première image (sélection à la manette)
			screen.destroy()
	Remplit `parent`, défile si besoin ; 3 colonnes, 2 en portrait.
]]

local Ideas = require(script.Parent:WaitForChild("CreateIdeas"))
local Posters = require(script.Parent:WaitForChild("StorePosters"))
local UITheme = require(script.Parent:WaitForChild("UITheme"))

local C = UITheme.Colors
local GAP = 14
local ROW_H, MORE_H = 58, 52
local MAX_IDEA = 200 -- caractères, comme le serveur

local CreateScreen = {}

local function make(class, parent, props): any
	local x = Instance.new(class) :: any
	for k, v in pairs(props) do
		x[k] = v
	end
	x.Parent = parent
	return x
end

-- Affiche du genre : le décor, son dessin, son nom et une ligne. `small` : sans la ligne.
local function card(parent, idea, order, small)
	local button = make("TextButton", parent, {
		Name = "Idea_" .. idea.id,
		LayoutOrder = order,
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Text = "",
	})
	-- la face grossit autour de son centre : la grille, elle, ne bouge pas
	local face = make("Frame", button, {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local scale = make("UIScale", face, {})
	Posters.draw(face, idea.theme, idea.id)
	local footHeight = small and 40 or 62
	-- tout l'espace au-dessus du nom : jamais dessous, même quand l'image est basse
	make("TextLabel", face, {
		Name = "Emoji",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(0.8, 0, 1, -footHeight - 6),
		BackgroundTransparency = 1,
		Font = UITheme.Font,
		Text = idea.emoji,
		TextColor3 = Color3.new(1, 1, 1), -- blanc : un emoji garde alors ses couleurs
		TextScaled = true,
		ZIndex = 70,
	})
	local foot = make("Frame", face, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, footHeight),
		BackgroundColor3 = C.ink,
		BorderSizePixel = 0,
		ZIndex = 71,
	})
	UITheme.corner(foot, 14)
	make("UIGradient", foot, { Rotation = 90, Transparency = NumberSequence.new(0.5, 0.05) })
	local name = make("TextLabel", face, {
		Name = "Title",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, small and -8 or -29),
		Size = UDim2.new(1, -12, 0, small and 24 or 30),
		Text = idea.name,
		TextColor3 = C.text,
		TextSize = small and 19 or 28,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 72,
	})
	UITheme.gameText(name, 2)
	if not small then
		make("TextLabel", face, {
			Name = "Line",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 6, 1, -8),
			Size = UDim2.new(1, -12, 0, 21),
			BackgroundTransparency = 1,
			Font = UITheme.MediumFont,
			Text = idea.line,
			TextColor3 = C.text,
			TextSize = 18,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 72,
		})
	end
	local rim = make("Frame", face, {
		Name = "Rim",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 73,
	})
	UITheme.corner(rim, 14)
	local border = UITheme.stroke(rim, C.ink)
	border.Thickness = 5
	local veil = make("Frame", face, {
		Name = "Veil",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.bg,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 74,
	})
	UITheme.corner(veil, 14)

	local function disabled()
		return button:GetAttribute("Disabled") == true
	end
	local function light(on)
		on = button:GetAttribute("Picked") == true or (on and not disabled())
		UITheme.tween(border, 0.12, { Color = on and C.accent2 or C.ink })
		UITheme.tween(scale, 0.16, { Scale = on and 1.03 or 1 })
	end
	button:GetAttributeChangedSignal("Disabled"):Connect(function()
		veil.Visible = disabled() and button:GetAttribute("Picked") ~= true
		light(false)
	end)
	button.MouseEnter:Connect(function()
		light(true)
		if not disabled() then
			UITheme.play("Hover")
		end
	end)
	button.MouseLeave:Connect(function()
		light(false)
	end)
	button.SelectionGained:Connect(function()
		light(true)
	end)
	button.SelectionLost:Connect(function()
		light(false)
	end)
	return button
end

function CreateScreen.mount(parent, options)
	local onPick = options.onPick
	local busy = false
	local buttons = {}

	local holder = make("Frame", parent, {
		Name = "CreateScreen",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	})
	-- 100 unités d'interface : donne l'échelle réelle (UIScale des parents)
	local probe = make("Frame", holder, { Name = "Probe", BackgroundTransparency = 1, Size = UDim2.fromOffset(100, 0) })
	local scroll = make("ScrollingFrame", holder, {
		Name = "Scroll",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		SelectionGroup = false,
	})
	UITheme.styleScroll(scroll)
	make("UIPadding", scroll, {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 14),
	})
	make("UIListLayout", scroll, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, GAP) })

	local note = make("TextLabel", scroll, {
		Name = "Message",
		LayoutOrder = 0,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = UITheme.MediumFont,
		Text = "",
		TextColor3 = C.warn,
		TextSize = 20,
		TextWrapped = true,
		Visible = false,
	})

	local function pick(wish)
		if not busy then
			onPick(wish)
		end
	end
	local function track(button, wish)
		button:SetAttribute("Disabled", busy)
		table.insert(buttons, button)
		if wish then
			button.Activated:Connect(function()
				if not busy then
					UITheme.play("Press")
					button:SetAttribute("Picked", true) -- reste allumée pendant l'attente
				end
				pick(wish)
			end)
		end
		return button
	end
	local function grid(name, order)
		local f = make("Frame", scroll, {
			Name = name,
			LayoutOrder = order,
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
		})
		local layout = make("UIGridLayout", f, {
			SortOrder = Enum.SortOrder.LayoutOrder,
			CellPadding = UDim2.fromOffset(GAP, GAP),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		})
		return f, layout
	end

	local main, mainLayout = grid("Ideas", 1)
	for i, idea in ipairs(Ideas.MAIN) do
		track(card(main, idea, i, false), { id = idea.id })
	end

	-- surprise, ou sa propre phrase
	local row = make("Frame", scroll, {
		Name = "Own",
		LayoutOrder = 2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, ROW_H),
	})
	make("UIListLayout", row, {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 10),
	})
	track(
		UITheme.depthButton(row, "Surprends-moi !", UITheme.Tints.projets, {
			Name = "Surprise",
			LayoutOrder = 1,
			Size = UDim2.fromOffset(204, ROW_H),
			TextSize = 22,
		}, { sound = false }),
		{ surprise = true }
	)
	local input = make("TextBox", row, {
		Name = "Idea",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(0, ROW_H - 4),
		ClearTextOnFocus = false,
		Font = UITheme.MediumFont,
		PlaceholderText = "ou écris ton idée…",
		PlaceholderColor3 = C.muted,
		Text = "",
		TextColor3 = C.text,
		TextSize = 21,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	UITheme.styleField(input, 12)
	make("UIPadding", input, { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) })
	make("UIFlexItem", input, { FlexMode = Enum.UIFlexMode.Fill })
	UITheme.raiseOnFocus(input, options.panel or holder)
	local go = track(UITheme.depthButton(row, "Créer", C.accent, {
		Name = "Go",
		LayoutOrder = 3,
		Size = UDim2.fromOffset(108, ROW_H),
		TextSize = 22,
	}))

	local moreButton = track(UITheme.depthButton(scroll, "Plus d'idées", C.steel, {
		Name = "More",
		LayoutOrder = 3,
		Size = UDim2.fromOffset(190, MORE_H),
		TextSize = 19,
	}))

	local moreGrid, moreLayout = nil, nil

	-- les six images et la ligne du dessous tiennent sans défiler dès que la hauteur le permet
	local function fit()
		local k = probe.AbsoluteSize.X / 100
		local w, h = scroll.AbsoluteSize.X, scroll.AbsoluteSize.Y
		if k <= 0 or w <= 0 or h <= 0 then
			return
		end
		w, h = w / k - 22, h / k - 18
		local columns = w < h * 0.8 and 2 or 3
		local rows = #Ideas.MAIN / columns
		local free = h - ROW_H - MORE_H - GAP * (rows + 1)
		mainLayout.CellSize = UDim2.fromOffset(
			math.floor((w - GAP * (columns - 1)) / columns),
			math.clamp(math.floor(free / rows), 128, 230)
		)
		if moreLayout then
			local n = columns == 3 and 5 or 3
			moreLayout.CellSize = UDim2.fromOffset(math.floor((w - GAP * (n - 1)) / n), 118)
		end
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()

	local screen = { first = main:FindFirstChild("Idea_" .. Ideas.MAIN[1].id) }

	function screen.setBusy(on)
		busy = on == true
		input.TextEditable = not busy
		for _, button in ipairs(buttons) do
			if not busy then
				button:SetAttribute("Picked", nil)
			end
			button:SetAttribute("Disabled", busy)
		end
	end

	function screen.message(text)
		note.Text = text or ""
		note.Visible = text ~= nil
		if text then
			scroll.CanvasPosition = Vector2.zero
		end
	end

	function screen.showMore(on)
		if on and not moreGrid then
			moreGrid, moreLayout = grid("MoreIdeas", 4)
			for i, idea in ipairs(Ideas.MORE) do
				track(card(moreGrid, idea, i, true), { id = idea.id })
			end
			fit()
		end
		if moreGrid then
			moreGrid.Visible = on
		end
		moreButton.Text = on and "Moins d'idées" or "Plus d'idées"
	end

	function screen.destroy()
		holder:Destroy()
	end

	moreButton.Activated:Connect(function()
		if busy then
			return
		end
		local on = not (moreGrid and moreGrid.Visible)
		screen.showMore(on)
		if on then
			task.wait() -- la hauteur de la page est connue à l'image suivante
			local y = moreButton.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y
			UITheme.tween(scroll, 0.3, { CanvasPosition = Vector2.new(0, y) })
		end
	end)

	input:GetPropertyChangedSignal("Text"):Connect(function()
		local cut = utf8.len(input.Text) and utf8.offset(input.Text, MAX_IDEA + 1)
		if cut and cut <= #input.Text then
			input.Text = input.Text:sub(1, cut - 1)
		end
	end)
	local function sendText()
		if busy then
			return
		end
		if not input.Text:find("%S") then
			screen.message("Écris ton idée en quelques mots, ou touche une image.")
			return
		end
		screen.message(nil)
		pick({ text = input.Text })
	end
	go.Activated:Connect(sendText)
	input.FocusLost:Connect(function(enter)
		if enter then
			sendText()
		end
	end)

	return screen
end

return CreateScreen

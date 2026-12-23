--!nonstrict
--[[
	DevOSTests — bureau DevOS : registre des applications et gestionnaire de fenêtres.
	Tourne sur un ScreenGui non parenté ; la caméra, le fondu et la barre des tâches se
	vérifient en Play.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local DevOS = ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("DevOS")
local AppRegistry = require(DevOS:WaitForChild("AppRegistry"))
local WindowManager = require(DevOS:WaitForChild("WindowManager"))
local UITheme = require(ReplicatedStorage.AI_CORE_Shared:WaitForChild("UITheme"))
local CreateScreen = require(ReplicatedStorage.AI_CORE_Shared:WaitForChild("CreateScreen"))

local function setup()
	local registry = AppRegistry.new()
	local mounts = {}
	for i, id in ipairs({ "a", "b", "c" }) do
		registry.register({
			id = id,
			title = "App " .. id,
			icon = "game",
			order = i,
			mount = function(container)
				mounts[id] = (mounts[id] or 0) + 1
				local label = Instance.new("TextLabel")
				label.Name = "Body"
				label.Parent = container
			end,
		})
	end
	local gui = Instance.new("ScreenGui")
	local desktop = Instance.new("Frame")
	desktop.Size = UDim2.fromOffset(1280, 672)
	desktop.Parent = gui
	return WindowManager.new(desktop, { registry = registry }), desktop, mounts, registry
end

local function windowCount(desktop)
	local n = 0
	for _, c in ipairs(desktop:GetChildren()) do
		if c:GetAttribute("AIC_AppId") then
			n += 1
		end
	end
	return n
end

return function()
	local T = TestHarness.new("DevOSTests")
	local eq, ok = T.eq, T.ok

	T:test("UITheme.short : montants courts pour les compteurs", function()
		eq(UITheme.short(0), "0")
		eq(UITheme.short(999), "999")
		eq(UITheme.short(9999), "9 999")
		eq(UITheme.short(18600), "18,6K")
		eq(UITheme.short(999999), "999,9K", "jamais arrondi au-dessus")
		eq(UITheme.short(1000000), "1M")
		eq(UITheme.short(2540000000), "2,5B")
	end)

	T:test("UITheme.fitBubble : la bulle suit la longueur du texte", function()
		local label = Instance.new("TextLabel")
		label.Text = "Oui"
		UITheme.fitBubble(label, { textSize = 20, maxWidth = 300 })
		local short = label.Size
		label.Text = "Un message plus long"
		task.wait()
		local long = label.Size
		ok(long.X.Offset > short.X.Offset, "plus large")
		eq(long.Y.Offset, short.Y.Offset, "toujours une ligne")
		label.Text = string.rep("mot ", 60)
		task.wait()
		ok(label.Size.X.Offset <= 302, "largeur plafonnée")
		ok(label.Size.Y.Offset > long.Y.Offset, "passe à la ligne")
		label:Destroy()
	end)

	T:test("UITheme.Moves : chaque icône revient au repos", function()
		for name, move in pairs(UITheme.Moves) do
			for _, t in ipairs({ 0, 1 }) do
				local x, y, rotation, sx, sy = move(t)
				local still = math.abs(x) < 0.01 and math.abs(y) < 0.01 and math.abs(sx - 1) < 0.01
				ok(still and math.abs(sy - 1) < 0.01, name .. " : place et taille à t = " .. t)
				local turn = rotation % 360
				ok(math.min(turn, 360 - turn) < 0.5, name .. " : rotation à t = " .. t)
			end
		end
	end)

	T:test("UITheme.depthButton : grisé puis rendu aussitôt, il reprend sa couleur", function()
		local frame = Instance.new("Frame")
		local color = Color3.fromRGB(200, 60, 20)
		local b = UITheme.depthButton(frame, "Publier", color, {})
		local plate = b:FindFirstChild("Plate", true)
		b:SetAttribute("Disabled", true)
		b.BackgroundColor3 = color:Lerp(Color3.new(), 0.01) -- une animation vers le gris est en cours
		task.wait()
		b:SetAttribute("Disabled", false)
		task.wait(0.4)
		local seen, want = plate.BackgroundColor3, b.BackgroundColor3
		ok(math.abs(seen.R - want.R) + math.abs(seen.G - want.G) + math.abs(seen.B - want.B) < 0.02, tostring(seen))
		frame:Destroy()
	end)

	T:test("WindowManager : open deux fois → une fenêtre", function()
		local wm, desktop, mounts = setup()
		local w1 = wm:open("a")
		local w2 = wm:open("a")
		ok(w1, "fenêtre créée")
		eq(w1, w2, "même fenêtre")
		eq(windowCount(desktop), 1, "une seule fenêtre")
		eq(mounts.a, 1, "monté une seule fois")
		ok(w1:FindFirstChild("Body", true), "contenu de l'app")
		eq(wm:open("inconnue"), nil, "app inconnue")
	end)

	T:test("WindowManager : minimize puis open → visible et devant", function()
		local wm = setup()
		local a = wm:open("a")
		wm:open("b")
		eq(wm:focused(), "b", "b devant")
		wm:minimize("b")
		eq(wm:focused(), "a", "a devant après réduction de b")
		local b = wm:open("b")
		eq(b.Visible, true, "b visible")
		eq(wm:focused(), "b", "b de nouveau devant")
		ok(b.ZIndex > a.ZIndex, "b au-dessus de a")
		wm:close("b")
		eq(wm:focused(), "a", "a devant après fermeture de b")
	end)

	T:test("WindowManager : snapshot/restore rouvre les mêmes apps", function()
		local wm, desktop = setup()
		wm:open("c")
		wm:open("a")
		wm:open("b")
		wm:minimize("b")
		local snap = wm:snapshot()
		eq(#snap, 2, "deux fenêtres visibles")
		eq(snap[2], "a", "a au premier plan")
		wm:close("a")
		wm:close("b")
		wm:close("c")
		eq(windowCount(desktop), 0, "tout fermé")
		wm:restore(snap)
		eq(windowCount(desktop), 2, "deux fenêtres rouvertes")
		eq(wm:focused(), "a", "même app devant")
	end)

	T:test("AppRegistry.list trié par order", function()
		local registry = AppRegistry.new()
		local mount = function() end
		registry.register({ id = "z", title = "Z", icon = "game", order = 3, mount = mount })
		registry.register({ id = "x", title = "X", icon = "game", order = 1, mount = mount })
		registry.register({ id = "y", title = "Y", icon = "game", order = 2, mount = mount })
		local fired = 0
		registry.changed.Event:Connect(function()
			fired += 1
		end)
		registry.register({ id = "w", title = "W", icon = "game", order = 0, mount = mount })
		local ids = {}
		for _, app in ipairs(registry.list()) do
			table.insert(ids, app.id)
		end
		eq(table.concat(ids, ","), "w,x,y,z", "ordre")
		ok(not pcall(registry.register, { id = "bad" }), "app incomplète refusée")
		task.wait() -- les BindableEvent sont différés
		eq(fired, 1, "changed déclenché")
	end)

	T:test("CreateScreen : six images, le reste à la demande, tout se bloque pendant l'envoi", function()
		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromOffset(900, 600)
		local function cards()
			local n = 0
			for _, d in ipairs(frame:GetDescendants()) do
				if d:IsA("GuiButton") and d.Name:sub(1, 5) == "Idea_" then
					n += 1
				end
			end
			return n
		end
		local function find(name)
			return frame:FindFirstChild(name, true)
		end
		local screen = CreateScreen.mount(frame, { onPick = function() end })
		eq(cards(), 6, "les six grandes images")
		ok(find("Surprise"), "Surprends-moi")
		ok(find("More"), "Plus d'idées")
		ok(find("Idea") and find("Idea"):IsA("TextBox"), "champ d'une ligne")
		eq(screen.first, find("Idea_obby"), "première image, pour la manette")
		screen.setBusy(true)
		eq(find("Idea_obby"):GetAttribute("Disabled"), true)
		eq(find("Surprise"):GetAttribute("Disabled"), true)
		screen.showMore(true)
		eq(cards(), 23, "tous les genres")
		eq(find("Idea_quiz"):GetAttribute("Disabled"), true, "bloquée aussi")
		screen.setBusy(false)
		eq(find("Idea_quiz"):GetAttribute("Disabled"), false)
		screen.message("Raté")
		eq(find("Message").Text, "Raté")
		eq(find("Message").Visible, true)
		screen.message(nil)
		eq(find("Message").Visible, false)
		screen.destroy()
		eq(#frame:GetChildren(), 0, "rien ne reste")
		frame:Destroy()
	end)

	return T
end

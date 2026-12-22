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

	return T
end

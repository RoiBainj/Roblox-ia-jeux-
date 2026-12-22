--!nonstrict
--[[
	BackdropTests — fonds animés des fenêtres : chaque scène tourne, reste sous son plafond
	d'éléments et range tout à la fermeture. Le rendu se vérifie en Play.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TestHarness = require(script.Parent.TestHarness)
local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local Backdrop = require(Shared:WaitForChild("Backdrop"))
local UITheme = require(Shared:WaitForChild("UITheme"))

local function run(fx, seconds)
	local alive = true
	for _ = 1, math.floor(seconds * 60 + 0.5) do
		alive = fx:tick(1 / 60)
	end
	return alive
end

return function()
	local T = TestHarness.new("BackdropTests")
	local eq, ok = T.eq, T.ok

	T:test("Chaque ambiance a sa scène, et toutes ses images existent", function()
		for id, look in pairs(Backdrop.Looks) do
			ok(Backdrop.Scenes[id], "scène " .. id)
			for _, name in ipairs(look.icons) do
				ok(UITheme.isLogo(name), id .. " : logo " .. name)
			end
		end
		for name, id in pairs(UITheme.Effects) do
			ok(id:match("^rbxassetid://%d+$"), "image envoyée : " .. name)
		end
	end)

	for id in pairs(Backdrop.Looks) do
		for _, light in ipairs({ false, true }) do
			T:test(
				("Scène %s (%s) : tourne, plafonnée, rangée"):format(id, light and "allégée" or "complète"),
				function()
					local holder = Instance.new("Frame")
					local fx = Backdrop.new(holder, { light = light })
					fx:open(id)
					local most, count = 0, 0
					for _ = 1, 240 do
						ok(fx:tick(1 / 60), "scène ouverte")
						most = math.max(most, #fx.parts)
					end
					count = #fx.root:GetChildren()
					ok(most > 10, "des particules")
					ok(most <= (light and 90 or 210), "plafond de particules : " .. most)
					ok(count < (light and 260 or 480), "éléments créés : " .. count)
					eq(fx.trauma, 0, "la secousse s'éteint")
					eq(fx.level, 1, "fond entièrement affiché")
					fx:celebrate()
					ok(fx.trauma > 0, "récompense ressentie")
					fx:close()
					eq(run(fx, 0.5), false, "fermée")
					eq(#fx.parts, 0, "plus de particules")
					eq(next(fx.els), nil, "plus d'éléments de scène")
					eq(fx.root.Visible, false, "masquée")
					holder:Destroy()
				end
			)
		end
	end

	T:test("Passer d'une scène à l'autre ne garde rien de la précédente", function()
		local holder = Instance.new("Frame")
		local fx = Backdrop.new(holder)
		fx:open("stats")
		run(fx, 0.5)
		ok(fx.els.sun, "soleil de Mes jeux")
		fx:open("boutique")
		run(fx, 0.5)
		eq(fx.els.sun, nil, "soleil retiré")
		ok(fx.els.rays1, "rayons de la Boutique")
		holder:Destroy()
	end)

	T:test("Engrenages : les dents s'emboîtent au point de contact", function()
		local tooth = 2 * math.pi / 9
		for _, direction in ipairs({ 1.22, 1.98, -1.92 }) do
			local first = 0.4
			local second = Backdrop.meshAngle(first, direction)
			-- phase d'une dent, vue du point de contact, sur chaque roue (sens opposés)
			local a = (direction - first) / tooth % 1
			local b = (direction + math.pi - second) / tooth % 1
			local sum = (a + b) % 1
			ok(math.abs(sum - 0.5) < 1e-6, "dent contre creux : " .. sum)
		end
	end)

	T:test("Opacité des particules : nulle au début et à la fin", function()
		eq(Backdrop.fade(0, 1), 0)
		eq(Backdrop.fade(1, 1), 0)
		eq(Backdrop.fade(0.3, 1), 1)
	end)

	return T
end

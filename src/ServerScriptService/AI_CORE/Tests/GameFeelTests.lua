--!nonstrict
-- GameFeelTests — marge de saut et hauteur du son en série (règles pures).

local TestHarness = require(script.Parent.TestHarness)
local GameFeel = require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("GameFeel"))

return function()
	local h = TestHarness.new("GameFeelTests")

	h:test("F1. Juste après le bord, le saut passe encore", function()
		local jump = GameFeel.newJump()
		h.no(jump:step(1, true))
		h.no(jump:step(1.05, false))
		h.ok(jump:request(1.1, false))
		h.no(jump:request(1.11, false), "pas de second saut")
	end)

	h:test("F2. Trop tard après le bord : pas de saut", function()
		local jump = GameFeel.newJump()
		jump:step(1, true)
		h.no(jump:request(1.2, false))
	end)

	h:test("F3. Appui juste avant l'atterrissage : saut à l'arrivée au sol", function()
		local jump = GameFeel.newJump()
		h.no(jump:request(2, false))
		h.ok(jump:step(2.1, true))
		h.no(jump:step(2.12, true), "une seule fois")
	end)

	h:test("F4. Appui trop tôt avant l'atterrissage : oublié", function()
		local jump = GameFeel.newJump()
		jump:request(2, false)
		h.no(jump:step(2.3, true))
	end)

	h:test("F5. Après un saut normal, aucun second saut en l'air", function()
		local jump = GameFeel.newJump()
		jump:step(3, true)
		h.no(jump:request(3.01, true), "au sol, Roblox saute tout seul")
		jump:jumped()
		h.no(jump:step(3.05, false))
		h.no(jump:request(3.08, false))
	end)

	h:test("F6. Son en série : monte puis plafonne", function()
		h.eq(GameFeel.comboPitch(1), 1)
		h.ok(GameFeel.comboPitch(3) > GameFeel.comboPitch(2))
		h.eq(GameFeel.comboPitch(50), 1.6)
	end)

	return h
end

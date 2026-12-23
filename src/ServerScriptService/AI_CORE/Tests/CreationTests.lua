--!nonstrict
-- CreationTests — carte du but, mode Modifier, création en un appui, prochaine étape.

local TestHarness = require(script.Parent.TestHarness)
local TestEnv = require(script.Parent.TestEnv)
local AdventureRuntime = require(script.Parent.Parent.Runtime.AdventureRuntime)
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local Attr, Tags = Constants.PlayerAttr, Constants.Tags

local function fakePlayer(id)
	local attrs = {}
	return {
		UserId = id,
		SetAttribute = function(_, k, v)
			attrs[k] = v
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
	}
end

local function firstTagged(container, tag)
	for _, inst in ipairs(container:GetDescendants()) do
		if CollectionService:HasTag(inst, tag) then
			return inst
		end
	end
	return nil
end

local function build(env, player, text)
	local req, err = env.core:Generate(player, text, Constants.Modes.CompleteGame)
	assert(req, err and err.message)
	local container = env.parent:FindFirstChild(env.config.GeneratedContainerName):FindFirstChild(req.id)
	return AdventureRuntime.GetController(container), container
end

local OBBY = "Un obby de lave avec 12 plateformes et 6 pièces, il faut atteindre l'arrivée"

local function withGame(fn)
	TestEnv.with(nil, function(env)
		local ctl, container = build(env, env.player(4001), OBBY)
		fn(ctl, container, fakePlayer(4001), env)
	end)
end

return function()
	local h = TestHarness.new("CreationTests")

	h:test("Carte du but : à l'entrée, le jeu ne peut ni blesser ni compter", function()
		withGame(function(ctl, container, p)
			ctl.enter(p)
			h.ok((p:GetAttribute(Attr.Brief) or 0) > workspace:GetServerTimeNow(), "fin de carte à venir")
			h.ok(#container:GetAttribute("AIC_Title") > 0, "le jeu porte son titre")
			h.eq(p:GetAttribute(Attr.Title), container:GetAttribute("AIC_Title"))
			h.no(ctl.hitHazard(p), "danger")
			h.no(ctl.collect(p, firstTagged(container, Tags.Collectible)), "objet")
			h.no(ctl.takeBonus(p, firstTagged(container, Tags.Bonus)), "étoile")
			h.no(ctl.takePower(p, firstTagged(container, Tags.PowerUp)), "pouvoir")
			h.no(ctl.reachGoal(p), "arrivée")
			h.eq(p:GetAttribute(Attr.Toast), nil, "aucun message par-dessus la carte")
		end)
	end)

	h:test("Carte du but : la fermer lance la partie et le chrono", function()
		withGame(function(ctl, _, p)
			ctl.enter(p)
			ctl.stateOf(p).startedAt -= 50
			h.ok(AdventureRuntime.Ready(p))
			h.eq(p:GetAttribute(Attr.Brief), nil)
			h.ok(math.abs(ctl.stateOf(p).startedAt - workspace:GetServerTimeNow()) < 0.2, "chrono remis à zéro")
			h.ok(ctl.hitHazard(p), "le danger est de retour")
			h.no(AdventureRuntime.Ready(p), "déjà fermée")
		end)
	end)

	h:test("Carte du but : ni chrono ni lave tant qu'elle est ouverte", function()
		TestEnv.with(nil, function(env)
			local ctl = build(
				env,
				env.player(4001),
				"Une tour de 12 plateformes avec de la lave qui monte et un chrono de 90 secondes"
			)
			local p = fakePlayer(9)
			ctl.enter(p)
			h.eq(p:GetAttribute(Attr.RunStart), nil, "chrono")
			h.eq(p:GetAttribute(Attr.Lava), nil, "lave")
			AdventureRuntime.Ready(p)
			h.ok(p:GetAttribute(Attr.RunStart), "chrono lancé")
			h.ok(p:GetAttribute(Attr.Lava), "lave lancée")
		end)
	end)

	h:test("Carte du but : elle se ferme seule, et Rejouer ne la remontre pas", function()
		withGame(function(ctl, _, p)
			ctl.enter(p)
			ctl.update(p)
			h.ok(p:GetAttribute(Attr.Brief), "encore ouverte")
			ctl.stateOf(p).heldUntil = 1
			ctl.update(p)
			h.eq(p:GetAttribute(Attr.Brief), nil)
			h.ok(ctl.hitHazard(p))
			ctl.reset(p)
			h.eq(p:GetAttribute(Attr.Brief), nil)
			h.ok(ctl.hitHazard(p))
		end)
	end)

	h:test("Modifier : le créateur est protégé jusqu'à ce qu'il teste", function()
		withGame(function(ctl, _, p)
			ctl.enter(p)
			h.ok(AdventureRuntime.SetEditing(p, true))
			h.eq(p:GetAttribute(Attr.Editing), true)
			h.eq(p:GetAttribute(Attr.Brief), nil, "la carte se ferme")
			h.no(ctl.hitHazard(p))
			h.no(AdventureRuntime.Ready(p), "Ready ne sort pas du mode Modifier")
			local lives = p:GetAttribute(Attr.Lives)
			ctl.died(p)
			h.eq(p:GetAttribute(Attr.Lives), lives, "une mort ne coûte rien")
			ctl.update(p)
			h.no(ctl.hitHazard(p), "toujours protégé après une mort")
			h.ok(AdventureRuntime.SetEditing(p, false))
			h.eq(p:GetAttribute(Attr.Editing), nil)
			h.ok(ctl.hitHazard(p), "la partie de test commence")
		end)
	end)

	h:test("Modifier : refusé à un visiteur et à qui ne joue pas", function()
		withGame(function(ctl, _, p)
			local visitor = fakePlayer(77)
			ctl.enter(visitor)
			local good, why = AdventureRuntime.SetEditing(visitor, true)
			h.eq(good, false)
			h.ok(type(why) == "string" and #why > 0)
			h.eq(visitor:GetAttribute(Attr.Editing), nil)
			h.ok(visitor:GetAttribute(Attr.Brief), "sa carte reste")
			h.eq((AdventureRuntime.SetEditing(p, true)), false, "hors d'un jeu")
		end)
	end)

	h:test("Modifier : le mode survit à la reconstruction du jeu, pas au départ", function()
		withGame(function(ctl, _, p, env)
			ctl.enter(p)
			h.ok(AdventureRuntime.SetEditing(p, true))
			local again = build(env, env.player(4001), "Une tour de glace de 10 plateformes avec une arrivée")
			h.ok(again ~= ctl, "nouveau jeu")
			again.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), true)
			h.eq(p:GetAttribute(Attr.Brief), nil, "pas de carte")
			h.no(again.hitHazard(p))
			h.ok(AdventureRuntime.LeavePlayer(p))
			again.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), nil, "partir termine la modification")
			h.ok(p:GetAttribute(Attr.Brief))
		end)
	end)

	h:test("Modifier : aller dans le jeu d'un autre termine la modification", function()
		withGame(function(ctl, _, p, env)
			ctl.enter(p)
			AdventureRuntime.SetEditing(p, true)
			local other = build(env, env.player(4002), OBBY)
			other.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), nil)
			ctl.enter(p)
			h.eq(p:GetAttribute(Attr.Editing), nil)
		end)
	end)

	return h
end

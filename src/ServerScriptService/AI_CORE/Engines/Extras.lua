--!nonstrict
--[[
	Extras — bonus posés d'office dans chaque jeu qui a un parcours, après les builders :
	  - 3 étoiles bonus en hauteur, chacune au-dessus d'un trampoline au sol à côté du parcours ;
	  - des pouvoirs (vitesse, aimant, bouclier) sur le bord de certaines plateformes.
	Ce n'est pas une mécanique du plan : les jeux déjà sauvegardés en profitent à leur reconstruction.
	Un terrain peut imposer l'emplacement des trampolines : state.bonusSpots.
	Règles : AdventureRuntime. Élan du trampoline : AI_CORE_Abilities (côté joueur).

	Extras.Apply({ container, state, random }) -> nombre de pièces (remplace celles déjà posées).
	Le container doit être à l'origine, comme pour les builders.
]]

local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local ProgressRules = require(Shared:WaitForChild("ProgressRules"))
local Util = require(script.Parent.Builders._Util)

local Tags = Constants.Tags
local BONUS_COUNT = 3
local SIDE = 11 -- écart latéral des trampolines (une plateforme s'arrête à 5)
local BONUS_HEIGHT = 13

local Extras = {}

local function clearOf(container, position, tag, distance)
	for _, part in ipairs(container:GetChildren()) do
		if part:IsA("BasePart") and CollectionService:HasTag(part, tag) then
			local d = part.Position - position
			if Vector2.new(d.X, d.Z).Magnitude < distance then
				return false
			end
		end
	end
	return true
end

local function ghost(part)
	part.CanCollide = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
end

local function badge(part, text)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Badge"
	gui.Size = UDim2.fromScale(2.6, 2.6)
	gui.StudsOffset = Vector3.new(0, 2.2, 0) -- au-dessus de la boule
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	gui.Parent = part
end

function Extras.Apply(ctx)
	local container, state, random = ctx.container, ctx.state, ctx.random
	for _, inst in ipairs(container:GetChildren()) do
		if inst:GetAttribute("AIC_Mechanic") == "Extras" then
			inst:Destroy()
		end
	end
	local platforms = state.platforms
	if not platforms or #platforms < 3 or not state.groundTop then
		return 0
	end
	local count = 0

	for k = 1, BONUS_COUNT do
		local reserved = state.bonusSpots and state.bonusSpots[k]
		if state.bonusSpots and not reserved then
			continue -- parcours travaillé sans place pour cette étoile
		end
		local base = platforms[math.clamp(math.floor(#platforms * (k - 0.5) / BONUS_COUNT) + 1, 1, #platforms)]
		local side = k % 2 == 0 and -1 or 1
		-- on s'écarte des zones de danger posées au hasard sur les côtés
		local spot = Vector3.new(base.X, state.groundTop + 0.2, side * SIDE)
		for _, shift in ipairs(reserved and {} or { 0, 4, -4, 8, -8 }) do
			local try = spot + Vector3.new(shift, 0, 0)
			if clearOf(container, try, Tags.Hazard, 7) then
				spot = try
				break
			end
		end
		spot = reserved or spot -- le terrain a prévu la place (Builders/_Course)
		local pad = Util.part(
			ctx,
			"Extras",
			"JumpPad_" .. k,
			Vector3.new(5, 0.4, 5),
			spot,
			Color3.fromRGB(180, 90, 255),
			Tags.JumpPad
		)
		ghost(pad)
		local star = Util.part(
			ctx,
			"Extras",
			"Bonus_" .. k,
			Vector3.new(1.8, 1.8, 1.8),
			spot + Vector3.new(0, BONUS_HEIGHT, 0),
			Color3.fromRGB(255, 214, 70),
			Tags.Bonus
		)
		star.Shape = Enum.PartType.Ball
		ghost(star)
		star:SetAttribute("AIC_Index", k)
		badge(star, "⭐")
		count += 2
	end

	local powers = math.clamp(math.floor(#platforms / 3), 1, 4)
	local first = random:NextInteger(1, #ProgressRules.POWER_ORDER)
	for k = 1, powers do
		-- jamais la première plateforme ; ordre tournant : un jeu long offre les trois
		local top = platforms[math.clamp(math.floor(k * #platforms / (powers + 1)) + 1, 2, #platforms)]
		local kind = ProgressRules.POWER_ORDER[(first + k - 2) % #ProgressRules.POWER_ORDER + 1]
		local power = ProgressRules.POWERS[kind]
		local orb = Util.part(
			ctx,
			"Extras",
			"Power_" .. k,
			Vector3.new(1.6, 1.6, 1.6),
			top + Vector3.new(0, 2.2, (k % 2 == 0) and 2.2 or -2.2),
			power.color,
			Tags.PowerUp
		)
		orb.Shape = Enum.PartType.Ball
		ghost(orb)
		orb:SetAttribute("AIC_Index", k)
		orb:SetAttribute("AIC_Kind", kind)
		badge(orb, power.emoji)
		count += 1
	end
	return count
end

return Extras

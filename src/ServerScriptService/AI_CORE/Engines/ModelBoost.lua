--!nonstrict
--[[
	ModelBoost — ce qu'un meilleur modèle IA (CityCatalog.Models) ajoute à un jeu.

	ModelBoost.enrich(plan, analysis, model, registry)
		avant CreateStructure : plus de plateformes et d'objets, carte plus longue, mécaniques en plus.
		Toujours dans les bornes de MechanicRegistry. Ne change jamais une quantité demandée par le
		joueur ni un jeu demandé « court ». Une seule fois par plan (reprise d'une demande).
	ModelBoost.decorate({ container, state, random, tier, theme? }) -> nombre de pièces
		après les builders, jeu à l'origine : bonus surprises et décor des bords.
		Remplace ce qui avait déjà été posé. Le décor n'est jamais solide : il ne bloque personne.
]]

local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))
local ProgressRules = require(Shared:WaitForChild("ProgressRules"))
local Themes = require(script.Parent.Themes)
local Util = require(script.Parent.Builders._Util)

local Tags = Constants.Tags
local ID = "ModelBoost" -- attribut AIC_Mechanic des pièces posées ici
local SURPRISE_SIDE = 20 -- plus loin que les zones de danger (16) et les trampolines d'Extras (11)
local SURPRISE_HEIGHT = 11
local PROPS_PER_LEVEL = 8

-- paramètres multipliés par boost.rich ; gentle : effet adouci (terrain, difficulté) ;
-- harder : laissé tel quel si le joueur a demandé un jeu facile
local GENTLE = 0.25
local RICH = {
	{ id = "Parkour", param = "platformCount" },
	{ id = "Collectibles", param = "count" },
	{ id = "Relief", param = "count", gentle = true },
	{ id = "Maze", param = "size", gentle = true, harder = true },
	{ id = "Enemies", param = "count", gentle = true, harder = true },
	{ id = "Zombies", param = "count", gentle = true, harder = true },
}

local ModelBoost = {}

function ModelBoost.enrich(plan, analysis, model, registry)
	if plan.modelTier then
		return
	end
	plan.modelTier = model.tier
	local boost = model.boost
	analysis = analysis or {}
	if model.tier <= 1 or table.find(analysis.constraints or {}, "Length:Short") then
		return
	end
	plan.paramOverrides = plan.paramOverrides or {}

	local function spec(mechanicId, param)
		local def = table.find(plan.mechanics, mechanicId) and registry:Get(mechanicId)
		return def and def.params[param]
	end
	local function set(mechanicId, param, value, limits)
		value = math.clamp(math.floor(value + 0.5), limits.min or value, limits.max or value)
		plan.paramOverrides[mechanicId] = plan.paramOverrides[mechanicId] or {}
		plan.paramOverrides[mechanicId][param] = value
	end
	-- valeur venant d'une quantité écrite par le joueur (« 6 pièces »)
	local function requested(value, limits)
		for _, quantity in pairs(analysis.quantities or {}) do
			if
				type(quantity) == "number"
				and math.clamp(quantity, limits.min or quantity, limits.max or quantity) == value
			then
				return true
			end
		end
		return false
	end

	local easy = table.find(analysis.constraints or {}, "Difficulty:Easy") ~= nil
	for _, target in ipairs(RICH) do
		local mechanicId, param = target.id, target.param
		local limits = spec(mechanicId, param)
		local factor = target.gentle and 1 + (boost.rich - 1) * GENTLE or boost.rich
		if limits and not (target.harder and easy) then
			local current = (plan.paramOverrides[mechanicId] or {})[param]
			if current == nil or not requested(current, limits) then
				set(mechanicId, param, (current or limits.default) * factor, limits)
			end
		end
	end
	local map = spec("Exploration", "mapSize")
	if map and boost.mapSize then
		local current = (plan.paramOverrides.Exploration or {}).mapSize or map.default
		if current < boost.mapSize then
			set("Exploration", "mapSize", boost.mapSize, map)
		end
	end
	for _, id in ipairs(boost.mechanics or {}) do
		local def = registry:Get(id)
		local fits = def ~= nil
			and def.status == Constants.MechanicStatus.Implemented
			and not table.find(plan.mechanics, id)
		for _, dependency in ipairs(def and def.dependencies or {}) do
			fits = fits and table.find(plan.mechanics, dependency) ~= nil
		end
		if fits then
			table.insert(plan.mechanics, id)
		end
	end
end

-- ------------------------------------------------------------------ décor et surprises

local function ghost(part)
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	return part
end

local function clearOfHazards(container, position)
	for _, part in ipairs(container:GetChildren()) do
		if part:IsA("BasePart") and CollectionService:HasTag(part, Tags.Hazard) then
			local d = part.Position - position
			if Vector2.new(d.X, d.Z).Magnitude < 7 then
				return false
			end
		end
	end
	return true
end

local function surpriseOrb(ctx, k, index, position)
	local kind = ProgressRules.POWER_ORDER[ctx.random:NextInteger(1, #ProgressRules.POWER_ORDER)]
	local orb = Util.part(
		ctx,
		ID,
		"Surprise_" .. k,
		Vector3.new(2, 2, 2),
		position,
		ProgressRules.POWERS[kind].color,
		Tags.PowerUp
	)
	orb.Shape = Enum.PartType.Ball
	orb.Material = Enum.Material.Neon
	orb.CanCollide = false
	orb.CastShadow = false
	orb:SetAttribute("AIC_Index", index)
	orb:SetAttribute("AIC_Kind", kind)
end

-- endroits où le joueur passe, selon le terrain (nil : parcours en ligne droite, voir surprises)
local function reachableSpots(container, state)
	local spots = {}
	if state.platforms then
		if not state.bonusSpots then
			return nil
		end
		for i = 2, #state.platforms do
			table.insert(spots, state.platforms[i] + Vector3.new(0, 2.2, 0))
		end
	elseif state.itemSpots then
		table.move(state.itemSpots, 1, #state.itemSpots, 1, spots)
	elseif state.track then
		for _, spot in ipairs(state.enemySpots or {}) do
			table.insert(spots, spot + Vector3.new(0, 2.4, 0))
		end
		for _, part in ipairs(container:GetChildren()) do -- piste chargée : aussi sur les portes
			if part:IsA("BasePart") and CollectionService:HasTag(part, Tags.Checkpoint) then
				table.insert(spots, part.Position + Vector3.new(0, 2.4, 0))
			end
		end
	else
		for i = 1, 12 do -- terrain ouvert : un cercle autour du centre
			local a = i / 12 * 2 * math.pi
			local r = state.mapSize * 0.28
			table.insert(spots, Vector3.new(math.cos(a) * r, state.groundTop + 2.4, math.sin(a) * r))
		end
	end
	return spots
end

-- place libre : rien d'autre à ramasser, ni danger, ni mur ou abri à cet endroit
local function isFree(container, position)
	for _, part in ipairs(container:GetChildren()) do
		if part:IsA("BasePart") and part.Name ~= "Ground" and part:GetAttribute("AIC_Mechanic") ~= "Scenery" then
			local tagged = CollectionService:HasTag(part, Tags.Collectible)
				or CollectionService:HasTag(part, Tags.PowerUp)
				or CollectionService:HasTag(part, Tags.Bonus)
			if tagged and (part.Position - position).Magnitude < 4 then
				return false
			end
			local hazard = CollectionService:HasTag(part, Tags.Hazard)
			if part.CanCollide or hazard then
				local p = part.CFrame:PointToObjectSpace(position)
				local half = part.Size / 2 + Vector3.one * (hazard and 2 or 1)
				if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
					return false
				end
			end
		end
	end
	return true
end

local function surprises(ctx, count)
	local container, state = ctx.container, ctx.state
	if not state.startX or not state.groundTop then
		return 0
	end
	-- numéros à la suite des pouvoirs déjà posés : chaque joueur ramasse les siens
	local index = 0
	for _, part in ipairs(container:GetChildren()) do
		if CollectionService:HasTag(part, Tags.PowerUp) then
			index = math.max(index, part:GetAttribute("AIC_Index") or 0)
		end
	end
	local made = 0
	local spots = reachableSpots(container, state)
	if spots then
		-- parcours : réparties du départ à l'arrivée ; ailleurs : au hasard
		if not state.platforms then
			Util.shuffle(spots, ctx.random)
		end
		for k = 1, count do
			local first = state.platforms and math.floor(#spots * k / (count + 1)) or 0
			for i = 1, 2 * #spots do
				-- tout est pris : au deuxième tour, au-dessus (à portée d'un saut)
				local lift = i > #spots and 4.2 or 0
				local spot = spots[(first + i - 1) % #spots + 1] + Vector3.new(0, lift, 0)
				if isFree(container, spot) then
					index += 1
					surpriseOrb(ctx, k, index, spot)
					made += 1
					break
				end
			end
		end
		return made
	end
	for k = 1, count do
		local x = state.startX + (state.endX - state.startX) * k / (count + 1)
		local spot = Vector3.new(x, state.groundTop + 0.2, (k % 2 == 0 and 1 or -1) * SURPRISE_SIDE)
		if clearOfHazards(container, spot) then
			local pad = Util.part(
				ctx,
				ID,
				"SurprisePad_" .. k,
				Vector3.new(5, 0.4, 5),
				spot,
				Color3.fromRGB(180, 90, 255),
				Tags.JumpPad
			)
			pad.Material = Enum.Material.Neon
			pad.CanCollide = false
			pad.CastShadow = false
			index += 1
			surpriseOrb(ctx, k, index, spot + Vector3.new(0, SURPRISE_HEIGHT, 0))
			made += 2
		end
	end
	return made
end

-- silhouettes par décor : tronc + feuillage, sucettes, ou cristaux
local SHAPES = { Ice = "crystal", Lava = "crystal", Space = "crystal", Candy = "lollipop" }

local function prop(ctx, name, x, z, top, look)
	local h = ctx.random:NextInteger(6, 12)
	local shape = SHAPES[ctx.theme] or "tree"
	if shape == "crystal" then
		local c = ghost(Util.part(ctx, ID, name, Vector3.new(2, h, 2), Vector3.new(x, top + h / 2 - 0.5, z), look.glow))
		c.Material = Enum.Material.Neon
		c.Transparency = 0.25
		c.CFrame *= CFrame.Angles(math.rad(ctx.random:NextInteger(-14, 14)), math.rad(45), 0)
		return 1
	end
	local trunk =
		ghost(Util.part(ctx, ID, name .. "_Trunk", Vector3.new(1, h, 1), Vector3.new(x, top + h / 2, z), look.trunk))
	trunk.Material = Enum.Material.SmoothPlastic
	local size = shape == "lollipop" and 4 or ctx.random:NextInteger(5, 7)
	local crown = ghost(
		Util.part(ctx, ID, name .. "_Crown", Vector3.new(size, size, size), Vector3.new(x, top + h, z), look.crown)
	)
	crown.Shape = Enum.PartType.Ball
	crown.Material = shape == "lollipop" and Enum.Material.SmoothPlastic or Enum.Material.Grass
	return 2
end

local function scenery(ctx, level)
	local ground = ctx.container:FindFirstChild("Ground")
	if level <= 0 or not ground then
		return 0
	end
	local theme = Themes.Get(ctx.theme)
	local look = {
		glow = theme and theme.Goal[1] or Color3.fromRGB(120, 230, 160),
		trunk = ctx.theme == "Candy" and Color3.new(1, 1, 1) or Color3.fromRGB(105, 78, 56),
		crown = ctx.theme == "Candy" and Color3.fromRGB(255, 120, 180)
			or ctx.theme == "Night" and Color3.fromRGB(38, 84, 74)
			or Color3.fromRGB(74, 150, 70),
	}
	local top = ground.Position.Y + ground.Size.Y / 2
	local halfX, halfZ = ground.Size.X / 2 - 5, ground.Size.Z / 2 - 5
	local made = 0
	-- deux rangées le long des bords, avec un peu de hasard
	local perSide = PROPS_PER_LEVEL * level / 2
	for i = 1, perSide do
		for _, side in ipairs({ -1, 1 }) do
			local x = -halfX + (i - 0.5) * 2 * halfX / perSide + ctx.random:NextNumber(-1.5, 1.5)
			local z = side * (halfZ + 2 - ctx.random:NextNumber(0, 2)) -- bordure : hors des terrains
			made += prop(ctx, ("Decor_%d_%s"):format(i, side < 0 and "a" or "b"), x, z, top, look)
		end
	end
	if level >= 3 then -- portique lumineux au-dessus du départ et de l'arrivée
		for k, x in ipairs({ -halfX + 6, halfX - 6 }) do
			for _, z in ipairs({ -9, 9 }) do
				local pillar = ghost(
					Util.part(ctx, ID, "Gate_" .. k, Vector3.new(1.4, 18, 1.4), Vector3.new(x, top + 9, z), look.glow)
				)
				pillar.Material = Enum.Material.Neon
			end
			local beam = ghost(
				Util.part(ctx, ID, "Gate_" .. k, Vector3.new(1.4, 1.4, 19.4), Vector3.new(x, top + 18, 0), look.glow)
			)
			beam.Material = Enum.Material.Neon
			local light = Instance.new("PointLight")
			light.Color = look.glow
			light.Range = 24
			light.Parent = beam
			made += 3
		end
	end
	if level >= 4 then -- anneau d'éclats flottant au-dessus du jeu
		for i = 1, 16 do
			local a = i / 16 * 2 * math.pi
			local shard = ghost(
				Util.part(
					ctx,
					ID,
					"Shard_" .. i,
					Vector3.new(1.6, 5, 1.6),
					Vector3.new(math.cos(a) * halfX * 0.8, top + 34 + (i % 3) * 3, math.sin(a) * halfZ * 0.8),
					look.glow
				)
			)
			shard.Material = Enum.Material.Neon
			shard.CFrame *= CFrame.Angles(math.rad(20), a, math.rad(20))
			made += 1
		end
	end
	return made
end

function ModelBoost.decorate(ctx)
	for _, inst in ipairs(ctx.container:GetChildren()) do
		if inst:GetAttribute("AIC_Mechanic") == ID then
			inst:Destroy()
		end
	end
	local model = Catalog.Models[ctx.tier or 1] -- anciens jeux : pas de modèle, donc Pixie
	if not model then
		return 0
	end
	return surprises(ctx, model.boost.surprises) + scenery(ctx, model.boost.decor)
end

return ModelBoost

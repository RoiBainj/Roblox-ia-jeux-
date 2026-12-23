--!nonstrict
--[[
	_Board — aide commune aux terrains qui occupent toute la carte (couleurs, quiz, football...).
	Leurs dimensions sont fixes, centrées sur l'origine : la recette impose la taille de la carte.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Util = require(script.Parent._Util)

local Board = {}

Board.STONE = Color3.fromRGB(105, 110, 130)

-- terrain réservé : les autres builders n'y posent rien. items : où poser des objets.
function Board.claim(ctx, items)
	ctx.state.board = true
	ctx.state.itemSpots = items
end

-- le jeu a son propre but (règle dans Runtime/Modes)
function Board.objective(ctx)
	ctx.container:SetAttribute("AIC_HasObjective", true)
end

-- maker(ctx, id) -> part(nom, taille, position, couleur, rôle?, tag?)
function Board.maker(ctx, id)
	return function(name, size, position, color, role, tag)
		local p = Util.part(ctx, id, name, size, position, color or Board.STONE, tag)
		if role then
			Util.role(p, role)
		end
		return p
	end
end

-- sol mortel sous un terrain en hauteur
function Board.deadlyFloor(ctx, id)
	local size = ctx.state.mapSize
	local floor = Util.part(
		ctx,
		id,
		"DeadlyFloor",
		Vector3.new(size, 0.5, size),
		Vector3.new(0, ctx.state.groundTop + 0.25, 0),
		Color3.fromRGB(200, 60, 40),
		Constants.Tags.Hazard
	)
	floor.Material = Enum.Material.Neon
	Util.role(floor, "Deadly")
end

-- départ sur le terrain lui-même : la dalle de départ ne doit ni porter ni se voir
function Board.hiddenSpawn(ctx, position, lookAt)
	Util.moveSpawn(ctx, position, lookAt)
	local spawn = ctx.container:FindFirstChildOfClass("SpawnLocation")
	if spawn then
		spawn.Transparency = 1
		spawn.CanCollide, spawn.CanTouch, spawn.CanQuery = false, false, false
	end
end

-- décor ou repère : se voit, ne se touche pas
function Board.ghost(part, material)
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	part.Material = material or part.Material
	return part
end

-- grand texte au-dessus d'une pièce
function Board.label(part, text, height)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Label"
	gui.Size = UDim2.fromScale(12, 4)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height or 6, 0)
	gui.StudsOffset = Vector3.new(0, 0, 2.5) -- devant la pièce, vu de la caméra
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.2
	label.Text = text
	label.Parent = gui
	gui.Parent = part
end

-- quatre murs autour d'un rectangle centré
function Board.fence(part, halfX, halfZ, height, ground)
	for i, sign in ipairs({ -1, 1 }) do
		part(
			"FenceX_" .. i,
			Vector3.new(1.5, height, 2 * halfZ),
			Vector3.new(sign * halfX, ground + height / 2, 0),
			nil,
			"Wall"
		)
		part(
			"FenceZ_" .. i,
			Vector3.new(2 * halfX, height, 1.5),
			Vector3.new(0, ground + height / 2, sign * halfZ),
			nil,
			"Wall"
		)
	end
end

return Board

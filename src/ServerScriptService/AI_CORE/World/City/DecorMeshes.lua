--!nonstrict
--[[
	DecorMeshes — décors modélisés dans Blender (tools/blender/decor_props.py) : arbre feuillu,
	conifère, lampadaire, banc ; lot 2 (decor_props2.py) : bureau, fauteuil, fontaine, buisson
	fleuri, rocher ; lot 3 (decor_props3.py) : comptoir du Market, quai de transport, poubelle.

	Chaque décor est fait de plusieurs pièces (une couleur / un matériau Roblox chacune). Une pièce
	est trouvée, dans l'ordre :
		1. ServerStorage.AI_CORE_Decor.<piece> (MeshPart, ou Model qui en contient une) ;
		2. MODEL_IDS[piece] : asset « Model » envoyé par Open Cloud (tools/roblox/upload_meshes.py),
		   chargé avec InsertService:LoadAsset (le propriétaire du jeu doit posséder l'asset) ;
		3. MESH_IDS[piece] : identifiant de mesh (rbxassetid://…) importé à la main dans Studio.
	S'il manque une seule pièce d'un décor, DecorMeshes.place renvoie nil et l'appelant construit
	l'ancienne version en blocs. Rien ne casse tant que les modèles ne sont pas importés.

	Tailles et centres : assets/meshes/manifest.json, en studs, repère Roblox (Y haut, avant = -Z),
	origine = pied du modèle au sol.

	DecorMeshes.place(parent, kind, cf, scale?) -> Model?
]]

local AssetService = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")

local Kit = require(script.Parent.CityKit)
local P = Kit.Palette

local DecorMeshes = {}

-- Assets « Model » envoyés par Open Cloud (assets/meshes/uploaded.json), nombres.
DecorMeshes.MODEL_IDS = {
	tree_trunk = 98215236943602,
	tree_canopy = 104427039468145,
	pine_trunk = 93300308294962,
	pine_canopy = 114664759062266,
	lamp_body = 137554745649542,
	lamp_glow = 73236421520927,
	bench_slats = 90798902603622,
	bench_frame = 125494830294457,
	bench_glow = 130191331057235,
	desk_body = 105248035009855,
	desk_frame = 109324840185143,
	desk_glow = 119956084567595,
	chair_seat = 96027015299734,
	chair_base = 89925874908176,
	fountain_stone = 126877215803139,
	fountain_water = 76573058833768,
	fountain_glow = 108008116322471,
	bush_leaves = 108047591031266,
	bush_flowers = 104112852147526,
	rock = 140022618292066,
	counter_body = 121209346937278,
	counter_top = 105982820717563,
	counter_glow = 83237136675964,
	hubpad_base = 97906718808997,
	hubpad_glow = 107073127949360,
	bin_body = 102963984444145,
	bin_glow = 118633267848922,
}

-- Meshes importés à la main dans Studio (ex. "rbxassetid://1234567890").
DecorMeshes.MESH_IDS = {
	tree_trunk = "",
	tree_canopy = "",
	pine_trunk = "",
	pine_canopy = "",
	lamp_body = "",
	lamp_glow = "",
	bench_slats = "",
	bench_frame = "",
	bench_glow = "",
	desk_body = "",
	desk_frame = "",
	desk_glow = "",
	chair_seat = "",
	chair_base = "",
	fountain_stone = "",
	fountain_water = "",
	fountain_glow = "",
	bush_leaves = "",
	bush_flowers = "",
	rock = "",
	counter_body = "",
	counter_top = "",
	counter_glow = "",
	hubpad_base = "",
	hubpad_glow = "",
	bin_body = "",
	bin_glow = "",
}

local WOOD = Color3.fromRGB(95, 70, 55)

-- size / center : manifest.json. solid = collision (boîte englobante, peu coûteuse).
local KINDS = {
	Tree = {
		{
			piece = "tree_trunk",
			size = Vector3.new(3.707, 8.5, 2.165),
			center = Vector3.new(0.166, 4.25, -0.132),
			color = WOOD,
			material = Enum.Material.Wood,
			solid = true,
		},
		{
			piece = "tree_canopy",
			size = Vector3.new(10.125, 9.242, 8.877),
			center = Vector3.new(0.058, 11.003, 0.235),
			color = Color3.fromRGB(72, 170, 98),
			material = Enum.Material.SmoothPlastic,
		},
	},
	Pine = {
		{
			piece = "pine_trunk",
			size = Vector3.new(0.9, 5, 0.9),
			center = Vector3.new(0, 2.5, 0),
			color = WOOD,
			material = Enum.Material.Wood,
			solid = true,
		},
		{
			piece = "pine_canopy",
			size = Vector3.new(7.025, 10.55, 6.478),
			center = Vector3.new(0.003, 7.525, 0.034),
			color = Color3.fromRGB(46, 128, 86),
			material = Enum.Material.SmoothPlastic,
		},
	},
	StreetLight = {
		{
			piece = "lamp_body",
			size = Vector3.new(1.725, 16.352, 7.013),
			center = Vector3.new(0, 8.176, -2.644),
			color = P.Metal,
			material = Enum.Material.Metal,
			solid = true,
		},
		{
			piece = "lamp_glow",
			size = Vector3.new(1.24, 10.77, 6.27),
			center = Vector3.new(0, 9.995, -2.665),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
	Bench = {
		{
			piece = "bench_slats",
			size = Vector3.new(6, 1.67, 2.38),
			center = Vector3.new(0, 2.615, 0.22),
			color = Color3.fromRGB(168, 112, 72),
			material = Enum.Material.WoodPlanks,
			solid = true,
		},
		{
			piece = "bench_frame",
			size = Vector3.new(5.32, 3.538, 2.575),
			center = Vector3.new(0, 1.769, 0.252),
			color = P.Metal,
			material = Enum.Material.Metal,
			solid = true,
		},
		{
			piece = "bench_glow",
			size = Vector3.new(4.8, 0.1, 0.1),
			center = Vector3.new(0, 1.62, -0.95),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
	Desk = {
		{
			piece = "desk_body",
			size = Vector3.new(7, 3.2, 3.2),
			center = Vector3.new(0, 2, 0),
			color = P.Dark,
			material = Enum.Material.SmoothPlastic,
		},
		{
			piece = "desk_frame",
			size = Vector3.new(6.5, 3.489, 2.9),
			center = Vector3.new(0, 1.71, 0),
			color = P.MetalLight,
			material = Enum.Material.Metal,
		},
		{
			piece = "desk_glow",
			size = Vector3.new(6.8, 2.9, 0.55),
			center = Vector3.new(0, 2, -1.375),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
	Chair = {
		{
			piece = "chair_seat",
			size = Vector3.new(2.92, 3.168, 3.507),
			center = Vector3.new(0, 3.125, -0.605),
			color = P.Metal,
			material = Enum.Material.Fabric,
			solid = true,
		},
		{
			piece = "chair_base",
			size = Vector3.new(2.74, 2.688, 2.611),
			center = Vector3.new(0, 1.351, 0.022),
			color = P.MetalLight,
			material = Enum.Material.Metal,
		},
	},
	Fountain = {
		{
			piece = "fountain_stone",
			size = Vector3.new(16.3, 3.15, 16.3),
			center = Vector3.new(0, 1.575, 0),
			color = P.Tile,
			material = Enum.Material.Concrete,
		},
		{
			piece = "fountain_water",
			size = Vector3.new(14.52, 2.07, 14.52),
			center = Vector3.new(0, 2.015, 0),
			color = Color3.fromRGB(40, 140, 220),
			material = Enum.Material.Glass,
			transparency = 0.3,
		},
		{
			piece = "fountain_glow",
			size = Vector3.new(15.4, 0.08, 15.4),
			center = Vector3.new(0, 1.34, 0),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
	Bush = {
		{
			piece = "bush_leaves",
			size = Vector3.new(3.772, 2.62, 3.085),
			center = Vector3.new(-0.033, 1.271, -0.224),
			color = Color3.fromRGB(58, 140, 78),
			material = Enum.Material.SmoothPlastic,
		},
		{
			piece = "bush_flowers",
			size = Vector3.new(2.534, 1.529, 2.958),
			center = Vector3.new(-0.027, 1.914, -0.251),
			color = Color3.fromRGB(255, 120, 190),
			material = Enum.Material.SmoothPlastic,
		},
	},
	Rock = {
		{
			piece = "rock",
			size = Vector3.new(3.529, 1.054, 2.35),
			center = Vector3.new(0.03, 0.508, -0.028),
			color = Color3.fromRGB(120, 124, 134),
			material = Enum.Material.Slate,
			solid = true,
		},
	},
	Counter = {
		{
			piece = "counter_body",
			size = Vector3.new(9.133, 3.2, 3.5),
			center = Vector3.new(0, 1.6, 0.45),
			color = Color3.fromRGB(235, 238, 245),
			material = Enum.Material.Marble,
			solid = true,
		},
		{
			piece = "counter_top",
			size = Vector3.new(9.788, 0.28, 4.067),
			center = Vector3.new(0, 3.34, 0.483),
			color = P.Dark,
			material = Enum.Material.Glass,
		},
		{
			piece = "counter_glow",
			size = Vector3.new(8.983, 2.74, 1.656),
			center = Vector3.new(0, 1.77, -0.542),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
	HubPad = {
		{
			piece = "hubpad_base",
			size = Vector3.new(7, 0.46, 7),
			center = Vector3.new(0, 0.23, 0),
			color = Color3.fromRGB(28, 32, 44),
			material = Enum.Material.Metal,
		},
		{
			piece = "hubpad_glow",
			size = Vector3.new(7, 0.28, 7),
			center = Vector3.new(0, 0.34, 0),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
	Bin = {
		{
			piece = "bin_body",
			size = Vector3.new(1.76, 3.15, 1.8),
			center = Vector3.new(0, 1.575, -0.02),
			color = Color3.fromRGB(28, 32, 44),
			material = Enum.Material.Metal,
			solid = true,
		},
		{
			piece = "bin_glow",
			size = Vector3.new(1.8, 0.12, 1.8),
			center = Vector3.new(0, 1.96, 0),
			material = Enum.Material.Neon,
			tint = true,
		},
	},
}
DecorMeshes.KINDS = KINDS

-- Position de la lentille du lampadaire (pour la SpotLight), repère du modèle.
DecorMeshes.LAMP_LENS = Vector3.new(0, 15.3, -4.6)

local templates = {} -- piece -> MeshPart | false

local function findStored(piece)
	local folder = ServerStorage:FindFirstChild("AI_CORE_Decor")
	local inst = folder and folder:FindFirstChild(piece)
	if inst and inst:IsA("Model") then
		inst = inst:FindFirstChildWhichIsA("MeshPart", true)
	end
	return inst and inst:IsA("MeshPart") and inst or nil
end

local function template(piece)
	local cached = templates[piece]
	if cached ~= nil then
		return cached or nil
	end
	local found = findStored(piece)
	local modelId = DecorMeshes.MODEL_IDS[piece]
	if not found and modelId and modelId > 0 then
		local ok, result = pcall(InsertService.LoadAsset, InsertService, modelId)
		if ok then
			found = result:FindFirstChildWhichIsA("MeshPart", true)
		else
			warn(("[AI_CORE] DecorMeshes : asset %d (%s) non chargé : %s"):format(modelId, piece, tostring(result)))
		end
	end
	if not found then
		local id = DecorMeshes.MESH_IDS[piece]
		if id and id ~= "" then
			local ok, result = pcall(function()
				-- la fidélité ne s'écrit qu'ici (propriétés en lecture seule pour les scripts)
				return AssetService:CreateMeshPartAsync(id, {
					CollisionFidelity = Enum.CollisionFidelity.Box,
					RenderFidelity = Enum.RenderFidelity.Automatic,
				})
			end)
			if ok then
				found = result
			else
				warn(("[AI_CORE] DecorMeshes : %s introuvable (%s), décor en blocs"):format(piece, tostring(result)))
			end
		end
	end
	templates[piece] = found or false
	return found
end

-- Vrai si toutes les pièces du décor sont disponibles.
function DecorMeshes.available(kind)
	local spec = KINDS[kind]
	if not spec then
		return false
	end
	for _, item in ipairs(spec) do
		if not template(item.piece) then
			return false
		end
	end
	return true
end

-- Pose le décor `kind` : `cf` = pied au sol, avant = -Z. `tint` colore les néons.
function DecorMeshes.place(parent, kind, cf, scale, tint)
	if not DecorMeshes.available(kind) then
		return nil
	end
	scale = scale or 1
	local m = Kit.model(parent, kind)
	for _, item in ipairs(KINDS[kind]) do
		local p = template(item.piece):Clone()
		p.Name = item.piece
		p.Anchored = true
		p.Size = item.size * scale
		p.CFrame = cf * CFrame.new(item.center * scale)
		p.Material = item.material
		p.Color = item.tint and (tint or P.Cyan) or item.color
		p.CanCollide = item.solid == true
		p.CanTouch = false
		p.CanQuery = item.solid == true
		p.Transparency = item.transparency or 0
		p.CastShadow = item.material ~= Enum.Material.Neon and not item.transparency
		p.Parent = m
	end
	return m
end

return DecorMeshes

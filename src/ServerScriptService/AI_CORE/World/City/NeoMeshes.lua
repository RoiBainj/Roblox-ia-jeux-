--!nonstrict
--[[
	NeoMeshes — pièces « Lotus » de la ville (tour, pétales, couronnes, arbres, véhicules…).

	Les maillages sortent de tools/blender/neo_city.py et sont chargés avec InsertService:LoadAsset ;
	identifiants et dimensions sont dans NeoMeshData (généré). La fin du nom d'une pièce donne sa
	matière (LOOKS). Toutes les pièces sont décoratives : ni collision ni requête, les collisions
	restent aux blocs simples posés par les constructeurs.

	NeoMeshes.preload(timeout?)        charge tous les décors en parallèle (une seule fois)
	NeoMeshes.available(kind)          -> bool
	NeoMeshes.place(parent, kind, cf, { scale?, tint? = { [matière] = Color3 }, name?, shadow?, only? })
	                                   -> Model, ou nil si le décor manque (l'appelant pose ses blocs)
	NeoMeshes.export(parent, kinds)    copie des gabarits pour les clients (ReplicatedStorage)
]]

local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")

local Data = require(script.Parent.NeoMeshData)

local NeoMeshes = {}

-- L'import FBX tourne chaque maillage d'un demi-tour autour de la verticale (mesuré sur les sommets) :
-- sans cette rotation, les pièces d'un même modèle se montent à l'envers les unes par rapport aux autres.
local IMPORT = CFrame.Angles(0, math.pi, 0)

local M = Enum.Material
local rgb = Color3.fromRGB
-- couleur, matière, transparence, réflexion, ombre portée, étiquette d'animation
local LOOKS = {
	white = { rgb(212, 216, 226), M.SmoothPlastic, 0, 0.05, true },
	body = { rgb(220, 224, 233), M.SmoothPlastic, 0, 0.14, true },
	glass = { rgb(78, 118, 156), M.Glass, 0.22, 0.35, true },
	win = { rgb(255, 214, 160), M.Neon, 0, 0, false, "AIC_NightWindow" },
	win2 = { rgb(196, 226, 255), M.Neon, 0, 0, false, "AIC_NightWindow" },
	glow = { rgb(96, 208, 255), M.Neon, 0, 0, false, "AIC_NightGlow" },
	rear = { rgb(255, 70, 80), M.Neon, 0, 0, false },
	green = { rgb(98, 146, 62), M.Plaster, 0, 0, false },
	leaves = { rgb(112, 158, 66), M.Plaster, 0, 0, true },
	petals = { rgb(255, 255, 255), M.SmoothPlastic, 0, 0, false },
	trunk = { rgb(126, 92, 66), M.Wood, 0, 0, true },
	wood = { rgb(176, 128, 88), M.WoodPlanks, 0, 0, false },
	metal = { rgb(150, 160, 178), M.Metal, 0, 0.1, true },
	dark = { rgb(34, 38, 50), M.SmoothPlastic, 0, 0.1, false },
	holo = { rgb(90, 180, 255), M.ForceField, 0, 0, false },
	rock = { rgb(214, 214, 224), M.Rock, 0, 0, false },
	-- intérieur des studios : neon prend la couleur du studio, beam garde ses couleurs de sommets
	copper = { rgb(204, 124, 84), M.Metal, 0, 0.15, false },
	screen = { rgb(12, 16, 28), M.SmoothPlastic, 0, 0.12, false },
	crystal = { rgb(170, 214, 255), M.SmoothPlastic, 0, 0.3, false },
	clear = { rgb(206, 230, 250), M.SmoothPlastic, 0.74, 0.12, false }, -- pas Glass : il masquerait les autres pièces transparentes
	fabric = { rgb(74, 80, 104), M.Fabric, 0, 0, false },
	neon = { rgb(96, 208, 255), M.Neon, 0, 0, false },
	beam = { rgb(255, 255, 255), M.Neon, 0, 0, false },
}
NeoMeshes.LOOKS = LOOKS

local templates = {} -- [kind] = { [pièce] = MeshPart } ou false si le chargement a échoué
local loading = {} -- [kind] = vrai pendant le chargement
local container -- gabarits hors du monde

local function suffix(piece)
	return piece:match("_(%w+)$")
end

local function dress(part, piece, spec)
	local look = LOOKS[suffix(piece)] or LOOKS.white
	part.Name = piece
	part.Size = spec.size
	part.Color, part.Material = look[1], look[2]
	part.Transparency, part.Reflectance = look[3], look[4]
	part.CastShadow = look[5]
	part.Anchored = true
	part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
	if look[6] then
		CollectionService:AddTag(part, look[6])
	end
end

local function load(kind)
	if templates[kind] ~= nil or loading[kind] then
		return
	end
	loading[kind] = true
	local info = Data[kind]
	local found = {}
	local complete = info ~= nil and info.id > 0
	if complete then
		local ok, asset = pcall(InsertService.LoadAsset, InsertService, info.id)
		if ok then
			for _, d in ipairs(asset:GetDescendants()) do
				if d:IsA("MeshPart") and info.pieces[d.Name] then
					found[d.Name] = d
				end
			end
			for piece, spec in pairs(info.pieces) do
				local part = found[piece]
				if part then
					part:ClearAllChildren()
					dress(part, piece, spec)
					part.Parent = container
				else
					complete = false
				end
			end
			asset:Destroy()
		else
			complete = false
			warn(("[NeoMeshes] %s indisponible, version en blocs utilisée : %s"):format(kind, tostring(asset)))
		end
	end
	templates[kind] = complete and found or false
	loading[kind] = nil
end

function NeoMeshes.preload(timeout)
	container = container or Instance.new("Folder")
	for kind in pairs(Data) do
		if templates[kind] == nil and not loading[kind] then
			task.spawn(load, kind)
		end
	end
	local deadline = os.clock() + (timeout or 20)
	while next(loading) and os.clock() < deadline do
		task.wait()
	end
end

function NeoMeshes.available(kind)
	if templates[kind] == nil then
		NeoMeshes.preload()
	end
	return type(templates[kind]) == "table"
end

function NeoMeshes.place(parent, kind, cf, opts)
	if not NeoMeshes.available(kind) then
		return nil
	end
	opts = opts or {}
	local scale = opts.scale or 1
	local model = Instance.new("Model")
	model.Name = opts.name or kind
	for piece, template in pairs(templates[kind]) do
		local look = suffix(piece)
		if not opts.only or opts.only[look] then
			local spec = Data[kind].pieces[piece]
			local part = template:Clone()
			part.Size = spec.size * scale
			part.CFrame = cf * CFrame.new(spec.center * scale) * IMPORT
			if opts.tint and opts.tint[look] then
				part.Color = opts.tint[look]
			end
			if opts.shadow == false then
				part.CastShadow = false
			end
			part.Parent = model
		end
	end
	model.WorldPivot = cf
	model.Parent = parent
	return model
end

function NeoMeshes.export(parent, kinds)
	local folder = Instance.new("Folder")
	folder.Name = "AI_CORE_Neo"
	for _, kind in ipairs(kinds) do
		NeoMeshes.place(folder, kind, CFrame.identity)
	end
	folder.Parent = parent
	return folder
end

return NeoMeshes

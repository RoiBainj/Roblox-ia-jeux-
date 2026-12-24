--!nonstrict
--[[
	GearModels — le modèle 3D de chaque article de matériel, et le poste de travail complet.

	Les pièces viennent des gabarits Blender (ReplicatedStorage.AI_CORE_Neo, voir NeoMeshes) ; un
	gabarit absent est remplacé par quelques blocs, jamais une erreur. Rien ne collisionne.

		GearModels.place(parent, kind, cf, accent, templates, opts?) -> Model
			opts : { scale, skip = { [matière] = true }, name }
		GearModels.build(itemId, accent, templates)  -> Model   article seul, pivot au pied
		GearModels.desk(gear, accent, templates, simple?) -> Model   poste complet, enfants nommés par article
		                                                       simple : petits objets en blocs (téléphone)
		GearModels.deskSpot(itemId) -> CFrame                   où se trouve l'article (repère du bureau)
		GearModels.ghost(model, color, price?, at?)             change un modèle en hologramme
]]

local Shared = script.Parent
local StudioGear = require(Shared:WaitForChild("StudioGear"))
local Catalog = require(Shared:WaitForChild("CityCatalog"))

local M = Enum.Material
local rgb = Color3.fromRGB
local WHITE, DARK, METAL = rgb(212, 216, 226), rgb(20, 24, 36), rgb(150, 160, 178)

local GearModels = {}

-- Secours en blocs : { taille, centre, couleur ou "accent" }
local V = Vector3.new
local BLOCKS = {
	GearScreen = { { V(2.9, 1.75, 0.15), V(0, 1.72, 0), DARK }, { V(2.4, 1.2, 0.05), V(0, 1.75, -0.1), "accent" } },
	GearScreen4K = { { V(5.4, 2.3, 0.15), V(0, 2, 0), DARK }, { V(4.8, 1.7, 0.05), V(0, 2, -0.1), "accent" } },
	GearMouse = { { V(1.5, 0.05, 1.2), V(0, 0.03, 0), "accent" }, { V(0.4, 0.25, 0.7), V(0, 0.15, 0), WHITE } },
	GearKeyboard = { { V(2.7, 0.15, 1), V(0, 0.08, 0), "accent" }, { V(2.5, 0.12, 0.85), V(0, 0.2, 0), WHITE } },
	GearCooling = {
		{ V(0.12, 1, 0.12), V(-0.55, 1.2, -0.6), "accent" },
		{ V(0.12, 1, 0.12), V(0.55, 1.2, -0.6), "accent" },
	},
	GearCoolingTank = { { V(3.4, 0.9, 3.4), V(0, 0.45, 0), WHITE }, { V(2.2, 7.4, 2.2), V(0, 4.6, 0), "accent" } },
	GearCPU = { { V(0.4, 0.4, 0.5), V(0, 1.7, 0.1), rgb(170, 214, 255) } },
	GearCPUColumn = { { V(3.4, 0.9, 3.4), V(0, 0.45, 0), WHITE }, { V(1.5, 6, 1.5), V(0, 4, 0), rgb(170, 214, 255) } },
	GearGPU = { { V(1.24, 0.58, 0.2), V(0, 1, -0.35), DARK }, { V(1, 0.1, 0.05), V(0, 1, -0.5), "accent" } },
	GearServer = { { V(3.4, 7.6, 2.2), V(0, 3.8, 0.1), DARK }, { V(2.6, 6.4, 0.1), V(0, 3.8, -1.05), "accent" } },
	StudioDesk = { { V(7, 0.25, 3.2), V(0, 3.48, 0), WHITE }, { V(6, 3.3, 0.2), V(0, 1.7, 1), METAL } },
	StudioChair = { { V(2, 1.8, 1.9), V(0, 0.95, 0), METAL }, { V(2, 2.8, 0.3), V(0, 3.2, 1.1), METAL } },
}
for tier = 1, 5 do
	local h = 2.7 + tier * 0.3
	BLOCKS["GearPC" .. tier] = {
		{ V(1.8, h, 2.4), V(0, h / 2, 0), WHITE },
		{ V(1.2, h * 0.6, 0.05), V(0, h / 2, -1.22), "accent" },
	}
end

-- [article] = { version seule, version dans la tour si elle diffère }
local KINDS = {
	ProMouse = { "GearMouse" },
	MechKeyboard = { "GearKeyboard" },
	Monitor4K = { "GearScreen4K" },
	LiquidCooling = { "GearCoolingTank", "GearCooling" },
	CPUQuantum = { "GearCPUColumn", "GearCPU" },
	GPUNova = { "GearGPU" },
	ServerRack = { "GearServer" },
}
for tier = 1, StudioGear.MAX_PC do
	KINDS[StudioGear.pcId(tier)] = { "GearPC" .. tier }
end

local function frozen(p)
	p.Anchored = true
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	return p
end
GearModels.frozen = frozen

function GearModels.place(parent, kind, cf, accent, templates, opts)
	opts = opts or {}
	local scale = opts.scale or 1
	local model = Instance.new("Model")
	model.Name = opts.name or kind
	local source = templates and templates:FindFirstChild(kind)
	if source then
		for _, src in ipairs(source:GetChildren()) do
			local look = string.match(src.Name, "_(%w+)$")
			if src:IsA("BasePart") and not (opts.skip and opts.skip[look]) then
				local p = frozen(src:Clone())
				p.Size = src.Size * scale
				p.CFrame = cf * (src.CFrame.Rotation + src.CFrame.Position * scale)
				if look == "neon" then
					p.Color = accent
				end
				p.Parent = model
			end
		end
	else
		for _, b in ipairs(BLOCKS[kind] or { { V(2, 2, 2), V(0, 1, 0), "accent" } }) do
			local p = frozen(Instance.new("Part"))
			p.Name = kind
			p.Size = b[1] * scale
			p.CFrame = cf * CFrame.new(b[2] * scale)
			p.Color = b[3] == "accent" and accent or b[3]
			p.Material = b[3] == "accent" and M.Neon or M.SmoothPlastic
			p.Parent = model
		end
	end
	model.WorldPivot = cf
	model.Parent = parent
	return model
end

function GearModels.build(itemId, accent, templates)
	local kinds = KINDS[itemId]
	return GearModels.place(nil, kinds and kinds[1] or "", CFrame.identity, accent, templates, { name = itemId })
end

-- ------------------------------------------------------------------ poste complet (repère du bureau)

local TOP = 3.6 -- dessus du plateau
local TOWER = CFrame.new(4.7, 0, 0.1) -- posée au sol, au bout du bureau
local SPOTS = {
	ProMouse = CFrame.new(-2.25, TOP, -0.55),
	MechKeyboard = CFrame.new(0, TOP, -0.45),
	Monitor4K = CFrame.new(0, TOP, 0.9),
	ServerRack = CFrame.new(3, TOP, 0.5),
}

function GearModels.deskSpot(itemId)
	return SPOTS[itemId] or TOWER
end

-- Un article à sa place sur le poste : utilisé pour le matériel et pour les hologrammes.
function GearModels.onDesk(parent, itemId, accent, templates)
	local kinds = KINDS[itemId]
	if not kinds then
		return nil
	end
	return GearModels.place(parent, kinds[2] or kinds[1], GearModels.deskSpot(itemId), accent, templates, {
		name = itemId,
		scale = itemId == "ServerRack" and 0.25 or 1,
	})
end

-- Écrans du niveau : { x, rangée, angle } ; avec l'écran 4K, ils montent au-dessus de lui.
local WALLS = {
	{ { 0, 0, 0 } },
	{ { -1.5, 0, 4 }, { 1.5, 0, -4 } },
	{ { -2.75, 0, 16 }, { 0, 0, 0 }, { 2.75, 0, -16 } },
	{ { -2.75, 0, 16 }, { 0, 0, 0 }, { 2.75, 0, -16 }, { 0, 1, 0 } },
	{ { -2.75, 0, 16 }, { 0, 0, 0 }, { 2.75, 0, -16 }, { -2.75, 1, 16 }, { 0, 1, 0 }, { 2.75, 1, -16 } },
}

local function screens(model, gear, accent, templates)
	local wide = gear.items.Monitor4K
	if wide then
		GearModels.onDesk(model, "Monitor4K", accent, templates)
	end
	local group = Instance.new("Model")
	group.Name = "Screens"
	for _, s in ipairs(WALLS[wide and gear.pc - 1 or gear.pc] or {}) do
		local row = s[2] + (wide and 1 or 0)
		local x, z = s[1], 0.95 - math.abs(s[1]) * 0.13
		local y = TOP + row * 1.85 + (wide and 0.6 or 0)
		if row > 0 then -- rangée haute : portée par un bras fin, sans son pied
			local arm = frozen(Instance.new("Part"))
			arm.Name = "Arm"
			arm.Size = V(0.12, y + 1.2 - TOP, 0.12)
			arm.CFrame = CFrame.new(x, (TOP + y + 1.2) / 2, z + 0.3)
			arm.Color, arm.Material = METAL, M.Metal
			arm.Parent = group
		end
		GearModels.place(
			group,
			"GearScreen",
			CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(s[3]), 0),
			accent,
			templates,
			{
				skip = row > 0 and { metal = true } or nil,
			}
		)
	end
	group.Parent = model
end

function GearModels.desk(gear, accent, templates, simple)
	local model = Instance.new("Model")
	model.Name = "DeskGear"
	GearModels.place(model, "StudioDesk", CFrame.identity, accent, templates)
	GearModels.place(model, "StudioChair", CFrame.new(0, 0, -3) * CFrame.Angles(0, math.pi, 0), accent, templates)
	screens(model, gear, accent, templates)
	GearModels.onDesk(model, StudioGear.pcId(gear.pc), accent, templates)
	for _, id in ipairs(StudioGear.ITEMS) do
		if gear.items[id] and id ~= "Monitor4K" then
			GearModels.onDesk(model, id, accent, not simple and templates or nil)
		end
	end
	-- souris et clavier de départ : gris et éteints
	for id, size in pairs({ ProMouse = V(0.4, 0.2, 0.65), MechKeyboard = V(2.3, 0.12, 0.8) }) do
		if not gear.items[id] then
			local p = frozen(Instance.new("Part"))
			p.Name = "Basic" .. id
			p.Size = size
			p.CFrame = SPOTS[id] * CFrame.new(0, size.Y / 2, 0)
			p.Color, p.Material = rgb(96, 102, 118), M.SmoothPlastic
			p.Parent = model
		end
	end
	model.WorldPivot = CFrame.identity
	return model
end

-- ------------------------------------------------------------------ hologramme

-- `at` : où poser le prix (monde) ; par défaut juste au-dessus du modèle, déjà en place.
function GearModels.ghost(model, color, price, at)
	local high = -math.huge
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Material = M.ForceField
			p.Color = color
			p.Transparency = 0
			p.Reflectance = 0
			p.CanQuery = true -- cliquable (AI_CORE_StudioInterior)
			high = math.max(high, p.Position.Y + p.Size.Y / 2)
		end
	end
	if price then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Price"
		gui.Size = UDim2.fromScale(2.2, 0.55)
		gui.MaxDistance = 22
		gui.LightInfluence = 0
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = rgb(12, 16, 28)
		label.BackgroundTransparency = 0.25
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Text = price
		label.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.4, 0)
		corner.Parent = label
		local anchor = model:FindFirstChildWhichIsA("BasePart", true)
		local pivot = model:GetPivot().Position
		gui.StudsOffsetWorldSpace = (at or V(pivot.X, high + 0.45, pivot.Z)) - anchor.Position
		gui.Adornee = anchor
		gui.Parent = model
	end
	return model
end

function GearModels.priceOf(itemId)
	local h = Catalog.findHardware(itemId)
	local digits = tostring(h and h.price or 0)
	return string.gsub(string.reverse(string.gsub(string.reverse(digits), "(%d%d%d)", "%1 ")), "^ ", "") .. " DevBux"
end

return GearModels

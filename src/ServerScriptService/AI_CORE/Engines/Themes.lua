--!nonstrict
--[[
	Themes — décors visuels appliqués APRÈS la construction (couleurs et matériaux uniquement).

	Un thème ne change jamais la géométrie ni les règles : les contrôles de jouabilité restent
	valables. Les zones dangereuses gardent une couleur vive et du Neon pour rester lisibles, et
	aucune plateforme ne reçoit un matériau glissant (Ice/Glacier).
	L'ambiance (heure du jour) est appliquée côté CLIENT par le HUD à partir de AIC_Theme :
	le serveur ne modifie pas Lighting.

	API :
		Themes.Detect(constraints) -> themeId?        (première contrainte "Theme:X" reconnue)
		Themes.Get(id) -> theme?    Themes.List() -> { id }
		Themes.Apply(container, id) -> (count) | (nil, message)
]]

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Tags = Constants.Tags

local M = Enum.Material
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- rôle -> { couleur, matériau }
local THEMES = {
	Lava = {
		name = "Volcan",
		Ground = { rgb(45, 35, 35), M.Basalt },
		Platform = { rgb(90, 80, 80), M.Slate },
		Hazard = { rgb(255, 110, 20), M.Neon },
		Collectible = { rgb(255, 220, 80), M.Neon },
		Goal = { rgb(255, 170, 40), M.Neon },
		Checkpoint = { rgb(80, 200, 255), M.Neon }, -- froid : ne pas confondre avec les objets
		Spawn = { rgb(70, 60, 60), M.Slate },
	},
	Ice = {
		name = "Glace",
		Ground = { rgb(235, 245, 255), M.Snow },
		Platform = { rgb(170, 210, 240), M.SmoothPlastic },
		Hazard = { rgb(220, 40, 90), M.Neon },
		Collectible = { rgb(120, 230, 255), M.Neon },
		Goal = { rgb(90, 200, 255), M.Neon },
		Checkpoint = { rgb(150, 120, 255), M.Neon },
		Spawn = { rgb(200, 220, 240), M.SmoothPlastic },
	},
	Jungle = {
		name = "Jungle",
		Ground = { rgb(60, 120, 50), M.Grass },
		Platform = { rgb(120, 85, 55), M.Wood },
		Hazard = { rgb(210, 40, 40), M.Neon },
		Collectible = { rgb(255, 210, 60), M.Neon },
		Goal = { rgb(120, 230, 90), M.Neon },
		Checkpoint = { rgb(80, 170, 255), M.Neon },
		Spawn = { rgb(100, 75, 50), M.WoodPlanks },
	},
	Space = {
		name = "Espace",
		Ground = { rgb(40, 35, 60), M.Slate },
		Platform = { rgb(130, 135, 160), M.DiamondPlate },
		Hazard = { rgb(255, 50, 80), M.Neon },
		Collectible = { rgb(90, 255, 230), M.Neon },
		Goal = { rgb(200, 100, 255), M.Neon },
		Checkpoint = { rgb(80, 170, 255), M.Neon },
		Spawn = { rgb(90, 95, 120), M.Metal },
	},
	Candy = {
		name = "Bonbons",
		Ground = { rgb(255, 205, 225), M.SmoothPlastic },
		Platform = { rgb(170, 230, 255), M.SmoothPlastic },
		Hazard = { rgb(230, 30, 60), M.Neon },
		Collectible = { rgb(255, 240, 120), M.Neon },
		Goal = { rgb(140, 255, 170), M.Neon },
		Checkpoint = { rgb(200, 140, 255), M.Neon },
		Spawn = { rgb(255, 255, 255), M.SmoothPlastic },
	},
	Night = {
		name = "Nuit",
		Ground = { rgb(30, 40, 45), M.Grass },
		Platform = { rgb(60, 70, 90), M.Concrete },
		Hazard = { rgb(255, 40, 40), M.Neon },
		Collectible = { rgb(255, 230, 90), M.Neon },
		Goal = { rgb(90, 255, 140), M.Neon },
		Checkpoint = { rgb(80, 160, 255), M.Neon },
		Spawn = { rgb(80, 90, 110), M.Concrete },
	},
}

local ORDER = { "Lava", "Ice", "Jungle", "Space", "Candy", "Night" }

local Themes = {}

function Themes.List()
	return table.clone(ORDER)
end

function Themes.Get(id)
	return THEMES[id]
end

function Themes.Detect(constraints)
	for _, c in ipairs(constraints or {}) do
		local id = type(c) == "string" and c:match("^Theme:(%w+)$")
		if id and THEMES[id] then
			return id
		end
	end
	return nil
end

local function roleOf(inst)
	if inst:IsA("SpawnLocation") then
		return "Spawn"
	end
	if inst.Name == "Ground" then
		return "Ground"
	end
	if CollectionService:HasTag(inst, Tags.Hazard) then
		return "Hazard"
	elseif CollectionService:HasTag(inst, Tags.Platform) then
		return "Platform"
	elseif CollectionService:HasTag(inst, Tags.Collectible) then
		return "Collectible"
	elseif CollectionService:HasTag(inst, Tags.Goal) then
		return "Goal"
	elseif CollectionService:HasTag(inst, Tags.Checkpoint) then
		return "Checkpoint"
	end
	return nil
end

function Themes.Apply(container, id)
	local theme = THEMES[id]
	if not theme then
		return nil, "thème inconnu : " .. tostring(id)
	end
	local count = 0
	for _, inst in ipairs(container:GetDescendants()) do
		if inst:IsA("BasePart") then
			local role = roleOf(inst)
			local look = role and theme[role]
			if look then
				inst.Color = look[1]
				inst.Material = look[2]
				count += 1
			elseif inst.Name == "GoalBeacon" and theme.Goal then
				-- le repère d'arrivée prend la couleur de l'arrivée du décor, reste lumineux
				inst.Color = theme.Goal[1]
				local light = inst:FindFirstChildWhichIsA("PointLight")
				if light then
					light.Color = theme.Goal[1]
				end
			end
		end
	end
	container:SetAttribute("AIC_Theme", id)
	return count
end

return Themes

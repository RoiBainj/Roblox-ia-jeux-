--!nonstrict
--[[
	CityAtmosphere — éclairage de départ de la ville : heure dorée, ombres réalistes, nuages.

	CityAtmosphere.apply(lighting?, terrain?) : idempotent (réutilise les effets existants par leur
	nom). Appelé par HubManager:Start (pas par Build : les tests ne modifient pas l'éclairage).
	Le cycle jour → nuit et les ambiances des jeux générés sont ensuite joués par chaque client
	(AI_CORE_Sky) à partir des mêmes effets ; l'attribut AIC_CityEpoch de Lighting donne l'instant
	zéro du cycle, donc tous les joueurs voient la même heure.
]]

local CityAtmosphere = {}

CityAtmosphere.CLOCK_TIME = 17.35 -- heure dorée : première image du jeu

local function ensure(parent, className, name)
	local inst = parent:FindFirstChild(name)
	if not inst or not inst:IsA(className) then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = parent
	end
	return inst
end

function CityAtmosphere.apply(lighting, terrain)
	lighting = lighting or game:GetService("Lighting")
	-- LightingStyle (Realistic) et PrioritizeLightingQuality sont dans default.project.json : le moteur
	-- refuse qu'un script de jeu les modifie
	lighting.ClockTime = CityAtmosphere.CLOCK_TIME
	lighting.GeographicLatitude = 28
	lighting.Brightness = 2.3
	lighting.Ambient = Color3.fromRGB(44, 42, 58)
	lighting.OutdoorAmbient = Color3.fromRGB(98, 92, 116)
	lighting.ExposureCompensation = 0.1
	lighting.EnvironmentDiffuseScale = 1
	lighting.EnvironmentSpecularScale = 1
	lighting.ShadowSoftness = 0.2
	lighting.GlobalShadows = true
	lighting:SetAttribute("AIC_CityEpoch", workspace:GetServerTimeNow())

	local sky = ensure(lighting, "Sky", "AIC_Sky")
	sky.SunAngularSize = 8
	sky.MoonAngularSize = 15
	sky.StarCount = 5000

	local atmosphere = ensure(lighting, "Atmosphere", "AIC_Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(214, 190, 190)
	atmosphere.Decay = Color3.fromRGB(120, 92, 140)
	atmosphere.Glare = 0.4
	atmosphere.Haze = 1.5

	local bloom = ensure(lighting, "BloomEffect", "AIC_Bloom")
	bloom.Intensity = 0.55
	bloom.Size = 30
	bloom.Threshold = 1.5

	local rays = ensure(lighting, "SunRaysEffect", "AIC_SunRays")
	rays.Intensity = 0.09
	rays.Spread = 0.8

	local grade = ensure(lighting, "ColorCorrectionEffect", "AIC_ColorGrade")
	grade.Saturation = 0.12
	grade.Contrast = 0.08
	grade.TintColor = Color3.fromRGB(255, 249, 242)

	local clouds = ensure(terrain or workspace.Terrain, "Clouds", "AIC_Clouds")
	clouds.Cover = 0.56
	clouds.Density = 0.5
	clouds.Color = Color3.fromRGB(255, 230, 220)
	return lighting
end

return CityAtmosphere

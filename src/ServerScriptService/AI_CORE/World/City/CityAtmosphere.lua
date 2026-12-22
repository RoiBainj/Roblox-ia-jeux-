--!nonstrict
--[[
	CityAtmosphere — nuit bleutée de campus technologique : ciel nocturne, brume légère, halo
	discret sur les lumières. La lumière ambiante reste haute : les jeux des studios sont construits
	dans la même ville et doivent rester jouables.

	CityAtmosphere.apply(lighting?) : idempotent (réutilise les effets existants par leur nom).
	Appelé par HubManager:Start (pas par Build : les tests ne modifient pas l'éclairage).
	Les thèmes des jeux générés (Night, Space) changent ClockTime côté client puis reviennent à
	cette valeur, lue au démarrage du client.
]]

local CityAtmosphere = {}

CityAtmosphere.CLOCK_TIME = 18.6 -- nuit tombée : ciel bleu nuit (à 21 h le ciel Roblox devient noir)

local function ensure(parent, className, name)
	local inst = parent:FindFirstChild(name)
	if not inst or not inst:IsA(className) then
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = parent
	end
	return inst
end

function CityAtmosphere.apply(lighting)
	lighting = lighting or game:GetService("Lighting")
	lighting.ClockTime = CityAtmosphere.CLOCK_TIME
	lighting.GeographicLatitude = 35
	lighting.Brightness = 3
	lighting.Ambient = Color3.fromRGB(120, 130, 162)
	lighting.OutdoorAmbient = Color3.fromRGB(150, 164, 205)
	lighting.ExposureCompensation = 0.35 -- plateformes des jeux lisibles malgré la nuit
	lighting.EnvironmentDiffuseScale = 0.5
	lighting.EnvironmentSpecularScale = 0.5

	local atmosphere = ensure(lighting, "Atmosphere", "AIC_Atmosphere")
	atmosphere.Density = 0.32
	atmosphere.Offset = 0.2
	atmosphere.Color = Color3.fromRGB(110, 130, 190)
	atmosphere.Decay = Color3.fromRGB(60, 74, 130)
	atmosphere.Glare = 0
	atmosphere.Haze = 1.5

	local bloom = ensure(lighting, "BloomEffect", "AIC_Bloom")
	bloom.Intensity = 0.3
	bloom.Size = 18
	bloom.Threshold = 1.6

	local grade = ensure(lighting, "ColorCorrectionEffect", "AIC_ColorGrade")
	grade.Saturation = 0.05
	grade.Contrast = 0.1
	grade.TintColor = Color3.fromRGB(244, 247, 255)
	return lighting
end

return CityAtmosphere

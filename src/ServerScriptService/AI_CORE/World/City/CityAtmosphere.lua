--!nonstrict
--[[
	CityAtmosphere — ambiance de métropole technologique : coucher de soleil doré, brume légère,
	halo lumineux (Bloom) sur les néons et couleurs légèrement relevées.

	CityAtmosphere.apply(lighting?) : idempotent (réutilise les effets existants par leur nom).
	Appelé par HubManager:Start (pas par Build : les tests ne modifient pas l'éclairage).
	Les thèmes des jeux générés (Night, Space) changent ClockTime côté client puis reviennent à
	cette valeur, lue au démarrage du client.
]]

local CityAtmosphere = {}

CityAtmosphere.CLOCK_TIME = 17.8 -- coucher de soleil : néons visibles, zones de jeux bien éclairées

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
	lighting.Brightness = 2
	lighting.Ambient = Color3.fromRGB(70, 62, 80)
	lighting.OutdoorAmbient = Color3.fromRGB(140, 120, 130)
	lighting.EnvironmentDiffuseScale = 0.6
	lighting.EnvironmentSpecularScale = 0.8

	local atmosphere = ensure(lighting, "Atmosphere", "AIC_Atmosphere")
	atmosphere.Density = 0.25
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(255, 175, 150)
	atmosphere.Decay = Color3.fromRGB(120, 80, 150)
	atmosphere.Glare = 0.6
	atmosphere.Haze = 1.2

	local bloom = ensure(lighting, "BloomEffect", "AIC_Bloom")
	bloom.Intensity = 0.5
	bloom.Size = 24
	bloom.Threshold = 1.4

	local grade = ensure(lighting, "ColorCorrectionEffect", "AIC_ColorGrade")
	grade.Saturation = 0.15
	grade.Contrast = 0.08
	grade.TintColor = Color3.fromRGB(255, 245, 238)
	return lighting
end

return CityAtmosphere

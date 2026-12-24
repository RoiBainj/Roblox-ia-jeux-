--!nonstrict
--[[
	StudioInterior — coque serveur de l'intérieur d'un studio (plan : InteriorLayout).

	Le serveur pose ce qui compte pour jouer : mezzanine, escalier, 7 bureaux avec siège, invite et
	cible de caméra, vitrages, socle central, écran mural, lumières, et un mobilier simple. Ce mobilier
	porte l'attribut AIC_Plain : l'appareil du joueur le cache et met à sa place le thème, les modèles
	Blender et le matériel acheté (InteriorDresser). Les autres studios gardent la version simple.

	StudioInterior.build(model, cf, accent, index, prompts)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.CityKit)
local InteriorLayout = require(ReplicatedStorage:WaitForChild("AI_CORE_Shared"):WaitForChild("InteriorLayout"))

local P = Kit.Palette
local M = Enum.Material
local L = InteriorLayout

local StudioInterior = {}

local LIGHT = Color3.fromRGB(220, 235, 255)

-- caché par l'appareil qui habille ce studio
local function plain(part)
	part:SetAttribute("AIC_Plain", true)
	return part
end

local function workstation(model, cf, accent, deskIndex, index, prompts)
	local main = deskIndex == 1
	local desk = plain(
		Kit.part(
			model,
			main and "Desk" or "Workstation",
			Vector3.new(7, 3, 3.2),
			cf * CFrame.new(0, 1.5, 0),
			P.White,
			M.SmoothPlastic
		)
	)
	desk:SetAttribute("AIC_DeskIndex", deskIndex)
	if main then
		desk:SetAttribute("AIC_Lead", true)
	end
	plain(Kit.neon(desk, "PlainScreen", Vector3.new(3, 1.7, 0.15), cf * CFrame.new(0, 4.6, 0.9), Kit.soft(accent)))
	plain(Kit.deco(desk, "PlainChair", Vector3.new(2, 1.8, 2), cf * CFrame.new(0, 0.95, -3), P.Metal, M.Fabric))
	plain(Kit.deco(desk, "PlainChair", Vector3.new(2, 2.8, 0.3), cf * CFrame.new(0, 3.2, -4.1), P.Metal, M.Fabric))
	-- PC DevOS : siège géré par le serveur (Disabled : on ne s'y assoit pas en marchant dessus)
	-- et zone invisible devant les écrans, que la caméra du bureau DevOS vise
	local seat = Instance.new("Seat")
	seat.Name = "PCSeat"
	seat.Size = Vector3.new(2.4, 0.5, 2.4)
	seat.CFrame = cf * CFrame.new(0, 1.6, -3) * CFrame.Angles(0, math.pi, 0) -- regarde le bureau
	seat.Anchored = true
	seat.CanCollide = false
	seat.Transparency = 1
	seat.Disabled = true
	seat:SetAttribute("AIC_BaseIndex", index)
	seat:SetAttribute("AIC_Main", main)
	seat.Parent = desk
	-- face avant (LookVector) tournée vers le fauteuil
	Kit.deco(desk, "PCScreen", Vector3.new(6.2, 1.9, 0.05), cf * CFrame.new(0, 5.4, 0.75), P.Dark, nil, {
		Transparency = 1,
	})
	prompts[#prompts + 1] = Kit.prompt(desk, "Ouvrir AI CORE", "Poste de travail", {
		AIC_Action = "OpenStudio",
		AIC_BaseIndex = index,
		AIC_Owner = 0,
	}, { name = "StudioPrompt", distance = 9 })
end

local function anchor(model, zone, cf)
	local p = Kit.deco(model, "InteriorAnchor", Vector3.one, cf, P.Dark, nil, { Transparency = 1 })
	p:SetAttribute("AIC_Zone", zone)
end

function StudioInterior.build(model, cf, accent, index, prompts)
	local function at(x, y, z)
		return cf * CFrame.new(x, y, z)
	end
	local glow = Kit.soft(accent)
	local width, mezY, mezZ, back = L.HALF_WIDTH * 2, L.MEZZANINE_Y, L.MEZZANINE_Z, L.BACK

	-- mezzanine, garde-corps et escalier le long du mur gauche
	Kit.part(
		model,
		"Mezzanine",
		Vector3.new(width, 1, back - mezZ),
		at(0, mezY - 0.5, (mezZ + back) / 2),
		P.White,
		M.SmoothPlastic
	)
	Kit.glass(model, "Railing", Vector3.new(48, 3.5, 0.3), at(6, mezY + 1.75, mezZ + 0.2))
	Kit.neon(model, "RailGlow", Vector3.new(48, 0.2, 0.4), at(6, mezY + 3.6, mezZ + 0.2), glow)
	Kit.wedge(
		model,
		"Stairs",
		Vector3.new(7, mezY - L.FLOOR, 19),
		at(-27.5, (mezY + L.FLOOR) / 2, mezZ - 9.5),
		P.MetalLight,
		M.SmoothPlastic
	)

	for i, desk in ipairs(L.DESKS) do
		workstation(model, cf * desk, accent, i, index, prompts)
	end

	-- cœur : socle plein (on ne traverse pas la pièce centrale)
	local r = L.HEART_RADIUS
	plain(Kit.cylinder(model, "HeartBase", r * 1.8, 2, cf * L.HEART * CFrame.new(0, 1, 0), P.White, M.SmoothPlastic))
	-- salle serveur : vitrage côté allée (passage de 6 studs près de l'entrée) et devant
	local s, half = L.SERVER_ROOM, L.SERVER_SIZE / 2
	local x1, z0, z1 = s.X + half.X, s.Z - half.Z, s.Z + half.Z
	local h = half.Y * 2 - 0.4
	local y = L.FLOOR + h / 2
	plain(Kit.glass(model, "ServerWall", Vector3.new(half.X * 2, h, 0.3), at(s.X, y, z0)))
	plain(Kit.glass(model, "ServerWall", Vector3.new(0.3, h, 1.4), at(x1, y, z0 + 0.7)))
	plain(Kit.glass(model, "ServerWall", Vector3.new(0.3, h, z1 - z0 - 7.6), at(x1, y, (z0 + 7.6 + z1) / 2)))

	-- salon de la mezzanine (le détail est posé par l'appareil)
	local lounge = L.LOUNGE
	plain(Kit.part(model, "LoungeSofa", Vector3.new(8, 1.6, 3), cf * lounge * CFrame.new(0, 0.8, 1), P.Steel, M.Fabric))
	plain(
		Kit.part(
			model,
			"LoungeTable",
			Vector3.new(11, 3, 4.6),
			at(L.TABLE.X, mezY + 1.5, L.TABLE.Z),
			P.White,
			M.SmoothPlastic
		)
	)

	-- mur d'écrans de la salle de développement
	local wall = Kit.part(model, "DevScreen", Vector3.new(30, 8, 0.4), cf * L.DEV_SCREEN, P.Dark, M.SmoothPlastic)
	local dev = Kit.board(wall, Enum.NormalId.Front, "SALLE DE DÉVELOPPEMENT", 3, accent, { ppu = 20 })
	dev.lines[1].Text = "Pipeline AI CORE : analyse → plan → construction → tests"
	dev.lines[2].Text = "Ouvre un poste de travail pour créer ou modifier ton jeu."
	dev.lines[3].Text = "Les jeux sont construits dans la zone de jeux derrière le studio."

	anchor(model, "Heart", cf * L.HEART)
	anchor(model, "Server", cf * L.SERVER_ROOM)
	anchor(model, "Trophies", cf * L.TROPHIES)
	anchor(model, "Lounge", cf * L.LOUNGE)

	-- lumière intérieure (2 sources par studio)
	Kit.light(Kit.neon(model, "CeilingPanel", Vector3.new(30, 0.2, 3), at(6, mezY - 1.1, 21), LIGHT), LIGHT, 30, 1.2)
	Kit.light(Kit.neon(model, "CeilingPanel", Vector3.new(30, 0.2, 3), at(4, L.CEILING - 0.2, 22), LIGHT), LIGHT, 26, 1)
end

return StudioInterior

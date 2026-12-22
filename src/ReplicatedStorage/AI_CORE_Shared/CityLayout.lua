--!nonstrict
--[[
	CityLayout — géométrie pure de Developer City (aucune Instance créée).

	Repère : centre de la ville en (0, 0, 0), dessus de l'île à y = 0.
	Angle 0 = nord (-Z), sens horaire vu du dessus. polar(r, a) -> Vector3(r·sin a, y, -r·cos a).

	Anneaux depuis le centre (studs) :
		0 – 92     AI CORE MARKET (bâtiment dodécagonal, 12 entrées alignées sur les 12 studios,
		           6 départements, noyau holographique et quais de transport au centre)
		92 – 130   esplanade du Market
		130 – 226  parcs (entre les allées) et 12 allées radiales Market -> route
		226 – 254  route circulaire (ROAD_RADIUS ± ROAD_WIDTH/2)
		258 – 342  parvis + bâtiment de chaque studio (centre à STUDIO_RADIUS)
		372 – 590  zones de jeux (un carré HubPlotSize aligné sur les axes par studio)
		620        bord de l'île

	Les zones de jeux restent alignées sur les axes : GameBuilder déplace un jeu par translation.
	Avec 12 studios (30°) et HubPlotSize = 160, deux zones voisines sont séparées d'au moins 175 studs
	sur un axe (vérifié par HubTests).
]]

local Layout = {}

Layout.ISLAND_RADIUS = 620
Layout.MARKET_RADIUS = 92 -- apothème du dodécagone (murs extérieurs)
Layout.PLAZA_RADIUS = 130
Layout.ROAD_RADIUS = 240
Layout.ROAD_WIDTH = 28
Layout.SIDEWALK_WIDTH = 8
Layout.STUDIO_RADIUS = 300
Layout.PLOT_RADIUS = 480
Layout.PATH_WIDTH = 14
Layout.MAX_STUDIOS = 12

-- Lot d'un studio (repère local : -Z vers le centre, X vers la droite en regardant le centre)
Layout.LOT_WIDTH = 96
Layout.LOT_DEPTH = 84

-- Noms par défaut des 12 entreprises (renommables par leur propriétaire)
Layout.STUDIO_NAMES = {
	"Nova Forge",
	"Pixel Horizon",
	"Quantum Bricks",
	"Neon Arcade",
	"Skyline Games",
	"Byte Titans",
	"Echo Labs",
	"Lumen Works",
	"Orbit Studio",
	"Vertex Dynamics",
	"Cyber Nest",
	"Prism Interactive",
}

-- Couleur d'accent de chaque studio (néons, enseigne, toit)
Layout.STUDIO_COLORS = {
	Color3.fromRGB(0, 200, 255),
	Color3.fromRGB(255, 70, 170),
	Color3.fromRGB(120, 255, 120),
	Color3.fromRGB(255, 170, 40),
	Color3.fromRGB(150, 110, 255),
	Color3.fromRGB(255, 80, 80),
	Color3.fromRGB(40, 255, 210),
	Color3.fromRGB(255, 230, 70),
	Color3.fromRGB(90, 150, 255),
	Color3.fromRGB(255, 120, 60),
	Color3.fromRGB(200, 90, 255),
	Color3.fromRGB(80, 255, 160),
}

-- Départements du AI CORE MARKET : 6 secteurs de 60°. Chaque secteur a son allée centrale
-- (entrée à 30° + 60°·k) ; les entrées à 60°·k servent de couloirs entre deux départements.
-- Le 6e secteur (Mission Center) accueille les missions et événements du système économique.
Layout.DEPARTMENTS = {
	{ id = "GameMarket", letter = "A", title = "GAME MARKET", color = Color3.fromRGB(0, 200, 255) },
	{ id = "PublishCenter", letter = "B", title = "PUBLISH CENTER", color = Color3.fromRGB(120, 255, 120) },
	{ id = "AIToolShop", letter = "C", title = "AI TOOL SHOP", color = Color3.fromRGB(190, 100, 255) },
	{ id = "ModelMarket", letter = "D", title = "MODEL MARKET", color = Color3.fromRGB(255, 170, 40) },
	{ id = "HardwareShop", letter = "E", title = "HARDWARE SHOP", color = Color3.fromRGB(255, 70, 120) },
	{ id = "MissionCenter", letter = "F", title = "MISSION CENTER", color = Color3.fromRGB(255, 230, 70) },
}

function Layout.polar(r, angle, y)
	return Vector3.new(r * math.sin(angle), y or 0, -r * math.cos(angle))
end

-- Angle (radians) d'une base : 360° / count entre deux bases (30° pour 12).
function Layout.studioAngle(index, count)
	count = count or Layout.MAX_STUDIOS
	return math.rad((index - 1) * (360 / count))
end

-- Repère du studio : origine au centre du lot (au sol), -Z (LookVector) tourné vers le centre.
function Layout.studioCFrame(index, count)
	local pos = Layout.polar(Layout.STUDIO_RADIUS, Layout.studioAngle(index, count))
	return CFrame.lookAt(pos, Vector3.new(0, 0, 0))
end

-- Centre de la zone de jeux (carré aligné sur les axes).
function Layout.plotCenter(index, count)
	return Layout.polar(Layout.PLOT_RADIUS, Layout.studioAngle(index, count))
end

-- Repère d'une allée / d'un parc : à mi-chemin angulaire entre deux studios.
function Layout.parkAngle(index, count)
	count = count or Layout.MAX_STUDIOS
	return Layout.studioAngle(index, count) + math.rad(180 / count)
end

-- Centre angulaire du secteur du département d (1..6) : 30°, 90°, 150°...
function Layout.departmentAngle(d)
	return math.rad((d - 1) * 60 + 30)
end

-- Emplacements des stands d'un département : { rayon, décalage angulaire en degrés }.
-- Hors de l'allée centrale (δ = 0) et des couloirs (δ = ±30°), vérifié par CityTests.
Layout.STAND_SLOTS = {
	{ 58, -17 }, -- 1 : comptoir + vendeur
	{ 58, 17 },
	{ 72, -17 },
	{ 72, 17 },
	{ 86, -17 },
	{ 86, 17 },
	{ 65, -10 },
	{ 65, 10 },
	{ 79, -10 },
	{ 79, 10 },
}
Layout.AISLE_HALF_WIDTH = 6

-- Point d'apparition central : sur l'esplanade, au sud, face au Market.
Layout.SPAWN_POSITION = Vector3.new(0, 0, 112)

-- Quai de transport d'un studio (repère local du studio) et du Market (couronne autour du noyau).
Layout.STUDIO_STATION_LOCAL = Vector3.new(-40, 0, -24)
Layout.HUB_STATION_RADIUS = 24

-- Arrivée devant l'entrée d'un studio (sur l'allée du parvis, face au bâtiment).
function Layout.studioArrival(index, count)
	local cf = Layout.studioCFrame(index, count)
	local pos = (cf * CFrame.new(0, 3.5, -34)).Position
	return CFrame.lookAt(pos, (cf * CFrame.new(0, 3.5, 0)).Position)
end

-- Arrivée dans l'atrium du Market, à côté du quai du studio, tournée vers l'extérieur.
function Layout.marketArrival(index, count)
	local a = Layout.studioAngle(index or 1, count)
	local pos = Layout.polar(Layout.HUB_STATION_RADIUS + 8, a + math.rad(8), 3.5)
	return CFrame.lookAt(pos, Layout.polar(80, a + math.rad(8), 3.5))
end

-- Silhouette du studio (StudioBuilder) : 4 styles en alternance autour du cercle.
Layout.STUDIO_STYLES = { "Tower", "Dome", "Twin", "Spire" }

function Layout.studioStyle(index)
	return Layout.STUDIO_STYLES[(index - 1) % #Layout.STUDIO_STYLES + 1]
end

function Layout.studioName(index)
	return Layout.STUDIO_NAMES[index] or ("Studio " .. index)
end

function Layout.studioColor(index)
	return Layout.STUDIO_COLORS[(index - 1) % #Layout.STUDIO_COLORS + 1]
end

return Layout

--!strict
--[[
	ThemeScenes — couleurs d'aperçu des décors : { ciel haut, ciel bas, sol, plateforme, objet, arrivée }.
	Mêmes couleurs que les décors construits (Engines/Themes.lua, côté serveur). Sert aux vignettes
	(ShopUI) et aux maquettes du Model Market (MarketBuilder).
]]

local rgb = Color3.fromRGB

return {
	Jungle = {
		rgb(120, 204, 220),
		rgb(206, 238, 190),
		rgb(60, 120, 50),
		rgb(120, 85, 55),
		rgb(255, 210, 60),
		rgb(120, 230, 90),
	},
	Ice = {
		rgb(92, 150, 220),
		rgb(206, 232, 250),
		rgb(235, 245, 255),
		rgb(140, 190, 230),
		rgb(120, 230, 255),
		rgb(90, 200, 255),
	},
	Night = {
		rgb(14, 18, 44),
		rgb(52, 58, 104),
		rgb(30, 40, 45),
		rgb(84, 96, 126),
		rgb(255, 230, 90),
		rgb(90, 255, 140),
	},
	Lava = {
		rgb(58, 18, 28),
		rgb(206, 72, 32),
		rgb(45, 35, 35),
		rgb(112, 96, 96),
		rgb(255, 220, 80),
		rgb(255, 170, 40),
	},
	Candy = {
		rgb(255, 150, 200),
		rgb(255, 222, 234),
		rgb(255, 190, 216),
		rgb(150, 218, 255),
		rgb(255, 240, 120),
		rgb(120, 236, 156),
	},
	Space = {
		rgb(12, 8, 34),
		rgb(74, 40, 122),
		rgb(40, 35, 60),
		rgb(130, 135, 160),
		rgb(90, 255, 230),
		rgb(200, 100, 255),
	},
}

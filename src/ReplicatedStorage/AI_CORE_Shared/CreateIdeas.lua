--!strict
--[[
	CreateIdeas — les images de l'écran de création : un genre de jeu chacune.

	MAIN : les six grandes images, dans l'ordre ; MORE : « Plus d'idées ».
	id : genre du générateur (Engines/Recipes) ; theme : décor de l'image, et du jeu créé avec elle.
	Un genre ajouté à Recipes doit avoir son image ici (vérifié par CreationTests).
]]

export type Idea = { id: string, name: string, line: string, theme: string }

local MAIN: { Idea } = {
	{ id = "obby", name = "Parcours", line = "Saute sans tomber", theme = "Jungle" },
	{ id = "tower", name = "Tour", line = "Grimpe au sommet", theme = "Night" },
	{ id = "race", name = "Course", line = "Bats le chrono", theme = "Ice" },
	{ id = "arena", name = "Arène", line = "Bats le boss", theme = "Ice" },
	{ id = "survival", name = "Survie", line = "Tiens jusqu'au bout", theme = "Night" },
	{ id = "treasure", name = "Trésor", line = "Trouve les coffres", theme = "Jungle" },
}

local MORE: { Idea } = {
	{ id = "maze", name = "Labyrinthe", line = "Fuis les fantômes", theme = "Night" },
	{ id = "simulator", name = "Simulateur", line = "Gagne des pièces", theme = "Jungle" },
	{ id = "colors", name = "Couleurs", line = "Cours sur la bonne", theme = "Night" },
	{ id = "falling", name = "Sol qui tombe", line = "Ne t'arrête jamais", theme = "Ice" },
	{ id = "glass", name = "Pont de verre", line = "Choisis la bonne vitre", theme = "Ice" },
	{ id = "redlight", name = "1, 2, 3 soleil", line = "Ne bouge plus !", theme = "Jungle" },
	{ id = "sweeper", name = "Balai tournant", line = "Saute les barres", theme = "Night" },
	{ id = "disasters", name = "Catastrophes", line = "Mets-toi à l'abri", theme = "Jungle" },
	{ id = "defense", name = "Défense", line = "Protège le cristal", theme = "Jungle" },
	{ id = "shooter", name = "Tir", line = "Vise les vagues", theme = "Night" },
	{ id = "farm", name = "Ferme", line = "Plante et récolte", theme = "Jungle" },
	{ id = "pets", name = "Animaux", line = "Ouvre des œufs", theme = "Jungle" },
	{ id = "quiz", name = "Quiz", line = "Vrai ou faux ?", theme = "Ice" },
	{ id = "delivery", name = "Livraison", line = "Trouve la maison", theme = "Ice" },
	{ id = "stealth", name = "Infiltration", line = "Évite les gardiens", theme = "Night" },
	{ id = "football", name = "Football", line = "Marque des buts", theme = "Jungle" },
	{ id = "rooms", name = "Chambres hantées", line = "Cache-toi à temps", theme = "Night" },
}

return { MAIN = MAIN, MORE = MORE }

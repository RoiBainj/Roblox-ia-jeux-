--!strict
--[[
	CreateIdeas — les images de l'écran de création : un genre de jeu chacune.

	MAIN : les six grandes images, dans l'ordre ; MORE : « Plus d'idées ».
	id : genre du générateur (Engines/Recipes) ; theme : décor de l'image, et du jeu créé avec elle.
	emoji : le dessin posé sur l'affiche, pour reconnaître le genre sans lire.
	Un genre ajouté à Recipes doit avoir son image ici (vérifié par CreationTests).
]]

export type Idea = { id: string, emoji: string, name: string, line: string, theme: string }

local MAIN: { Idea } = {
	{ id = "obby", emoji = "🏃", name = "Parcours", line = "Saute sans tomber", theme = "Jungle" },
	{ id = "tower", emoji = "🗼", name = "Tour", line = "Grimpe au sommet", theme = "Night" },
	{ id = "race", emoji = "🏁", name = "Course", line = "Bats le chrono", theme = "Ice" },
	{ id = "arena", emoji = "👹", name = "Arène", line = "Bats le boss", theme = "Ice" },
	{ id = "survival", emoji = "🧟", name = "Survie", line = "Tiens jusqu'au bout", theme = "Night" },
	{ id = "treasure", emoji = "💎", name = "Trésor", line = "Trouve les coffres", theme = "Jungle" },
}

local MORE: { Idea } = {
	{ id = "maze", emoji = "👻", name = "Labyrinthe", line = "Fuis les fantômes", theme = "Night" },
	{ id = "simulator", emoji = "💰", name = "Simulateur", line = "Gagne des pièces", theme = "Jungle" },
	{ id = "colors", emoji = "🎨", name = "Couleurs", line = "Cours sur la bonne", theme = "Night" },
	{ id = "falling", emoji = "💥", name = "Sol qui tombe", line = "Ne t'arrête jamais", theme = "Ice" },
	{ id = "glass", emoji = "💠", name = "Pont de verre", line = "Choisis la bonne vitre", theme = "Ice" },
	{ id = "redlight", emoji = "🚦", name = "1, 2, 3 soleil", line = "Ne bouge plus !", theme = "Jungle" },
	{ id = "sweeper", emoji = "🌀", name = "Balai tournant", line = "Saute les barres", theme = "Night" },
	{ id = "disasters", emoji = "🌋", name = "Catastrophes", line = "Mets-toi à l'abri", theme = "Jungle" },
	{ id = "defense", emoji = "🏰", name = "Défense", line = "Protège le cristal", theme = "Jungle" },
	{ id = "shooter", emoji = "🎯", name = "Tir", line = "Vise les vagues", theme = "Night" },
	{ id = "farm", emoji = "🌽", name = "Ferme", line = "Plante et récolte", theme = "Jungle" },
	{ id = "pets", emoji = "🐣", name = "Animaux", line = "Ouvre des œufs", theme = "Jungle" },
	{ id = "quiz", emoji = "❓", name = "Quiz", line = "Vrai ou faux ?", theme = "Ice" },
	{ id = "delivery", emoji = "📦", name = "Livraison", line = "Trouve la maison", theme = "Ice" },
	{ id = "stealth", emoji = "👀", name = "Infiltration", line = "Évite les gardiens", theme = "Night" },
	{ id = "football", emoji = "⚽", name = "Football", line = "Marque des buts", theme = "Jungle" },
	{ id = "rooms", emoji = "🚪", name = "Chambres hantées", line = "Cache-toi à temps", theme = "Night" },
}

return { MAIN = MAIN, MORE = MORE }

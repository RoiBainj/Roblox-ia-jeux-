--!strict
--[[
	InteriorLayout — plan de l'intérieur d'un studio, commun aux 12 (repère local de
	CityLayout.studioCFrame : -Z vers la rue, sol fini à y = 0,6).

	Un bureau regarde +Z dans son propre repère : fauteuil à z = -3, écrans côté +Z.
]]

local FLOOR = 0.6
local TURN = CFrame.Angles(0, math.pi, 0)

local InteriorLayout = {}

InteriorLayout.FLOOR = FLOOR
InteriorLayout.HALF_WIDTH = 31 -- face intérieure des murs latéraux
InteriorLayout.FRONT, InteriorLayout.BACK = -10, 33
InteriorLayout.MEZZANINE_Y, InteriorLayout.MEZZANINE_Z = 14.5, 10
InteriorLayout.CEILING = 28

-- [1] = directeur ; [2..7] = équipe, rangée avant d'abord
local desks = { CFrame.new(18, FLOOR, -2) * TURN }
for _, z in ipairs({ 16.5, 28 }) do
	for _, x in ipairs({ -8, 6, 20 }) do
		table.insert(desks, CFrame.new(x, FLOOR, z))
	end
end
InteriorLayout.DESKS = desks

InteriorLayout.HEART = CFrame.new(0, FLOOR, 2.5)
InteriorLayout.HEART_RADIUS = 4.5
InteriorLayout.SERVER_ROOM = CFrame.new(-24.5, FLOOR, 22.5)
InteriorLayout.SERVER_SIZE = Vector3.new(13, 13, 21)
InteriorLayout.DEV_SCREEN = CFrame.new(6, 7.5, 31.9) -- devant les reliefs des murs (0,7 stud au plus)
InteriorLayout.TROPHIES = CFrame.new(30, FLOOR, 22) * CFrame.Angles(0, math.pi / 2, 0) -- regarde -X
InteriorLayout.LOUNGE = CFrame.new(-14, InteriorLayout.MEZZANINE_Y, 23)
InteriorLayout.TABLE = CFrame.new(10, InteriorLayout.MEZZANINE_Y, 22) -- table de réunion

-- salle serveur : contre le mur gauche, tournés vers l'allée (+X)
local FACE_AISLE = CFrame.Angles(0, -math.pi / 2, 0)
local SERVER_SLOTS: { [string]: CFrame } = {
	LiquidCooling = CFrame.new(-28.5, FLOOR, 16) * FACE_AISLE,
	CPUQuantum = CFrame.new(-28.5, FLOOR, 22.5) * FACE_AISLE,
	ServerRack = CFrame.new(-28.5, FLOOR, 29) * FACE_AISLE,
}

function InteriorLayout.serverSlot(itemId: string): CFrame?
	return SERVER_SLOTS[itemId]
end

-- Où poser un personnage (centre du corps) pour regarder un article.
function InteriorLayout.view(deskIndex: number, itemId: string): CFrame
	local slot = deskIndex == 1 and SERVER_SLOTS[itemId] or nil
	if slot then
		return slot * CFrame.new(0, 3, -6.5) * TURN
	end
	local desk = desks[deskIndex] or desks[1]
	local from = (desk * CFrame.new(3.4, 3, -5.5)).Position
	local to = (desk * CFrame.new(0, 3, 0)).Position
	return CFrame.lookAt(from, to)
end

return InteriorLayout

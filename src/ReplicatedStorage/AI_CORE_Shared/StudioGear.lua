--!strict
--[[
	StudioGear — règles du matériel visible dans les studios (pures : serveur, client et tests).

	Un équipement = le meilleur PC (1 à 5) et les composants achetés. Il voyage en texte dans un
	attribut : "3|ProMouse,GPUNova". Un texte abîmé donne l'équipement de départ, jamais une erreur.
]]

local Catalog = require(script.Parent:WaitForChild("CityCatalog"))

export type Gear = { pc: number, items: { [string]: boolean } }

local StudioGear = {}

-- composants, dans l'ordre du texte codé
StudioGear.ITEMS = {
	"ProMouse",
	"MechKeyboard",
	"Monitor4K",
	"LiquidCooling",
	"CPUQuantum",
	"GPUNova",
	"ServerRack",
}

local PCS: { string } = {} -- [niveau] = id
for _, h in ipairs(Catalog.Hardware) do
	if h.kind == "PC" then
		PCS[h.tier] = h.id
	end
end
StudioGear.MAX_PC = #PCS

function StudioGear.pcId(tier: number): string
	return PCS[math.clamp(tier, 1, #PCS)]
end

-- niveau d'un PC d'après son id ; nil pour un composant
function StudioGear.tierOf(itemId: string): number?
	return table.find(PCS, itemId)
end

function StudioGear.starter(): Gear
	return { pc = 1, items = {} }
end

function StudioGear.of(purchases: { [string]: boolean }?): Gear
	local gear = StudioGear.starter()
	local owned = purchases or {}
	for tier, id in ipairs(PCS) do
		if owned[id] == true then
			gear.pc = tier
		end
	end
	for _, id in ipairs(StudioGear.ITEMS) do
		if owned[id] == true then
			gear.items[id] = true
		end
	end
	return gear
end

function StudioGear.encode(gear: Gear): string
	local ids = {}
	for _, id in ipairs(StudioGear.ITEMS) do
		if gear.items[id] then
			table.insert(ids, id)
		end
	end
	return gear.pc .. "|" .. table.concat(ids, ",")
end

function StudioGear.decode(text: any): Gear
	local gear = StudioGear.starter()
	if type(text) ~= "string" then
		return gear
	end
	local pc, list = string.match(text, "^(%d+)|(.*)$")
	if not pc or not list then
		return gear
	end
	gear.pc = math.clamp(tonumber(pc) or 1, 1, #PCS)
	for id in string.gmatch(list, "[^,]+") do
		if table.find(StudioGear.ITEMS, id) then
			gear.items[id] = true
		end
	end
	return gear
end

-- articles à montrer en hologramme : le PC du niveau suivant seulement, puis les composants absents
function StudioGear.ghosts(gear: Gear): { string }
	local ids = {}
	if gear.pc < #PCS then
		table.insert(ids, PCS[gear.pc + 1])
	end
	for _, id in ipairs(StudioGear.ITEMS) do
		if not gear.items[id] then
			table.insert(ids, id)
		end
	end
	return ids
end

-- articles gagnés entre deux états (à animer)
function StudioGear.added(before: Gear, after: Gear): { string }
	local ids = {}
	if after.pc > before.pc then
		table.insert(ids, PCS[after.pc])
	end
	for _, id in ipairs(StudioGear.ITEMS) do
		if after.items[id] and not before.items[id] then
			table.insert(ids, id)
		end
	end
	return ids
end

return StudioGear

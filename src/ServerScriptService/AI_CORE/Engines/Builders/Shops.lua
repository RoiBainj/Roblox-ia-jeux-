--!nonstrict
--[[
	Builder Shops — dalles d'achat : marcher dessus achète (règle : Runtime/GameModes, prix dans les
	attributs de la dalle, vérifiés par le serveur). Le contenu acheté (« Machine_k », monument)
	existe pour tout le monde mais n'est montré qu'à ceux qui l'ont acheté.
]]

local Util = require(script.Parent._Util)

local TAG = "AIC_Pad"
-- prix en simulateur / prix quand les pièces ne reviennent pas
local ITEMS = {
	{ kind = "Speed", value = 1.35, text = "Bottes rapides", price = 10, small = 2 },
	{ kind = "Income", value = 1, text = "Machine à pièces", price = 25, small = 3 },
	{ kind = "Magnet", value = 12, text = "Aimant", price = 45, small = 4 },
	{ kind = "Gold", value = 2, text = "Pièces en or", price = 80, small = 5 },
	{ kind = "Income", value = 4, text = "Super machine", price = 130, small = 6 },
}

local function build(ctx, name, size, position, color, pad)
	local p = Util.part(ctx, "Shops", name, size, position, color)
	p:SetAttribute("AIC_PadIndex", pad)
	p.CanCollide = false
	return p
end

return {
	phase = 3,
	Build = function(ctx, params)
		local state = ctx.state
		if not state.startX then
			return false, "Exploration doit être construite avant Shops"
		end
		local ground = state.groundTop
		local simulator = state.economy
		local count = math.min(params.itemCount or #ITEMS, #ITEMS)
		local function pad(index, item, price, position)
			local p = Util.part(
				ctx,
				"Shops",
				"Pad_" .. index,
				Vector3.new(6, 0.4, 6),
				position,
				Color3.fromRGB(80, 200, 120),
				TAG
			)
			p.Material = Enum.Material.Neon
			p.CanCollide = false
			p:SetAttribute("AIC_Index", index)
			p:SetAttribute("AIC_Kind", item.kind)
			p:SetAttribute("AIC_Value", item.value)
			p:SetAttribute("AIC_Price", price)
			p:SetAttribute("AIC_Text", item.text)
		end
		local spawn = state.spawnPosition
		for i = 1, count do
			local item = ITEMS[i]
			if simulator then
				local z = (i - (count + 1) / 2) * 13
				local position = Vector3.new(state.startX + 13, ground + 0.2, z)
				pad(i, item, item.price, position)
				if item.kind == "Income" then
					local base = Vector3.new(state.startX + 3, ground, z)
					local grey, gold = Color3.fromRGB(90, 95, 115), Color3.fromRGB(255, 205, 60)
					build(ctx, "Machine_" .. i, Vector3.new(5, 5, 5), base + Vector3.new(0, 2.5, 0), grey, i)
					build(ctx, "MachineTop_" .. i, Vector3.new(3, 2, 3), base + Vector3.new(0, 6, 0), gold, i).Material =
						Enum.Material.Neon
				end
			elseif item.kind ~= "Income" then
				-- bande de départ : à côté du point d'apparition
				local side = i % 2 == 0 and -1 or 1
				local z = spawn.Z + side * (8 + math.floor(i / 2) * 7)
				pad(i, item, item.small, Vector3.new(spawn.X, ground + 0.2, z))
			end
		end
		if simulator then
			local center = Vector3.new(state.endX - 10, ground, 0)
			pad(
				count + 1,
				{ kind = "Monument", value = 0, text = "Le monument" },
				simulator.goalPrice or 250,
				center - Vector3.new(12, -0.2, 0)
			)
			local gold = Color3.fromRGB(255, 205, 60)
			for level = 1, 4 do
				local size = 14 - level * 3
				local p = build(
					ctx,
					"Monument_" .. level,
					Vector3.new(size, 6, size),
					center + Vector3.new(0, level * 6 - 3, 0),
					gold,
					count + 1
				)
				p.Material = level == 4 and Enum.Material.Neon or Enum.Material.Metal
			end
		end
		return true
	end,
}

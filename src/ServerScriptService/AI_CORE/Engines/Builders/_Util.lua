--!nonstrict
--[[
	_Util — aide commune aux builders (le préfixe "_" l'exclut du chargement automatique).
]]

local CollectionService = game:GetService("CollectionService")

local Util = {}

-- Crée une Part ancrée directement sous le container, marquée avec la mécanique qui l'a créée.
function Util.part(ctx, mechanicId, name, size, position, color, tag)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.Position = position
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("AIC_Mechanic", mechanicId)
	if tag then
		CollectionService:AddTag(p, tag)
	end
	p.Parent = ctx.container
	return p
end

-- rôle de couleur d'une pièce sans tag de jeu (Themes) : "Wall", "Platform", "Cover", "Deadly"...
function Util.role(part, role)
	part:SetAttribute("AIC_Role", role)
	return part
end

-- pièce animée (Shared/Movers) : le serveur ne la bouge pas
function Util.mover(part, kind, speed, phase, amp)
	part:SetAttribute("AIC_Mover", kind)
	part:SetAttribute("AIC_Speed", speed)
	part:SetAttribute("AIC_Phase", phase)
	part:SetAttribute("AIC_Amp", amp)
	CollectionService:AddTag(part, "AIC_Moving")
	return part
end

-- invisible et sans contact : repère pour le runtime
function Util.marker(ctx, mechanicId, name, position, tag)
	local p = Util.part(ctx, mechanicId, name, Vector3.new(2, 1, 2), position, Color3.new(1, 1, 1), tag)
	p.Transparency = 1
	p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
	return p
end

-- point de départ du jeu : déplacé par les terrains dont l'entrée n'est pas au centre
function Util.moveSpawn(ctx, position, lookAt)
	local spawn = ctx.container:FindFirstChildOfClass("SpawnLocation")
	if spawn then
		spawn.CFrame = CFrame.lookAt(position, Vector3.new(lookAt.X, position.Y, lookAt.Z))
	end
	ctx.state.spawnPosition = position
end

function Util.shuffle(list, random)
	for i = #list, 2, -1 do
		local j = random:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
	return list
end

return Util

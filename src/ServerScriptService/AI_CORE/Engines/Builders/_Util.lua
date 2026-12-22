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

return Util

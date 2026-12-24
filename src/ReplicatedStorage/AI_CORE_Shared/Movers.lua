--!nonstrict
--[[
	Movers — mouvement des obstacles, calculé à partir de l'heure du serveur (fonctions pures).

	Le serveur ne déplace jamais ces pièces : chaque client les anime chez lui, et le serveur refait
	le même calcul pour savoir si un joueur est touché. Aucun trafic réseau, aucun à-coup.

	Attributs d'une pièce mobile :
		AIC_Mover  "Spin" (tourne) | "Slide" (va-et-vient) | "Blink" (plateforme qui disparaît)
		           "Loop" (traverse puis repart du début) | "Patrol" (ronde : regarde devant elle)
		AIC_Base   CFrame de repos (posé par le runtime quand le jeu est à sa place)
		AIC_Speed, AIC_Phase, AIC_Amp (débattement en studs, le long de Z)
		AIC_Shift  Patrol : place de la pièce autour du garde, qui regarde vers -Z
		AIC_Harmless, AIC_Toast : contact sans danger, message au joueur touché
]]

local Movers = {}

Movers.BLINK_PERIOD = 4
Movers.BLINK_SOLID = 2.7 -- secondes pendant lesquelles la plateforme porte
Movers.BLINK_WARN = 0.7 -- clignote avant de disparaître

Movers.RUSH_SPEED = 45 -- studs par seconde : la créature des chambres
Movers.FLOOD_SECONDS = 14

local PATROL_WALK = 0.44 -- part de la ronde passée à marcher dans un sens ; le reste : une pause

local FEET = 3 -- hauteur du centre du personnage au-dessus du sol
local BODY = 0.9 -- demi-largeur du personnage

function Movers.cframe(kind, base, t, speed, phase, amp, shift)
	local angle = ((speed or 1) * t + (phase or 0)) % (2 * math.pi)
	if kind == "Spin" then
		return base * CFrame.Angles(0, angle, 0)
	elseif kind == "Slide" then
		return base * CFrame.new(0, 0, (amp or 0) * math.sin(angle))
	elseif kind == "Loop" then
		return base * CFrame.new(0, 0, (amp or 0) * (angle / math.pi - 1))
	elseif kind == "Patrol" then
		local u = angle / (2 * math.pi)
		local back = u >= 0.5
		local walked = math.min((u % 0.5) / PATROL_WALK, 1) * 2 - 1 -- -1 → 1
		local z = (amp or 0) * (back and walked or -walked)
		return base
			* CFrame.new(0, 0, z)
			* CFrame.Angles(0, back and math.pi or 0, 0)
			* CFrame.new(shift or Vector3.zero)
	end
	return base
end

function Movers.of(part, t)
	local get = function(name)
		return part:GetAttribute(name)
	end
	return Movers.cframe(
		get("AIC_Mover"),
		get("AIC_Base") or part.CFrame,
		t,
		get("AIC_Speed"),
		get("AIC_Phase"),
		get("AIC_Amp"),
		get("AIC_Shift")
	)
end

-- inondation : hauteur de 0 à 1, x secondes après son début
function Movers.flood(x)
	return math.clamp(math.min(x / 5, (Movers.FLOOD_SECONDS - x) / 3), 0, 1)
end

-- "solid" | "warn" | "gone"
function Movers.blink(t, phase)
	local x = (t + (phase or 0)) % Movers.BLINK_PERIOD
	if x >= Movers.BLINK_SOLID then
		return "gone"
	end
	return x >= Movers.BLINK_SOLID - Movers.BLINK_WARN and "warn" or "solid"
end

-- le personnage (position de son centre) touche-t-il la pièce ?
function Movers.touches(cframe, size, position)
	local p = cframe:PointToObjectSpace(position)
	return math.abs(p.X) <= size.X / 2 + BODY
		and math.abs(p.Z) <= size.Z / 2 + BODY
		and p.Y - FEET < size.Y / 2 -- pieds plus bas que le dessus de la pièce
		and p.Y + 1.5 > -size.Y / 2
end

return Movers

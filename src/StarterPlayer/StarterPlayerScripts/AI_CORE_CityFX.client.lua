--!nonstrict
--[[
	AI_CORE_CityFX — animations d'ambiance de Developer City, jouées uniquement côté client.

	Le serveur ne déplace rien : il pose des tags (CityKit) et ce script anime localement
	(aucun trafic réseau, aucune physique) :
		AIC_Spin  (Part ou Model) : rotation autour de l'axe Y, AIC_SpinSpeed en degrés/s
		AIC_Bob   (Part)          : flottement vertical, AIC_BobHeight en studs
		AIC_Pulse (Part)          : néon qui respire, AIC_PulsePhase / AIC_PulseMin / AIC_PulseMax
	Optimisation : seuls les objets à moins de FX_DISTANCE de la caméra sont animés ; avec
	StreamingEnabled, les objets apparaissent et disparaissent via les signaux de tags.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local FX_DISTANCE = 450
local camera = workspace.CurrentCamera

local entries = {} -- [inst] = { kind, base, ... }

local function register(inst, kind)
	if entries[inst] and entries[inst][kind] then
		return
	end
	local e = entries[inst] or {}
	if inst:IsA("Model") then
		e.base = e.base or inst:GetPivot()
	elseif inst:IsA("BasePart") then
		e.base = e.base or inst.CFrame
		e.transparency = e.transparency or inst.Transparency
	else
		return
	end
	e[kind] = true
	entries[inst] = e
end

local function unregister(inst)
	entries[inst] = nil
end

for _, kind in ipairs({ "AIC_Spin", "AIC_Bob", "AIC_Pulse" }) do
	for _, inst in ipairs(CollectionService:GetTagged(kind)) do
		register(inst, kind)
	end
	CollectionService:GetInstanceAddedSignal(kind):Connect(function(inst)
		register(inst, kind)
	end)
	CollectionService:GetInstanceRemovedSignal(kind):Connect(unregister)
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	local camPos = camera and camera.CFrame.Position or Vector3.zero
	for inst, e in pairs(entries) do
		if not inst.Parent then
			entries[inst] = nil
			continue
		end
		local pos = e.base.Position
		if (pos - camPos).Magnitude > FX_DISTANCE then
			continue
		end
		if e.AIC_Spin or e.AIC_Bob then
			local cf = e.base
			if e.AIC_Bob then
				local h = inst:GetAttribute("AIC_BobHeight") or 0.5
				cf = cf + Vector3.new(0, math.sin(t * 1.6 + pos.X * 0.05) * h, 0)
			end
			if e.AIC_Spin then
				local speed = inst:GetAttribute("AIC_SpinSpeed") or 30
				cf = cf * CFrame.Angles(0, math.rad(t * speed % 360), 0)
			end
			if inst:IsA("Model") then
				inst:PivotTo(cf)
			else
				inst.CFrame = cf
			end
		end
		if e.AIC_Pulse and inst:IsA("BasePart") then
			local phase = inst:GetAttribute("AIC_PulsePhase") or 0
			local lo = inst:GetAttribute("AIC_PulseMin") or e.transparency
			local hi = inst:GetAttribute("AIC_PulseMax") or math.min(1, e.transparency + 0.6)
			local k = 0.5 + 0.5 * math.sin(t * 2.4 + phase * math.pi * 2)
			inst.Transparency = lo + (hi - lo) * k
		end
	end
end)

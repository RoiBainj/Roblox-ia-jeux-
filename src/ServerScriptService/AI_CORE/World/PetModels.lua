--!nonstrict
--[[
	PetModels — charge les compagnons IA (assets « Model » envoyés par tools/roblox/upload_pets.py) et
	les range dans ReplicatedStorage.AI_CORE_Pets.<ia>.<pièce>, où chaque client les copie.
	Un modèle absent ou incomplet n'est pas publié : le client dessine alors un robot simplifié.
]]

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("AI_CORE_Shared")
local AIPets = require(Shared:WaitForChild("AIPets"))
local Parts = require(Shared:WaitForChild("AIPetParts"))

local PetModels = {}

-- identifiants écrits par tools/roblox/upload_pets.py (0 = pas encore envoyé)
PetModels.MODEL_IDS = {
	pixie = 113780799863119,
	nova = 113804258378710,
	atlas = 89986863751733,
	orion = 133812198120815,
	zenith = 124704125230704,
}

-- pièces du modèle importé (noms « <ia>_<pièce> »), ou nil s'il en manque une
function PetModels.collect(key, imported)
	local found = {}
	for _, d in ipairs(imported:GetDescendants()) do
		if d:IsA("MeshPart") then
			for _, spec in ipairs(Parts[key]) do
				if d.Name == key .. "_" .. spec.part then
					found[spec.part] = d
				end
			end
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = key
	for _, spec in ipairs(Parts[key]) do
		local mesh = found[spec.part]
		if not mesh then
			folder:Destroy()
			return nil, spec.part
		end
		local copy = mesh:Clone()
		copy:ClearAllChildren()
		copy.Name = spec.part
		copy.Anchored = true
		copy.Parent = folder
	end
	return folder
end

function PetModels.load()
	local root = Instance.new("Folder")
	root.Name = AIPets.FOLDER
	root.Parent = ReplicatedStorage
	for key, id in pairs(PetModels.MODEL_IDS) do
		if id > 0 then
			task.spawn(function()
				local ok, result = pcall(InsertService.LoadAsset, InsertService, id)
				if not ok then
					warn(("[AI_CORE] Compagnon %s non chargé : %s"):format(key, tostring(result)))
					return
				end
				local folder, missing = PetModels.collect(key, result)
				if folder then
					folder.Parent = root
				else
					warn(("[AI_CORE] Compagnon %s : pièce %s absente"):format(key, tostring(missing)))
				end
				result:Destroy()
			end)
		end
	end
end

return PetModels

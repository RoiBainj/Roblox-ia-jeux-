--!nonstrict
-- La géométrie de la ville est partagée avec les clients (bandeaux de zone, panneau Studios) :
-- elle vit dans ReplicatedStorage.AI_CORE_Shared.CityLayout. Ce module garde les require existants.
return require(game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared"):WaitForChild("CityLayout"))

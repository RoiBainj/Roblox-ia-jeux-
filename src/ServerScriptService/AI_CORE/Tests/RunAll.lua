--!nonstrict
--[[
	RunAll — exécute toutes les suites et affiche un rapport.
	Dans la barre de commande de Studio (en mode Edit ou pendant un Play) :
		require(game.ServerScriptService.AI_CORE.Tests.RunAll).run()
	Retourne { passed, failed, suites }.
]]

local RunAll = {}

function RunAll.run()
	local suites = {}
	local totalPassed, totalFailed = 0, 0
	for _, name in ipairs({
		"CoreTests",
		"PipelineTests",
		"ValidationTests",
		"ConversationTests",
		"GameplayTests",
		"HubTests",
		"CityTests",
		"StudioTests",
		"PCTests",
		"DevOSTests",
		"BackdropTests",
		"EconomyTests",
		"ShopTests",
		"StandTests",
		"PetTests",
		"GameFeelTests",
		"StoreTests",
		"ProgressTests",
		"MiniGameTests",
		"GenreTests",
		"CreationTests",
		"InteriorTests",
	}) do
		local ok, built = pcall(function()
			return require(script.Parent[name])()
		end)
		if not ok then
			print(("[AI_CORE tests] %s : ERREUR DE CHARGEMENT : %s"):format(name, tostring(built)))
			totalFailed += 1
			table.insert(suites, {
				name = name,
				passed = 0,
				failed = 1,
				failures = { { name = "chargement", message = tostring(built) } },
			})
		else
			local result = built:run()
			totalPassed += result.passed
			totalFailed += result.failed
			table.insert(suites, result)
			print(("[AI_CORE tests] %s : %d réussis, %d échoués"):format(name, result.passed, result.failed))
			for _, f in ipairs(result.failures) do
				print(("   ÉCHEC — %s\n      %s"):format(f.name, f.message))
			end
		end
	end
	print(("[AI_CORE tests] TOTAL : %d réussis, %d échoués"):format(totalPassed, totalFailed))
	return { passed = totalPassed, failed = totalFailed, suites = suites }
end

return RunAll

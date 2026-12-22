--!nonstrict
--[[
	PipelineManager — exécute la génération progressive, étape par étape.

	Étapes (ordre fixe) : analyze, plan, profile, mechanics, dependencies, structure, build,
	tests, corrections, save, final.

	Contrat d'un handler : function(request) -> (status, result, errorRecord?)
		status ∈ "Completed" | "NeedsReview" | "Failed"
		result = résumé sérialisable (les objets lourds vont dans request.data)
	Une étape n'est Completed qu'après le retour du handler ET la validation optionnelle du résultat.
	Un handler qui lève une exception, dépasse la durée maximale ou renvoie un statut invalide
	produit une étape Failed — jamais une étape terminée par défaut.

	Reprise : Run() saute les étapes déjà Completed/NeedsReview et ré-exécute les autres. Les
	handlers doivent donc être idempotents (le builder nettoie avant de reconstruire).

	API :
		PipelineManager.new({ errors, states, config, clock? })
		:SetHandler(stepId, handler, validate?)   validate(result) -> boolean
		:GetStepDefs() -> { {id, name} }
		:Run(request, notify?) -> "Completed" | "Failed" | "Cancelled"
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("AI_CORE_Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Code = Constants.ErrorCode
local SS = Constants.StepStatus

local STEP_DEFS = {
	{ id = "analyze", name = "Analyse du prompt" },
	{ id = "plan", name = "Création du plan" },
	{ id = "profile", name = "Sélection du profil" },
	{ id = "mechanics", name = "Recherche des mécaniques" },
	{ id = "dependencies", name = "Vérification des dépendances" },
	{ id = "structure", name = "Génération de la structure" },
	{ id = "build", name = "Construction" },
	{ id = "tests", name = "Tests" },
	{ id = "corrections", name = "Corrections" },
	{ id = "save", name = "Sauvegarde" },
	{ id = "final", name = "Résultat final" },
}

local VALID_RESULT_STATUS = { [SS.Completed] = true, [SS.NeedsReview] = true, [SS.Failed] = true }

local PipelineManager = {}
PipelineManager.__index = PipelineManager

function PipelineManager.new(deps)
	assert(
		type(deps) == "table" and deps.errors and deps.states and deps.config,
		"PipelineManager.new: dépendances manquantes"
	)
	return setmetatable({
		_errors = deps.errors,
		_states = deps.states,
		_config = deps.config,
		_clock = deps.clock or os.time,
		_handlers = {},
		_validators = {},
	}, PipelineManager)
end

function PipelineManager:SetHandler(stepId, handler, validate)
	assert(type(handler) == "function", "handler doit être une fonction")
	self._handlers[stepId] = handler
	self._validators[stepId] = validate
end

function PipelineManager:GetStepDefs()
	local out = {}
	for _, d in ipairs(STEP_DEFS) do
		table.insert(out, { id = d.id, name = d.name })
	end
	return out
end

local function findStep(request, id)
	for _, s in ipairs(request.steps) do
		if s.id == id then
			return s
		end
	end
	return nil
end

function PipelineManager:Run(request, notify)
	notify = notify or function() end
	-- crée les enregistrements d'étapes une seule fois (conservés à la reprise)
	if #request.steps == 0 then
		for _, def in ipairs(STEP_DEFS) do
			table.insert(request.steps, { id = def.id, name = def.name, status = SS.Pending, errors = {} })
		end
	end

	for _, def in ipairs(STEP_DEFS) do
		local step = findStep(request, def.id)
		if step.status ~= SS.Completed and step.status ~= SS.NeedsReview then
			if request.state == Constants.RequestState.Cancelled then
				return "Cancelled"
			end

			local handler = self._handlers[def.id]
			step.status = SS.Running
			step.startedAt = self._clock()
			step.finishedAt = nil
			step.errors = {}
			request.currentStep = def.id
			notify(request)

			local failure
			local status, result
			if not handler then
				failure = self._errors:Create(
					Code.ModuleMissing,
					"Aucun handler pour l'étape " .. def.id,
					"PipelineManager",
					nil,
					def.id
				)
			else
				local ok, s, r, e = pcall(handler, request)
				if not ok then
					failure = self._errors:FromException(s, "PipelineManager", def.id)
				elseif not VALID_RESULT_STATUS[s] then
					failure = self._errors:Create(
						Code.StepInvalidResult,
						"Statut d'étape invalide : " .. tostring(s),
						"PipelineManager",
						nil,
						def.id
					)
				else
					status, result = s, r
					if s == SS.Failed then
						failure = e
							or self._errors:Create(
								Code.StepFailed,
								"Étape en échec : " .. def.id,
								"PipelineManager",
								nil,
								def.id
							)
					elseif e then
						table.insert(step.errors, e)
					end
				end
			end

			-- une demande annulée pendant l'étape ne doit pas être déclarée terminée
			if request.state == Constants.RequestState.Cancelled then
				step.status = SS.Failed
				step.finishedAt = self._clock()
				table.insert(
					step.errors,
					self._errors:Create(Code.Cancelled, "Demande annulée.", "PipelineManager", nil, def.id)
				)
				notify(request)
				return "Cancelled"
			end

			-- validation du résultat avant de déclarer l'étape terminée
			if not failure and status ~= SS.Failed then
				local validate = self._validators[def.id]
				if validate then
					local okV, valid = pcall(validate, result)
					if not okV or valid ~= true then
						failure = self._errors:Create(
							Code.StepInvalidResult,
							"Résultat d'étape invalide : " .. def.id,
							"PipelineManager",
							nil,
							def.id
						)
					end
				end
			end

			-- durée maximale (coopérative : on ne peut pas interrompre un handler en cours)
			if not failure and (self._clock() - step.startedAt) > self._config.MaxRequestDurationSeconds then
				failure =
					self._errors:Create(Code.Timeout, "Étape trop longue : " .. def.id, "PipelineManager", nil, def.id)
			end

			step.finishedAt = self._clock()
			if failure then
				step.status = SS.Failed
				table.insert(step.errors, failure)
				table.insert(request.errors, failure)
				notify(request)
				return "Failed"
			end
			step.status = status
			step.result = result
			notify(request)
		end
	end
	request.currentStep = nil
	return "Completed"
end

return PipelineManager

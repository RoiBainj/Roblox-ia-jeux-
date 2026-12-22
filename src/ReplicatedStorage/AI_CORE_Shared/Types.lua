--!strict
--[[
	Types — contrats de données partagés (types Luau uniquement, aucune logique).
	Convention de retour des API : (résultat, ErrorRecord?) — ErrorRecord non nil = échec.
]]

export type RequestState = "Pending" | "Running" | "Completed" | "Failed" | "NeedsReview" | "Cancelled"
export type StepStatus = "Pending" | "Running" | "Completed" | "Failed" | "NeedsReview"

export type ErrorRecord = {
	code: string,
	message: string,
	module: string?,
	step: string?,
	time: number,
	context: { [string]: any }?,
}

export type StepRecord = {
	id: string,
	name: string,
	status: StepStatus,
	startedAt: number?,
	finishedAt: number?,
	result: any?,
	errors: { ErrorRecord },
}

export type Request = {
	id: string,
	userId: number,
	prompt: string,
	mode: string,
	createdAt: number,
	updatedAt: number,
	state: RequestState,
	currentStep: string?,
	result: any?,
	errors: { ErrorRecord },
	engineVersion: string,
	steps: { StepRecord },
	history: { { from: string, to: string, at: number, reason: string? } },
	data: { [string]: any }, -- données internes du pipeline (analysis, plan, structure...) : jamais exposées telles quelles
}

export type Analysis = {
	language: string, -- "fr" | "en" | "unknown"
	method: string, -- "rules" : analyse par règles/mots-clés, pas un modèle de langage
	genre: string?,
	mechanics: { { id: string, matched: { string }, confidence: number } },
	goals: { string },
	constraints: { string },
	complexity: string,
	unknownFeatures: { string },
	normalizedPrompt: string,
}

export type PlanStep = {
	id: string,
	name: string,
	kind: string, -- "build" | "test" | "save"
	mechanicId: string?,
	successCriteria: { string },
}

export type Plan = {
	mode: string,
	title: string,
	mechanics: { string }, -- ordre de construction (dépendances résolues)
	steps: { PlanStep },
	complexity: string,
	complexityScore: number,
	notes: { string },
}

export type Profile = {
	id: string,
	name: string,
	description: string,
	specialties: { string },
	stats: { [string]: number },
	level: number,
	experience: number,
	skills: { string },
	evolutions: { string },
	simulated: boolean,
}

export type ParamSpec = {
	type: string, -- "number" | "boolean" | "string"
	min: number?,
	max: number?,
	default: any,
	integer: boolean?,
	allowed: { string }?,
}

export type MechanicDef = {
	id: string,
	name: string,
	description: string,
	version: string,
	params: { [string]: ParamSpec },
	dependencies: { string },
	builder: string, -- module responsable
	events: { string },
	tests: { string },
	status: string,
	keywords: { string }?, -- mots-clés FR/EN utilisés par le PromptEngine
}

export type CheckResult = {
	id: string,
	name: string,
	passed: boolean,
	details: string?,
}

export type QualityReport = {
	executed: boolean,
	passed: boolean,
	score: number,
	checks: { CheckResult },
	failures: { CheckResult },
}

return {}

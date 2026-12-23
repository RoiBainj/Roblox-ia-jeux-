--!strict
--[[
	NextStep — la prochaine chose à faire, affichée en permanence au joueur.

	NextStep.of({ hasGame, current?, publishedCount?, visits?, level?, levelAt?, nextLevelAt? })
		current = le jeu du terrain { finished, published } ; sans lui, ses jeux déjà publiés comptent
		-> { id, text, value?, goal? }    value / goal : la barre, absente quand il n'y a rien à mesurer
		id : "create" | "finish" | "publish" | "visits" | "level" | "max"
]]

local NextStep = {}

local FIRST_VISITS = 10

export type Step = { id: string, text: string, value: number?, goal: number? }
export type Info = {
	hasGame: boolean?,
	current: { finished: boolean?, published: boolean? }?,
	publishedCount: number?,
	visits: number?,
	level: number?,
	levelAt: number?,
	nextLevelAt: number?,
}

function NextStep.of(info: Info): Step
	if not info.hasGame then
		return { id = "create", text = "Crée ton premier jeu" }
	end
	local current = info.current
	local published = (info.publishedCount or 0) > 0
	if current then
		published = current.published == true
	end
	if not published then
		if current and current.finished then
			return { id = "publish", text = "Publie ton jeu" }
		end
		return { id = "finish", text = "Finis ton jeu pour le publier" }
	end
	local visits = info.visits or 0
	if visits < FIRST_VISITS then
		return {
			id = "visits",
			text = ("Attire %d visites (%d / %d)"):format(FIRST_VISITS, visits, FIRST_VISITS),
			value = visits,
			goal = FIRST_VISITS,
		}
	end
	local goal = info.nextLevelAt
	if not goal then
		return { id = "max", text = "Studio au niveau maximum" }
	end
	local from = info.levelAt or 0
	return {
		id = "level",
		text = ("Studio niveau %d : %d / %d visites"):format((info.level or 1) + 1, visits, goal),
		value = visits - from,
		goal = goal - from,
	}
end

return NextStep

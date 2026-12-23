--!strict
--[[
	StudioRanking — les studios du serveur, du plus visité au moins visité.

	StudioRanking.order({ { index, name, visits } }) -> { { index, name, visits, place } }
		même nombre de visites : même place, puis par nom
	StudioRanking.lines(ordered, count) -> { string }    toujours `count` lignes, pour le mur du Market
]]

local StudioRanking = {}

export type Studio = { index: number, name: string, visits: number }
export type Ranked = { index: number, name: string, visits: number, place: number }

function StudioRanking.order(studios: { Studio }): { Ranked }
	local ordered: { Ranked } = {}
	for _, s in ipairs(studios) do
		table.insert(ordered, { index = s.index, name = s.name, visits = s.visits, place = 0 })
	end
	table.sort(ordered, function(a: Ranked, b: Ranked)
		if a.visits ~= b.visits then
			return a.visits > b.visits
		elseif a.name ~= b.name then
			return a.name < b.name
		end
		return a.index < b.index
	end)
	for i, s in ipairs(ordered) do
		local above = ordered[i - 1]
		s.place = above and above.visits == s.visits and above.place or i
	end
	return ordered
end

function StudioRanking.lines(ordered: { Ranked }, count: number): { string }
	local lines = {}
	for i = 1, count do
		local s = ordered[i]
		lines[i] = s and ("%d.   %s — %d visite%s"):format(s.place, s.name, s.visits, s.visits > 1 and "s" or "")
			or ("%d.   —"):format(i)
	end
	return lines
end

return StudioRanking

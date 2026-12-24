--!nonstrict
--[[
	StoreRules — règles pures du store de jeux (partagées client / serveur).

	Entrée de catalogue : { id, owner, ownerName, name, description, icon, theme, projectId,
	                        at (publication), upd (mise à jour), v (visites), u (pouces haut), d (pouces bas) }
]]

local Rules = {}

Rules.REVIEW_MIN, Rules.REVIEW_MAX = 3, 200
Rules.MAX_REVIEWS = 50 -- avis gardés par jeu (les plus récents)
Rules.REPORTS_TO_HIDE = 3
Rules.ROW = 16 -- jeux par rangée
Rules.MAX_RESULTS = 60

-- décors dans l'ordre des filtres (ids de Engines/Themes)
Rules.THEMES = {
	{ id = "Jungle", name = "Jungle" },
	{ id = "Ice", name = "Glace" },
	{ id = "Night", name = "Nuit" },
	{ id = "Lava", name = "Volcan" },
	{ id = "Candy", name = "Bonbons" },
	{ id = "Space", name = "Espace" },
}

function Rules.isTheme(id)
	for _, t in ipairs(Rules.THEMES) do
		if t.id == id then
			return true
		end
	end
	return false
end

function Rules.gameKey(ownerUserId, localId)
	return ("%d_%s"):format(ownerUserId, localId)
end

-- part de pouces hauts (0 à 1), ou nil sans vote
function Rules.ratio(e)
	local total = e.u + e.d
	return total > 0 and e.u / total or nil
end

-- borne basse de Wilson (95 %) : 1 vote positif ne passe pas devant 90 votes sur 100
function Rules.confidence(e)
	local n = e.u + e.d
	if n == 0 then
		return 0
	end
	local z, p = 1.96, e.u / n
	return (p + z * z / (2 * n) - z * math.sqrt((p * (1 - p) + z * z / (4 * n)) / n)) / (1 + z * z / n)
end

-- tendance : visites pondérées par la note, qui s'usent avec l'âge du jeu
function Rules.trend(e, now)
	local hours = math.max(0, now - e.at) / 3600
	return (e.v + 1) * (0.5 + Rules.confidence(e)) / (hours + 12) ^ 0.8
end

-- trie une copie de la liste (égalités : id, pour un ordre stable)
function Rules.sorted(list, score)
	local scored = {}
	for _, e in ipairs(list) do
		table.insert(scored, { e = e, s = score(e) })
	end
	table.sort(scored, function(a, b)
		if a.s ~= b.s then
			return a.s > b.s
		end
		return a.e.id < b.e.id
	end)
	local out = {}
	for i, x in ipairs(scored) do
		out[i] = x.e
	end
	return out
end

-- minuscules sans accents : « Forêt » se trouve en tapant « foret »
function Rules.fold(text)
	local ok, nfd = pcall(utf8.nfdnormalize, text)
	return ((ok and nfd or text):gsub("\204[\128-\191]", ""):gsub("\205[\128-\175]", ""):lower())
end

-- chaque mot cherché doit être dans le nom, le créateur ou la description
function Rules.matches(e, query, theme)
	if theme and e.theme ~= theme then
		return false
	end
	local hay = Rules.fold(table.concat({ e.name, e.ownerName, e.description or "" }, " "))
	for word in Rules.fold(query or ""):gmatch("%S+") do
		if not hay:find(word, 1, true) then
			return false
		end
	end
	return true
end

return Rules

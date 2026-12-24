--!nonstrict
--[[
	Quiz — une affirmation, deux plateaux : le mauvais tombe. Une affirmation sur deux est un calcul
	tiré au hasard. Questions communes, score par joueur.
	Ajouter une question : une ligne { texte, vrai ? } dans QUESTIONS.
]]

local ASK, DROP, REST = 10, 2.5, 2.5

local QUESTIONS = {
	{ "Une araignée a huit pattes.", true },
	{ "La Terre tourne autour du Soleil.", true },
	{ "Le kangourou vit à l'état sauvage en Australie.", true },
	{ "L'eau gèle à 0 degré Celsius.", true },
	{ "La baleine est un mammifère.", true },
	{ "Il y a 24 heures dans une journée.", true },
	{ "Paris est la capitale de la France.", true },
	{ "Un triangle a trois côtés.", true },
	{ "Mars est surnommée la planète rouge.", true },
	{ "Le jaune et le bleu mélangés en peinture donnent du vert.", true },
	{ "Une année bissextile compte 366 jours.", true },
	{ "La chenille peut devenir un papillon.", true },
	{ "Le Nil est un fleuve d'Afrique.", true },
	{ "Jupiter est la plus grande planète du système solaire.", true },
	{ "Une guitare classique a six cordes.", true },
	{ "Les abeilles fabriquent du miel.", true },
	{ "Le Soleil est une planète.", false },
	{ "Les pingouins et les manchots vivent dans le désert du Sahara.", false },
	{ "Une minute dure 100 secondes.", false },
	{ "Un carré a cinq côtés.", false },
	{ "Rome est la capitale de l'Espagne.", false },
	{ "La Lune est plus grande que la Terre.", false },
	{ "Les poissons respirent avec des poumons comme nous.", false },
	{ "Il y a huit jours dans une semaine.", false },
	{ "Le requin est un mammifère.", false },
	{ "Un octogone a six côtés.", false },
	{ "Le Brésil se trouve en Europe.", false },
	{ "Les vaches pondent des œufs.", false },
	{ "La tour Eiffel se trouve à Londres.", false },
	{ "Le rouge est la couleur d'une émeraude.", false },
	{ "Une équipe de football aligne quinze joueurs sur le terrain.", false },
	{ "Les chauves-souris sont des oiseaux.", false },
}

local function sum()
	local a, b = math.random(3, 12), math.random(3, 12)
	local truth = math.random(1, 2) == 1
	local times = math.random(1, 2) == 1
	local result = times and a * b or a + b
	local shown = truth and result or result + ({ -2, -1, 1, 2 })[math.random(1, 4)]
	return { ("%d %s %d = %d"):format(a, times and "×" or "+", b, shown), truth }
end

return function(ctx)
	local goal = ctx.container:GetAttribute("AIC_QuizGoal")
	local plates = ctx.named("Answer_")
	if not goal or #plates < 2 then
		return nil
	end
	local done, deck = {}, {}
	local phase, left, count, question = "rest", REST, 0, nil
	local mode = { objective = ("donne %d bonnes réponses"):format(goal), questions = QUESTIONS }

	local function nextQuestion()
		count += 1
		if count % 2 == 0 then
			return sum()
		end
		if #deck == 0 then -- chaque question une fois avant d'en revoir une
			deck = table.clone(QUESTIONS)
		end
		return table.remove(deck, math.random(1, #deck))
	end

	local function solid(plate, yes)
		plate.CanCollide, plate.Transparency = yes, yes and 0 or 1
	end

	local function reset()
		phase, left, question = "rest", REST, nil
		solid(plates[1], true)
		solid(plates[2], true)
	end
	reset()

	function mode.start(player)
		done[player] = 0
		if ctx.alone(player) then
			reset()
		end
	end
	function mode.removed(player)
		done[player] = nil
	end
	function mode.missing(player)
		local n = done[player] or 0
		return n < goal and ("Bonnes réponses encore à donner : %d."):format(goal - n) or nil
	end
	function mode.status(player)
		return ("🧠 %d / %d"):format(done[player] or 0, goal)
	end
	function mode.current() -- tests
		return phase, question
	end

	function mode.step(dt, actors)
		if #actors == 0 then
			return
		end
		left -= dt
		if left <= 0 then
			if phase == "rest" then
				question = nextQuestion()
				phase, left = "ask", ASK
			elseif phase == "ask" then
				phase, left = "drop", DROP
				local right = plates[question[2] and 1 or 2]
				solid(plates[question[2] and 2 or 1], false)
				for _, actor in ipairs(actors) do
					if done[actor.player] and ctx.over(right, actor.position, 0.5, 9) then
						done[actor.player] += 1
						ctx.api.addScore(actor.player, 25)
						ctx.api.check(actor.player)
					end
				end
			else
				phase, left = "rest", REST
				solid(plates[1], true)
				solid(plates[2], true)
			end
		end
		if phase == "ask" then
			ctx.banner(("%s   %d"):format(question[1], math.ceil(left)), "info")
		elseif phase == "drop" then
			ctx.banner(question[2] and "C'était VRAI !" or "C'était FAUX !", question[2] and "ok" or "danger")
		else
			ctx.banner("Prochaine question...", "info")
		end
	end

	return mode
end

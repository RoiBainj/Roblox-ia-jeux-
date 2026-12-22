# Idées simples → vrais mini-jeux

**Demande** : pousser la génération (des mini-jeux travaillés) et la rendre très simple : quelques mots, le moins de clics possible.

## Principe
Toujours déterministe, sans modèle externe. Une idée courte choisit une **recette** (`Engines/Recipes.lua`) : genre, mécaniques, réglages équilibrés, décor et nom du jeu. Les précisions du joueur (quantités, difficulté, décor, ajouts, retraits) l'emportent toujours sur la recette.

## Recettes
Parcours (sol mortel, barres tournantes, plateformes qui disparaissent) · Tour (spirale) · Lave qui monte · Arène (épée, vagues, boss) · Survie (tenir N secondes) · Labyrinthe (fantômes) · Course (piste, haies, élans, portes) · Simulateur (pièces → améliorations → monument) · Chasse au trésor (relief, chrono).

## Règles
- Une idée = une construction immédiate, sans question. Idée inconnue : un jeu complet est quand même créé, et ce qui n'a pas été compris est dit.
- La dernière recette citée gagne ; « enlève X » retire ; « surprise » tire une idée au hasard.
- Véhicules, construction, compagnons, agriculture restent « pas encore construits » et sont annoncés comme tels.
- Aucun script dans le jeu généré. Serveur : règles (`Runtime/GameModes`, `Runtime/EnemyRuntime`). Client : animation locale (`AI_CORE_GameWorld`), calculée à partir de l'heure du serveur.
- Les jeux déjà sauvegardés se reconstruisent à l'identique : tout nouveau réglage a une valeur « comme avant ».
- Les décors choisis d'office sont toujours des décors gratuits.

## Interface
Un champ, Entrée envoie. Des idées en un clic, « Surprends-moi ». Une barre de progression, puis un gros bouton « Jouer » et des retouches en un clic.

## Approches écartées
Modèle de langage externe (coût, clé, latence, modération) ; jeux entièrement préfabriqués (pas de variété).

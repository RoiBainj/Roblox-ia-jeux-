# Refonte visuelle « Neo Developer City — le Lotus »

Demande : ville et graphismes « magnifiques », « moins cubiques », « extrêmement modernes », rendu
proche du ray tracing, plus d'interactions et de petites animations. Initiative totale laissée.

## Direction
Archipel lumineux : coques blanches courbes, verre, végétation dense, lagon turquoise. La Developer
Tower devient une tour torsadée au cœur d'un lotus géant dont les pétales s'ouvrent le jour et se
referment la nuit. Cycle jour → heure dorée → heure bleue → nuit, identique pour tous les joueurs.

## Choix
| Sujet | Retenu | Écarté |
|---|---|---|
| Éclairage | `LightingStyle.Realistic` + `PrioritizeLightingQuality` | style Soft actuel (plat) |
| « Ray tracing » | Roblox n'en propose pas : reflets d'environnement + miroir réel de la place (géométrie dupliquée sous un sol poli, ordinateur seulement) | faux shaders en images |
| Bâtiments | pièces Blender lisses (`tools/blender/neo_city.py`) | davantage de blocs |
| Eau, plages, herbe | terrain Roblox | plaque de verre |
| Vie de la ville | 100 % côté client (tramway, voitures volantes, passants, baleine holographique) | PNJ serveur |

## Contraintes conservées
- Repères, noms et attributs lus par le reste du jeu (`CityLayout`, tests CityTests / HubTests).
- Aucun script dans la ville, moins de 9 000 pièces, 80 lumières au plus.
- Si un modèle Blender manque, l'ancienne version en blocs est construite.
- Le terrain est écrit par `HubManager:Start`, jamais par `Build` (les tests construisent des villes).
- « Réduire les animations » et téléphones : effets allégés.
- Aucun faux chiffre ni faux joueur sur les écrans. Rien n'est publié sans accord.

## Ordre
1. ciel, éclairage, post-traitement ; 2. pièces Blender ; 3. tour, lotus, studios ; 4. terrain ;
5. vie et interactions ; 6. reflets ; 7. ambiances des jeux générés ; 8. tests et mesures.

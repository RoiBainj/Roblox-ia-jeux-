# Sound style : Roblox AI Studio (Developer City)

- Moteur : Roblox (sons à importer via le Créateur de ressources, puis IDs dans `AI_CORE_Shared/UITheme.lua` -> `Sounds`).
- Monde : ville de développeurs sci-fi, métal sombre, verre, néons cyan et magenta.
- Matières sonores : métal léger, verre, blips électroniques propres (triangle/sinus, un peu de ring-mod), jamais de bois ni de 8-bit criard.
- Tonalité : A majeur pentatonique (UI). Erreurs = une seule ligne descendante, jamais un accord.
- Loudness : UI de -20 à -24 LUFS, crête <= -1 dB. Hover le plus discret (-26).
- Dossier de sortie : `assets/sfx/`.

## Palette UI
| Catégorie | Fichier | Idée |
|---|---|---|
| hover | ui_hover.wav | tick de verre très court et doux |
| press | ui_press.wav | clic métal sec + blip descendant |
| open | ui_open.wav | glissando montant filtré (panneau qui s'allume) |
| close | ui_close.wav | même geste, descendant |
| success | ui_success.wav | deux notes montantes (A5 -> E6) brillantes |
| fail | ui_fail.wav | deux notes graves descendantes, feutrées |

## Palette jeu et ville
| Catégorie (UITheme) | Fichier | Idée |
|---|---|---|
| Collect | game_collect.wav | deux notes E6 -> A6, court |
| Checkpoint | game_checkpoint.wav | arpège A4 C#5 E5 |
| Hurt | game_hurt.wav | ligne descendante |
| Win | game_win.wav | arpège A4 C#5 E5 puis A5 tenu, scintillements |
| GameStart | game_start.wav | montée filtrée qui finit sur E5 |
| Respawn | game_respawn.wav | scintillement de verre A5 -> E6, discret |
| Door (3D) | city_door.wav | souffle pneumatique + petit choc de rail |
| ElevatorHum (3D, boucle) | city_elevator_hum.wav | bourdonnement A1, boucle 2 s |
| ElevatorDing (3D) | city_elevator_ding.wav | carillon E6 -> A5 (arrivé) |
| Teleport | city_teleport.wav | whoosh montant A3 -> A5 + éclat E6 |
| Notify | city_notify.wav | deux blips C#6 -> E6 (invitation) |
| Zone | city_zone.wav | souffle très doux, bandeau de zone |

## Décisions
- 2026-12-22 : palette créée pour le polish d'UI (skill roblox-ui-polish).
- 2026-12-22 : 9 sons ajoutés (victoire, entrée en jeu, réapparition, porte, ascenseur, transport, notification, zone). La victoire a son propre jingle au lieu de ui_success. Pas encore écoutés par l'utilisateur.

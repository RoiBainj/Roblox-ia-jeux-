# Nouveaux types de mini-jeux

**Demande** : reprendre les grands types de jeux Roblox pour que le générateur sache tous les faire.

## Genres ajoutés (8 → 23)
Couleurs (block party) · Sol qui s'effondre (spleef) · Pont de verre · 1, 2, 3 soleil · Balai tournant · Catastrophes · Défense de base (tower defense) · Jeu de tir · Ferme · Animaux (œufs) · Quiz vrai ou faux · Livraison · Infiltration (prison) · Football · Portes (hôtel hanté).

## Principe
- Une recette (`Engines/Recipes`), un terrain (`Engines/Builders/<Id>`) et, si besoin, des règles (`Runtime/Modes/<Id>`), chargées par `GameModes`. Ajouter un genre ne touche plus au moteur.
- Ces terrains occupent toute la carte : `accepts` liste ce qui peut s'y ajouter. Un ajout impossible (« des zombies » dans un quiz) est refusé et dit au joueur.
- `fixed` : la carte garde sa taille, même « court ». Durée et difficulté règlent les manches, la vitesse, le nombre de pièges.
- Tous se gagnent seul ; à plusieurs, le terrain est commun et chacun garde son score.
- Serveur : toutes les décisions. Client : dessin seulement.
- Œufs : payés avec les pièces du mini-jeu, jamais avec des Robux ni des DevBux.

## Écartés
Jeux qui exigent plusieurs joueurs (enquête, cache-cache, échanges) ; vraies voitures conduites ; construction libre ; jeu de rôle ouvert.

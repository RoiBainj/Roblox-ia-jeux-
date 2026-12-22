# Interface à logos et pièce DevBux — conception

Date : 2026-12-22 · Statut : validé par l'utilisateur (maquette + pièce « hexagone D »)

## Intention
Reprendre l'esprit d'interface d'un jeu Roblox populaire (capture fournie) : gros boutons carrés à logo,
nom écrit dessus, compteurs avec logo, et une interface homogène : textes centrés, bulles à la taille du texte.

## Objectifs
- En ville : Boutique et Studios à gauche, Mes jeux à droite, visites et DevBux en bas à gauche
  (en haut à gauche sur tactile : le joystick occupe le bas).
- Boutique et Mes jeux (stats) s'ouvrent en ville. Créer un jeu reste réservé au PC.
- Un logo en couleur par bouton, application, compteur : même contour, même lumière. Dessins originaux.
- DevBux garde son nom ; « DB » devient une pièce hexagonale dorée marquée « D », devant chaque montant.
- Bulles calculées d'après leur texte, mêmes marges, groupe logo + texte centré. Un logo pas encore
  chargé ne décale jamais le texte.

## Non-objectifs / interdits
- Aucun logo ni nom Robux / Roblox, aucun dessin repris de l'autre jeu. Pas de changement d'économie.

## Approches
- A (retenue) : images PNG faites maison + composants communs dans UITheme ; les écrans existants les utilisent.
- B : dessiner les logos avec des Frames : sans envoi d'image, mais lourd et grossier.
- C : images de la Creator Store : rapide, mais styles mélangés et droits incertains.

# NEO DEVELOPER CITY — refonte visuelle : conception

**But** : ville futuriste de nuit, campus mondial du jeu vidéo, sans changer le fonctionnement du jeu.

## Approches
1. **Retoucher seulement les scripts qui dessinent la ville** — choisie par l'utilisateur le 2026-12-22 (« Oui, ceux-là seulement »).
2. Modèles statiques ajoutés autour, aucun script touché — écartée : anciens bâtiments, néons et coucher de soleil resteraient.

## Contraintes
- Fichiers modifiables, et eux seuls : `World/City/{CityKit,CityAtmosphere,PlatformBuilder,StudioBuilder,MarketBuilder}.lua`. Aucun nouveau script. Ni tests, ni `CityLayout` (partagé avec l'interface), ni services.
- Noms, attributs, invites, portes, ascenseurs, quais, valeurs renvoyées : identiques.
- Moins de 9 000 pièces, 80 lumières au plus (CityTests C7). Aucun script dans la ville.
- Pas de magasin d'armes. Classements, prix et statistiques : supports vides, aucune fausse donnée. Avis d'exemple signalés comme tels.
- Rien n'est publié sans accord.

## Conception
- **Ambiance** : nuit bleutée, lumière ambiante assez haute pour les jeux construits dans la ville.
- **Palette** : bleu nuit, anthracite, blanc architectural, métal ; cyan, violet discret, or. Néon réservé aux contours, enseignes, équipements.
- **Developer Tower** (centre, modèle `HoloCore` conservé) : 4 volumes à 12 pans, environ 320 studs avec le mât, 4 écrans géants. Galerie dans la couronne du Market (Hall of Fame, Awards, statistiques, mur de classement), terrasse autour (événements, 5 maquettes de prestige, cafés).
- **Accès à la terrasse** : 2 grands escaliers extérieurs (un test existant exige 12 ascenseurs dans la ville, pas plus).
- **Market** : 6 départements inchangés, 5 stands ouverts sur la place, dont le Business Center.
- **Studios** : intérieur, lot et enseigne en place ; 12 couronnements et 6 habillages de façade différents.
- **Métro** : rail suspendu circulaire (r 214), 4 stations dans les parcs, rames fixes ; les quais de transport rapide des studios deviennent des abris de métro.
- **Espaces publics** : bordures en pierre, marquage blanc, promenade arrière (r 350), jardins, bancs, PNJ fixes, panneaux publicitaires.

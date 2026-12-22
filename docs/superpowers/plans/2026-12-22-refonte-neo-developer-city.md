# Refonte NEO DEVELOPER CITY — plan

**But** : appliquer `docs/superpowers/specs/2026-12-22-refonte-neo-developer-city-design.md`.
**Exécution** : dans cette session, tâche par tâche. Vérification : CityTests, HubTests, StudioTests et ShopTests existants, plus contrôles en Play et captures.

## Contraintes globales
Celles de la conception (5 fichiers seulement, < 9 000 pièces, ≤ 80 lumières, noms et attributs intacts).

- [ ] **0. Référence** : nombre de tests réussis, de pièces, de lumières ; liste des invites (nom, attributs, position) avant travaux.
- [ ] **1. CityKit, CityAtmosphere, PlatformBuilder** : `Kit.soft(color)`, `Kit.person(parent, cf, opts)`, `Kit.adScreen(parent, cf, w, h, title, text, opts)`, `Kit.windows(...)` ; nuit, routes, parcs, métro, promenade.
- [ ] **2. StudioBuilder** : 12 couronnements, 6 façades, abri de métro sur le quai existant.
- [ ] **3. MarketBuilder** : tour, écrans géants, galerie, terrasse, escaliers, stands, PNJ.
- [ ] **4. Vérification** : tests, comparaison des invites avec la référence, points d'arrivée, chevauchements, captures, Play.
- [ ] **5. Journal** : `AI_CORE_CHANGELOG.md`.

## Points à surveiller
- Personnage bloqué à l'arrivée (station, Market, apparition) : volume dégagé.
- Escaliers de la terrasse : montée et retour à pied.
- Jeux générés : zone de 150 x 150 toujours libre.
- Décors Blender absents en local : version en blocs correcte aussi.
- Dalles superposées : hauteurs distinctes, pas de scintillement.

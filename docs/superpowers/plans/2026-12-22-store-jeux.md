# Store de jeux BloxHub — plan

Spec : `docs/superpowers/specs/2026-12-22-store-jeux-design.md`. Exécuté dans la session.

- [x] 1. `AI_CORE_Shared/StoreRules` (classements, recherche) + `Store/StoreService` (catalogue, votes, avis, abonnements)
- [x] 2. `Core` : GetProjectStructure, BuildInZone, GamePlayers, CleanupGame ; `Store/ArenaService` (8 zones)
- [x] 3. `BloxHubService` : `.published`, SettleStoreVisits ; `Store/StoreNet` (RemoteFunction AI_CORE_Store) ; `init.server`
- [x] 4. `AI_CORE_Shared/StorePosters` + `AI_CORE_Store.client` ; bouton « Jeux » dans `AI_CORE_CityHUD`
- [x] 5. `Tests/StoreTests` dans `RunAll` ; stylua, selene, luau-lsp, `rojo build` ; Play

**À surveiller** : catalogue illisible (ne jamais l'écraser) ; écriture ratée (votes regroupés conservés) ;
deux joueurs qui lancent le même jeu en même temps ; zones toutes occupées ; joueur qui part pendant la construction.

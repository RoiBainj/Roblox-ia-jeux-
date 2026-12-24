# Stands utilisables — plan

Spec : `docs/superpowers/specs/2026-12-22-stands-utilisables-design.md`. Exécuté dans la session, branche
`stands-utilisables` (deux autres sessions modifient le dossier principal).

- [x] 1. `CityCatalog.Models`, `modelOf(profile)`, `hardwareBonus(purchases)` ; `Tools` retirés
- [x] 2. `PlayerProfile.model`, `ShopService:Equip`, `EconomyNet "Equip"`, bonus dans `BloxHubRules` / `BloxHubService`
- [x] 3. `Engines/ModelBoost` : `enrich(plan, analysis, model, registry)` dans Core (étape structure),
      `decorate(ctx)` dans `GameBuilder:_applyExtras`
- [x] 4. `MarketBuilder` : invites `AIC_Action = "Stand"`, `AIC_Menu`, `AIC_Item`
- [x] 5. `AI_CORE_Stands.client` ; anciennes fiches retirées de `AI_CORE_CityUI`
- [x] 6. Tests (`StandTests`), stylua, selene, luau-lsp, `rojo build`, Play

**À surveiller** (testé dans `StandTests`) : reprise d'une demande (ne pas enrichir deux fois) ; quantité
demandée ; ancien profil ou ancien jeu sans modèle ; équiper un modèle non acheté ; objets bonus avec le
même numéro que ceux du jeu.

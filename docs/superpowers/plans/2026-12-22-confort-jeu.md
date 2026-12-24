# Confort et sensations — plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans.

**Goal:** appliquer l'option A. **Spec:** `docs/superpowers/specs/2026-12-22-confort-jeu-design.md`
**Architecture:** règles pures dans `AI_CORE_Shared/GameFeel.lua` (testées) ; aimant côté serveur dans
`AdventureRuntime` ; effets côté client.

## Global Constraints
Valeurs : réapparition 1.5 ; marge 0.12 ; tampon 0.15 ; aimant 5 studs ; série 2 s, +0.08, max 1.6.

## Review Focus
- Assis au PC (JumpPower 0) ou hors jeu : aucun saut forcé.
- Saut normal au sol : jamais de second saut en l'air.
- Aimant : joueur mort ou objet déjà pris : rien n'est compté.
- Rejouer : remet bien les objets à zéro.

## Tâches
- [ ] 1. Vies : modifier G7 (`Collected` = 1 après la perte des vies, `Taken` non vide) ; `resetRun(player, s, keepItems)`.
- [ ] 2. Aimant : test G15 `controller.magnet(player, position: Vector3) -> number` (loin : 0 ; sur l'objet : 1 ; redit : 0) ;
  boucle Heartbeat (0,1 s) dans `AdventureRuntime.Start`.
- [ ] 3. `GameFeel.comboPitch(streak: number) -> number` et `GameFeel.newJump() -> jump`, avec
  `jump:request(t, grounded) -> boolean`, `jump:step(t, grounded) -> boolean`, `jump:jumped()` ; suite `GameFeelTests` ajoutée à `RunAll`.
- [ ] 4. Client : `AI_CORE_JumpAssist.client.lua` (+ `default.project.json`, `Players.RespawnTime` = 1.5) ;
  `UITheme.play(category, pitch?)` ; vol de l'objet et son en série dans `AI_CORE_GameFX`.
- [ ] 5. stylua, selene, `rojo build`, `RunAll` dans Studio, essai en Play.

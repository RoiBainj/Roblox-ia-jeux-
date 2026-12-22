# Interface à logos — plan

**Goal:** écran en ville à gros boutons, pièce DevBux partout, bulles ajustées au texte.
**Spec:** docs/superpowers/specs/2026-12-22-interface-logos-design.md
**Exécution:** native, dans la session.

## Review Focus
- logo non chargé : texte centré, rien de décalé ; montant toujours lisible
- petit écran (iPhone paysage) : rien sous le joystick ni hors écran
- Boutique ouverte en ville puis PC allumé : une seule instance montée
- très grands nombres et noms de studio longs : pas de débordement
- pendant un jeu généré et au PC : l'écran de ville est masqué

- [ ] 1. `tools/icons/make_logos.py` -> assets/logos/{svg,png}/*.png (256 px), envoi Open Cloud, `UITheme.Logos`
- [ ] 2. `UITheme.short(n)` (test : 999 -> "999", 18600 -> "18,6K", 1000000 -> "1M"), `logo`, `labelLogo`,
      `fitBubble`, `hudButton` ; attribut `AIC_TotalVisits` (test dans EconomyTests)
- [ ] 3. `AI_CORE_CityHUD.client.lua` : boutons, compteurs, fenêtre en ville ; panneau Studios relié
- [ ] 4. DevOS, Boutique, Stats, BloxHub : logos et pièce
- [ ] 5. HUD de jeu, notifications, bandeau, invitation : `fitBubble`
- [ ] 6. Tests, Play ordinateur + téléphone simulé, changelog

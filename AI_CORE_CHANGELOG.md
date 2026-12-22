
## 0.5.8 — 2026-12-22 — build publié dans l'expérience par Open Cloud
- `tools/roblox/publish_place.py` : envoie un `.rbxl` dans une place (API Place Publishing, version `Saved` ou `Published`). La publication par Studio échouait (liste des expériences : « Échec de la récupération », session web de Studio sans authentification).
- Clé Open Cloud : système `universe-places` (write) **limité à l'expérience « Roblox AI Studio »**, en plus de `assets` (read/write) et `asset-permissions` (write).
- `RobloxAIStudio_test23.rbxl` (stylua, selene, luau-lsp, `rojo build` OK) envoyé dans la place 100553233811972 (univers 10792684789) : **version 5, `Saved`** (pas encore en ligne). Expérience toujours privée.
- **Non vérifié** : affichage des 20 modèles Blender dans la place (permission d'univers accordée, mais aucun Play dans l'expérience publiée n'a encore été fait).
- **Republié le 2026-12-22 : version 6** de la place `100553233811972` (expérience `10792684789`, toujours privée), envoyée en « Published » par `tools/roblox/publish_place.py` (clé Open Cloud de l'utilisateur, limitée à cette expérience), depuis `rojo build` → `RobloxAIStudio_pub.rbxl` avec les 28 icônes et les 18 sons.
- Vérifié avant : dans une place locale (non rattachée à l'expérience), les icônes sont placées mais leurs images ne se chargent pas (« Authentication required to access Asset ») : c'est attendu pour des contenus « Restreints ». **Non vérifié dans la place publiée** : la session de Studio demande une reconnexion au compte Roblox.
- 2026-12-22 : `RobloxAIStudio_test23.rbxl` publié en ligne (`Published`) dans la place 100553233811972 : **version 7**. Expérience toujours privée (propriétaire seul). Affichage des décors Blender en jeu : à vérifier.

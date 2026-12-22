# Roblox AI Studio

Expérience Roblox « Roblox AI Studio » : le système AI CORE (génération de jeux à partir d'un prompt) et la ville Developer City.
Le code est synchronisé dans Studio avec [Rojo](https://rojo.space) (`default.project.json`).

## Organisation

| Dossier / fichier | Contenu |
|---|---|
| `src/` | Code Luau synchronisé par Rojo (serveur, partagé, scripts client) |
| `default.project.json` | Arborescence Rojo |
| `RobloxAIStudio_test23.rbxl` | Place de référence actuelle |
| `places/archive/` | Anciennes places (test6 à test26), gardées en local, non suivies par git |
| `docs/` | Architecture, tests, changelog, audit, prompts de travail |
| `assets/` | Contenus finaux : modèles Blender (`meshes/`), icônes (`icons/`), sons (`sfx/`), identifiants Roblox envoyés |
| `sfx/` | Atelier son : réglages de synthèse, prises, pages d'écoute, guide de style |
| `tools/` | Scripts : génération Blender, icônes, envoi Open Cloud |
| `captures/` | Captures d'écran et aperçus Blender |

## Démarrer

1. Ouvrir `RobloxAIStudio_test23.rbxl` dans Roblox Studio.
2. `rojo serve`, puis se connecter avec le plugin Rojo.
3. Détails d'installation et tests : [docs/AI_CORE_README.md](docs/AI_CORE_README.md) et [docs/AI_CORE_TESTING.md](docs/AI_CORE_TESTING.md).

## Clés

Les scripts de `tools/roblox/` lisent `ROBLOX_API_KEY` et `ROBLOX_CREATOR_ID` dans les variables d'environnement (`tools/roblox/set_key.ps1`). Aucune clé n'est stockée dans le dépôt.

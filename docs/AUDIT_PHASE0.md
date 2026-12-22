# AUDIT PHASE 0 — ROBLOX AI STUDIO

Date : 2026-12-21. Aucun fichier existant modifié ou supprimé.

## 1. Constat principal

Le prototype « AI CORE v1.0 » n'existe pas dans le dossier du projet.

Le dossier `jeux roblox ia` contient un seul fichier : `PROMPT_CLAUDE_CODE_V3.md.txt` (le cahier des charges, 868 lignes).

Recherches faites :
- Dossier du projet : un seul fichier.
- Recherche dans `C:\Users\ferna` (profondeur 5) de `AIProfiles`, `PromptEngine`, `InnovationEngine`, `GameBuilder`, `AIService`, `AIInterface`, `*.rbxl`, `*.rbxm` : aucun résultat.
- Dossier voisin `jeux roblox` : projet Rojo distinct (jeu de mascottes/capture, ProfileStore, TweenPlus). Il ne contient aucun module AI CORE. Ce n'est pas le prototype.

Conséquence : les 12 points à examiner en PHASE 0 (AIProfiles, PromptEngine, InnovationEngine, GameBuilder, AIService, AIInterface, RemoteEvents, dépendances, structure, sécurité, fonctionnement) ne peuvent pas être audités. Il n'y a aucun script à lire. Je n'invente donc aucune erreur de code.

Le prototype est probablement dans Roblox Studio (place non exportée) ou dans une conversation. Voir la section 4.

## 2. Audit du cahier des charges (seul élément existant)

Points à corriger ou à trancher avant la PHASE 1 :

| # | Sujet | Problème | Correction proposée |
|---|---|---|---|
| 1 | Nom du fichier | `.md.txt` : double extension | Renommer en `PROMPT_CLAUDE_CODE_V3.md` (à ta validation) |
| 2 | Contradiction PHASE 0 | Demande d'auditer un prototype absent | Fournir le prototype, ou requalifier la PHASE 0 en « démarrage à zéro » |
| 3 | Génération de jeu sans API payante | « Comprendre une demande en langage naturel » sans LLM est limité : l'analyse sera à base de règles et mots-clés | Moteur algorithmique à gabarits (templates paramétrés). Les LLM gratuits restent optionnels (PHASE 9) |
| 4 | Génération à l'exécution dans Roblox | Un script serveur ne peut pas créer de scripts à l'exécution (`Script.Source` est inaccessible hors plugin Studio) | Choisir : (a) plugin Studio qui construit le jeu, ou (b) mécaniques pré-écrites activées par données (recommandé) |
| 5 | HttpService | Bloqué en Studio par défaut, appels sortants limités | Garder les services externes facultatifs, comme prévu |
| 6 | DataStore / MemoryStore | Quotas et taille (4 Mo par clé DataStore) | Stocker des plans JSON compacts et versionnés, pas des jeux entiers |
| 7 | Profils GPT/Claude/Gemini/Grok | Risque de faire croire à de vrais appels | Étiquette « simulé » obligatoire dans l'UI et les données (déjà exigé §7.1) |
| 8 | Tests | Pas d'exécution Roblox locale ici | Séparer logique pure (testable avec Lune/TestEZ) et code dépendant de Roblox (testé en Studio) |

## 3. Sécurité (par conception, avant tout code)

À imposer dès la PHASE 1 :
- Aucun `loadstring` ni exécution du texte utilisateur.
- Chaque RemoteEvent : validation de type, taille et fréquence côté serveur.
- Aucun secret dans un LocalScript.
- Données sauvegardées validées par schéma et versionnées.

## 4. Corrections prioritaires et ordre

1. **Bloquant** : récupérer le prototype AI CORE v1.0 (export `.rbxl`/`.rbxm`, dossier Rojo, ou scripts collés). Sans cela, la PHASE 0 est incomplète.
2. Décider de l'approche de génération (point 4 du tableau) : plugin Studio ou mécaniques pré-écrites pilotées par données.
3. Renommer le fichier prompt.
4. Si aucun prototype n'existe : démarrer la PHASE 1 à zéro.

## 5. Arborescence recommandée (projet Rojo)

```
jeux roblox ia/
  default.project.json
  README.md  ARCHITECTURE.md  ROADMAP.md  CHANGELOG.md  TESTING.md  DECISIONS.md
  src/
    shared/   (Types, Schemas, MechanicRegistry, ProfileData)
    server/   (AIService, AICore, PromptEngine, PlanningEngine,
               InnovationEngine, GameBuilder, ProgressionEngine, SaveManager)
    client/   (AIInterface)
  tests/      (logique pure)
```

## 6. Critère de validation PHASE 0

Non atteint : le prototype est introuvable, donc il n'est pas compris. Les corrections prioritaires sont identifiées, mais seulement au niveau du cahier des charges.

La PHASE 1 n'est pas commencée.

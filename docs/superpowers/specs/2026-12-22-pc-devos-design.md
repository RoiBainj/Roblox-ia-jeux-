# PC « DevOS » : créer, tester, publier et vivre de ses jeux — conception

Date : 2026-12-22 · Statut : validé le 2026-12-22 (à confirmer)

## 1. Intention

Aujourd'hui, dans Roblox AI Studio, on crée un jeu depuis un panneau AI CORE qui s'ouvre n'importe où
(bouton « Mon studio » en bas à gauche, ou invite « Ouvrir AI CORE » au poste du studio).

On veut que **créer un jeu soit une activité physique dans le monde** : le joueur marche jusqu'au PC de
son studio, s'assoit, et un **bureau d'ordinateur ressemblant à Windows 11** remplit l'écran. Ses
applications servent à fabriquer le jeu, le tester, le publier sur une **plateforme imaginaire**
(« BloxHub »), puis à suivre ses **statistiques** et les **DevBux** qu'il rapporte, comme un vrai
développeur Roblox. Les DevBux servent à progresser.

Succès = un joueur comprend sans explication la boucle : *s'asseoir → décrire son jeu → tester →
publier → voir les visites et les gains monter → acheter mieux → refaire un meilleur jeu*.

## 2. Objectifs

1. Le PC du studio est le **seul** endroit où l'on crée (le bouton flottant « Mon studio » disparaît).
2. Assis au PC, le joueur **reste au PC** : personnage assis, caméra fixe, aucun déplacement tant que
   le PC est allumé. On en sort par **Démarrer → Éteindre** (ou en lançant un test).
3. Bureau **DevOS** au look Windows 11 : fond d'écran, fenêtres à coins arrondis (déplacer, réduire,
   fermer), barre des tâches centrée, menu Démarrer, horloge, solde DevBux.
4. Applications :
   - **Assistant IA** : la conversation AI CORE actuelle (génération par prompt), avec boutons
     **Tester** et **Publier**.
   - **Mes projets** : l'Historique et le Catalogue actuels.
   - **BloxHub** (dans une fenêtre de navigateur) : page de publication (nom, icône parmi une liste,
     description), page publique du jeu, bouton « Mettre à jour ».
   - **Stats** : visites, joueurs en ligne, « j'aime », taux de retour, DevBux gagnés, courbe récente.
   - **Boutique** : déblocages, publicité, améliorations du studio (voir §5).
5. **Tester** : le joueur se lève, est téléporté dans son jeu (mécanisme « Jouer » existant), et un
   bouton « Retour au PC » le ramène assis devant le bureau, fenêtres restaurées.
6. **Monnaie DevBux**, simulée, gérée et sauvegardée par le serveur.

## 3. Non-objectifs

- Faire écrire du vrai code au joueur ou exécuter du code tapé en jeu (impossible et interdit).
- Un éditeur libre de blocs (option C écartée).
- Donner ou afficher de vrais Robux ; aucun achat en Robux dans cette version.
- Rendre la plateforme BloxHub visible hors du PC (le PUBLISH CENTER physique du marché reste un décor
  pour l'instant ; il pourra plus tard afficher un classement).

## 4. Anti-objectifs (échec même si « ça marche »)

- Le mot **« Robux »** ou un logo Roblox/Windows/Microsoft dans l'interface : risque de modération
  (« Robux gratuits ») et de marque. Le système s'appelle **DevOS**, la plateforme **BloxHub**.
- Un joueur coincé au PC (sortie impossible, bug de caméra après un test, mort pendant qu'il est assis).
- Des DevBux falsifiables par le client, ou des gains astronomiques en laissant tourner la nuit.
- Illisible sur téléphone.

## 5. Économie DevBux

**Monnaie.** DevBux (symbole proposé : « DB »). Elle **remplace** la monnaie « Crédits » déjà déclarée
mais jamais utilisée dans `CityCatalog` (`Catalog.Currency`) : une seule monnaie dans le jeu.

**Plusieurs jeux par joueur** (décision de l'utilisateur). Chaque jeu publié est un **instantané
sauvegardé** : la demande et le plan qui permettent de le reconstruire, le score qualité, la page
BloxHub (nom, icône, description), la date de publication, le minuteur de nouveauté, les stats cumulées.
Tous les jeux publiés rapportent **en même temps**.
- Générer dans l'Assistant IA crée un **brouillon**. « Publier » en fait un nouveau jeu ; « Mettre à
  jour » remplace un jeu déjà publié par le brouillon (il garde ses stats, sa nouveauté se recharge un peu).
- Le terrain derrière le studio n'accueille qu'**un jeu à la fois** : le dernier brouillon pendant
  qu'on crée ou teste, sinon celui que le directeur choisit dans Mes projets (« Mettre sur le terrain »),
  ce qui le reconstruit. Seul ce jeu reçoit les **vraies visites** de la dalle « Jouer ».

**DevBux à chaque joueur** (décision de l'utilisateur). Solde, jeux et stats sont rangés par joueur
(clé userId), jamais par studio. Les gains d'un jeu vont au joueur qui l'a publié, et chacun
dépense seul. Les améliorations du studio achetées par le directeur s'appliquent à son studio.

**Gains (simulés côté serveur, chaque minute pour chaque jeu publié).**
- Visites/minute = base × qualité × page × pub × nouveauté.
  - *qualité* : score du QualityEngine (0–1) et nombre de mécaniques réellement construites ;
  - *page* : nom, icône et description remplis (chaque élément manquant pénalise) ;
  - *pub* : multiplicateur temporaire acheté en Boutique ;
  - *nouveauté* : bonus qui décroît après la publication et se recharge un peu à chaque « Mettre à jour »
    avec un jeu modifié.
- Joueurs en ligne, « j'aime » et taux de retour sont dérivés des visites et de la qualité (avec un peu
  d'aléatoire pour que ça vive).
- DevBux gagnés = f(visites, taux de retour). Les **vraies visites** (joueurs du serveur passés par la
  dalle « Jouer ») comptent en plus et rapportent davantage.
- **Hors ligne** : au retour, rattrapage des gains limité à **8 h**.

**Dépenses (Boutique), par priorité.**
1. **Déblocages** pour l'Assistant IA : les **décors** (6 aujourd'hui). *Choix de Claude* : Jungle,
   Glace et Nuit gratuits au départ ; Volcan, Bonbons et Espace payants. Nouvelle section `Themes`
   dans `CityCatalog`. Pas de « réglages » vendus tant qu'aucun n'existe vraiment ; les mécaniques
   futures (quand elles seront construites) rejoindront cette section.
2. **Publicité BloxHub** : campagnes de durée limitée (ex. 10 min ×2 visites), une à la fois par jeu.
3. **Améliorations du studio** : articles `Hardware` (PC Starter → AI Supercomputer, écrans…) et
   `Tools` déjà listés dans `CityCatalog`, avec leurs prix. Effet visible : le PC 3D change, et un
   meilleur PC donne un petit bonus (qualité perçue ou vitesse de génération).

**Niveau du studio** (*choix de Claude*). `CityCatalog` verrouille déjà des articles par niveau
(`level`, `unlock = "level"`), mais rien ne fait monter le niveau. Le niveau monte avec le **total de
visites cumulées** de tous les jeux publiés (paliers croissants). La Boutique respecte les verrous :
un article au-dessus du niveau est visible mais grisé (« Niveau N requis »). Les articles
`unlock = "level"` restent gratuits une fois le niveau atteint.

**Règles.** Tout achat et tout gain sont décidés par le serveur, prix lus dans `CityCatalog`. Solde,
jeux publiés, stats cumulées et achats sont sauvegardés (DataStore, via le SaveManager existant ou un
magasin dédié du même style).

## 6. Approches envisagées

Pour l'affichage du bureau :
- **A. Bureau DevOS en ScreenGui qui réutilise l'interface AI CORE existante** (le panneau de conversation,
  l'Historique et le Catalogue deviennent le contenu de fenêtres). Rien ne se perd, rapide. **Retenu.**
- B. Tout réécrire de zéro en applications : même résultat, plus long, plus de risque de régression.
- C. Bureau affiché sur l'écran 3D du PC (SurfaceGui) : immersif mais illisible sur mobile.

Pour garder l'effet « je m'assois au PC », la caméra zoome d'abord sur l'écran 3D, puis le bureau
remplit l'écran. Le choix A est celui de Claude (l'utilisateur a laissé le « comment »).

Pour la création du jeu, l'utilisateur a choisi **l'Assistant IA (prompt)** plutôt qu'une app de
réglages ou un éditeur de blocs. Pour les DevBux, il a choisi **les trois usages** (§5).

## 7. Découpage

Trois étapes, chacune livrée et testée en Play avant la suivante :
1. **PC + DevOS** : s'asseoir, caméra, bureau, fenêtres, Assistant IA, Mes projets, Tester / Retour au
   PC, Éteindre. Le bouton flottant disparaît.
2. **BloxHub + Stats + DevBux** : publication, page du jeu, simulation, sauvegarde, rattrapage hors ligne.
3. **Boutique** : déblocages, publicité, améliorations du studio (avec changement visuel du PC).

## 8. Contraintes

- Rojo + Luau, conventions du projet (stylua, selene, tests dans `Tests/` lancés par `RunAll`).
- Serveur autoritaire ; le client envoie seulement des demandes.
- Textes saisis par le joueur (nom et description du jeu) filtrés par TextService avant affichage.
- Mobile : tout doit tenir sur un téléphone en paysage (≈ 375 px de haut), comme le panneau actuel.
- Un seul PC par studio ; seul le propriétaire (et les membres ?) l'utilise — voir §9.

## 9. Laissé au constructeur / à trancher

- Formules exactes et équilibrage des gains (cible : premier achat utile en ~15 min de jeu actif).
- Détails visuels de DevOS (fond d'écran, icônes : réutiliser `assets/icons` et `UITheme`).
- *Choix de Claude* : les membres d'un studio utilisent les postes de travail secondaires, avec leur
  propre DevOS, leurs jeux et leurs DevBux. Le PC principal et le choix du jeu sur le terrain restent
  au directeur ; les jeux des membres reçoivent seulement des visites simulées.

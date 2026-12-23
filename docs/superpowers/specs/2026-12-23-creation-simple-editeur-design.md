# Créer un jeu aussi simplement que dans Mario Maker

Date : 2026-12-23 · Validé par l'utilisateur (« Oui, valide »).

## Intention

Demande : « simplifier le plus possible la génération de jeux », en s'appuyant sur Mario Maker ; garder
l'IA mais « vraiment la simplifier » ; « quand on arrive dans le jeu, qu'on comprenne directement ce
qu'il faut faire, c'est quoi le but, pourquoi ».

Choix de l'utilisateur : **les joueurs posent des pièces à la main, avec l'IA** (l'IA fait la base, le
joueur la modifie). Le reste de ce document est une proposition du constructeur.

Lecture du pourquoi (supposée, non confirmée) : un nouveau joueur doit s'amuser dès la première minute
au lieu de partir parce qu'il est perdu.

## Aujourd'hui

- Arrivée : cinq boutons, des compteurs, une ligne « Fonde ton studio ! ». Aucun but expliqué.
- Création : ouvrir Studios → Fonder → aller au PC → s'asseoir → choisir une idée → Jouer.
- IA : 25 idées, trois onglets, une discussion.
- Le joueur ne peut ni poser ni déplacer une pièce. Un jeu est sauvegardé comme une recette
  (mécaniques + réglages), pas comme une liste de pièces.
- Dans la place publiée, seul le propriétaire de l'expérience peut créer (`RestrictToAllowList`).
- Le mur « MEILLEURS STUDIOS » de la ville est vide : « devenir n°1 » ne mène à rien.

## Objectifs

1. Un nouveau joueur sait quoi faire et pourquoi en lisant un seul écran.
2. Trois appuis au plus entre l'arrivée et son premier jeu jouable, sans marcher.
3. Poser, déplacer, effacer une pièce sans mode d'emploi, à la souris comme au doigt.
4. Passer de « Modifier » à « Tester » en moins de deux secondes.
5. Ne jamais perdre une pièce posée à la main à cause de l'IA.

**Hors périmètre** : pièces à la main dans les genres à terrain imposé (quiz, football, ferme, labyrinthe…),
création à plusieurs en même temps, scripts ou règles personnalisés, import de modèles, modèle de langage
externe.

**Échecs à éviter** : un éditeur puissant mais intimidant ; un tutoriel à lire ; une ville devenue
inutile ; un jeu publié impossible à finir ; un faux chiffre affiché.

## Le parcours du joueur

### 1. Arrivée
Un seul écran, par-dessus la ville floutée, à chaque connexion :

- titre **Crée ton jeu.** puis « Fais-y jouer les autres et deviens le studio n°1 ! » ;
- trois dessins : Crée → Publie → Gagne des visites ;
- un énorme bouton **Créer mon jeu** ; un plus petit **Jouer** (ouvre le store de jeux).

Un joueur qui a déjà un jeu voit **Continuer « Nom du jeu »** en grand, puis « Nouveau jeu » et « Jouer ».
Fermer l'écran (croix) laisse en ville. L'écran attend que l'appareil et le profil du joueur soient chargés (5 secondes au plus), pour ne
pas changer de bouton sous le doigt.

### 2. Création
- **Six grandes images** : Parcours, Tour, Course, Arène, Survie, Trésor. Toutes acceptent l'éditeur.
- **Surprends-moi**, un champ « ou écris ton idée… », et un petit **Plus d'idées** (les autres genres).
- Un appui lance la construction. Le premier studio libre est attribué d'office. Le joueur voit son
  terrain pendant la construction, puis arrive directement dans son jeu, en mode Tester.
- Pas de discussion, pas d'onglets, pas de catalogue : l'ancien panneau de l'Assistant est **retiré**. Les
  anciens jeux restent dans « Mes projets » ; en ouvrir un le remet sur le terrain.

### 3. Le but, dans chaque jeu
À l'entrée d'un jeu (le sien ou celui d'un autre), une carte de 3 secondes : nom du jeu, dessin et **une
phrase** (« Ramasse 8 pièces, puis atteins l'arrivée »). Un appui la ferme. Pas de danger ni de chrono
pendant la carte. « Rejouer » ne la remontre pas.

### 4. Modifier
Un gros bouton **Modifier** ⇄ **Tester**, au même endroit dans les deux modes, visible du créateur seul.

En mode Modifier :
- vue de trois quarts au-dessus du terrain ; glisser déplace la vue, pincer ou molette zoome, deux
  boutons tournent la vue d'un quart de tour ;
- **barre de dix pièces** en bas : Plateforme, Plateforme fragile (disparaît), Mur, Barre qui tourne,
  Sol piquant, Ennemi, Pièce, Trampoline, Drapeau (point de contrôle), Arrivée ;
- choisir une pièce puis toucher le décor : elle se pose sur ce qu'on touche, alignée sur une grille ;
- **quatre « + » autour d'une plateforme touchée** : un appui pose la suivante à la bonne distance de saut ;
- toucher une pièce posée : poignée pour la déplacer, tourner, monter, descendre, effacer ;
- **Annuler** toujours visible (30 étapes) ; **Gomme** pour effacer en série ;
- une plateforme trop loin pour être atteinte devient orange, avec « Trop loin pour sauter ».
  C'est un conseil, jamais un blocage.

Le départ et l'arrivée se déplacent mais ne s'effacent pas ; il n'y a qu'une arrivée. Dans une arène ou
une survie, qui n'ont pas d'arrivée, la pièce Arrivée n'est pas proposée.

### 5. Le robot IA
Un robot dans un coin de l'écran Modifier. L'ouvrir montre quatre boutons — **Plus dur**, **Plus facile**,
**Ajoute des pièces**, **Change le décor** — et un champ d'une ligne. Il répond en une phrase.

- L'IA **retouche les pièces présentes**, elle ne reconstruit pas : le travail du joueur reste.
- Une demande à l'IA = une seule étape d'Annuler.
- Ordres compris : ajouter ou enlever un type de pièce (avec un nombre), plus dur, plus facile, changer
  le décor, ajouter ou enlever le chrono ou les vies. Sinon il le dit et montre des exemples.
- « Un autre jeu » reconstruit tout, après confirmation : « Tes pièces seront remplacées ».

Pour les genres sans éditeur, **Modifier** ouvre directement le robot ; il reconstruit comme aujourd'hui.

### 6. Publier
- Il faut **finir son jeu une fois** depuis la dernière modification. Sinon le bouton dit « Finis ton jeu
  pour le publier ». Vaut pour tous les genres, et pour la mise à jour d'un jeu déjà publié.
- À la victoire du créateur : « Bravo, ton jeu se termine ! » et un gros bouton **Publier**.
- Publication en un appui : nom et icône déjà remplis, modifiables.

### 7. Pourquoi continuer
Une seule ligne, visible en ville et en mode Modifier, qui remplace les conseils actuels. En mode Tester,
sa place est prise par le but du jeu.

| Situation | Ligne affichée |
|---|---|
| aucun jeu | Crée ton premier jeu |
| jeu jamais fini | Finis ton jeu pour le publier |
| fini, pas publié | Publie ton jeu |
| publié, moins de 10 visites | Attire 10 visites (3 / 10) |
| ensuite | prochain niveau de studio, avec sa barre |

Le mur « MEILLEURS STUDIOS » affiche les vrais studios du serveur, classés par visites totales ; le rang du
joueur apparaît à côté de la ligne (« Studio n°3 sur 7 »).

### 8. La ville
Rien n'est retiré de la ville. Avant le premier jeu créé, seuls **Créer mon jeu** et **Jeux** sont visibles ;
Boutique, Studios, Mes jeux, Progrès et les compteurs apparaissent ensuite. **Créer mon jeu** ouvre l'écran
de création partout ; le PC ouvre le même. « Mes projets » (historique) reste au PC.

## Approches pour l'éditeur

| | Principe | Pour | Contre |
|---|---|---|---|
| **A. Jeu figé en pièces — retenue** | à la première modification, le jeu construit est converti en liste de pièces ; l'éditeur et l'IA travaillent sur cette liste | rien n'est jamais perdu, simple à expliquer, jeu reconstruit à l'identique partout | il faut apprendre à l'IA à retoucher des pièces |
| B. Retouches par-dessus la recette | on garde la recette et une liste de changements | moins de travail au départ | « plus dur » reconstruit la base : pièces du joueur dans le vide ou mal placées |
| C. Éditeur séparé, terrain vide | un second outil, sans lien avec l'IA | le plus simple à programmer | page blanche, et contraire à la demande « avec l'IA » |

La vue de côté en 2D, comme Mario Maker, est écartée : les jeux existants sont en 3D.

## Comment c'est construit

**Données.** `structure.level = { v = 1, enemies = n, pieces = { … } }`, chaque pièce : type, position locale au
terrain, quart de tour, taille si elle n'est pas standard, et réglages de mouvement. La liste voyage dans la
structure déjà copiée par la sauvegarde, le terrain et le store : aucun nouveau stockage. Sans `level`, un
jeu se reconstruit exactement comme aujourd'hui.

**Conversion.** Un module lit les pièces réellement construites (étiquettes et attributs existants) et en
fait la liste. Le sol, le sol mortel, la végétation et le décor du modèle IA restent générés, non modifiables.
Les étoiles bonus, pouvoirs, collines, murs et haies déjà présents deviennent des pièces déplaçables et
effaçables, sans être proposés dans la barre. Une pièce composée (barre et son axe, arrivée et sa colonne)
compte pour une seule. Les étoiles et pouvoirs ne sont donc plus posés d'office dans un jeu figé.
Le pilier d'une tour devient un Mur et sa passerelle une Plateforme, avec leur taille d'origine.

**Construction.** `GameBuilder:Build` reste l'unique entrée. Avec `level`, les constructeurs de pièces sont
remplacés par un constructeur de niveau ; sol, chrono, vies, armes, survie, lave et décor gardent les leurs.

**Quels jeux.** Un jeu est modifiable si toutes ses mécaniques sont dans une liste autorisée : Exploration,
Parkour, Race, Relief, Collectibles, Checkpoints, Progression, Enemies, Zombies, Combat, Survival, Timer,
Lives, RisingLava. La règle regarde les mécaniques, pas le nom du genre.

**Ennemis.** Chaque Ennemi est un point d'arrivée et ajoute un ennemi au total du jeu ; l'effacer en retire un.
Zéro point = pas d'ennemis. Dans une arène ou une survie, le dernier ne s'efface pas : c'est le but du jeu.

**Drapeaux.** L'ordre d'origine est gardé. Un nouveau drapeau s'insère là où il rallonge le moins le trajet
départ → drapeaux → arrivée (sans arrivée : à la fin). Les numéros sont refaits après chaque modification.

**Trop loin.** Une plateforme est orange si aucun appui (plateforme, mur, départ, sol non mortel) n'est à moins de
7 studs à l'horizontale et 3 en dessous : les limites déjà utilisées par le contrôle qualité.

**Lave.** Sa hauteur finale est recalculée pour s'arrêter sous l'arrivée, même déplacée.

**Contrôle qualité.** Dans un jeu figé, les contrôles qui comparent à la recette (nombre d'objets, écarts,
arrivée) sont remplacés par : un départ, une arrivée si le genre en a une, au moins un but, règles actives. Retoucher
son jeu ne doit pas faire baisser sa note, qui compte dans les visites.

**Serveur seul maître.** Un nouvel événement réseau porte : ouvrir, poser, déplacer, effacer, annuler,
demander à l'IA, tester, fermer. Le serveur vérifie que le joueur est le propriétaire du terrain, que le
type existe, que la position est un nombre fini et dans le terrain (hauteur 0 à 100 : la plus haute tour actuelle atteint environ 78), et limite le rythme
(rafale de 12, puis 8 par seconde). Au plus **200 pièces** par jeu ; la barre prévient à partir de 180. Un jeu de l'IA qui dépasse
déjà ce nombre s'ouvre quand même : on peut y déplacer et effacer, pas ajouter. Le client
montre un aperçu immédiat, corrigé si le serveur refuse.

**Modifier / Tester.** Modifier arrête les règles du jeu, sort les visiteurs avec un message, met le personnage du
créateur à l'abri et prend la caméra. Tester relance les règles sur les pièces présentes, sans tout
reconstruire. Pendant ce temps, la dalle « Jouer » du terrain répond « Le créateur modifie ce jeu ». Les copies ouvertes
dans le store ne sont pas touchées.

**Fini une fois.** Le brouillon porte un drapeau « fini », mis par la victoire du créateur sur son terrain, retiré à
chaque modification, sauvegardé avec le projet, vérifié par la publication côté serveur.

**Sauvegarde.** Une version en quittant l'éditeur, à la publication, au départ du joueur, et toutes les
60 secondes s'il y a eu un changement. « Continuer » recharge le projet le plus récent sur le terrain.

**IA sur les pièces.** Le même analyseur de mots-clés, puis des opérations sur la liste. Plus dur : pièges sur des
plateformes libres, mouvements 25 % plus rapides, une plateforme sur six devient fragile, un ennemi de plus
s'il y en a. Jamais deux pièges de suite, jamais sur un drapeau, le départ ou l'arrivée. Plus facile : l'inverse,
et un drapeau de plus. Les ajouts vont sur des places libres.

**Studios.** L'attribution d'office passe par la fondation de studio existante. Un membre du studio d'un autre
joueur se voit proposer de le quitter pour créer. Les 12 studios pris : message clair et bouton Jouer. La
limite de joueurs de l'expérience doit rester à 12 ou moins.

**Entrées et écrans.** Input Action System pour les raccourcis, `PreferredInput` pour l'affichage, `Player.Presence`
pour attendre le joueur. Thème `UITheme`, affiches `StorePosters`. « Réduire les animations » respecté.

**Ouverture à tous.** `RestrictToAllowList` passe à `false`. L'expérience est privée : personne de plus n'y entre
tant que l'utilisateur ne la rend pas publique.

## Deux livraisons

1. **Comprendre et jouer en une minute** : arrivée, création en images, studio d'office, carte du but, ligne
   d'objectif, classement, « finir pour publier », publication en un appui, ouverture à tous.
2. **Poser ses pièces** : jeu figé en pièces, éditeur, robot IA sur les pièces.

Chacune est testable et publiable seule, avec son propre plan. Entre les deux, **Modifier** ouvre le robot IA
pour tous les genres. Rien n'est publié sans l'accord de l'utilisateur.

## Réussi quand

- Arrivée → jeu jouable en trois appuis au plus, chronométré sous 60 secondes par quelqu'un qui découvre.
- Une personne qui n'a jamais vu le jeu dit le but après l'écran d'arrivée, sans aide.
- Les six genres modifiables : convertir puis reconstruire donne les mêmes pièces aux mêmes places.
- « Plus dur » après des pièces posées à la main : elles sont toutes encore là.
- Un jeu jamais fini est refusé par le serveur, même si le client insiste.
- Les jeux déjà sauvegardés se reconstruisent comme avant ; les 259 tests actuels passent, adaptés seulement là
  où ce document change une règle.
- Éditeur utilisable au doigt sur un écran de téléphone simulé ; vrai téléphone à vérifier par l'utilisateur.

## Laissé au constructeur

Pas de la grille, tailles standard, courbes de caméra, sons, textes secondaires, découpage des fichiers,
présentation exacte sur petit écran.

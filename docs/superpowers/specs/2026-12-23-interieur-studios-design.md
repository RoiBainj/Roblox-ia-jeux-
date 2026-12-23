# Intérieur des studios et matériel visible — conception

**Statut** : à valider. Marques : **[toi]** = choisi par l'utilisateur, **[moi]** = proposition à corriger librement.

## But
L'intérieur actuel est fait de blocs et ne ressemble plus à la ville du Lotus. Et sur le matériel vendu
au shop, seul le niveau du PC se voit. On veut un studio beau et original, où chaque achat de
matériel se voit et donne envie du suivant.

**Réussi si** : on reconnaît chaque studio au premier regard ; un achat change visiblement le bureau ;
on peut passer du studio au shop et du shop au studio en un appui ; ça reste fluide sur téléphone.

**Raté si** : douze fois la même salle recolorée ; des hologrammes qui encombrent ; un membre qui paie
en croyant gagner un bonus ; un téléphone qui rame.

## Hors sujet
Extérieur des studios, prix et effets du matériel, modèles IA et décors du shop (non affichés dans le
studio **[toi]**), règles d'accès aux studios.

## Approches
1. **Base commune + une fiche de thème par studio + affichage des achats à part** — choisie **[toi]**.
   Une correction vaut pour les 12 ; en échange, le plan est le même partout.
2. Douze intérieurs programmés séparément : plus libre, mais chaque correction est à refaire 12 fois.
3. Douze intérieurs entiers modélisés dans Blender : lourds sur téléphone, lents à retoucher.

## Style
Labo high-tech **[toi]**, dans la langue du Lotus **[moi]** : coques blanches courbes, verre, plantes,
sol sombre poli, lignes de lumière à la couleur du studio. La ville a un cycle jour / nuit : l'intérieur
doit être beau aux deux (lumière du jour par la façade, lignes et hologrammes la nuit).

## Plan de la salle **[moi, à partir du croquis montré]**
```
                     FOND
 [ salle serveur ]  [ mur d'écrans ]  [ trophées ]
 [   vitrée      ]  [poste] [poste] [poste]
                    [poste] [poste] [poste]       au-dessus : mezzanine,
 [ escalier ]                                      salon détente et réunion
              ( cœur holographique )
                                [ bureau directeur ]
                    ENTRÉE
```
- **Cœur holographique** : dans le vide sur deux niveaux, visible depuis la rue. Socle = pièce centrale
  du thème ; au-dessus, un hologramme du jeu posé sur le terrain du studio (nom, décor, visites réelles).
  Sans jeu : « Crée ton premier jeu ». Jamais de faux chiffre.
- **Salle serveur vitrée** : serveur, refroidissement, processeur du directeur.
- **Salon** (mezzanine) : canapés, borne d'arcade, distributeur, table de réunion.
- **Mur des trophées** : jeux publiés, visites, niveau du studio, lus dans les vraies statistiques.
- Bâtiment, porte, ascenseur, les 7 postes et leurs sièges restent utilisables ; tout chemin fait au
  moins 5 studs de large.

## Les 12 thèmes **[principe : toi ; contenu : moi]**
Le thème reste attaché à l'emplacement, même si le directeur renomme son studio.

| Studio | Sol | Murs et plafond | Pièce centrale |
|---|---|---|---|
| Nova Forge | pierre sombre veinée de lumière | cuivre et coques blanches | étoile en fusion dans un creuset de verre |
| Pixel Horizon | damier de grands pixels | dégradé de coucher de soleil en carreaux | soleil en pixels qui se lève |
| Quantum Bricks | briques encastrées | blocs décalés en relief | cube qui se démonte et se remonte |
| Neon Arcade | moquette d'arcade à motifs | noir et tubes de lumière | manette géante |
| Skyline Games | verre au-dessus d'un plan de ville | lames verticales, ciel au plafond | ville miniature flottante |
| Byte Titans | plaques de métal rivetées | grandes arches de métal | buste de robot titan |
| Echo Labs | anneaux concentriques | panneaux acoustiques en vagues | onde sonore en anneaux |
| Lumen Works | pierre claire satinée | plafond en pétales lumineux | fleur de lumière |
| Orbit Studio | noir étoilé | hublots et dôme | système planétaire |
| Vertex Dynamics | triangles | facettes pliées | polyèdre qui change de forme |
| Cyber Nest | bois clair et mousse | lattes tressées, plantes | nid tressé et œuf lumineux |
| Prism Interactive | terrazzo irisé | verre dichroïque | prisme qui sépare la lumière |

Créations originales : aucun personnage ni logo existant.

## Matériel visible
| Article | Ce qu'on voit |
|---|---|
| PC Starter → AI Supercomputer | 5 tours différentes ; de 1 petit écran à un mur d'écrans courbe |
| Souris pro / Clavier mécanique | souris et tapis lumineux / clavier à touches éclairées |
| Écran 4K | grand écran courbe à la place de l'écran de base |
| Refroidissement liquide | tubes lumineux dans la tour ; cuve à bulles en salle serveur |
| Processeur Quantum | cristal sous verre dans la tour ; colonne en salle serveur |
| Carte graphique Volta | carte à ventilateurs éclairés derrière la vitre de la tour |
| Serveur de studio | baie aux voyants animés en salle serveur ; mini-baie au bureau d'un membre |

**La salle suit le PC du directeur [toi]**, chaque niveau gardant les précédents **[moi]** :
1 lumière simple · 2 lignes de lumière au sol · 3 anneaux au plafond et écrans muraux ·
4 flux de données entre postes et cœur · 5 colonne de supercalculateur reliée au cœur.

### Qui voit quoi
- Bureau principal, salle et salle serveur : achats du directeur **[toi]**.
- Chaque membre (3 au plus) reçoit un des 6 autres bureaux, avec son nom et ses achats **[toi]**. Les
  bureaux sans membre montrent l'équipement de départ **[moi]**. On peut toujours s'asseoir à n'importe
  quel poste autorisé aujourd'hui **[moi]**.
- **Hologrammes des objets non achetés [toi]** : visibles seulement par le joueur concerné, sur son
  bureau (et en salle serveur pour le directeur), avec le prix. Pour le PC, seulement le niveau
  suivant **[moi]**. L'équipement de départ reste là : le bureau n'est jamais vide **[moi]**.

## Lien avec le shop **[toi]**
- **Acheter depuis le studio** : toucher un hologramme ouvre le menu Matériel sur cet article ; une seule
  invite « Améliorer mon poste » par bureau, pour ne pas encombrer un écran de téléphone **[moi]**.
- **Aperçu 3D** : les cartes du matériel (stand et boutique du PC) montrent le modèle ; seule la carte
  choisie tourne **[moi]**.
- **Animation d'achat** : l'objet se matérialise avec lumière et son. Acheté ailleurs, il joue
  l'animation à la prochaine arrivée au studio **[moi]**.
- **Voir au studio** : après l'achat, dépose le joueur devant l'objet. Refusé pendant un jeu ; le serveur
  calcule la destination.

## Règles du shop qui changent
- Un membre peut acheter du matériel (refusé aujourd'hui). Sans studio, c'est toujours refusé **[moi]**.
- Seuls les achats du directeur donnent des bonus **[toi]**. La carte le dit à un membre avant l'achat :
  « Pour ton bureau. Le bonus compte quand tu diriges un studio. » **[moi]**
- « Déjà un meilleur PC » compare avec les achats du joueur lui-même.
- **Défaut existant à corriger au passage** (lu dans le code, pas reproduit) : le matériel n'est appliqué
  qu'à la connexion et à l'achat. Fonder un studio après coup ne l'applique pas, et le bonus d'un
  directeur parti reste au studio pour le suivant. On recalculera à chaque changement d'équipe.

## Comment c'est construit
- **Serveur** : murs, sols, bureaux, sièges, invites, collisions, et l'état du matériel en attributs.
  Il reste seul à décider des achats.
- **Joueur** : thème, matériel, hologrammes et animations sont affichés par son appareil, pour le seul
  studio où il se trouve ou dont il est proche. Les autres gardent un mobilier simple. C'est ce qui permet
  12 intérieurs sans alourdir la ville.
- Modèles Blender envoyés sur le compte Roblox avec la clé existante et autorisés pour l'expérience.
  Un modèle absent est remplacé par une version simple.

## Contraintes
- Noms lus par le reste du jeu conservés (`Desk`, `Workstation`, `PCSeat`, `PCScreen`, `Mezzanine`,
  `Stairs`, `DevScreen`…), aucun script dans la ville.
- Ville sous 9 000 pièces et 80 lumières (CityTests C7). Mesurer avant de commencer.
- Budget affiché côté joueur : 60 000 triangles au plus par intérieur, 1 500 par objet, 6 lumières sans
  ombre. À confirmer par la mesure.
- « Réduire les animations » respecté ; textes lisibles et boutons assez grands au tactile.
- Le test de l'écran qui grandit avec le PC est remplacé par des tests de l'état du matériel ; celui du
  refus au membre est inversé.
- Le travail en cours sur le tutoriel n'est ni modifié ni enregistré par ce chantier.
- **Rien n'est publié sans accord.**

## Vérification
Tests : état du matériel par bureau, arrivée / départ d'un membre, changement de directeur, achat par
un membre sans bonus, destination de « Voir au studio ». En Play : les 12 intérieurs de jour et de nuit,
les 5 niveaux, chaque article, téléphone simulé. Un vrai téléphone et une vraie équipe restent à essayer
par l'utilisateur.

## Livraison
Tout d'un coup **[toi]**. En interne, un studio complet est fait et mesuré d'abord, pour ne pas répéter
une erreur douze fois.

## Laissé au constructeur
Dimensions exactes, forme des modèles, sons, découpage des fichiers, réglage des animations.

# Store de jeux BloxHub — conception

Date : 2026-12-22 · Validé par l'utilisateur (« Oui, construis-le »).

**Intention.** Découvrir les jeux de tous les joueurs, y jouer, donner son avis, suivre les créateurs.
**Identité.** Originale : bleu nuit et corail de UITheme, affiches verticales dessinées selon le décor
du jeu, « à la une » en grand. Aucune image, logo ni mise en page recopiés d'une autre plateforme.

**Objectifs**
- Accès : bouton « Jeux » en ville, application « Jeux » au PC.
- Accueil : À la une, Tendances, Nouveautés, Mieux notés, Créateurs suivis, Reprendre ; recherche ; filtre par décor.
- Page d'un jeu : Jouer, pouce haut / bas, avis, créateur, S'abonner. Page d'un créateur : jeux, abonnés, visites.
- Jouer même si le créateur est hors ligne, dans une zone à part ; « Quitter » ramène en ville.

**Règles**
- Avoir joué pour voter ou écrire ; un vote et un avis par joueur et par jeu ; jamais sur son propre jeu.
- Avis filtrés (TextService), un envoi par minute, signalables ; masqués à 3 signalements.
- Seuls les vrais votes et vraies visites s'affichent. Une vraie visite rapporte 10 DevBux au créateur,
  versés aussi à son retour s'il était absent.

**Approches.** A. catalogue partagé (DataStore) + zones de jeu séparées : retenu. B. jeux des joueurs
connectés seulement : plus simple, store souvent vide : écarté.

**Choix du constructeur.** Catalogue en 4 clés (4 000 jeux au plus par clé, les moins visités sortent) ;
modifications regroupées toutes les 60 s ; copie de la structure du jeu à la publication ; 8 zones par serveur.

# UX Design : Esprit Festivalier App

**Date :** 2026-11-25
**Designer :** clement
**Version :** 1.2 (social : « J'y vais ! », amis, invitations, E17 à E22 ; 2026-12-03)

## Projet

- **Plateforme :** iPhone (iOS 17+), mode portrait. Android plus tard, avec les mêmes parcours.
- **Accessibilité :** WCAG 2.1 AA (NFR-006), VoiceOver, Dynamic Type.
- **Direction artistique :** celle du site (`docs/design/direction-artistique.md`). Esprit premium et sobre ; récompenses discrètes (animation du favori, badges), sans effet « enfant ».
- **Ton :** tutoiement, phrases courtes, vocabulaire de festivalier.

## Périmètre

- **Écrans MVP :** 22 (plus 4 états communs).
- **Parcours :** 9.
- **Composants :** 26.
- Écrans de phase 2 (premium, concours, fiche partenaire) esquissés à la fin.

---

## Principes

1. **Le jour J d'abord.** « Mes festivals » s'ouvre directement sur le prochain festival et sa timetable quand il a lieu dans moins de 48 h.
2. **Rien à demander au lancement.** Ni compte, ni position, ni notifications : chaque autorisation se demande au moment où elle sert, avec un écran qui explique pourquoi.
3. **Hors ligne visible.** Un bandeau discret dit quand l'app affiche des données en cache ; rien ne se bloque.
4. **Une action principale par écran.** Bouton plein (pilule `accent-fill`) pour l'action principale, bouton pilule clair pour le reste.
5. **Transparence.** « Partenaire », « Mis en avant » et « Sponsorisé » sont toujours affichés.

---

## Navigation

Barre d'onglets, 5 onglets :

| Onglet | Icône SF Symbols | Contenu |
|---|---|---|
| Accueil | `house` | À la une, programmations, festivals du week-end, articles |
| Festivals | `magnifyingglass` | Liste et carte, filtres, recherche |
| Mes festivals | `heart` | Favoris, prochain festival, ma timetable |
| Articles | `newspaper` | Rubriques du site |
| Amis | `person.2` | E18 : demandes, amis, demandes envoyées, personnes bloquées. Pastille : nombre de demandes en attente (cachée à 0) |

**Profil n'est pas un onglet** (décision du 2026-12-04, STORY-084) : chaque racine d'onglet a, en haut à droite, un bouton `person.crop.circle` (VoiceOver : « Profil ») qui ouvre E12 en feuille (bouton « OK » pour la fermer). L'Accueil montre donc une barre de navigation en ligne : le logo au centre, le bouton à droite.

Adresses du site routées dans l'app : `/festival/<slug>/` → fiche ; `/<slug>-<numéro>/` → article ; `/author/<slug>/` → auteur. Liens universels : plus tard (FR-034). Une notification ouvre l'écran concerné, avec le bon onglet sélectionné.

Lien d'ami (FR-040) : `espritfestivalier://ami/<code>` → onglet Amis, fiche de la personne (E20). Le QR code porte ce lien.

---

## Parcours

### P1 : Choisir un festival

**Entrée :** onglet Festivals, ou « Ce week-end » sur l'Accueil.

1. Liste → touche « Filtres » → feuille Filtres (région ou « autour de moi », période, genres) → « Voir 23 festivals ».
2. Liste filtrée → bascule « Carte » → touche un point → aperçu → touche l'aperçu → Fiche.
3. Fiche → ♥ (favori) → animation et vibration légère.
4. Fiche → « Billets » → billetterie dans Safari (feuille intégrée).

**Décisions :**
- « Autour de moi » sans autorisation de position → écran d'explication → demande iOS. Refus → on propose de choisir une région.
- Premier favori sans notifications autorisées → feuille « Préviens-moi » (P5).

**Erreurs :**
- Aucun résultat → état vide : « Aucun festival avec ces filtres » + « Élargir à 100 km » / « Effacer les filtres ».
- Réseau coupé → liste du cache + bandeau hors ligne.

### P2 : Vivre le jour J

**Entrée :** notification J-1, ou onglet Mes festivals.

1. Mes festivals → carte « Demain : Festival X » → Fiche (disponible hors ligne).
2. Fiche → « Timetable » → coche 5 concerts (☆ devient ★).
3. Deux concerts se chevauchent → bandeau « 2 concerts en même temps » sur les deux lignes.
4. 15 min avant → notification locale « Artiste Y sur la scène Z dans 15 min ».

**Erreurs :** horaires modifiés par le festival → notification + ligne « Horaire modifié » surlignée en jaune `sun` dans la timetable.

### P3 : Suivre l'actualité

1. Notification « Nouvelle programmation : Festival X » → écran Programmation.
2. Touche un artiste → page Artiste → festivals à venir de l'artiste → ♥.

### P4 : Lire un article

1. Articles → rubrique « Live reports » → article, en entier dans l'app.
2. Un lien du texte (article, festival, auteur, artiste, rubrique) ouvre l'écran de l'app ; un lien vers un autre site ouvre une feuille Safari.
3. Fin de l'article → réaction → bloc auteur → page auteur (E16) → autre article.
4. Rubrique en tête d'article → festival cité → Fiche. « Partager » → lien du site.

**Erreurs :** lecture impossible ou hors ligne sans copie → extrait du flux + « Réessayer » ; jamais d'ouverture de Safari sans action de l'utilisateur.

### P5 : Activer les notifications

**Entrée :** premier favori, ou bouton Profil → Notifications.

1. Feuille « Ne rate rien » : 3 lignes d'exemple (programmation, J-1, rappels de concerts) → « Activer » → demande iOS.
2. Refus → la feuille ne revient pas d'elle-même ; bouton Profil → Notifications montre « Désactivées dans Réglages » + bouton « Ouvrir Réglages ».

### P6 : Créer un compte

**Entrée :** bouton Profil → « Se connecter », ou « Synchroniser mes favoris » (bandeau dans Mes festivals après 3 favoris).

1. Feuille Connexion → « Continuer avec Apple » → compte créé → favoris locaux envoyés.
2. Ou « Continuer avec un e-mail » → saisie → code à 6 chiffres → connecté.

**Erreurs :** code faux → « Code incorrect, vérifie le dernier e-mail reçu » + « Renvoyer le code » (actif après 30 s).

**Sortie :** retour à l'écran d'origine avec le message « Favoris synchronisés ».

### P7 : Dire « J'y vais ! »

**Entrée :** fiche d'un festival à venir ou en cours (E5).

1. « J'y vais ! » → le bouton devient « ✓ J'y vais », vibration légère ; le festival entre dans les favoris s'il n'y était pas. Aucun compte demandé.
2. Sans profil : une ligne sous le bouton, « Tes amis ne le voient pas encore · Ajouter des amis » → E22.
3. Avec des amis : le bloc « Qui y va » montre les amis qui y vont et « Inviter des amis ».

**Sortie :** toucher « ✓ J'y vais » le retire, sans confirmation ; le favori reste. Retirer le favori d'un festival où je vais : « Tu n'y vas plus ? » → « Retirer » ou « Annuler ».

### P8 : Devenir amis

**Entrée :** onglet Amis (E18), ou « Ajouter des amis » depuis une fiche.

1. Sans compte → Connexion (E13). Sans profil → Mon profil (E22) : pseudo, nom affiché → « Créer mon profil ».
2. Amis → « ＋ » → Ajouter un ami (E19) : « Mon QR », « Pseudo » ou « Numéro ».
3. Je montre mon QR code ou je partage mon lien ; ou je cherche un pseudo ; ou je donne un numéro → « Demander en ami ».
4. L'autre reçoit la demande (notification, Amis → Demandes) → « Accepter ». Les deux sont amis.

**Erreurs :** lien réinitialisé → « Ce lien n'est plus valable » ; pas de réseau → « Pas de réseau. Réessaie plus tard. »

**Sortie :** la personne paraît dans « Mes amis ».

### P9 : Inviter un ami à un festival

**Entrée :** fiche d'un festival où je vais → « Inviter des amis ».

1. Inviter des amis (E21) : je coche un ou plusieurs amis → « Inviter ».
2. L'ami reçoit « Léa t'invite : Hellfest » : notification, carte en haut de Mes festivals (E9), bandeau sur la fiche (E5).
3. Il répond « J'y vais ! » → il paraît parmi les amis qui y vont ; je reçois « Karim y va aussi ».
4. Ou « Pas cette fois » → la carte disparaît chez lui ; chez moi, rien ne change (« Invité »).

---

## Écrans

Les maquettes sont dessinées pour un iPhone de 390 pt de large. Marges latérales de 16 pt.

### E1 : Accueil

```
┌───────────────────────────────┐
│ [logo Esprit Festivalier]  🔔 │  barre (logo à gauche)
├───────────────────────────────┤
│ ┌───────────────────────────┐ │
│ │      [grande photo]       │ │  À la une (article ou
│ │ LIVE REPORT               │ │  partenaire « Mis en avant »)
│ │ Titre sur 2 lignes        │ │  texte blanc sur dégradé night
│ └───────────────────────────┘ │
│ Programmations      Tout voir │
│ ┌──────┐ ┌──────┐ ┌──────┐    │  défilement horizontal
│ │visuel│ │visuel│ │visuel│    │
│ │Fest. │ │Fest. │ │Fest. │    │
│ │12 art│ │8 art.│ │20 art│    │
│ └──────┘ └──────┘ └──────┘    │
│ Ce week-end         Tout voir │
│ ┌───────────────────────────┐ │
│ │[img] Nom du festival    ♥ │ │  FestivalRow (3 max)
│ │      13-15 juin · Rennes  │ │
│ │      [Électro] [Rock]     │ │
│ └───────────────────────────┘ │
│ Derniers articles   Tout voir │
│ [ArticleCard] [ArticleCard]   │
├───────────────────────────────┤
│  🏠    🔍    ♥    📰    👤    │
└───────────────────────────────┘
```

- **But :** donner envie et montrer ce qui est nouveau.
- 🔔 ouvre l'historique des notifications (phase 2 ; masqué au MVP).
- Rafraîchir en tirant vers le bas.
- « Ce week-end » sans festival proche → remplacé par « Ce mois-ci ».

### E2 : Festivals (liste et carte)

```
┌───────────────────────────────┐
│ Festivals                     │  grand titre (Chivo)
│ [🔍 Rechercher un festival  ] │
│ [Filtres · 2] [Ce week-end]   │  pastilles rapides
│ [Autour de moi] [Électro] …   │
│ ┌───────────────────────────┐ │
│ │  petite carte (≈ 180 pt)  │ │  aperçu : un seul bouton
│ └───────────────────────────┘ │
├───────────────────────────────┤
│ JUIN 2027                     │  en-tête de mois (Raleway, majuscules)
│ ┌───────────────────────────┐ │
│ │[img] Nom du festival    ♥ │ │
│ │      13-15 juin · Rennes  │ │
│ │      [Électro]  PARTENAIRE│ │
│ └───────────────────────────┘ │
│ ┌───────────────────────────┐ │
│ │[img] Autre festival     ♡ │ │
│ │      20-22 juin · Lyon    │ │
│ └───────────────────────────┘ │
│ JUILLET 2027                  │
│ …                             │
└───────────────────────────────┘
```

- Groupé par mois, comme le site.
- Partenaire mis en avant : en tête de son mois, avec le badge « Mis en avant ».
- Glisser une ligne vers la gauche → favori (même effet que ♥).
- La petite carte montre les mêmes festivals que la liste (recherche, pastilles, feuille E3). Elle défile avec la liste et n'a aucun geste propre : la faire glisser fait défiler la liste. La toucher ouvre E4.
- VoiceOver : un seul bouton « Carte des festivals, N festivals », indice « Ouvre la carte en grand ». Hauteur fixe : les grandes tailles de texte ne la déforment pas.
- Sans résultat ou en erreur : pas de carte, seulement l'état vide.

### E3 : Filtres (feuille)

```
┌───────────────────────────────┐
│ Filtres            Effacer    │
│ OÙ                            │
│ (•) Autour de moi  [ 50 km ▾] │
│ ( ) Région         [Bretagne▾]│
│ QUAND                         │
│ [Ce week-end][Ce mois-ci]     │
│ [Choisir des dates]           │
│ GENRES                        │
│ [Rock][Électro][Rap][Pop]     │
│ [Jazz][Metal][Reggae][…]      │
│                               │
│ [   Voir 23 festivals     ]   │  bouton plein, compte en direct
└───────────────────────────────┘
```

- Feuille à deux hauteurs (moyenne et grande).
- Le compteur du bouton se met à jour à chaque choix.

### E4 : Festivals (carte)

Écran poussé depuis la petite carte de E2. « ‹ » revient à la liste, au même endroit. Il montre les festivals filtrés dans E2 ; les filtres se changent dans E2.

```
┌───────────────────────────────┐
│ ‹            Carte            │
│   ·  (12)       ·             │  points regroupés
│        ●   ·                  │
│   (5)        ●                │
│              [◎]              │  recentrer sur moi
│ ┌───────────────────────────┐ │
│ │[img] Nom du festival    ♥ │ │  aperçu (après un toucher)
│ │      13-15 juin · Rennes  │ │
│ └───────────────────────────┘ │
└───────────────────────────────┘
```

- Point : rond `accent-fill` ; point favori : cœur ; partenaire : contour `sun`.
- Toucher un groupe → zoom sur ce groupe.

### E5 : Fiche festival

```
┌───────────────────────────────┐
│ ‹                    ⤴    ♥   │  barre transparente sur la photo
│      [photo plein écran]      │
│ ÉLECTRO · PARTENAIRE          │
│ Nom du festival               │  titre Chivo
│ 13-15 juin 2027 · Rennes (35) │
├───────────────────────────────┤
│ [ Billets ↗ ]  [ Itinéraire ] │  plein + pilule claire
│ ┌───────────────────────────┐ │
│ │ (L)(K)(M) Léa, Karim et   │ │  bloc « Qui y va » (v1.2) ;
│ │ 1 autre ami y vont        │ │  toucher les noms → E17
│ │ 128 y vont                │ │
│ │ [ J'y vais ! ]            │ │  pilules claires ; code : bouton, puis « Inviter des amis »
│ │ [ Inviter des amis ]      │ │  (si j'y vais), ligne des amis et total dessous
│ └───────────────────────────┘ │
│ [Infos][Programmation][Timetable][Accès]  onglets ancrés
│ À PROPOS                      │
│ Texte court… Lire plus        │
│ PROGRAMMATION (24)  Tout voir │
│ (●)(●)(●)(●)(●) →             │  avatars d'artistes
│ INFOS PRATIQUES               │
│ 🚌 Navettes depuis la gare    │
│ 🚫 Objets interdits           │
│ ☁️ Météo (phase 2)             │
│ PLAN DU SITE                  │
│ [image du plan, zoomable]     │
│ ARTICLES                      │
│ [ArticleCard]                 │
│ Disponible hors ligne ✓       │  si favori
└───────────────────────────────┘
```

- Les sections sans données sont masquées.
- La section « Articles » liste les articles du festival (FR-032) ; plus de lien « Lire sur Esprit Festivalier ».
- « Billets » ouvre la billetterie dans une feuille Safari ; libellé VoiceOver « Billets, site externe ».
- Favori : le cœur se remplit avec une petite animation de rebond (désactivée si « Réduire les animations ») et une vibration légère.

**Bloc « Qui y va » (FR-037, FR-043, FR-044) :**

- « Billets » reste la seule action pleine de l'écran ; « J'y vais ! » est une pilule claire. Actif : « ✓ J'y vais », fond `accent-fill`, texte blanc.
- Ligne des amis : trois avatars au plus, deux noms au plus, puis « et 3 autres amis ». Un seul ami : « Léa y va ».
- Total : « 128 y vont » ; un seul participant : « 1 personne y va » ; moi seul : « Tu y vas ». Jamais « 0 y vont » : sans participant, le bloc ne garde que le bouton.
- « Inviter des amis » ne paraît que si j'y vais et que j'ai un profil.
- Festival terminé : pas de bloc.
- Invitation reçue : bandeau au-dessus du bloc, « Léa t'invite » + « J'y vais ! » et « Pas cette fois ».
- Données simulées : `DemoCaption` « Données de démonstration » sous le bloc.

| État du bloc | Rendu |
|---|---|
| Sans compte ou sans profil | Bouton + total ; après « J'y vais ! » : « Tes amis ne le voient pas encore · Ajouter des amis » |
| Profil, aucun ami n'y va | Bouton + total |
| Des amis y vont | Avatars, noms, total, bouton |
| J'y vais | « ✓ J'y vais » + « Inviter des amis » |
| Sans compteur (avant le serveur, hors démonstration) | Bouton seul |
| Hors ligne | Dernier état connu ; le bouton marche ; « Inviter des amis » ouvre E21, dont l'envoi répond « Pas de réseau. Réessaie plus tard. » |

### E6 : Timetable

```
┌───────────────────────────────┐
│ ‹ Timetable            [Moi]  │  [Moi] = seulement mes concerts
│ [Ven 13][Sam 14][Dim 15]      │
│ GRANDE SCÈNE                  │
│ 19:00  Artiste A          ☆   │
│ 20:30  Artiste B          ★   │
│ ⚠ En même temps qu'Artiste D  │  conflit (#0e1a26 sur fond sun)
│ CHAPITEAU                     │
│ 20:45  Artiste D          ★   │
│ ⚠ En même temps qu'Artiste B  │
│ 22:00  Artiste E          ☆   │
│        Horaire modifié        │  surligné sun
└───────────────────────────────┘
```

- Liste par scène plutôt qu'une grille : plus lisible en grand texte, avec VoiceOver et à une main.
- Le concert en cours porte la mention « Maintenant ».
- Toucher ★ ou ☆ coche ou décoche ; rappel 15 min avant (réglable dans Profil).

### E7 : Programmations

Liste de cartes : visuel du festival, nom, date d'annonce, 5 premiers artistes, « + 19 ». Toucher → écran Programmation du festival (liste d'artistes en grille de 2, avec photo et nom).

### E8 : Artiste

Photo, nom, genres, « Suivre » (phase 2), liste « En festival » (FestivalRow), lien vers Apple Music.

### E9 : Mes festivals

```
┌───────────────────────────────┐
│ Mes festivals                 │
│ ┌───────────────────────────┐ │
│ │ (L) Léa t'invite          │ │  InvitationCard (v1.2), une par
│ │ Hellfest · 17-20 juin     │ │  festival ; toucher → fiche
│ │ [ J'y vais ! ][Pas cette fois]│
│ └───────────────────────────┘ │
│ ┌───────────────────────────┐ │
│ │ DEMAIN                    │ │  carte « Prochain » (fond deep,
│ │ Nom du festival           │ │  texte blanc)
│ │ 5 concerts dans ta timetable│
│ │ [ Ma timetable ]          │ │
│ └───────────────────────────┘ │
│ À VENIR                       │
│ [FestivalRow ♥] …             │
│ PASSÉS                        │
│ [FestivalRow grisé] …         │
│ ┌───────────────────────────┐ │
│ │ Synchronise tes favoris   │ │  après 3 favoris, sans compte
│ │ [ Se connecter ]       ✕  │ │
│ └───────────────────────────┘ │
└───────────────────────────────┘
```

**État vide :** illustration sobre (logo en contour) + « Ajoute des festivals en favori pour les retrouver ici, même sans réseau » + « Explorer les festivals ».

**Social (v1.2) :** les invitations reçues sont en haut, avant la carte « Prochain » ; elles s'affichent même sans favori. Un `FestivalRow` où je vais porte la mention « J'y vais » sous les dates ; s'il y a des amis : « J'y vais · 2 amis y vont ».

### E10 : Articles

Grand titre, pastilles des rubriques défilantes (Tout, Live reports, Programmations, Interviews, Actus, Guides, Décryptages, Chroniques). Liste d'ArticleCard : image 16:9, rubrique, titre, auteur et date, badge « Sponsorisé » si besoin. Au bout des articles du flux, la liste d'une rubrique continue avec les archives du site, chargées en bas de liste (FR-031). Les pages liste du site (festival, artiste, mot-clé) reprennent ce même écran (FR-032).

### E11 : Article (lecteur complet, v1.1)

Le texte complet est dans l'app (FR-027, ADR-007). Plus de « Lire sur le site ».

```
┌───────────────────────────────┐
│ ‹                          ⤴  │  barre : retour, partager
│ [photo de couverture,         │  pleine largeur, proportions
│  bord à bord]                 │  d'origine
│ Orelsan / Mano Le Bris        │  légende et crédit (Légende, muted)
│ LIVE REPORT · TERRES DU SON ↗︎ │  rubrique ; festival en lien → E5
│ [SPONSORISÉ]                  │  Badge, si sponsorisé
│ Titre de l'article            │  Titre 1 (Chivo Bold 28)
│ Chapô sur quelques lignes…    │  Corps, ink
│ (ML) Par Mano Le Bris         │  avatar 32 pt ; nom en lien → E16
│      25 nov. 2026 · 3 min     │  Corps secondaire, muted
├───────────────────────────────┤
│ Paragraphe, avec du gras, de  │  Corps (Open Sans 17), interligne 1,5
│ l'italique et un lien.        │  liens accent-dark soulignés
│ Intertitre                    │  Titre 3 (Chivo Bold 20)
│ [image bord à bord]           │
│ Vald @odieuxboby              │  légende
│ ┃ « Citation »                │  barre accent 3 pt, Corps italique
│ ┌ LIRE AUSSI ───────────────┐ │  carte fond sky
│ │ Superbus : deux heures… › │ │
│ └───────────────────────────┘ │
│ ┌ ▶ VIDÉO YOUTUBE ──────────┐ │  contenu tiers : rien ne charge
│ │ Mentir au psy  youtube ↗  │ │  avant le toucher
│ └───────────────────────────┘ │
│ TA RÉACTION                   │  en-tête de section
│ (❤️ J'adore 12)(🔥 Ça chauffe 3)│  ReactionBar, pilules sur
│ (👏 Bravo)(🤩 Waouh)(💡 Instructif)│  plusieurs lignes
│ [Concert] [Orelsan] [Zénith]  │  mots-clés et artistes → écrans de l'app
│ ┌───────────────────────────┐ │  AuthorBlock (carte)
│ │ (ML) Mano Le Bris         │ │
│ │ Reporter bénévole …       │ │
│ │ [ Voir ses articles ]     │ │  SecondaryButton → E16
│ └───────────────────────────┘ │
│ ARTICLES CONNEXES             │
│ [ArticleCard] ×3              │
└───────────────────────────────┘
```

Réactions en emoji (décision du 2026-11-25) : ❤️ J'adore, 🔥 Ça chauffe, 👏 Bravo, 🤩 Waouh, 💡 Instructif. L'emoji suit Dynamic Type (taille du Corps) ; VoiceOver lit le libellé, jamais le nom de l'emoji. Les photos des photographes de l'association paraissent avec leur crédit.

**Blocs et typographie (tokens existants, pas de nouveau style) :**

| Bloc | Rendu |
|---|---|
| Rubrique, festival | Rubrique, en-tête de section (Raleway Bold 13, majuscules), `accent-dark` ; festival en lien |
| Titre | Titre 1, `ink`, trait d'en-tête VoiceOver |
| Chapô | Corps, `ink` (le texte courant est aussi en `ink`, la signature en dessous fait la séparation) |
| Signature | Avatar 32 pt (photo ou initiales sur `sky`), « Par » + nom en lien `accent-dark`, date et durée de lecture en Corps secondaire `muted` |
| Paragraphe | Corps 17 pt, interligne 1,5, 16 pt entre paragraphes ; gras et italique ; liens `accent-dark` soulignés (la couleur n'est jamais le seul signe) |
| Intertitre | Niveau 2 : Titre 2 ; niveaux 3 et 4 : Titre 3 ; 32 pt au-dessus, 8 pt en dessous |
| Image | Bord à bord sur iPhone (sans les marges de 16 pt, sans arrondi) ; largeur de lecture et arrondi de 12 pt au-delà de 680 pt ; place réservée avec les proportions d'origine ; fond `thumb` pendant le chargement |
| Légende et crédit | Légende (Open Sans 12), `muted`, 8 pt sous l'image, dans les marges ; un auteur reconnu dans le crédit devient un lien `accent-dark` → E16 |
| Citation | Corps italique, barre verticale `accent` de 3 pt (décorative), source en Légende |
| Liste | Puces ou numéros, retrait de 16 pt, 8 pt entre éléments |
| Lire aussi | Carte fond `sky`, « LIRE AUSSI » en en-tête de section, titre en Libellé fort, chevron |
| Contenu tiers | Carte fond `card` avec contour `line`, icône du type (vidéo, son, publication), titre, fournisseur, ↗ ; toucher ouvre l'app ou une feuille Safari |
| Séparateur | Filet `line` de 1 pt, 40 % de la largeur, centré |

- Largeur de lecture limitée à 680 pt (iPad, paysage), comme aujourd'hui.
- Toucher une image : plein écran sur fond `night`, zoom au pincement, légende en bas, glisser vers le bas pour fermer (fondu si « Réduire les animations »).
- Sélection du texte possible dans un paragraphe.

**États :**

| État | Rendu |
|---|---|
| Chargement | Couverture, titre et extrait du flux tout de suite ; squelettes pour le texte |
| Copie hors ligne | Article de la copie + bandeau hors ligne |
| Hors ligne sans copie | Extrait du flux, « Article complet indisponible hors ligne », « Réessayer » |
| Lecture impossible | Extrait, « Impossible d'afficher cet article dans l'app », « Réessayer », lien secondaire « Ouvrir sur le site ↗ » |

### E16 : Auteur

E15 existe déjà (premier lancement) : la page auteur prend le numéro E16.

```
┌───────────────────────────────┐
│ ‹ Auteur                   ⤴  │  partager : lien de la page sur le site
│             (ML)              │  avatar 80 pt (photo ou initiales)
│         Mano Le Bris          │  Titre 1
│ Reporter bénévole pour        │  Corps, ink2 (si connue)
│ Esprit Festivalier            │
│ 12 articles                   │  Corps secondaire, muted
│ [Instagram ↗]                 │  liens, s'il y en a un jour
├───────────────────────────────┤
│ [ArticleCard]                 │
│ [ArticleCard]                 │
│ [SkeletonBlock]               │  page suivante en bas de liste
└───────────────────────────────┘
```

- **Entrées :** signature, bloc auteur, crédit photo reconnu, lien `/author/…` dans un texte.
- L'en-tête (nom, avatar, présentation) vient de l'article d'où l'on vient : il s'affiche sans attendre ; seule la liste charge.
- **États :** liste en squelettes ; erreur → en-tête gardé + « Réessayer » ; aucun article → « Pas encore d'article » ; hors ligne → copie + bandeau.
- « Suivre » (si la proposition est acceptée) : bouton pilule sous le nom, plus tard.

### Réactions : états

| État | Rendu |
|---|---|
| Neutre | Pilule fond `sky`, emoji, libellé `ink2` |
| Active | Fond `accent-fill`, libellé `onFill` ; vibration légère ; rebond de l'emoji de 0,3 s (coupé si « Réduire les animations ») |
| Sans compteurs (bêta, avant le serveur) | Libellé seul ; jamais de « 0 » |
| Démo (source `mock`) | Compteurs + `DemoCaption` « Données de démonstration » sous la barre |
| Avec compteurs | Nombre après le libellé ; 0 masqué ; « 1,2 k » au-delà de 999 ; apparition en fondu, sans décaler les pilules |
| Hors ligne, erreur serveur | Aucun message : l'état reste sur l'appareil et part à la synchronisation suivante |

Placement : à la fin du texte, avant les mots-clés et le bloc auteur ; on réagit après avoir lu. Pas de barre flottante.

### Accessibilité du lecteur et des réactions

- **Ordre de lecture :** rubrique, titre, signature, chapô, texte, réactions, mots-clés, auteur, articles connexes.
- **Intertitres :** trait d'en-tête, pour naviguer au rotor « En-têtes ».
- **Liens :** dans le `Text`, accessibles au rotor « Liens » ; lien tiers annoncé « site externe ».
- **Images :** description = texte alternatif, sinon légende ; le crédit est lu après ; image sans l'un ni l'autre ignorée.
- **Contenu tiers :** « Vidéo YouTube, Mentir au psy, ouvre une app externe ».
- **Réactions :** chaque pilule est un bouton ; l'emoji est masqué pour VoiceOver ; libellé « J'adore », valeur « 12 réactions », trait « Sélectionné » si active ; groupe « Réactions » ; cibles de 44 × 44 pt.
- **Dynamic Type :** texte et légendes suivent la taille ; images toujours en pleine largeur ; aux tailles d'accessibilité, les réactions passent en liste verticale.
- **Contraste :** réaction active, blanc sur `accent-fill` 5,5:1 ; neutre, `ink2` sur `sky` 9,9:1 (clair) et 10,3:1 (sombre).

### E12 : Profil

Feuille ouverte par le bouton « Profil » de chaque racine d'onglet (titre « Profil », bouton « OK »). Sections : compte (connexion ou e-mail, « Se déconnecter », « Supprimer mon compte »), notifications (par type, délai des rappels ; « Invitations » et « Amis »), confidentialité (position, mesure d'audience, « Exporter mes données » ; avec un profil : « On peut me trouver par mon pseudo », « On peut me trouver par mon numéro »), à propos (le média, rejoindre la rédaction, contact, licence, version).

Le texte de « Supprimer mon compte » cite aussi le profil, les amis et les invitations (FR-047).

### E13 : Connexion (feuille)

Logo, « Garde tes festivals sur tous tes appareils », bouton « Continuer avec Apple » (style Apple officiel), « Continuer avec un e-mail », mention de la politique de confidentialité.

### E14 : Pré-autorisations (feuille, modèle commun)

Icône, titre (« Ne rate rien », « Festivals autour de toi »), 2 ou 3 lignes d'exemple, bouton plein « Activer », lien « Plus tard ». Utilisé pour les notifications et la position.

### E15 : Accueil de premier lancement

Un seul écran, pas de tunnel : logo, « Le média des festivals, par ceux qui les vivent », « Trouve ton prochain festival » (bouton plein) → onglet Festivals. Pas de demande d'autorisation ici.

### Social (v1.2) : E17 à E22

Décisions du 2026-12-03 (FR-037 à FR-047, ADR-008). Les amis et les participants sont simulés tant que le serveur n'existe pas : chaque écran qui en montre porte `DemoCaption` « Données de démonstration ». Aucun écran ne contient de champ de message.

### E17 : Participants (écran poussé)

```
┌───────────────────────────────┐
│ ‹ Retour      Qui y va        │
│ 128 y vont                    │  Titre 2
│ Tu y vas ✓                    │  si c'est le cas
│ TES AMIS (2)                  │
│ (L) Léa Martin              › │  PersonRow → E20
│     @lea.rennes               │
│ (K) Karim B.                › │
│     @karim_b                  │
│ ET 125 AUTRES FESTIVALIERS    │  aucun nom, aucune liste
│ Données de démonstration      │
└───────────────────────────────┘
```

- **Entrée :** toucher le bloc « Qui y va » (E5), un seul élément VoiceOver (avatars, ligne des amis, total) ; l'écran est poussé sur la pile, pas une feuille. Le bouton « Inviter des amis » (si j'y vais et que j'ai un profil) ouvre E21.
- **Détail :** « Tu y vas ✓ » n'est pas répété quand le total dit déjà « Tu y vas » (je suis seul à y aller).
- **États :** squelettes de lignes ; erreur → « Réessayer » (le total n'est pas gardé) ; hors ligne → dernière liste connue + bandeau.
- **Vides :** sans compte → le total, « Connecte-toi pour voir tes amis qui y vont », « Se connecter » ; compte sans profil → le total, « Crée ton profil pour voir tes amis qui y vont. », « Créer mon profil » (E22) ; sans ami qui y va → le total, « Aucun de tes amis n'y va encore ».

### E18 : Amis

```
┌───────────────────────────────┐
│            Amis             ＋ │  ＋ → E19
│ DEMANDES (1)                  │
│ (M) Mano L.  @mano            │
│     t'a trouvé par ton pseudo │  ou « ton numéro », « ton lien »
│     [ Accepter ]  [ Refuser ] │
│ MES AMIS (3)                  │
│ (L) Léa Martin              › │  PersonRow → E20
│     @lea.rennes · 2 festivals │
│ (K) Karim B.                › │
│ ENVOYÉES (1)                  │
│ (S) @sam_b · Demande envoyée  │  glisser : « Annuler »
│ Mon profil  @clem           › │  → E22
│ Personnes bloquées          › │
│ Données de démonstration :    │
│ ces amis sont simulés.        │
└───────────────────────────────┘
```

- **Racine de l'onglet Amis** (titre « Amis », bouton « Profil » en haut à droite). **Entrée :** onglet Amis ; notification d'une demande ; « Ajouter des amis » depuis E5.
- Glisser un ami : « Retirer » (confirmation : « Retirer Léa de tes amis ? Cette personne ne sera pas prévenue. »).
- « Refuser » retire la ligne sans rien dire à l'autre.
- **Vides :** sans compte → « Retrouve tes amis en festival » + « Se connecter » (E13) ; sans profil → « Choisis un pseudo pour ajouter des amis » + « Créer mon profil » (E22) ; sans ami → « Ajoute tes amis pour voir qui va où » + « Ajouter un ami » (E19). Avec un profil, « ＋ » dans la barre ouvre E19.
- **Hors ligne :** dernière liste connue + bandeau ; « Accepter », « Refuser », « Retirer » répondent « Pas de réseau. Réessaie plus tard. »

### E19 : Ajouter un ami (feuille)

Sélecteur à trois parties : « Mon QR », « Pseudo », « Numéro ».

```
┌───────────────────────────────┐
│ Ajouter un ami              ✕ │
│ [ Mon QR | Pseudo | Numéro ]  │
│        ┌───────────┐          │
│        │  QR code  │          │  200 pt, noir sur blanc en clair
│        └───────────┘          │  et en sombre
│         Léa Martin            │
│         @lea.rennes           │
│ Ton ami scanne ce code avec   │
│ l'appareil photo de son iPhone│
│ [ Partager mon lien ]         │  plein
│ Réinitialiser mon lien        │  lien ; confirmation
└───────────────────────────────┘
```

- **Pseudo :** champ de recherche (« @pseudo ») ; à 3 caractères, liste de `PersonRow` avec « Demander » ; état de chaque ligne : « Demander », « Demande envoyée », « Amis », « T'a demandé ». Aucun résultat : « Aucun résultat » et « Aucun pseudo ne commence par “xyz” ».
- **Numéro :** champ « Numéro de téléphone » + « Choisir un contact » (sélecteur d'iOS, sans autorisation) → « Demander en ami » → « Si ce numéro a un compte, ta demande est partie. » Cette réponse est toujours la même. Dessous : « Pour ce champ et ce sélecteur, l'app ne lit pas ton carnet d'adresses : elle reçoit seulement le numéro choisi. »
- **Retrouver mes contacts (dans « Numéro ») :** un texte (« Compare une seule fois les numéros de tes contacts avec ceux des amis qui veulent être trouvés par leur numéro. Rien n'est gardé et personne n'est prévenu. ») et le bouton « Retrouver mes contacts ». Jamais au lancement : l'autorisation Contacts n'est demandée qu'à l'appui. Résultat : `PersonRow` des personnes trouvables par numéro, chacune avec « Demander », « Demande envoyée » ou « Amis » ; pas de « Tout ajouter ». Aucun contact trouvé : « Aucun de tes contacts n'est trouvable par son numéro pour l'instant. » Refusé : explication + « Ouvrir Réglages ». Accès limité (iOS 18) : « Tu n'as partagé qu'une partie de tes contacts : seuls ceux-là sont comparés. »
- **« Mon QR » :** le segment arrive avec STORY-074 ; d'ici là E19 n'a que « Pseudo » et « Numéro ».
- **Me trouver :** « On peut me trouver par mon pseudo » (actif par défaut) sous « Pseudo » ; « On peut me trouver par mon numéro » sous « Numéro », comme dans E12.
- **Numéro, être trouvable :** ligne « On peut me trouver par mon numéro » → saisie de mon numéro → code à 6 chiffres → actif. Coupé par défaut.
- **Hors ligne :** « Mon QR » s'affiche ; « Pseudo » et « Numéro » répondent « Pas de réseau. Réessaie plus tard. »
- L'app n'a pas de lecteur de QR code : le scan se fait avec l'appareil photo de l'iPhone, qui ouvre le lien.

### E20 : Personne (feuille)

```
┌───────────────────────────────┐
│                         ⋯   ✕ │  ⋯ : Bloquer, Signaler, Retirer
│             (LM)              │  avatar 80 pt, initiales
│          Léa Martin           │  Titre 1
│          @lea.rennes          │  Corps secondaire, muted
│ [ Demander en ami ]           │  selon la relation
│ FESTIVALS À VENIR (2)         │  amis seulement
│ [FestivalRow] Hellfest        │  → E5
│ [FestivalRow] Trans Musicales │
└───────────────────────────────┘
```

| Relation | Action principale | Contenu |
|---|---|---|
| Inconnu | « Demander en ami » | Avatar, nom, pseudo ; rien d'autre |
| Demande envoyée | « Demande envoyée » (désactivé) + « Annuler la demande » | Idem |
| Demande reçue | « Accepter » + « Refuser » | Idem + « t'a trouvé par… » |
| Ami | « Inviter à un festival » (si je vais à un festival où il ne va pas) | + festivals à venir où il va |
| Moi (mon propre lien) | Aucune | « C'est ton lien. » |

- **Entrées :** lien ou QR code d'ami, résultat de recherche, ligne d'un ami (E18, E17).
- **Bloquer :** confirmation « Bloquer Léa ? Vous ne serez plus amis et cette personne ne pourra plus te trouver. Elle ne sera pas prévenue. »
- **Signaler :** liste de 4 motifs (FR-046) → « Signaler » → « Merci. L'association regarde sous 24 h. » + « Bloquer aussi ». Avant le serveur : « Démonstration : ce signalement n'est pas envoyé. »
- **Lien invalide :** « Ce lien n'est plus valable » + « Fermer ».

### E21 : Inviter des amis (feuille)

```
┌───────────────────────────────┐
│ Inviter des amis            ✕ │
│ Hellfest                      │  sous-titre : nom du festival, sans article
│ (L) Léa Martin        y va ✓  │  grisé, non cochable
│ (K) Karim B.              ◯   │
│ (M) Mano L.               ◉   │
│ (S) Sam B.            invité  │  grisé
│ [ Inviter 1 ami ]             │  plein ; « Inviter » désactivé à 0
│ Ils recevront « Clément       │
│ t'invite : Hellfest ».        │
└───────────────────────────────┘
```

- **Entrée :** « Inviter des amis » (E5, E17) ; « Inviter à un festival » (E20) ouvre d'abord un menu de mes festivals à venir où je vais et où l'ami ne va pas ; le choix ouvre E21 avec l'ami déjà coché.
- **Sortie :** feuille fermée + message court « Invitation envoyée ».
- **Vides :** sans ami → « Tu n'as pas encore d'amis » + « Ajouter un ami » (ouvre E19) ; tous y vont ou sont invités → « Tous tes amis y vont ou sont déjà invités ».

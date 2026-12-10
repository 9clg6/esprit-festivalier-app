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
4. **Une action principale par écran.** Bouton plein (pilule `accent-fill`) pour l'action principale, bouton pilule clair pour le reste. La pilule reste ; la taille et la largeur suivent le rôle : taille normale du système et largeur du texte par défaut ; grande et pleine largeur, en bas de l'écran, seulement pour l'action qui termine un parcours (Bienvenue, « Activer », « Envoyer le code », « Vérifier », enregistrer le profil, « Envoyer » d'une invitation) ; grande et à la largeur du texte pour « Billets » (E5).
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
   Autres notifications du social (sans titre, le nom de l'app s'affiche) : « Léa t'a demandé en ami » (ouvre Amis), « Karim a accepté ta demande » (ouvre Amis). Festival inconnu : « Léa t'invite à un festival ». E12 : réglages « Invitations » et « Amis », activés par défaut.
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
│ [🔍 Rechercher              ] │  un mot : l'audit coupe plus long
│ [Filtres · 2] [Ce week-end]   │  pastilles rapides
│ [Autour de moi] [Électro] …   │
│ ┌───────────────────────────┐ │
│ │  petite carte (≈ 180 pt)  │ │  aperçu : un seul bouton
│ └───────────────────────────┘ │
├───────────────────────────────┤
│ JUIN 2027                     │  en-tête de mois (système, majuscules)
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
│ [   Voir 23 festivals     ]   │  bouton « Voir N festivals » dans la barre de la feuille (en haut à droite), compte en direct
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

Maquette « A2 », validée par Clément le 2026-12-09 (STORY-093). Aucun bouton pleine largeur ; pas de liste « Réglages » à carrés d'icônes colorés ; pas de carte en dégradé ni à bordure dorée.

Fiche partenaire (STORY-094) : variante sombre de la même fiche, libellé « Partenaire » sur la photo, offre en une ligne simple (icône, titre et détail, chevron s'il y a un lien). Sur l'écran Festivals, le bloc « À la une · Partenaires » (cartes photo, libellé « Partenaire », légende « Données de démonstration ») ne s'affiche que s'il y a un partenaire à venir.

```
┌───────────────────────────────┐
│ (‹)                  (⤴) (♥)  │  boutons ronds en verre sur la photo ; barre système masquée
│      [photo plein écran]      │
│ ÉLECTRO · PARTENAIRE          │  dégradé sombre en bas de la photo
│ Nom du festival               │  titre Chivo
│ 13-15 juin 2027 · Rennes (35) │
├───────────────────────────────┤
│ [Billets][J'y vais][Itinér.][Site]  4 tuiles égales, ~54 pt, rayon 12
│ Léa t'invite     J'y vais  Non │  ligne compacte, seulement avec une invitation
│ (L)(K)(M) Léa et 127 autres y vont ›   « Qui y va » → E17
│ À PROPOS                      │
│ Texte court…                  │
│ Programmation     12 artistes ›│  → programmation
│ (●)(●)(●)(●)(●) →             │  avatars ronds 80 pt, initiales
│ Timetable            Tout voir ›│  → E6
│ [jeu. 17 juin][ven. 18 juin] →│  cartes par jour : têtes d'affiche, « + n concerts »
│ Y aller                       │
│ Clisson              Itinéraire│  carte : lieu + texte « Itinéraire »
│ Infos pratiques               │
│ Articles                      │  STORY-059, en dernier
│ Disponible hors ligne ✓       │  si favori
└───────────────────────────────┘
```

- Les sections sans données sont masquées.
- Titres de section en Chivo ; tout le reste en police système (styles de texte du système).
- Titre de navigation en ligne (le nom du festival) : la barre système apparaît quand la photo a défilé, avec retour, titre, « Partager » et cœur ; l'écran suivant a un bouton retour « ‹ Hellfest ».
- La section « Articles » liste les articles du festival (FR-032) ; plus de lien « Lire sur Esprit Festivalier ».
- **Tuiles** (`FestivalSheet.tiles`, toujours dans cet ordre) : « Billets » (pleine `accent-fill` ; feuille Safari ; libellé VoiceOver « Billets, site externe » ; absente sans lien), « J'y vais » (bascule ; trait sélectionné quand actif ; absente une fois le festival fini), « Itinéraire » (Plans), « Site » (feuille Safari ; absente sans adresse http ou https). Identifiants : `festival.tile.tickets`, `.going`, `.directions`, `.website`. Aux tailles d'accessibilité, les tuiles passent l'une sous l'autre.
- **« Partager » (STORY-085, FR-048) :** bouton rond en verre à gauche du cœur, libellé VoiceOver « Partager » ; texte de 200 caractères au plus : « Hellfest », « 17–20 juin 2027 · Clisson », « J'y vais ! » seulement si j'y vais, puis `espritfestivalier://festival/<id>`. Aucun nom d'ami, aucun nombre. Le bouton paraît dès que la fiche est chargée.
- **Lien de festival ouvert :** les feuilles ouvertes se ferment, l'onglet Festivals est sélectionné et E5 s'empile sur la liste ; sans compte aussi. Festival inconnu ou lien mal formé : feuille « Ce festival n'est plus dans l'app » avec « Cherche-le dans la liste des festivals. » et ✕ (même forme que « Ce lien n'est plus valable » de E20).
- Favori : le cœur se remplit ; vibration légère.

**« Qui y va » et invitation (FR-037, FR-043, FR-044) :**

- Une ligne : avatars (trois au plus) + « Léa et 127 autres y vont » → E17. Un seul ami : « Léa y va ». Sans ami : le total seul (« 128 y vont », « 1 personne y va », « Tu y vas »). Rien sans ami ni compteur ; rien une fois le festival fini. Libellé VoiceOver : la même phrase. Identifiant `festival.whoGoes`.
- Le bouton « J'y vais ! » de ce bloc n'existe plus : seule la tuile « J'y vais » reste.
- « Inviter des amis » : action texte sous la ligne, seulement si j'y vais et que j'ai un profil.
- Invitation reçue : une ligne compacte « Léa t'invite » + actions texte « J'y vais » et « Non » (`festival.invitation`, `.accept`, `.decline`) ; elle disparaît une fois la réponse donnée. E9 garde « J'y vais ! » et « Pas cette fois ».
- Données simulées : `DemoCaption` « Données de démonstration » sous la ligne.
- « Programmation » : `FestivalSheet.artistAvatars` (huit au plus) + « N artistes › » (`festival.lineup`). « Timetable » : une carte par jour de festival (06:00 à 06:00), deux têtes d'affiche (les deux sets qui commencent le plus tard), « + n concerts » ; « Tout voir › » (`festival.timetable.seeAll`) ; cartes `festival.dayCard.<n>`.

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
│ Paragraphe, avec du gras, de  │  Corps (système 17), interligne 1,5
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
| Rubrique, festival | Rubrique, en-tête de section (système semi-gras 13, majuscules), `accent-dark` ; festival en lien |
| Titre | Titre 1, `ink`, trait d'en-tête VoiceOver |
| Chapô | Corps, `ink` (le texte courant est aussi en `ink`, la signature en dessous fait la séparation) |
| Signature | Avatar 32 pt (photo ou initiales sur `sky`), « Par » + nom en lien `accent-dark`, date et durée de lecture en Corps secondaire `muted` |
| Paragraphe | Corps 17 pt, interligne 1,5, 16 pt entre paragraphes ; gras et italique ; liens `accent-dark` soulignés (la couleur n'est jamais le seul signe) |
| Intertitre | Niveau 2 : Titre 2 ; niveaux 3 et 4 : Titre 3 ; 32 pt au-dessus, 8 pt en dessous |
| Image | Bord à bord sur iPhone (sans les marges de 16 pt, sans arrondi) ; largeur de lecture et arrondi de 12 pt au-delà de 680 pt ; place réservée avec les proportions d'origine ; fond `thumb` pendant le chargement |
| Légende et crédit | Légende (système 12), `muted`, 8 pt sous l'image, dans les marges ; un auteur reconnu dans le crédit devient un lien `accent-dark` → E16 |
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

Le texte de « Supprimer mon compte » cite le profil, les amis, les invitations et « J'y vais ! » (FR-047) : « Ton profil, tes amis, tes invitations, tes « J'y vais ! », tes favoris, tes concerts cochés et les fiches gardées hors ligne sur ce téléphone seront effacés. C'est définitif. »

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
- **Retrouver mes contacts (dans « Numéro ») :** un texte (« Compare une seule fois les numéros de tes contacts avec ceux des festivaliers qui veulent être trouvés par leur numéro. Rien n'est gardé et personne n'est prévenu. ») et le bouton « Retrouver mes contacts ». Jamais au lancement : l'autorisation Contacts n'est demandée qu'à l'appui. Résultat : `PersonRow` des personnes trouvables par numéro, chacune avec « Demander », « Demande envoyée » ou « Amis » ; pas de « Tout ajouter ». Aucun contact trouvé : « Aucun de tes contacts n'est trouvable par son numéro pour l'instant. » Refusé : explication + « Ouvrir Réglages ». Accès limité (iOS 18) : « Tu n'as partagé qu'une partie de tes contacts : seuls ceux-là sont comparés. »
- **« Mon QR » (STORY-074) :** premier segment, affiché à l'ouverture. QR code noir sur fond blanc, 200 pt, avec l'étiquette VoiceOver « QR code de mon lien d'ami ». « Partager mon lien » ouvre la feuille de partage d'iOS (Messages, Instagram, TikTok, etc.) avec une phrase et le lien : « Ajoute-moi sur Esprit Festivalier : espritfestivalier://ami/<code> ». « Réinitialiser mon lien » demande d'abord (« Réinitialiser ton lien ? Ton ancien lien et ton ancien QR code ne marcheront plus. Les amis que tu as déjà restent. ») ; hors ligne : « Pas de réseau. Réessaie plus tard. » et rien ne change. Sans compte, sans profil, ou premier chargement raté : l'état vide de l'écran, avec « Se connecter », « Créer mon profil » ou « Réessayer ».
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
- **Lien invalide :** « Ce lien n'est plus valable » + « Fermer » (✕). Même texte pour un code inconnu, un lien réinitialisé et une personne bloquée : jamais la raison.
- **Lien d'ami ouvert (STORY-074) :** l'onglet Amis est sélectionné et E20 s'ouvre par-dessus. Sans compte ou sans profil : « Connecte-toi pour ouvrir ce lien » + « Se connecter », ou « Choisis un pseudo pour ouvrir ce lien » + « Créer mon profil » ; le lien est gardé et s'ouvre une fois le compte prêt. Hors ligne : « Pas de réseau. Réessaie plus tard. » + « Réessayer ». Une demande faite depuis cette feuille part « par le lien ».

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
- **Hors ligne :** « Pas de réseau. Réessaie plus tard. » ; rien n'est mis en attente.

### E22 : Mon profil (feuille)

```
┌───────────────────────────────┐
│ Mon profil                  ✕ │
│             (CG)              │  initiales du nom affiché
│ Pseudo                        │
│ [ @clem                     ] │
│ 3 à 20 caractères : lettres,  │
│ chiffres, _ et .              │
│ Nom affiché                   │
│ [ Clément                   ] │
│ Tes amis voient ton pseudo,   │
│ ton nom et les festivals où   │
│ tu vas. Personne d'autre.     │
│ [ Créer mon profil ]          │  « Enregistrer » ensuite
└───────────────────────────────┘
```

- Le pseudo est mis en minuscules pendant la saisie ; le « @ » ne se tape pas.
- « J'ai 15 ans ou plus » à cocher pour créer le profil (ADR-008 §10), pas à la modification. Nom affiché de plus de 30 caractères : « 30 caractères au plus ».
- **Erreurs sous le champ :** « Ce pseudo est déjà pris » ; « 3 à 20 caractères : lettres, chiffres, _ et . » ; « Ce pseudo n'est pas disponible » (réservé).
- Après la création : feuille « Ne rate rien » (E14) si les notifications n'ont jamais été demandées.

### Social : états et hors ligne

| État | Rendu |
|---|---|
| « J'y vais ! » hors ligne | Marche ; gardé sur l'appareil, envoyé plus tard |
| Réponse à une invitation hors ligne | « J'y vais ! » marche (c'est FR-037) ; « Pas cette fois » répond « Pas de réseau. Réessaie plus tard. », la carte reste, rien en attente |
| Amis, participants, invitations hors ligne | Dernière copie + bandeau hors ligne |
| Demande d'ami, recherche, invitation, blocage hors ligne | « Pas de réseau. Réessaie plus tard. » ; rien en attente |
| Données simulées | `DemoCaption` sur E5 (bloc), E17, E18, E20, E21 |
| Déconnecté | « J'y vais ! » et le total restent ; noms d'amis et invitations masqués |

### Accessibilité du social

- **Bloc « Qui y va » :** un seul élément pour la ligne des amis et le total, « Léa, Karim et 1 autre ami y vont. 128 personnes y vont. », action « Voir les participants ».
- **« J'y vais ! » :** bouton « J'y vais », trait « Sélectionné » ; vibration légère à l'activation.
- **Avatars :** masqués pour VoiceOver ; le nom est lu.
- **`PersonRow` :** un seul élément, « Léa Martin, arobase lea.rennes, va à 2 festivals » ; actions « Retirer », « Bloquer », « Signaler ».
- **QR code :** image décrite « QR code de mon lien d'ami » ; « Partager mon lien » fait la même chose sans la vue.
- **Carte d'invitation :** « Léa t'invite, Hellfest, 17–20 juin 2027 », deux boutons de 44 pt. Plusieurs amis : « Léa et Karim t'invitent » ; à partir de trois : « Léa, Karim et 1 autre ami t'invitent ».
- **Dynamic Type :** aux tailles d'accessibilité, les avatars passent au-dessus des noms et les deux boutons s'empilent.
- **Contraste :** « ✓ J'y vais », blanc sur `accent-fill` 5,5:1 ; pilule claire, `accent-dark` sur `sky`, comme `SecondaryButton`.

### États communs

| État | Rendu |
|---|---|
| Chargement | Squelettes aux formes des cartes (fond `thumb`), animation de scintillement sauf si « Réduire les animations » |
| Hors ligne | Bandeau sous la barre : « Hors ligne · données du 12 juin à 18:04 » (fond `sky`, texte `ink2`) |
| Erreur | Message court + « Réessayer » ; jamais de code d'erreur technique |
| Vide | Phrase utile + une action |

### Phase 2 (esquisse)

- **Premium :** feuille d'offre avec 3 avantages, prix, « Essayer », « Restaurer mes achats », liens CGU et confidentialité. Badge « Premium » en jaune `sun`.
- **Concours :** visuel du lot, date de fin, règlement, « Participer » ; premium : « +2 entrées » affiché ; après participation : « Tu participes · résultat le 2 juin ».
- **Fiche partenaire :** même structure que E5, avec la couleur et la bannière du festival, des blocs en plus (vidéo, FAQ, sponsors) et la mention « Partenaire ».

---

## Accessibilité (WCAG 2.1 AA)

### Contrastes vérifiés

| Paire | Rapport | Usage autorisé |
|---|---|---|
| `ink` sur `card` (clair) | 17,6:1 | Texte |
| `muted` sur `card` (clair) | 5,1:1 | Texte secondaire |
| `muted` sur `bg` (clair) | 4,7:1 | Texte secondaire |
| `accent-dark` sur blanc | 5,5:1 | Liens, texte d'accent |
| Blanc sur `accent-fill` | 5,5:1 | Bouton plein |
| Blanc sur `deep` | 11,3:1 | Cartes sombres |
| `#0e1a26` sur `sun` (clair et sombre) | 12,2:1 | Badges, alertes de conflit (texte fixe `onSun` : jamais `ink`, qui tombe à 1,3:1 en sombre) |
| **`accent` sur blanc** | **3,1:1** | **Icônes, gros titres (≥ 24 pt) seulement ; jamais de texte courant** |
| Blanc sur `accent` | 3,1:1 | **Interdit** pour du texte ; utiliser `accent-fill` |
| `ink` sur `card` (sombre) | 15,2:1 | Texte |
| `muted` sur `card` (sombre) | 6,7:1 | Texte secondaire |
| `accent-dark` sur `card` (sombre) | 8,3:1 | Liens |
| `line` sur `card` (clair) | 1,3:1 | Séparateurs décoratifs seulement |

### Règles

- **VoiceOver :** chaque FestivalRow est lue comme un seul élément : « Nom du festival, 13 au 15 juin, Rennes, électro, partenaire, en favori ». ♥ est une action personnalisée (« Ajouter aux favoris »).
- **Dynamic Type :** toutes les polices passent par `Font.custom(_:size:relativeTo:)`. Aux tailles d'accessibilité, les lignes passent sur plusieurs lignes et les carrousels deviennent des listes verticales.
- **Cibles tactiles :** 44 × 44 pt minimum (♥, ☆, pastilles).
- **Couleur :** jamais seule. Conflit = icône ⚠ + texte ; favori = cœur plein + libellé.
- **Mouvement :** animations de rebond et de scintillement coupées si « Réduire les animations » est actif.
- **Images :** photos d'articles avec la légende du site comme description ; visuels décoratifs ignorés par VoiceOver.
- **Ordre de lecture :** titre → actions principales → contenu, sur chaque écran.
- **Audit :** `performAccessibilityAudit()` dans les tests d'interface des écrans E2, E5, E6, E9.

---

## Composants

| Composant | Contenu | États | Notes |
|---|---|---|---|
| `PrimaryButton` | Texte, icône facultative | normal, pressé (`accent-dark`), désactivé (50 %), chargement | Style natif `.borderedProminent`, forme capsule, teinte `accent-fill`, texte blanc ; `ButtonLayout` : `.inline` (taille normale, largeur du texte, 44 pt de cible, défaut), `.large` (grande, largeur du texte), `.bottom` (grande, pleine largeur) ; le système dessine l'état pressé |
| `SecondaryButton` | Texte | normal, pressé, désactivé | Style natif `.bordered`, forme capsule, teinte `accent-fill`, texte `accent-dark` ; mêmes `ButtonLayout` ; le système dessine l'état pressé |
| `FavoriteButton` | Cœur | vide, plein, animation | Vibration légère ; action VoiceOver |
| `FestivalRow` | Vignette 64 pt, nom, dates, ville, genres, ♥ | normal, pressé (`hover`), passé (grisé) | Un seul élément VoiceOver |
| `FestivalCard` | Visuel 16:9, nom, dates, nombre d'artistes | normal, pressé | Carrousels de l'Accueil |
| `HeroCard` | Grande photo, rubrique, titre | normal, pressé | Dégradé `night` pour le contraste du texte |
| `ArticleCard` | Image 16:9, rubrique, titre, auteur, date | normal, sponsorisé | Rubrique en police du système, majuscules |
| `GenreChip` | Libellé | normal, sélectionné (`accent-fill` + blanc) | Pilule |
| `Badge` | Partenaire, Mis en avant, Sponsorisé, Premium | — | Fond `sun`, texte `#0e1a26` fixe en clair et en sombre (`onSun`), police du système 12 pt semi-gras |
| `SectionHeader` | Titre, « Tout voir » | — | Titre système majuscules, lien `accent-dark` |
| `PerformanceCell` | Heure, artiste, ☆/★, conflit, modifié, maintenant | coché, conflit, modifié, en cours | Liste par scène |
| `OfflineBanner` | Texte et date du cache | — | Fond `sky` |
| `EmptyState` | Illustration, texte, action | — | |
| `SkeletonBlock` | Forme | animé, figé | Fond `thumb` |
| `PermissionSheet` | Icône, titre, exemples, Activer, Plus tard | — | E14 |
| `FestivalMapPin` | Point, cœur, contour partenaire, groupe | normal, sélectionné | `MKAnnotationView` |
| `ArticleBlockView` | Un bloc d'article (voir E11) | selon le bloc | Paragraphe = un seul `Text` avec `AttributedString` |
| `ArticleImageView` | Image, légende, crédit | chargement, chargée, échec (fond `thumb`) | Bord à bord ; plein écran au toucher |
| `EmbedCard` | Type, titre, fournisseur, ↗ | normal, pressé | Rien de tiers ne charge avant le toucher |
| `ReactionBar` | 5 pilules de réaction (emoji + libellé) | voir « Réactions : états » | Retour à la ligne (`FlowLayout`) ; liste aux tailles d'accessibilité |
| `AuthorBlock` | Avatar, nom, présentation, « Voir ses articles » | normal, pressé | Carte ; ouvre E16 |
| `GoingButton` | « J'y vais ! » / « ✓ J'y vais » | inactif (pilule claire), actif (`accent-fill`), pressé | Vibration légère ; trait « Sélectionné » ; taille normale, largeur du texte. **Le code fait l'inverse** : plein quand on n'y va pas, clair avec « ✓ » quand on y va ; à trancher |
| `AvatarStack` | 3 avatars à initiales au plus, qui se chevauchent | — | Reprend l'avatar à initiales de E16 ; masqué pour VoiceOver |
| `PersonRow` | Avatar, nom affiché, pseudo, mention, action | normal, pressé, grisé | Un seul élément VoiceOver |
| `InvitationCard` | Avatar, « Léa t'invite », festival, dates, « J'y vais ! », « Pas cette fois » | normal, plusieurs amis | E9 ; bandeau sur E5 |
| `FriendQRCode` | QR code du lien d'ami | — | Noir sur blanc dans les deux thèmes ; Core Image |

---

## Tokens

Couleurs : celles de `docs/design/direction-artistique.md`, dans un catalogue d'assets avec variantes claire et sombre. Règle d'usage ajoutée : **`accent` pour les icônes et grands titres seulement ; `accent-fill` pour les fonds de boutons ; `accent-dark` pour le texte d'accent.**

### Typographie (alignée sur Dynamic Type)

| Style | Police | Taille de base (pt) | Style iOS de référence |
|---|---|---|---|
| Grand titre | Chivo Black | 34 | `.largeTitle` |
| Titre 1 | Chivo Bold | 28 | `.title` |
| Titre 2 | Chivo Bold | 22 | `.title2` |
| Titre 3 | Chivo Bold | 20 | `.title3` |
| Libellé fort | Système, semi-gras | 17 | `.body` |
| Corps | Système | 17 | `.body` |
| Corps secondaire | Système | 15 | `.subheadline` |
| Rubrique, en-tête de section | Système semi-gras, majuscules, +0,06 em | 13 | `.footnote` |
| Légende | Système | 12 | `.caption` |

### Espacements

4, 8, 12, 16, 24, 32, 48 pt. Marges latérales 16 pt ; espace entre sections 32 pt ; padding des cartes 12 à 16 pt.

### Formes et ombres

- Rayon : cartes 16 pt, vignettes 12 pt, pastilles et boutons en pilule, avatars ronds. Arrondis continus (`.continuous`).
- Ombre des cartes (clair seulement) : `deep` à 6 %, rayon 2, puis `deep` à 25 %, rayon 15, décalage 10. En sombre : pas d'ombre, fond `card`.

### Mouvement

- Ressorts courts (`.snappy`) pour les changements d'état ; rebond du favori 0,3 s.
- Pas d'animation décorative en boucle, sauf les squelettes de chargement.

---

## Remise aux développeurs

### Ordre

1. `EFDesign` : couleurs, polices (Chivo embarquée pour les grands titres ; le reste en police du système), espacements, composants de base, avec aperçus clair, sombre et grand texte.
2. E2 et E5 (liste et fiche) sur la source `mock`, puis E3 et E4.
3. E9 et E6 (Mes festivals, timetable), puis E14 et P5.
4. E1, E10, E11, E7, E8, puis E12, E13, E15 ; E11 complet, E16 et `ReactionBar` (STORY-055 à 058).
5. États communs et finitions (animations, vibrations).
6. Social (STORY-071 à 077) : bloc « Qui y va » de E5 avec `GoingButton`, puis E22, E18, E20, E19, puis E17, E21 et `InvitationCard`.

### Notes

- Chaque écran a un aperçu SwiftUI alimenté par la source `mock`, en clair et en sombre, et en taille de texte AX3.
- Carte : `MKMapView` dans un `UIViewRepresentable` pour le regroupement des points.
- Billetterie et liens vers d'autres sites : `SFSafariViewController`. Liens du site : routés dans l'app (`OpenURLAction`).
- Vibrations : `sensoryFeedback(.impact(weight: .light), trigger:)`.

### Ressources à fournir

- Logo en SVG : `assets/brand/esprit-festivalier-logo.svg` (vectorisé).
- Icône d'app : dérivée de `/icons/icon-512.png`, à décliner en 1024 px.
- Polices : Chivo pour les grands titres (Google Fonts, SIL OFL) ; tout le reste en police du système. Décision Clément 2026-12-09 : Raleway et Open Sans quittent l'app.
- Icônes : SF Symbols.

---

## Validation

### Couverture des exigences

| Exigence | Écrans |
|---|---|
| FR-001 Liste | E2 |
| FR-002 Filtres | E2, E3 |
| FR-003 Carte | E4 |
| FR-004 Fiche | E5 |
| FR-005 Billetterie | E5 |
| FR-006 Programmations | E1, E7 |
| FR-007 Compte | E12, E13 |
| FR-008 Favoris | E2, E5, E9 |
| FR-009 Timetable | E6, E9 |
| FR-010 Notifications des favoris | E14, E12 |
| FR-011 Articles | E10, E11 |
| FR-012 Notifications d'articles | E12 |
| FR-013 Rédaction | E12 (à propos) |
| FR-027 Article complet | E11 |
| FR-028 Liens internes | E11, P4 |
| FR-029 Auteurs | E11 (signature, bloc auteur, crédits), E16 |
| FR-030 Réactions | E11 (`ReactionBar`) |
| FR-031 Archives | E10 (bas de liste) |
| FR-032 Pages liste | E5 (section Articles), E10 |
| FR-036 Lectures comptées | E11 (rien de visible ; choix dans E12, confidentialité) |
| FR-037 « J'y vais ! » | E5 (bloc « Qui y va »), E9, P7 |
| FR-038 Profil social | E22 |
| FR-039 Amis | E18, E20, P8 |
| FR-040 Lien ou QR code | E19 (« Mon QR »), E20 |
| FR-041 Pseudo | E19 (« Pseudo »), E12 (confidentialité) |
| FR-042 Numéro | E19 (« Numéro »), E12 (confidentialité) |
| FR-043 Participants | E5 (bloc « Qui y va »), E17 |
| FR-044 Invitations | E21, E9 (`InvitationCard`), E5 (bandeau), P9 |
| FR-045 Notifications du social | E12 (notifications), E14 |
| FR-046 Bloquer et signaler | E20, E18 (« Personnes bloquées ») |
| FR-047 Export et suppression | E12 |
| FR-014 à FR-022 | Esquisses de phase 2 |
| NFR-003 Hors ligne | E5 (« Disponible hors ligne »), bandeau hors ligne |
| NFR-006 Accessibilité | Section Accessibilité |
| NFR-007 DA | Section Tokens |

### À faire avant le développement

- [ ] Relecture par la rédaction (ton des textes)
- [x] Logo SVG (vectorisé, `assets/brand/`)
- [ ] Maquettes visuelles (facultatif : les aperçus SwiftUI pourront servir de maquettes)

---

*Créé avec la méthode BMAD v6 (UX Designer), 2026-11-25.*

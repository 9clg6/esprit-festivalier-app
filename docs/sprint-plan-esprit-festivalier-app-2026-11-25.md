# Sprint Plan : Esprit Festivalier App

**Date :** 2026-11-25
**Scrum master :** clement
**Niveau de projet :** 3
**Stories MVP :** 56 (220 points), dont 12 du social (41 points) · **Phase 2 et 3 :** 19 stories (96 points), non planifiées · **Après le serveur :** 5 stories du social (28 points) · **Plus tard :** 3 stories (6 points)
**Sprints planifiés :** 12 (du 2026-11-30 au 2027-05-16)
**Mise à jour :** 2026-12-03, social (STORY-067 à STORY-083, ADR-008, décisions de Clément du même jour) ; 2026-11-25, application complète (STORY-053 à STORY-066, ADR-007)

---

## Résumé

Le MVP (epics 1 à 4) se construit en 9 sprints de deux semaines. La bêta TestFlight pour les membres s'ouvre le 22 mars 2027 ; la soumission App Store se fait au sprint 10, avant le 1er mai. TestFlight est branché dès le sprint 2 : chaque sprint envoie une version testable.

**Chiffres clés :**
- Capacité : **24 points par sprint** (hypothèse : 1 développeur bénévole aidé par des agents ; 1 point ≈ 1 à 2 h). On vise environ 20 points, et 14 pendant les fêtes.
- MVP : 220 points (143 + 36 pour l'application complète + 41 pour le social en démonstration).
- Fin prévue : bêta le 22 mars 2027, App Store mi-avril 2027.
- La capacité sera recalée après le sprint 1 avec la vitesse réelle.

---

## Stories du MVP

### EPIC-001 : socle et sources de données

#### STORY-001 : Monorepo, projet Xcode et CI

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**En tant que** développeur, **je veux** un projet qui se construit et se teste automatiquement, **afin de** livrer sans casser.

**Critères :**
- [ ] Arborescence `ios/`, `api/`, `data/`, `contracts/` conforme à l'architecture.
- [ ] Projet `EspritFestivalier` (iOS 17, Swift 6) et package local `EFKit` avec les cibles `EFDomain`, `EFData`, `EFDesign`.
- [ ] GitHub Actions : build et tests sur chaque PR ; SwiftLint ; recherche de secrets (gitleaks).

**Notes :** bundle ID proposé `fr.espritfestivalier.app`, sur le compte Apple personnel.

#### STORY-002 : Design system `EFDesign`

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**En tant que** festivalier, **je veux** retrouver l'univers du site dans l'app.

**Critères :**
- [ ] Couleurs de la DA dans un catalogue d'assets, en clair et en sombre ; règle d'usage de `accent` respectée.
- [ ] Chivo embarquée (grands titres) et liée à Dynamic Type ; le reste en police du système (décision Clément 2026-12-09 ; avant : Raleway, Open Sans).
- [ ] `PrimaryButton`, `SecondaryButton`, `GenreChip`, `Badge`, `SectionHeader` avec aperçus en clair, en sombre et en taille AX3.

**Dépendances :** STORY-001

#### STORY-003 : Domaine, interfaces des sources et mocks

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**En tant que** développeur, **je veux** des écrans branchés sur des interfaces, **afin de** changer de source sans les toucher.

**Critères :**
- [ ] Modèles `Festival`, `FestivalDetail`, `Stage`, `Performance`, `Lineup`, `Artist`, `Article`.
- [ ] Interfaces `FestivalSource`, `LineupSource`, `ArticleSource`, `ArtistSource`.
- [ ] Sources `Mock…` sur JSON embarqué : 5 festivals de démo complets (dates, programmation, timetable).
- [ ] `AppEnvironment` choisit la source selon `EF_DATA_SOURCE` (configuration de build, argument de lancement).

**Dépendances :** STORY-001

#### STORY-004 : Contrats de l'instantané

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] JSON Schema pour `manifest`, `festivals` (index), `festivals/{id}` (détail), `lineups`, `artists`.
- [ ] Les mocks de STORY-003 sont valides contre ces schémas (test en CI).

**Dépendances :** STORY-003

#### STORY-005 : Pipeline de l'instantané (données ouvertes + mocks)

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**Critères :**
- [x] `data/build_snapshot.py` télécharge la liste des festivals en France (data.gouv.fr) et garde les festivals de musique.
- [x] Fusion avec les données de démo de l'app (`ios/EFKit/Sources/EFData/Resources`) par identifiant du ministère ou nom ; validation contre les schémas.
- [x] Tests pytest sur la fusion et la validation.

**Dépendances :** STORY-004

#### STORY-006 : Artistes MusicBrainz et publication nocturne

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**Critères :**
- [x] Résolution des artistes sur MusicBrainz, 1 requête par seconde au plus, User-Agent générique du projet, cache.
- [x] Lancement chaque nuit sur le Mac de Clément (launchd, ADR-010) ; publication sur R2 (`staging`) dès que le compte Cloudflare existe, fichiers sur le Mac en attendant ; alerte en cas d'échec. (R2 : POC sur le compte Cloudflare de Clément, bucket `esprit-festivalier-snapshot`, envoi des seuls fichiers changés ; cible finale : routes publiques du back-office.)
- [x] `manifest.json` liste les fichiers et leurs versions.

**Dépendances :** STORY-005

#### STORY-098 : Sources DATAtourisme, OpenAgenda et Wikidata (ADR-010)

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**Critères :**
- [x] Le pipeline lit l'API DATAtourisme (événements de type `Festival` de musique, sans ateliers, stages, marchés ni fêtes de Noël), l'API OpenAgenda (agendas « festival » de musique) et Wikidata (festivals de musique en France : identifiant et site officiel), clés lues dans `~/.config/esprit-festivalier/`.
- [x] Doublons repérés par nom, commune et dates ; identifiants de chaque source gardés dans `ids` ; producteur et date de mise à jour gardés dans `sources`.
- [x] Quotas tenus (DATAtourisme : 1 000 requêtes par heure) ; tests pytest sur la fusion, sans appel réseau.

**Dépendances :** STORY-005

#### STORY-099 : Robot de programmation (ADR-010)

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**Critères :**
- [x] Pour chaque festival qui a un site, le robot trouve la page programmation, la fait convertir en JSON par l'API Claude (Haiku) et ne garde que les artistes cités dans la page.
- [x] L'année d'édition est gardée ; une ancienne édition n'est jamais publiée comme à venir.
- [x] Erreurs de site ou d'API notées par festival, nouvelles tentatives, aucun plantage global ; tests pytest avec des pages enregistrées, sans appel réseau.

**Dépendances :** STORY-098

#### STORY-007 : Sources « instantané » et cache dans l'app

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**Critères :**
- [x] `Snapshot…Source` lit R2 ; le cache local répond d'abord, une mise à jour part au lancement (`SnapshotStore`).
- [x] Seuls les fichiers changés dans le manifeste sont téléchargés ; la fiche d'un festival l'est à son ouverture (premier lancement : 2,35 s).
- [x] Le même jeu de tests passe sur la source mock et la source instantané (NFR-008).

**Dépendances :** STORY-003, STORY-006

#### STORY-008 : Fiches favorites hors ligne

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Un favori copie sa fiche, son plan et ses images dans Application Support.
- [ ] En mode avion, la fiche s'affiche en entier avec la mention « Disponible hors ligne ».

**Dépendances :** STORY-015, STORY-018

#### STORY-009 : Worker de base et essai APNs

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 5

**Critères :**
- [x] Worker Hono avec D1, migrations, Vitest, déploiement `staging` depuis la CI. (le déploiement attend le compte Cloudflare)
- [ ] Essai : une notification envoyée à un iPhone depuis le Worker (HTTP/2, jeton ES256).
- [ ] Décision notée dans l'architecture : APNs direct ou repli FCM.

**Dépendances :** STORY-001

#### STORY-010 : Navigation, premier lancement et états communs

**Epic :** EPIC-001 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Barre à 5 onglets ; routes pour les adresses du site `/festival/<slug>/` et `/<slug>-<numéro>/` (article). Liens universels : plus tard (FR-034).
- [ ] Écran de premier lancement (E15), sans demande d'autorisation.
- [ ] `OfflineBanner`, `EmptyState`, `SkeletonBlock` disponibles.

**Dépendances :** STORY-002

### EPIC-002 : découverte des festivals

#### STORY-011 : Liste des festivals

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 5

**En tant que** festivalier, **je veux** voir les festivals à venir mois par mois.

**Critères :**
- [ ] Liste groupée par mois (E2), `FestivalRow`, festivals passés masqués.
- [ ] Rafraîchir en tirant ; défilement fluide avec 500 festivals.
- [ ] Partenaire mis en avant en tête de son mois, avec badge (si présent dans les données).

**Dépendances :** STORY-003, STORY-010

#### STORY-012 : Recherche et filtres

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] Filtres région, période (week-end, mois, dates), genres ; combinables ; compteur dans le bouton (E3).
- [ ] Recherche par nom.
- [ ] Logique de filtre dans `EFDomain`, testée unitairement.
- [ ] Aucun résultat : « Élargir » et « Effacer les filtres ».

**Dépendances :** STORY-011

#### STORY-013 : Autour de moi

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Feuille d'explication (E14) puis demande iOS, seulement quand on active le filtre.
- [ ] Rayon 25, 50 ou 100 km ; calcul de distance testé.
- [ ] Refus : proposition de choisir une région.

**Dépendances :** STORY-012

#### STORY-014 : Carte des festivals

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] `MKMapView` avec regroupement ; points favori et partenaire distincts (E4).
- [ ] Mêmes filtres que la liste ; aperçu au toucher, puis fiche.

**Dépendances :** STORY-012

#### STORY-015 : Fiche festival

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] Sections de E5 ; sections vides masquées.
- [ ] « Itinéraire » ouvre Plans ; plan du site zoomable.
- [ ] Lecture VoiceOver dans l'ordre titre, actions, contenu.

**Dépendances :** STORY-011

#### STORY-016 : Lien billetterie suivi

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 2

**Critères :**
- [ ] Bouton « Billets » : `SFSafariViewController`, paramètres `utm_source=esprit-festivalier-app`.
- [ ] Clic enregistré dans la file d'événements anonymes (envoyée par STORY-030).
- [ ] Sans lien connu, pas de bouton.

**Dépendances :** STORY-015

#### STORY-017 : Programmations et page artiste

**Epic :** EPIC-002 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] Liste des programmations, la plus récente en premier (E7) ; écran par festival avec la grille d'artistes.
- [ ] Page artiste (E8) : festivals à venir, lien Apple Music.

**Dépendances :** STORY-007

### EPIC-003 : compte, favoris et jour J

#### STORY-018 : Favoris et Mes festivals

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] `FavoriteButton` (animation, vibration légère, action VoiceOver) ; glisser pour ajouter depuis la liste.
- [ ] Favoris stockés sur l'appareil, sans compte.
- [ ] Mes festivals (E9) : carte « Prochain », à venir, passés, état vide.

**Dépendances :** STORY-015

#### STORY-019 : Timetable et conflits

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] Liste par jour et par scène (E6) ; cocher ☆/★ ; filtre « Moi » ; mention « Maintenant ».
- [ ] Conflits détectés dans `EFDomain`, testés (chevauchements, minuit passé).
- [ ] « Horaire modifié » affiché quand la donnée change.

**Dépendances :** STORY-015

#### STORY-020 : Rappels de concerts

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Notification locale 15 min avant (délai réglable).
- [ ] Les 64 rappels les plus proches sont programmés ; reprogrammation à chaque ouverture (test unitaire du choix).
- [ ] Marche sans réseau.

**Dépendances :** STORY-019

#### STORY-021 : Authentification dans le Worker

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 8

**Critères :**
- [ ] Better Auth sur D1 : Sign in with Apple (jeton natif) et code par e-mail (Resend).
- [ ] Suppression du compte et de ses données ; sessions de 30 jours.
- [ ] Limitation de débit sur l'envoi de codes ; tests Vitest.

**Dépendances :** STORY-009

#### STORY-022 : Connexion et Profil dans l'app

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] Feuille de connexion (E13) : Apple et e-mail avec code ; erreurs de P6.
- [ ] Jeton dans le trousseau.
- [ ] Profil (E12) : compte, déconnexion, suppression du compte.

**Dépendances :** STORY-021

#### STORY-023 : Synchronisation

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 8

**Critères :**
- [ ] `GET/PUT /v1/me/sync` : favoris, concerts cochés, préférences ; le plus récent gagne.
- [ ] À la première connexion, les favoris locaux sont envoyés.
- [ ] Les changements hors ligne partent au retour du réseau ; tests des conflits.

**Dépendances :** STORY-018, STORY-019, STORY-022

#### STORY-024 : Appareils et préférences de notification

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Feuille « Ne rate rien » au premier favori (P5), puis demande iOS.
- [ ] `PUT /v1/devices/{token}` avec rubriques et festivals suivis, sans compte obligatoire.
- [ ] Réglages par type de notification ; « Ouvrir Réglages » si refusé.

**Dépendances :** STORY-009, STORY-018

#### STORY-025 : Notifications des favoris

**Epic :** EPIC-003 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] Tâche planifiée toutes les 15 min : compare le manifeste avec l'état précédent.
- [ ] Notifie : programmation publiée, horaires modifiés, J-7, J-1 ; seulement les appareils qui suivent ce festival.
- [ ] Toucher la notification ouvre le bon écran.

**Dépendances :** STORY-024, STORY-006

### EPIC-004 : contenus éditoriaux

#### STORY-026 : Articles

**Epic :** EPIC-004 · **Priorité :** Must · **Points :** 5

**Critères :**
- [ ] `RSSArticleSource` lit `/feed/` ; rubriques du site.
- [ ] Liste (E10) avec badge « Sponsorisé » ; lecture (E11) de l'extrait du flux, avec partage. Le texte complet arrive avec STORY-055 : plus de « Lire sur le site ».

**Dépendances :** STORY-003

#### STORY-027 : Notifications d'articles

**Epic :** EPIC-004 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] La tâche planifiée détecte les nouveaux articles du flux RSS.
- [ ] Notification par rubrique choisie ; « Programmations » activée par défaut, rien d'autre.

**Dépendances :** STORY-024, STORY-026

#### STORY-028 : Accueil

**Epic :** EPIC-004 · **Priorité :** Must · **Points :** 3

**Critères :**
- [ ] E1 : à la une, programmations, ce week-end (ou ce mois-ci), derniers articles.
- [ ] Carrousels transformés en listes aux tailles de texte d'accessibilité.

**Dépendances :** STORY-011, STORY-017, STORY-026

#### STORY-029 : Encart rédaction et « À propos »

**Epic :** EPIC-004 · **Priorité :** Could · **Points :** 1

**Critères :**
- [x] Encart « Tu vis les festivals de l'intérieur ? » vers la page Recrutements ; section « À propos » du Profil.

**Dépendances :** STORY-022

### EPIC-004 (suite) : application complète (ADR-007)

« Mock first » : chaque source a sa version `mock` dès la première story ; seules STORY-054, 057, 059 et 062 lisent le vrai site, et les réactions restent sur l'appareil jusqu'au serveur (STORY-061).

#### STORY-053 : Lecteur HTML tolérant et modèle en blocs

**Epic :** EPIC-004 · **Priorité :** Must (FR-027) · **Points :** 5

**En tant que** développeur, **je veux** transformer le HTML d'un article en blocs typés, **afin de** l'afficher en natif.

**Critères :**
- [ ] `ArticleContent`, `ArticleBlock`, `InlineRun` dans `EFDomain` ; `ArticleContentSource` et `MockArticleContentSource`.
- [ ] `HTMLReader` dans `EFData` : balises, texte, entités (décodeur commun avec `RSSArticleSource`), éléments vides, fermetures implicites, `script`/`style`/`svg` sautés.
- [ ] Tests sur des cas limites (balise non fermée, entité inconnue, fermeture orpheline) ; aucun plantage sur un HTML tronqué.

**Dépendances :** STORY-026

#### STORY-054 : Source « page du site » et cache

**Epic :** EPIC-004 · **Priorité :** Must (FR-027, FR-011) · **Points :** 5

**Critères :**
- [ ] `SiteTemplate.v1` : tous les repères en un seul endroit, avec `parserVersion`.
- [ ] Métadonnées depuis le JSON-LD ; corps de `div.article-body` à `div.read-end` ; légendes, festival, bloc auteur, connexes, sponsorisé.
- [ ] Fixtures dorées : 5 extraits réels, comparés à un JSON attendu.
- [ ] `CachedArticleContentSource` : copie disque d'abord, rechargement après 1 h, 100 articles au plus.
- [ ] Seules les adresses `https://esprit-festivalier.fr/` sont téléchargées.

**Dépendances :** STORY-053

#### STORY-055 : Lecteur natif (E11)

**Epic :** EPIC-004 · **Priorité :** Must (FR-027) · **Points :** 5

**Critères :**
- [ ] Rendu de chaque bloc selon l'UX (E11) ; images pleine largeur avec crédit ; plein écran zoomable au toucher.
- [ ] Contenus tiers en carte, chargés seulement au toucher.
- [ ] Échec : extrait, message, « Réessayer » ; « Ouvrir sur le site ↗ » seulement après un échec de lecture.
- [ ] Plus de « Lire l'article complet » ; aperçus clair, sombre et AX3 sur la source `mock`.

**Dépendances :** STORY-054

#### STORY-056 : Liens internes

**Epic :** EPIC-004 · **Priorité :** Must (FR-028) · **Points :** 3

**Critères :**
- [ ] `SiteLink` classe les adresses du site ; tests sur toutes les adresses des fixtures.
- [ ] `OpenURLAction` du lecteur : article, festival connu, auteur, artiste connu, rubrique → écran de l'app ; lien tiers → feuille Safari.
- [ ] Nouvelle route par adresse d'article (liens internes, plus tard notifications et liens universels).

**Dépendances :** STORY-055

#### STORY-057 : Auteurs (E16)

**Epic :** EPIC-004 · **Priorité :** Must (FR-029) · **Points :** 5

**Critères :**
- [ ] `AuthorSource`, `SitePageAuthorSource` (lecteur de cartes partagé), `MockAuthorSource`.
- [ ] E16 : avatar ou initiales, nom, présentation venue de l'article, nombre d'articles, liste paginée.
- [ ] Liens depuis la signature, le bloc auteur et les crédits photo qui nomment un auteur connu (`KnownAuthors`, tests sur les légendes réelles).
- [ ] Vérifier la pagination sur un auteur qui a plusieurs pages d'articles.

**Dépendances :** STORY-056

#### STORY-058 : Réactions sur l'appareil (mock first)

**Epic :** EPIC-004 · **Priorité :** Must (FR-030) · **Points :** 3

**Critères :**
- [ ] `ReactionService` et `LocalReactionService` (Application Support).
- [ ] `ReactionBar` en fin d'article : 5 réactions, états de l'UX, sans compte.
- [ ] Pas de compteur en bêta ; compteurs de démo et `DemoCaption` avec la source `mock`.
- [ ] Réactions comprises dans l'export local des données.

**Dépendances :** STORY-055

#### STORY-059 : Pages liste et articles d'un festival

**Epic :** EPIC-004 · **Priorité :** Must (FR-032) · **Points :** 3

**Critères :**
- [x] D'abord : vérifier la structure des pages `/festival/<slug>/`, `/artiste/<slug>/`, `/tag/<slug>/` et `/category/<slug>/`.
- [x] Lecteur de cartes réutilisé ; un écran « liste d'articles » générique.
- [x] Section « Articles » sur la fiche festival ; « Lire sur Esprit Festivalier ↗ » supprimé.

**Dépendances :** STORY-057

#### STORY-060 : Garde-fou du gabarit

**Epic :** EPIC-004 · **Priorité :** Must · **Points :** 2

**Critères :**
- [x] Job GitHub Actions chaque nuit : lit les 3 derniers articles du flux avec le lecteur (`swift test` sur une cible dédiée, sans simulateur).
- [x] E-mail d'alerte si le titre, le corps ou l'auteur manque.

**Dépendances :** STORY-054

#### STORY-062 : Archives par rubrique

**Epic :** EPIC-004 · **Priorité :** Must (FR-031) · **Points :** 3

**Critères :**
- [x] D'abord : vérifier la pagination des pages `/category/<slug>/`.
- [x] Au bout des articles du flux, la liste d'une rubrique charge les pages suivantes (lecteur de cartes), à partir de la page 1 de `/category/<slug>/` ; aucun doublon (clé d'article) ; fin quand il n'y a plus de page suivante ; un échec d'une page garde ce qui est affiché et propose « Réessayer » ; une rubrique sans slug connu ne charge pas d'archive.
- [x] Source `mock` paginée pour les tests et les aperçus (archive « Archive Programmation n » pour la rubrique programmation).

**Dépendances :** STORY-059

#### STORY-066 : Lectures d'articles comptées (mock first)

**Epic :** EPIC-004 · **Priorité :** Must (FR-036) · **Points :** 2

**Critères :**
- [ ] Événement `article_view` (clé de l'article, jour) au premier affichage du texte complet ; au plus un par article et par jour sur l'appareil (test unitaire).
- [ ] Aucun identifiant d'utilisateur ni d'appareil ; respect du choix de mesure d'audience.
- [ ] Rangé dans la file d'événements locale ; envoyé plus tard par STORY-030 vers Analytics Engine.

**Dépendances :** STORY-055

### EPIC-008 : social (ADR-008)

« Mock first » : le domaine et le service simulé d'abord (STORY-067 à 070), puis les écrans (STORY-071 à 078). Rien n'est envoyé à un serveur ; chaque story tient dans une PR. Le vrai service suit le serveur (STORY-079 à 083).

#### STORY-067 : Domaine du social et interface

**Epic :** EPIC-008 · **Priorité :** Must (FR-037 à FR-046) · **Points :** 3

**En tant que** développeur, **je veux** les types et les règles du social sans stockage, **afin que** le service simulé et le futur Worker suivent les mêmes.

**Critères :**
- [ ] `EFDomain` : types de l'ADR-008 (partie 2) et `SocialService`.
- [ ] `Pseudo` et `PhoneNumber` : tests des cas limites (casse, accents, longueur, `06…` → `+33…`, numéro trop court).
- [ ] `FriendLink` : lit `espritfestivalier://ami/<code>` ; refuse le reste.
- [ ] `SocialRules` : les invariants 1 à 7 et 9 à 11 en fonctions pures, un test par règle.

**Dépendances :** aucune

#### STORY-068 : Service simulé : « J'y vais ! » et participants

**Epic :** EPIC-008 · **Priorité :** Must (FR-037, FR-043) · **Points :** 3

**Critères :**
- [ ] `MockSocialService` : `going`, `setGoing` (idempotent, `going.json`, sans compte), `participants`.
- [ ] `social-demo.json` : 12 personnes simulées, numéros de la plage réservée à la fiction.
- [ ] `total` stable d'un lancement à l'autre ; `isDemo` vrai ; sans profil, aucun nom rendu.
- [ ] `reset` et `reload` pour la suppression du compte ; fichier illisible → état vide, comme `FavoritesStore`.

**Dépendances :** STORY-067

#### STORY-069 : Service simulé : profil, amis, blocage

**Epic :** EPIC-008 · **Priorité :** Must (FR-038 à FR-042, FR-046) · **Points :** 5

**Critères :**
- [ ] Profil : création, pseudo pris ou réservé, réglage « trouvable par pseudo », code d'ami et sa réinitialisation, numéro avec le code `000000`.
- [ ] Demandes par code, pseudo et numéro ; réponse identique pour un numéro inconnu ; demandes croisées ; refus silencieux ; annulation.
- [ ] Scénario à la création du profil (3 amis, 1 demande reçue) ; réponses simulées selon l'horloge injectée.
- [ ] Retirer un ami, bloquer, débloquer, signaler (rangé, jamais envoyé) ; un bloqué ne sort d'aucune recherche.
- [ ] Sans session : `signedOut` ; un autre compte repart du scénario.

**Dépendances :** STORY-068

#### STORY-070 : Service simulé : invitations et événements

**Epic :** EPIC-008 · **Priorité :** Must (FR-044, FR-045) · **Points :** 3

**Critères :**
- [ ] `invite`, `invitations`, `answer(invitation:)` selon les invariants 6, 7 et 9 ; une erreur typée par refus.
- [ ] Scénario : 1 invitation reçue à la création du profil ; les amis simulés répondent selon `acceptsInvitations`.
- [ ] `events` rend chaque événement une seule fois ; jamais un refus, un retrait ni un blocage.

**Dépendances :** STORY-069

#### STORY-071 : « J'y vais ! » sur la fiche et dans Mes festivals

**Epic :** EPIC-008 · **Priorité :** Must (FR-037) · **Points :** 3

**En tant que** festivalier, **je veux** dire que je vais à un festival, **afin de** le retrouver et, plus tard, de le montrer à mes amis.

**Critères :**
- [x] `SocialModel` (dans `EFData`, comme `ReactionsModel` : la cible de l'app n'a pas de tests) et `AppEnvironment.social` ; `GoingButton` dans `EFDesign`.
- [x] E5 : bloc « Qui y va » réduit au bouton et au total ; masqué sur un festival terminé.
- [x] « J'y vais ! » ajoute le favori ; retirer le favori d'un festival où je vais demande confirmation et retire les deux.
- [x] E9 : mention « J'y vais » sur les lignes concernées.
- [x] Marche sans compte ; aperçus clair, sombre et AX3.

**Dépendances :** STORY-068

#### STORY-072 : Profil social et écran Amis

**Epic :** EPIC-008 · **Priorité :** Must (FR-038, FR-039, FR-046) · **Points :** 5

**Critères :**
- [x] E22 : pseudo et nom affiché, erreurs sous le champ, texte sur ce que voient les amis.
- [x] E18 : demandes (accepter, refuser), amis (retirer), envoyées (annuler), personnes bloquées ; états vides sans compte, sans profil, sans ami.
- [x] E20 : fiche d'une personne selon la relation ; bloquer et signaler avec leurs confirmations.
- [x] E12 : ligne « Amis » avec le nombre de demandes en attente.
- [x] `PersonRow` ; `DemoCaption` sur E18 et E20.

**Dépendances :** STORY-069, STORY-071

#### STORY-073 : Ajouter un ami par pseudo et par numéro

**Epic :** EPIC-008 · **Priorité :** Must (FR-041, FR-042) · **Points :** 3

**Critères :**
- [x] E19, « Pseudo » : recherche à 3 caractères, état de chaque ligne (« Demander », « Demande envoyée », « Amis », « T'a demandé »), aucun résultat.
- [x] E19, « Numéro » : saisie ou sélecteur de contact d'iOS, sans autorisation contacts ; réponse unique, toujours la même.
- [x] « Retrouver mes contacts » (décision du 2026-12-04) : bouton explicite, jamais au lancement ; autorisation Contacts demandée à ce moment ; seules les personnes trouvables par numéro sont listées, sans « tout ajouter » ; refus : explication et « Ouvrir Réglages » ; accès limité d'iOS 18 pris en charge.
- [x] « On peut me trouver par mon pseudo » et « par mon numéro » (code de démonstration) dans E12 et E19.
- [x] Point d'entrée : « ＋ » de E18, et les états vides de E18, E21 et E17.
- Hors de ce lot : `ContactAccessButton` (iOS 18 seulement, la cible est iOS 17).

**Dépendances :** STORY-072

#### STORY-074 : Ajouter un ami par lien et QR code

**Epic :** EPIC-008 · **Priorité :** Must (FR-040) · **Points :** 3

**Critères :**
- [x] E19, « Mon QR » : `FriendQRCode`, « Partager mon lien », « Réinitialiser mon lien ».
- [x] Schéma `espritfestivalier` dans `Info.plist` ; `onOpenURL` ouvre E20 dans l'onglet Amis ; lien invalide ou le mien.
- [ ] D'abord : vérifier sur un iPhone que l'appareil photo ouvre le lien du QR code ; sinon, le dire avant d'écrire un lecteur. (Le QR code se décode vers le lien sur simulateur ; la caméra d'un vrai iPhone reste à essayer.)

**Dépendances :** STORY-072

#### STORY-075 : Amis qui y vont et participants

**Epic :** EPIC-008 · **Priorité :** Must (FR-043) · **Points :** 3

**Critères :**
- [x] E5 : `AvatarStack`, noms de deux amis au plus, total, formes « 1 personne y va », « Tu y vas », « 1,2 k ».
- [x] E17 : amis par leur nom, « et 125 autres festivaliers » sans nom ; états vides.
- [x] E9 : « J'y vais · 2 amis y vont ». `DemoCaption` sur E5 et E17.
- [x] Un seul élément VoiceOver pour la ligne des amis et le total.

**Dépendances :** STORY-072

#### STORY-084 : Onglet Amis, bouton Profil

**Epic :** EPIC-008 · **Priorité :** Must · **Points :** 2

**Critères :**
- [x] Barre d'onglets : Accueil, Festivals, Mes festivals, Articles, Amis. L'onglet Amis est E18, avec le nombre de demandes en attente en pastille (cachée à 0).
- [x] Profil n'est plus un onglet : bouton « Profil » en haut à droite de chaque racine d'onglet (l'Accueil montre sa barre de navigation), qui ouvre E12 en feuille. La ligne « Amis » de E12 disparaît.
- [x] `-initialTab friends` ; E17 dit « Seuls tes amis voient ton nom. » (`ParticipantsModel.privacyLine`).

**Dépendances :** STORY-072, STORY-075

#### STORY-076 : Invitations

**Epic :** EPIC-008 · **Priorité :** Must (FR-044) · **Points :** 5

**Critères :**
- [x] E21 : choix des amis, amis grisés (« y va », « invité »), états vides.
- [x] `InvitationCard` en haut de E9, une par festival ; bandeau sur E5.
- [x] « J'y vais ! » accepte et ajoute le favori ; « Pas cette fois » retire la carte.
- [x] « Inviter des amis » sur E5 et E17 seulement si j'y vais ; « Inviter à un festival » sur E20.

**Dépendances :** STORY-070, STORY-075

#### STORY-085 : Partager un festival

**Epic :** EPIC-008 · **Priorité :** Should (FR-048, décision du 2026-12-04) · **Points :** 2

**Critères :**
- [x] E5 : bouton « Partager » en haut à droite, feuille de partage d'iOS avec une phrase de 200 caractères au plus : nom, dates, ville, « J'y vais ! » seulement si j'y vais, et le lien `espritfestivalier://festival/<id>` (`FestivalLink`, `FestivalShare`). Aucun nom d'ami.
- [x] `onOpenURL` : un lien de festival ferme les feuilles ouvertes, choisit l'onglet Festivals et ouvre E5 ; sans compte aussi.
- [x] Festival inconnu ou lien mal formé : « Ce festival n'est plus dans l'app » (feuille avec ✕, comme le lien d'ami mort).

**Dépendances :** STORY-074

#### STORY-093 : Fiche festival : nouvelle mise en page

**Epic :** EPIC-002 · **Priorité :** Should (maquette validée par Clément le 2026-12-09, artboard « A2 ») · **Points :** 5

**Critères :**
- [x] E5, en haut : titre, genre et dates sur la photo ; trois boutons ronds en verre sur la photo : retour, « Partager », favori. Aucun bouton pleine largeur sur E5.
- [x] Sous la photo, une rangée de tuiles compactes de même largeur (icône + libellé, environ 54 pt) : « Billets » (pleine ; ouvre le lien de billetterie dans la feuille Safari de l'app ; absente sans lien), « J'y vais » (bascule ; même état que l'ancien `GoingButton` ; absente une fois le festival fini), « Itinéraire » (Plans, comme aujourd'hui), « Site » (ouvre `festival.website` dans la feuille Safari ; absente sans adresse http ou https).
- [x] Invitation reçue : une seule ligne compacte « Léa t'invite » avec les actions texte « J'y vais » et « Non » ; elle disparaît une fois la réponse donnée. Le bouton « J'y vais ! » de « Qui y va » n'existe plus : seule la tuile reste.
- [x] « Qui y va » : une ligne, avatars + « Léa et N autres y vont » → participants (E17) ; rien sans ami ni compteur.
- [x] « Programmation » : rangée horizontale d'avatars ronds d'artistes (initiales pour l'instant) + « N artistes › » vers la programmation ; absente sans artiste.
- [x] « Timetable » : cartes horizontales, une par jour (jour, têtes d'affiche du jour, « + n concerts ») + « Tout voir › » vers le timetable ; absente sans timetable. Plus de bouton « Timetable » pleine largeur.
- [x] Puis la carte « Y aller » (lieu + « Itinéraire »), « Infos pratiques », puis « Articles » (STORY-059, si fusionnée).
- [x] E5 a un titre de navigation inline (le nom du festival, visible au défilement) : le bouton retour de l'écran suivant se lit « ‹ Hellfest », pas « ‹ Retour ».
- [x] Règles du propriétaire : pas de liste « Réglages » en retrait avec carrés d'icônes colorés ; pas de carte « premium » en dégradé ou à bordure dorée ; contrôles natifs compacts.
- [x] Logique testée sans écran : `FestivalSheet` (EFDomain, `FestivalSheetTests`) ; parcours dans `FestivalSheetFlowTests` (local seulement).

**Dépendances :** STORY-075, STORY-076, STORY-085

#### STORY-095 : Photos d'artistes

**Epic :** EPIC-005 · **Priorité :** Should (décision du 2026-12-09 : photos Wikimedia Commons, licences libres, crédit affiché) · **Points :** 3

**Critères :**
- [x] Un artiste peut avoir une photo (image carrée du site, rehébergée depuis Wikimedia Commons), avec son crédit tel que le site l'écrit et le lien vers la page Commons (`ArtistPhoto`, `Artist.photo`).
- [x] Avatars de la Programmation : photo si elle existe, sinon initiales.
- [x] Page artiste : photo et crédit visible ; sans photo, initiales et pas de crédit.
- [x] Jamais de photo sans crédit.
- [x] Source : page `/artiste/<slug>/` du site (JSON-LD image 1x1, `p.artist-credit`), testée sur pages réelles sauvegardées ; 404 → initiales (`SitePageArtistPhotoSource`, `ArtistPhotoSource`).
- [x] Démo : au moins deux artistes avec photo (Iron Maiden, Bring Me the Horizon), un sans (Limp Bizkit).

**Écart connu, non corrigé :** l'identifiant d'artiste de l'app « a-l-aube » n'est pas le slug du site « a-laube » : cette photo ne se trouverait pas par l'identifiant. `SitePageArtistPhotoSource` n'est pas encore branchée (l'app n'a que la source démo).

**Dépendances :** STORY-093

#### STORY-094 : Festivals partenaires (données simulées)

**Epic :** EPIC-006 · **Priorité :** Should (maquettes « Cartes » et « Partenaire » validées par Clément le 2026-12-09) · **Points :** 3

**Critères :**
- [x] Un festival peut être partenaire : niveau (ids du site : `editorial`, `mise-en-avant`, `reseaux`, `jeu-concours`), offre courte facultative, photos en plus et « À propos » plus riche facultatifs. Seuls les niveaux payants comptent ; `editorial` = festival normal.
- [x] Données simulées : Eurockéennes, Francofolies, Vieilles Charrues partenaires, légende « Données de démonstration » ; production sans partenaire par défaut.
- [x] « À la une · Partenaires » sur l'écran Festivals : une carte par partenaire à venir, début le plus proche d'abord, libellé « Partenaire », toucher ouvre la fiche ; bloc masqué sans partenaire.
- [x] Fiche partenaire (E5 sombre) : libellé « Partenaire », offre en une ligne simple qui ouvre le lien ; pas de dégradé, pas de bordure dorée.
- [x] Fiche non partenaire identique à STORY-093.

**Dépendances :** STORY-093

#### STORY-096 : Biographie des artistes

**Epic :** EPIC-005 · **Priorité :** Should · **Points :** 2

**Critères :**
- [x] Un artiste peut avoir une bio : le texte du site (JSON-LD `MusicGroup.description`), entités HTML décodées, espaces retirés, paragraphes gardés ; vide ou absente = pas de bio (`ArtistProfile`, `Artist.bio`).
- [x] Source : `SitePageArtistPhotoSource.profile(for:)` lit photo et bio en une requête ; `photo(for:)` en découle ; 404 → pas de profil.
- [x] Page artiste : bio sous le nom, coupée à 4 lignes, « Lire la suite » (masqué une fois ouverte ou si le texte tient), lien « Voir sur Esprit Festivalier » vers `/artiste/<slug>/` (feuille Safari). Sans bio, rien.
- [x] Démo : Iron Maiden et Bring Me the Horizon avec le texte du site, Limp Bizkit sans.

**Dépendances :** STORY-095

#### STORY-097 : Timetable : nouvelle mise en page

**Epic :** EPIC-005 · **Priorité :** Should (maquette B validée par Clément le 2026-12-09) · **Points :** 3

**Critères :**
- [x] Jours en pastilles compactes « Jeu Ven Sam Dim » (la pastille choisie remplie) ; le jour choisi, sinon le jour en cours, sinon le premier.
- [x] Une étoile « Seulement mes concerts » dans la page (plus de « Moi » dans la barre) ; rien de coché ce jour-là : phrase pour en ajouter.
- [x] Un bloc par scène (nom au-dessus), lignes « début–fin », nom de l'artiste, étoile de 44 pt séparée ; toucher la ligne ouvre l'artiste.
- [x] « Maintenant » et conflit gardés (texte discret, plus de bandeau jaune) ; légende « Horaires d'exemple ».
- [x] Modèle `TimetablePage` (EFDomain) ; la vue ne fait que dessiner.

**Dépendances :** STORY-019, STORY-093

#### STORY-100 : Se connecter avec Apple (bouton natif)

**Epic :** EPIC-003 · **Priorité :** Should (validé par Clément le 2026-12-10) · **Points :** 3

**Critères :**
- [x] Feuille de connexion (E13) : vrai bouton `SignInWithAppleButton` (AuthenticationServices), e-mail demandé ; la capacité « Sign in with Apple » est dans les entitlements.
- [x] Le `AppleCredential` obtenu passe par `AuthService.signInWithApple` (mock tant que STORY-021 n'est pas là) ; annulation silencieuse, autre erreur = message de P6.
- [x] À l'ouverture, `getCredentialState` : identifiant révoqué → déconnexion locale.

**Dépendances :** STORY-022 (STORY-021 pour la vérification du jeton sur le serveur)

#### STORY-101 : « Écouter sur… » depuis la page artiste

**Epic :** EPIC-002 · **Priorité :** Should (validé par Clément le 2026-12-10) · **Points :** 2

**Critères :**
- [x] Page artiste (E8) : liens « Apple Music », « Spotify », « Deezer », sans API ni clé : URL de recherche sur le nom de l'artiste, encodée (ouvre l'app si elle est installée, sinon le site).
- [x] Construction des URL dans `EFDomain`, testée (accents, espaces, « & »).
- [ ] Liens discrets (pas de gros bouton), cibles de 44 pt, libellés VoiceOver « Écouter <artiste> sur <service> ».

**Dépendances :** STORY-017

#### STORY-077 : Notifications du social (locales)

**Epic :** EPIC-008 · **Priorité :** Must (FR-045) · **Points :** 3

**Critères :**
- [x] Les quatre cas de `SocialEvent` deviennent des notifications locales, une seule fois chacun.
- [x] Réglages « Invitations » et « Amis » dans E12, compris dans l'export.
- [x] La notification ouvre la fiche du festival ou E18.
- [x] Feuille « Ne rate rien » après la création du profil si elle n'a jamais été proposée.

**Dépendances :** STORY-076

#### STORY-078 : Social : export, suppression, confidentialité

**Epic :** EPIC-008 · **Priorité :** Must (FR-047) · **Points :** 2

**Critères :**
- [x] `LocalDataExport` : partie `social` (profil, « J'y vais ! », amis, demandes, invitations, blocages).
- [x] « Supprimer mon compte » efface `going.json` et `social.json` ; le texte de confirmation le dit ; test sur le dossier.
- [x] Se déconnecter garde « J'y vais ! » et masque amis et invitations.
- [x] Relecture : aucun appel réseau dans le social ; `PrivacyInfo.xcprivacy` inchangé tant que rien ne part.

**Dépendances :** STORY-077

### Transverse

#### STORY-030 : Mesure d'audience anonyme

**Priorité :** Should (FR-026) · **Points :** 3

**Critères :**
- [ ] `POST /v1/events` vers Analytics Engine ; aucun identifiant d'utilisateur ni d'appareil.
- [x] Envoi par lots depuis l'app ; respect du consentement.

*Note :* côté app seulement : l'envoi échoue (`UnconfiguredAudienceSender`) et les événements restent en file ; `POST /v1/events` reste pour STORY-009.

**Dépendances :** STORY-009, STORY-016

#### STORY-031 : Accessibilité et finitions

**Priorité :** Must · **Points :** 3

**Critères :**
- [x] `performAccessibilityAudit()` sans erreur sur E2, E5, E6, E9.
- [x] Taille AX3 sans texte coupé ; « Réduire les animations » respecté.

#### STORY-032 : Confidentialité

**Priorité :** Must · **Points :** 3

**Critères :**
- [ ] `PrivacyInfo.xcprivacy`, politique de confidentialité publiée, étiquettes App Store préparées.
- [ ] `GET /v1/me/export` (export RGPD) accessible depuis le Profil.

**Dépendances :** STORY-022

#### STORY-033 : Chaîne TestFlight

**Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Signature avec le compte Apple personnel ; app créée dans App Store Connect.
- [ ] Envoi TestFlight déclenché à la main depuis la CI (ou en local avec `asc`).
- [ ] Groupe de testeurs internes créé.

**Dépendances :** STORY-001

#### STORY-034 : Soumission App Store

**Priorité :** Must · **Points :** 3

**Critères :**
- [ ] Fiche App Store (texte, captures, mots-clés), classification, confidentialité.
- [ ] Version soumise ; retours de la bêta corrigés.

**Dépendances :** toutes les stories du MVP

---

## Répartition par sprint

### Sprint 1 (30 nov. → 13 déc. 2026) : 20 / 24 points

**Objectif :** l'app démarre aux couleurs du site, sur données de démo, avec une CI verte ; on sait si les notifications Apple partent depuis un Worker.

- STORY-001 Monorepo, Xcode, CI (5)
- STORY-002 Design system (5)
- STORY-003 Domaine, interfaces, mocks (5)
- STORY-009 Worker de base et essai APNs (5)

**Risque :** essai APNs négatif → prévoir le repli FCM dans le sprint 2.

### Sprint 2 (14 → 27 déc.) : 14 / 16 points (fêtes)

**Objectif :** une première version TestFlight montre la liste des festivals de démo.

- STORY-010 Navigation et états communs (3)
- STORY-011 Liste des festivals (5)
- STORY-004 Contrats de l'instantané (3)
- STORY-033 Chaîne TestFlight (3)

### Sprint 3 (28 déc. → 10 janv. 2027) : 20 / 24 points

**Objectif :** trouver un festival : filtres, autour de moi, carte, fiche, billetterie.

- STORY-012 Recherche et filtres (5)
- STORY-013 Autour de moi (3)
- STORY-014 Carte (5)
- STORY-015 Fiche festival (5)
- STORY-016 Lien billetterie (2)

### Sprint 4 (11 → 24 janv.) : 20 / 24 points

**Objectif :** l'app lit les vraies données ouvertes, mises à jour chaque nuit, et garde des favoris.

- STORY-005 Pipeline de l'instantané (5)
- STORY-006 MusicBrainz et publication nocturne (5)
- STORY-007 Sources instantané et cache (5)
- STORY-018 Favoris et Mes festivals (5)

### Sprint 5 (25 janv. → 7 févr.) : 21 / 24 points

**Objectif :** le jour J et la lecture : timetable, rappels, hors ligne, programmations, articles.

- STORY-019 Timetable et conflits (5)
- STORY-020 Rappels de concerts (3)
- STORY-008 Fiches favorites hors ligne (3)
- STORY-017 Programmations et artiste (5)
- STORY-026 Articles (5)

### Sprint 6 (8 → 21 févr.) : 21 / 24 points

**Objectif :** compte et synchronisation sur plusieurs appareils.

- STORY-021 Authentification Worker (8)
- STORY-022 Connexion et Profil (5)
- STORY-023 Synchronisation (8)

**Risque :** deux stories à 8 points ; si l'une glisse, STORY-023 passe au sprint 7.

### Sprint 7 (22 févr. → 7 mars) : 23 / 24 points

**Objectif :** notifications utiles, accueil complet, mesure d'audience.

- STORY-024 Appareils et préférences (3)
- STORY-025 Notifications des favoris (5)
- STORY-027 Notifications d'articles (3)
- STORY-028 Accueil (3)
- STORY-029 Encart rédaction (1)
- STORY-030 Mesure d'audience (3)
- STORY-053 Lecteur HTML et modèle en blocs (5) — ajout v1.1, le sprint passe à 23 / 24 points

### Sprint 8 (8 → 21 mars) : 19 / 24 points

**Objectif :** bêta prête pour les membres, avec les articles complets dans l'app.

- STORY-031 Accessibilité (3)
- STORY-032 Confidentialité (3)
- STORY-054 Source « page du site » et cache (5)
- STORY-055 Lecteur natif E11 (5)
- STORY-056 Liens internes (3)

**Jalon :** bêta TestFlight ouverte aux membres le 22 mars 2027.

**Risque :** la marge de reprise passe de 18 à 5 points.

### Sprint 9 (22 mars → 4 avril) : 23 / 24 points + retours de bêta

**Objectif :** auteurs, réactions, pages liste et archives, lectures comptées ; le gabarit du site est surveillé.

- STORY-057 Auteurs (5)
- STORY-058 Réactions sur l'appareil (3)
- STORY-059 Pages liste et articles d'un festival (3)
- STORY-060 Garde-fou du gabarit (2)
- STORY-062 Archives par rubrique (3)
- STORY-066 Lectures d'articles comptées (2)

### Sprint 10 (5 → 18 avril) : 3 points + retours de bêta

**Objectif :** soumettre à l'App Store avant la saison.

- STORY-034 Soumission App Store (3)

**Risque :** la soumission recule de deux semaines ; il reste moins de deux semaines avant le 1er mai (O2). Le code est déjà en avance sur ce plan (timetable, rappels, favoris hors ligne et compte de démo livrés) : le recalage après le sprint 1 peut rendre ces deux semaines.

### Sprint 11 (19 avril → 2 mai) : 22 / 24 points

**Objectif :** le social en démonstration, du domaine à l'écran Amis.

- STORY-067 Domaine du social et interface (3)
- STORY-068 Service simulé : « J'y vais ! » et participants (3)
- STORY-069 Service simulé : profil, amis, blocage (5)
- STORY-070 Service simulé : invitations et événements (3)
- STORY-071 « J'y vais ! » sur la fiche et dans Mes festivals (3)
- STORY-072 Profil social et écran Amis (5)

### Sprint 12 (3 → 16 mai) : 23 / 24 points

**Objectif :** ajouter un ami des trois façons, voir qui y va, inviter.

- STORY-073 Ajouter un ami par pseudo et par numéro (3)
- STORY-074 Ajouter un ami par lien et QR code (3)
- STORY-075 Amis qui y vont et participants (3)
- STORY-076 Invitations (5)
- STORY-077 Notifications du social (3)
- STORY-078 Export, suppression, confidentialité (2)
- STORY-084 Onglet Amis, bouton Profil (2)
- STORY-085 Partager un festival (2)
- STORY-093 Fiche festival : nouvelle mise en page (5)
- STORY-094 Festivals partenaires, données simulées (3)

**Note :** dates nominales. Clément a demandé le social le 2026-12-03 : la série commence tout de suite, en avance sur ce calendrier comme le reste du code. La version App Store (STORY-034) ne montre pas d'amis simulés (ADR-008, question 1).

---

## Phase 2 et 3 (après la sortie, non planifiées)

| Story | Epic | Points | FR |
|---|---|---|---|
| STORY-035 Abonnement StoreKit 2 et écran d'offre | EPIC-005 | 8 | FR-014 |
| STORY-036 Vérification serveur des achats et notifications Apple | EPIC-005 | 8 | FR-014 |
| STORY-037 Programmations en avance (API premium) | EPIC-005 | 5 | FR-015 |
| STORY-038 Suivre des artistes à la main | EPIC-005 | 3 | FR-016 |
| STORY-039 Import Apple Music | EPIC-005 | 5 | FR-016 |
| STORY-040 Notification « artiste annoncé » | EPIC-005 | 3 | FR-016 |
| STORY-041 Festival autour de moi (sur l'appareil) | EPIC-005 | 5 | FR-017 |
| STORY-042 Réductions premium | EPIC-005 | 3 | FR-018 |
| STORY-043 Fiche partenaire (blocs, thème, contraste) | EPIC-006 | 8 | FR-019 |
| STORY-044 Mises en avant datées | EPIC-006 | 3 | FR-020 |
| STORY-045 Messages jour J (admin) | EPIC-006 | 5 | FR-021 |
| STORY-046 Concours : liste, règlement, participation, entrées en plus | EPIC-006 | 5 | FR-022 |
| STORY-047 Tirage serveur et résultat | EPIC-006 | 3 | FR-022 |
| STORY-048 Export des statistiques partenaires | EPIC-006 | 3 | FR-026 |
| STORY-049 Météo (WeatherKit) | EPIC-002 | 3 | FR-004 |
| STORY-050 Comptes photographes et galeries | EPIC-007 | 8 | FR-023 |
| STORY-051 Photos par QR code | EPIC-007 | 8 | FR-024 |
| STORY-052 Passeport et badges | EPIC-007 | 5 | FR-025 |
| STORY-061 Réactions sur le serveur : routes du Worker, table D1, limitation de débit, synchronisation | EPIC-004 | 5 | FR-030 |
| STORY-079 Social sur le serveur : profil, « J'y vais ! », participants (routes, tables D1, `RemoteSocialService`) | EPIC-008 | 8 | FR-037, FR-038, FR-043 |
| STORY-080 Social sur le serveur : amis, demandes, blocage, signalement et modération | EPIC-008 | 8 | FR-039 à FR-041, FR-046 |
| STORY-081 Social sur le serveur : invitations et push APNs | EPIC-008 | 5 | FR-044, FR-045 |
| STORY-082 Numéro de téléphone : SMS de confirmation, empreinte à clé, limites | EPIC-008 | 5 | FR-042 |
| STORY-083 Lien d'ami en https (avec STORY-064) | EPIC-008 | 2 | FR-040 |
| STORY-086 Radar : spike sur deux iPhone (go / no-go, peut passer avant le serveur) | EPIC-008 | 3 | FR-049 |
| STORY-087 Radar : clé et jeton tournant | EPIC-008 | 3 | FR-049 |
| STORY-088 Radar : mode trouvable | EPIC-008 | 5 | FR-049 |
| STORY-089 Radar : écran Radar (mode démo avant le serveur) | EPIC-008 | 5 | FR-049 |
| STORY-090 Radar : dernier mètre UWB (Could) | EPIC-008 | 5 | FR-049 |
| STORY-091 Radar : faire sonner (Could) | EPIC-008 | 2 | FR-049 |
| STORY-092 Radar : flèche par position (ADR-009) | EPIC-008 | 3 | FR-049 |
| STORY-095 Photos d'artistes (images du site, crédit Commons) | EPIC-005 | 3 | |
| STORY-096 Biographie des artistes (texte du site, « Lire la suite ») | EPIC-005 | 2 | |
| STORY-097 Timetable : nouvelle mise en page (maquette B) | EPIC-005 | 3 | |
| STORY-100 Se connecter avec Apple (bouton natif) | EPIC-003 | 3 | |
| STORY-101 « Écouter sur… » Apple Music, Spotify, Deezer (liens, sans API) | EPIC-002 | 2 | |

**Après le serveur :** STORY-061 et STORY-079 à 083 supposent STORY-021 et STORY-023 en vrai (aujourd'hui, compte et synchronisation sont des mocks).

### Plus tard (décision du 2026-11-25, non planifiées)

| Story | Points | FR |
|---|---|---|
| STORY-063 À lire plus tard, hors ligne | 3 | FR-033 |
| STORY-064 Liens universels (`/<slug>-<numéro>/`, `/festival/<slug>/`, `/author/<slug>/` ; demande le fichier `apple-app-site-association` sur le site) | 2 | FR-034 |
| STORY-065 À propos natif | 1 | FR-035 |

**Prérequis de la phase 2 :** avis juridique sur les concours, prix du premium.

---

## Traçabilité

### Epics

| Epic | Stories | Points | Sprints |
|---|---|---|---|
| EPIC-001 Socle et sources | 001-010 | 44 | 1-5 |
| EPIC-002 Découverte | 011-017 | 30 | 2-5 |
| EPIC-003 Compte et jour J | 018-025 | 42 | 4-7 |
| EPIC-004 Articles | 026-029, 053-060, 062, 066 | 48 | 5-9 |
| Transverse | 030-034 | 15 | 2, 7-9 |
| EPIC-005 Premium et artistes | 035-042 | 40 | Phase 2 |
| EPIC-006 Partenaires | 043-048 | 27 | Phase 2 |
| EPIC-007 Photos et passeport | 050-052 | 21 | Phase 3 |
| EPIC-008 Social | 067-078 ; 079-083 | 41 ; 28 | 11-12 ; après le serveur |

### Exigences

| FR | Stories | Sprint |
|---|---|---|
| FR-001 Liste | 011 | 2 |
| FR-002 Filtres | 012, 013 | 3 |
| FR-003 Carte | 014 | 3 |
| FR-004 Fiche | 015, 008 | 3, 5 |
| FR-005 Billetterie | 016 | 3 |
| FR-006 Programmations | 017 | 5 |
| FR-007 Compte | 021, 022 | 6 |
| FR-008 Favoris | 018, 023 | 4, 6 |
| FR-009 Timetable | 019, 020 | 5 |
| FR-010 Notifs favoris | 024, 025 | 7 |
| FR-011 Articles | 026 | 5 |
| FR-012 Notifs articles | 027 | 7 |
| FR-013 Rédaction | 029 | 7 |
| FR-027 Article complet | 053, 054, 055 | 7, 8 |
| FR-028 Liens internes | 056 | 8 |
| FR-029 Auteurs | 057 | 9 |
| FR-030 Réactions | 058, 061 | 9, après le serveur |
| FR-031 Archives | 062 | 9 |
| FR-032 Pages liste | 059 | 9 |
| FR-033 à FR-035 (plus tard) | 063-065 | Non planifiées |
| FR-036 Lectures comptées | 066, 030 | 9, 7 |
| FR-037 « J'y vais ! » | 067, 068, 071 ; 079 | 11 ; après le serveur |
| FR-038 Profil social | 069, 072 ; 079 | 11 ; après le serveur |
| FR-039 Amis | 069, 072 ; 080 | 11 ; après le serveur |
| FR-040 Lien ou QR code | 074 ; 083 | 12 ; après le serveur |
| FR-041 Pseudo | 073 ; 080 | 12 ; après le serveur |
| FR-042 Numéro | 073 ; 082 | 12 ; après le serveur |
| FR-043 Participants | 068, 075 ; 079 | 11, 12 ; après le serveur |
| FR-044 Invitations | 070, 076 ; 081 | 11, 12 ; après le serveur |
| FR-045 Notifications du social | 070, 077 ; 081 | 11, 12 ; après le serveur |
| FR-046 Bloquer et signaler | 069, 072 ; 080 | 11 ; après le serveur |
| FR-047 Export et suppression | 078 ; 079 | 12 ; après le serveur |
| FR-014 à FR-025 | 035-052 | Phases 2-3 |
| FR-026 Mesure | 030, 048 | 7, phase 2 |

Toutes les NFR « Must » sont couvertes par EPIC-001, STORY-031 et STORY-032.

---

## Risques

**Élevés**
- Notifications APNs depuis un Worker → essai au sprint 1, repli FCM.
- Temps bénévole variable → capacité recalée après chaque sprint ; les stories « Could » sautent en premier.

**Moyens**
- Données ouvertes incomplètes (pas de dates ni de programmations) → 5 festivals de démo écrits à la main.
- Deux stories à 8 points au sprint 6 → STORY-023 peut glisser au sprint 7.
- Validation Apple (connexion, suppression du compte, confidentialité) → STORY-032 et STORY-034 suivent les règles d'Apple.
- Gabarit du site modifié sans prévenir → repères dans `SiteTemplate`, garde-fou nocturne (STORY-060), repli sur l'extrait.
- Social simulé pris pour du vrai, ou refusé par Apple → « Données de démonstration » partout ; masqué en version App Store avant le serveur (ADR-008, question 1).

**Faibles**
- Limites de MusicBrainz → appels dans le pipeline seulement.

## Dépendances externes

- Compte Apple Developer personnel (actif).
- Compte Cloudflare (Workers, D1, R2), clé APNs (.p8), compte Resend.
- Contenus des 5 festivals de démo (à choisir).

---

## Définition de « terminé »

- [ ] Tests unitaires écrits avant le code pour la logique (`EFDomain`, `EFData`, API, pipeline), et verts.
- [ ] CI verte (build, tests, SwiftLint, recherche de secrets).
- [ ] PR relue puis fusionnée ; pas de push direct sur `main`.
- [ ] Aperçus SwiftUI en clair, en sombre et en AX3 pour chaque écran touché.
- [ ] Critères d'acceptation vérifiés dans le simulateur ou sur appareil.
- [ ] Documentation à jour si le comportement ou l'architecture change.

---

## Prochaines étapes

- Lancer le sprint 1 avec STORY-001 (`/dev-story STORY-001`).
- Rituels légers : bilan de sprint le dimanche de fin de sprint (démo TestFlight, vitesse réelle, ajustement de la capacité).

---

*Créé avec la méthode BMAD v6, phase 4 (planification de l'implémentation).*

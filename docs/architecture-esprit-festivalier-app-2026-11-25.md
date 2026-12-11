# Architecture : Esprit Festivalier App

**Date :** 2026-11-25
**Architecte :** clement
**Version :** 1.3 (ADR-010 : sources de données réelles, 2026-12-09)
**Type de projet :** mobile-app
**Niveau de projet :** 3
**Statut :** Validé (ADR-003 : option A, 2026-11-25)

---

## Présentation

Ce document décrit comment construire l'app pour satisfaire le PRD. Il couvre chaque exigence fonctionnelle (FR) et non fonctionnelle (NFR).

**Documents liés :**
- PRD : `docs/prd-esprit-festivalier-app-2026-11-25.md`
- Product brief : `docs/product-brief-esprit-festivalier-app-2026-11-25.md`
- Direction artistique : `docs/design/direction-artistique.md`

---

## Résumé

- **App iOS native** en SwiftUI (iOS 17 minimum), avec une logique et des sources de données dans un package Swift testable sans simulateur.
- **Données publiques** (festivals, programmations, timetables, artistes) : un **instantané JSON statique** produit chaque nuit par un script à partir des données ouvertes et des mocks, servi par Cloudflare (R2 et cache). Pas de serveur à faire tourner pour lire le catalogue.
- **Articles :** liste lue dans le flux RSS du site ; texte complet, auteurs et pages liste lus dans les pages du site et affichés en natif (ADR-007).
- **Application complète :** aucune fonction ne renvoie simplement vers le site ; seuls billetterie, itinéraire, partage, réglages et contenus tiers sortent de l'app (ADR-007).
- **Données personnelles** (compte, favoris, timetable, appareils, notifications) : une **API légère sur Cloudflare Workers** (TypeScript, Hono, Better Auth, base D1), avec des tâches planifiées pour les notifications.
- **Sources interchangeables :** l'app ne connaît que des interfaces (`FestivalSource`, `ArticleSource`…). Mocks, instantané ouvert et futur back-office sont des implémentations choisies par configuration.
- **Social (ADR-008) :** « J'y vais ! », amis, participants et invitations derrière `SocialService` ; un service simulé sur l'appareil d'abord, le Worker plus tard. Rien n'est envoyé à un serveur pour l'instant.
- **Local d'abord :** favoris, timetable et fiches favorites vivent sur l'appareil et marchent hors ligne ; le compte ne sert qu'à synchroniser.

---

## Facteurs déterminants

1. **NFR-008, sources interchangeables** → interfaces par type de donnée, modèle interne unique, sélection de la source par configuration.
2. **NFR-003 et NFR-002, hors ligne et réseau faible** → stockage local d'abord, cache disque des fiches favorites et de leurs images, notifications locales pour les rappels.
3. **NFR-012, coût < 20 €/mois** → données publiques en fichiers statiques sur CDN ; API serverless dans les offres gratuites ou à 5 $/mois.
4. **NFR-005, RGPD** → la position ne quitte jamais l'appareil ; mesure d'audience anonyme et agrégée ; un consentement par usage.
5. **NFR-004, dépôt public** → aucun secret dans le code ; droits premium vérifiés côté serveur ; contenus premium jamais dans l'instantané public.
6. **NFR-010, Android plus tard** → contrats (JSON Schema, OpenAPI) écrits hors de Swift et partagés.

---

## Vue d'ensemble

### Architecture générale

Quatre blocs :

1. **App iOS** : écrans SwiftUI, modèles de vue, package `EFKit` (domaine, sources, cache, design system).
2. **Pipeline de données** (`data/`) : script Python lancé chaque nuit, sur le Mac de Clément pour l'instant (launchd, ADR-010), hébergé ensuite. Il lit les données ouvertes (liste du ministère, DATAtourisme, OpenAgenda, Wikidata), lit les programmations sur les sites des festivals avec un modèle Claude, résout les artistes sur MusicBrainz, valide le résultat contre les schémas, puis publie les JSON sur R2.
3. **API** (`api/`) : Cloudflare Worker. Authentification, synchronisation des données personnelles, enregistrement des appareils, notifications push, mesure d'audience ; puis premium et concours en phase 2.
4. **Contrats** (`contracts/`) : JSON Schema de l'instantané et OpenAPI de l'API, sources de vérité pour iOS, Android et le futur back-office.

### Schéma

```mermaid
flowchart LR
  subgraph Sources ouvertes
    DG[Liste des festivals en France<br/>data.gouv.fr]
    MB[MusicBrainz]
    DT[API DATAtourisme]
    OA[API OpenAgenda]
    WD[Wikidata]
    SITES[Sites des festivals]
  end
  subgraph CI[Mac de Clément, launchd, chaque nuit — ADR-010]
    PIPE[data/build_snapshot.py]
    ROBOT[Robot programmation<br/>API Claude]
  end
  DG --> PIPE
  DT --> PIPE
  OA --> PIPE
  WD --> PIPE
  MB --> PIPE
  SITES --> ROBOT --> PIPE
  PIPE -->|JSON validés| R2[(R2 + cache CDN<br/>instantané v1)]

  RSS[esprit-festivalier.fr/feed/]

  subgraph Cloudflare Worker
    API[Hono API /v1]
    AUTH[Better Auth /api/auth]
    CRON[Cron 15 min]
  end
  D1[(D1 SQLite)]
  AE[(Analytics Engine)]
  APNS[APNs]

  API --- D1
  AUTH --- D1
  CRON --> RSS
  CRON --> R2
  CRON --> APNS
  API --> AE

  subgraph iPhone
    APP[App SwiftUI]
    CACHE[(Cache local<br/>JSON + images)]
  end
  APP -->|lecture| R2
  APP -->|lecture| RSS
  APP <-->|compte, favoris, appareils| API
  APP --- CACHE
  APNS --> APP
```

### Modèle d'architecture

**Modèle :** app native local d'abord + données publiques statiques + API serverless monolithique (un seul Worker, modules par domaine).

**Justification :** les données publiques changent peu (quelques fois par jour) et sont lues par tous : des fichiers statiques sur CDN sont plus rapides, moins chers et plus fiables qu'une API. Les données personnelles sont petites : un seul Worker suffit largement. Pas de microservices pour un projet bénévole.

---

## Choix techniques

### App iOS

**Choix :** Swift 6, SwiftUI, iOS 17 minimum, `@Observable`, `async/await`, Swift Testing.

**Justification :** iOS 17 donne Observation et les API SwiftUI récentes ; il couvre l'essentiel des iPhone en circulation. Swift 6 vérifie la concurrence à la compilation.

**Compromis :** les iPhone bloqués en iOS 16 sont exclus. La carte avec regroupement de points passe par `MKMapView` (SwiftUI `Map` ne regroupe pas les points en iOS 17).

### API

**Choix :** Cloudflare Workers en **TypeScript**, avec **Hono** (routes), **Better Auth** (authentification), **D1** (base), **Zod** (validation).

**Justification :** voir ADR-003. Better Auth est une bibliothèque TypeScript : il tourne nativement dans un Worker, avec D1. Une seule base de code, un seul déploiement.

**Compromis :** pas de FastAPI. Python reste utilisé pour le pipeline de données.

### Base de données

**Choix :** **D1** (SQLite managé) pour les comptes et les données personnelles ; **R2** pour l'instantané public et, plus tard, les photos ; **Workers Analytics Engine** pour la mesure d'audience.

**Justification :** volumes faibles (moins de 100 000 comptes visés), requêtes simples, offre gratuite large, aucune administration.

**Compromis :** limite de 10 Go par base D1 ; une seule région d'écriture. Largement suffisant ici.

### Infrastructure

**Choix :** Cloudflare (Workers, D1, R2, Cron Triggers), offre Workers Paid à 5 $/mois si les limites gratuites sont atteintes.

**Justification :** stack demandée, coût prévisible, pas de serveur.

### Services tiers

| Service | Usage | Phase |
|---|---|---|
| Liste des festivals en France (data.gouv.fr, Licence Ouverte 2.0) | Annuaire de base | 1 |
| MusicBrainz | Identifiants des artistes (dans le pipeline, pas dans l'app) | 1 |
| API DATAtourisme (Licence Ouverte, clé gratuite) | Événements « Festival » en France, mis à jour chaque jour (ADR-010) | 1 |
| API OpenAgenda (clé gratuite) | Agendas des festivals (ADR-010) | 1 |
| Wikidata (CC0, SPARQL) | Festivals d'Europe, site officiel, identifiant commun (ADR-010) | 1 |
| API Claude (Anthropic, payante) | Lecture des programmations sur les sites des festivals (ADR-010) | 1 |
| Flux RSS du site | Liste des articles | 1 |
| Pages du site (articles, auteurs, listes) | Texte complet, auteurs (ADR-007) | 1 |
| Apple MapKit | Carte, itinéraire | 1 |
| APNs | Notifications push | 1 |
| Sign in with Apple | Connexion | 1 |
| Resend (ou Cloudflare Email) | Codes de connexion par e-mail | 1 |
| WeatherKit | Météo des festivals | 2 |
| StoreKit 2 + App Store Server API | Premium | 2 |
| Apple MusicKit | Import des artistes | 2 |

### Développement et déploiement

- Git et GitHub, une PR par changement.
- GitHub Actions : build et tests iOS (runner macOS), tests de l'API (Vitest avec le pool Workers), tests du pipeline (pytest), construction nocturne de l'instantané.
- TestFlight : compte Apple Developer personnel de Clément Guyon ; envoi avec `xcodebuild` et le CLI `asc`.
- Déploiement de l'API : `wrangler deploy` depuis la CI après fusion sur `main`.

---

## Composants

### Composant : App iOS (cible `EspritFestivalier`)

**Rôle :** écrans et navigation.

**Responsabilités :**
- Onglets : Accueil, Festivals (liste et carte), Mes festivals, Articles, Profil.
- Un modèle de vue `@Observable` par écran ; aucune logique métier dans les vues.
- Injection des dépendances par un `AppEnvironment` placé dans l'environnement SwiftUI.

**Interfaces :** SwiftUI, adresses du site `/festival/<slug>/` et `/<slug>-<numéro>/` (article), routées dans l'app ; liens universels plus tard (FR-034) ; notifications.

**Dépendances :** `EFKit`.

**FR couvertes :** toutes les FR visibles.

### Composant : `EFKit` (package Swift local)

**Rôle :** tout ce qui se teste sans écran.

**Cibles :**
- `EFDomain` : modèles (`Festival`, `Performance`, `Artist`, `Article`…), règles (filtres, conflits de timetable, distance), interfaces des sources.
- `EFData` : implémentations des sources, cache disque, client de l'API, synchronisation.
- `EFDesign` : tokens de la DA (couleurs clair et sombre, polices, rayons, ombres), composants de base (carte, pastille, bouton).

**FR couvertes :** FR-001 à FR-012 (logique), NFR-007, NFR-008.

### Composant : couche de sources (cœur de NFR-008)

**Rôle :** séparer les écrans de l'origine des données.

**Interfaces (dans `EFDomain`) :**

```swift
public protocol FestivalSource: Sendable {
    func festivals(updatedSince: Date?) async throws -> [Festival]
    func festival(id: Festival.ID) async throws -> FestivalDetail
}

public protocol LineupSource: Sendable {
    func lineups() async throws -> [Lineup]
}

public protocol ArticleSource: Sendable {
    func articles(category: Article.Category?) async throws -> [Article]
}

public protocol ArtistSource: Sendable {
    func artists(ids: [Artist.ID]) async throws -> [Artist]
}
```

**Implémentations (dans `EFData`) :**

| Source | Festivals | Programmations | Articles | Artistes | Usage |
|---|---|---|---|---|---|
| `Mock…Source` | JSON embarqué | JSON embarqué | JSON embarqué | JSON embarqué | Tests, aperçus SwiftUI, démo sans réseau |
| `Snapshot…Source` | Instantané R2 | Instantané R2 | — | Instantané R2 | Bêta TestFlight |
| `RSSArticleSource` | — | — | Flux du site | — | Bêta TestFlight |
| `BackOffice…Source` | API du back-office | idem | idem | idem | Plus tard |

**Règles :**
- Chaque source convertit ses données vers le modèle interne ; aucun type d'une source ne sort de `EFData`.
- Un `CachedFestivalSource` enveloppe n'importe quelle source : il rend le cache tout de suite, puis met à jour (NFR-002).
- Le choix se fait dans `AppEnvironment` selon la configuration de build (`EF_DATA_SOURCE = mock | snapshot | backoffice`) ; un argument de lancement le force pour les tests.

**FR couvertes :** FR-001, FR-004, FR-006, FR-011 ; NFR-008.

### Composant : stockage local et synchronisation

**Rôle :** données de l'utilisateur sur l'appareil, synchronisées quand il est connecté.

**Responsabilités :**
- Favoris, concerts cochés, artistes suivis, préférences : fichiers JSON (`Codable`) dans Application Support.
- Synchronisation par lot avec l'API : chaque élément porte `updatedAt` et `deleted` ; le plus récent gagne.
- Fiches favorites et leurs images copiées dans Application Support (pas dans Caches, que le système peut vider).

**FR couvertes :** FR-008, FR-009, FR-016 ; NFR-003.

### Composant : notifications

**Rôle :** rappels locaux et notifications push.

**Responsabilités :**
- Rappels de timetable en **notifications locales**. Limite iOS : 64 notifications locales en attente. On programme donc les 64 plus proches, et on complète à chaque ouverture de l'app.
- Push : le Worker envoie à APNs (nouvel article par rubrique, programmation publiée, changement d'horaire d'un favori, J-7 et J-1, messages jour J).
- APNs direct, sans FCM (ADR-005, essai réussi le 2026-12-11) : l'émetteur `api/src/apns.ts` signe un jeton ES256 via WebCrypto ; l'app envoie son jeton à `POST /v1/devices` ; `POST /v1/admin/test-push` a livré une notification sur un iPhone (build TestFlight, environnement de production APNs).
- « Festival autour de moi » (FR-017) : calcul **sur l'appareil**. L'app utilise la surveillance des changements importants de position et l'instantané déjà téléchargé, puis envoie une notification locale. La position n'est jamais envoyée au serveur.

**FR couvertes :** FR-009, FR-010, FR-012, FR-017, FR-021.

### Composant : pipeline de données (`data/`)

**Rôle :** produire l'instantané public.

**Responsabilités :**
1. Télécharger la liste des festivals (data.gouv.fr) et filtrer les festivals de musique.
2. Ajouter les festivals et les dates de DATAtourisme, OpenAgenda et Wikidata ; repérer les doublons (nom, commune, dates) ; garder les identifiants de chaque source dans `ids` (ADR-010).
3. Lire les programmations sur les sites des festivals (robot, ADR-010) ; ne garder que les artistes cités dans la page ; noter l'année d'édition.
4. Fusionner avec `data/mocks/` (programmations, timetables, liens billetterie, thèmes partenaires) par identifiant stable ; les mocks gagnent sur les données lues.
5. Résoudre les artistes sur MusicBrainz (1 requête par seconde au plus, avec un User-Agent générique du projet), avec un cache.
6. Valider contre `contracts/snapshot/*.schema.json` ; un fichier invalide bloque la publication.
7. Publier sur R2 : `v1/festivals.json` (index léger), `v1/festivals/{id}.json` (détail), `v1/lineups.json`, `v1/artists.json`, `v1/manifest.json` (versions et dates).

**Règle :** aucune donnée premium (programmation en avance) dans l'instantané. Elles passent par l'API authentifiée.

**Règle :** les clés des sources et de l'API Claude restent hors du dépôt (`~/.config/esprit-festivalier/`, droits 600) ; le dépôt est public (NFR-004).

**FR couvertes :** FR-001 à FR-006 ; NFR-008, NFR-012.

### Composant : API (`api/`)

**Rôle :** tout ce qui dépend de l'utilisateur.

**Modules :** `auth` (Better Auth), `me` (favoris, timetable, préférences, export), `devices`, `events` (mesure d'audience), `notify` (tâches planifiées), puis `iap`, `contests`, `partners` en phase 2.

**FR couvertes :** FR-007, FR-008, FR-009, FR-010, FR-012, FR-014, FR-015, FR-021, FR-022, FR-026.

### Composant : design system (`EFDesign`)

**Rôle :** appliquer la DA partout.

**Responsabilités :**
- Couleurs dans un catalogue d'assets, avec variantes claire et sombre (valeurs de `docs/design/direction-artistique.md`).
- Police Chivo embarquée pour les grands titres (le reste : police du système, décision Clément 2026-12-09) (licence SIL OFL), branchées sur Dynamic Type (`relativeTo:`).
- Composants : carte festival, pastille de genre, bouton plein et bouton pilule, badge « Partenaire » ou « Premium » en jaune `sun`.
- Thème partenaire (FR-019) : couleurs lues dans les données ; si le contraste est inférieur à 4,5:1, on revient aux couleurs de la DA.

**FR couvertes :** FR-019 ; NFR-006, NFR-007.

---

## Données

### Modèle

**Instantané public (JSON) :**
- `Festival` (id, slug, nom, dates de début et de fin ou période, édition (année, statut : annoncée, annulée, reportée), sources (nom, producteur, date de mise à jour), identifiants par source, ville, département, région, latitude, longitude, genres, image, site, billetterie, réseaux, infos pratiques, `partner` facultatif)
  - a plusieurs `Stage`, `Performance`, `Lineup`
- `Stage` (id, festivalId, nom)
- `Performance` (id, festivalId, stageId, artistId, début, fin)
- `Lineup` (festivalId, annoncée le, artistIds, année d'édition)
- `Artist` (id, mbid, nom, image)
- Format exact : `contracts/snapshot/*.schema.json` (JSON Schema 2020-12), contrôlé par `data/tests/test_contracts.py`.
- `PartnerTheme` (couleurs, blocs : bannière, vidéo, plan, FAQ, sponsors ; dates de mise en avant)

**API (D1) :**
- Tables de Better Auth : `user`, `session`, `account`, `verification`
- `favorite` (userId, festivalId, updatedAt, deleted) — clé (userId, festivalId)
- `timetable_pick` (userId, performanceId, updatedAt, deleted)
- `followed_artist` (userId, artistId, updatedAt, deleted)
- `device` (token APNs, userId facultatif, rubriques suivies, festivals suivis, environnement, updatedAt)
- `preference` (userId, clé, valeur)
- `reaction` (article, réaction, votant) : voir ADR-007, après le serveur
- Social, après le serveur (ADR-008) : `profile`, `going`, `friendship`, `friend_request`, `invitation`, `block`, `report`
- Phase 2 : `entitlement` (userId, produit, expire le, transactionId d'origine), `contest`, `contest_entry` (contestId, userId, nombre d'entrées), `promotion`, `day_message`, `premium_lineup`

**Mesure d'audience (Analytics Engine) :** événements `festival_view`, `favorite_add`, `ticket_click`, `discount_use` avec festivalId et jour, `article_view` avec la clé de l'article et le jour (FR-036), **sans identifiant d'utilisateur ni d'appareil**.

### Base

- Une migration SQL par changement (`api/migrations/`), appliquée par `wrangler d1 migrations apply`.
- Index sur `favorite(festivalId)` et `device(token)` pour cibler les notifications.
- Pas de position stockée côté serveur.

### Flux des données

- **Lecture du catalogue :** app → cache local (affichage immédiat) → `manifest.json` → téléchargement des seuls fichiers changés → cache.
- **Écriture utilisateur :** app → stockage local (immédiat) → file de synchronisation → `PUT /v1/me/...` quand le réseau revient.
- **Notifications :** tâche planifiée toutes les 15 min → compare RSS et manifeste avec le dernier état → choisit les appareils ciblés dans D1 → APNs.

---

## API

### Principes

- REST JSON, préfixe `/v1`, contrat dans `contracts/openapi.yaml`.
- Authentification par Better Auth : jeton de session porteur (`Authorization: Bearer`), stocké dans le trousseau iOS.
- Erreurs au format `{ "error": { "code", "message" } }`.

### Points d'entrée

**Authentification (Better Auth)**
- `POST /api/auth/sign-in/social` : connexion Apple (jeton d'identité natif)
- `POST /api/auth/email-otp/send-verification-otp` puis `POST /api/auth/sign-in/email-otp` : connexion par code e-mail
- `POST /api/auth/sign-out`
- `GET /api/auth/get-session`
- `POST /api/auth/delete-user` : suppression du compte (FR-007, NFR-005)

**Données personnelles**
- `GET /v1/me/sync?since=` : favoris, concerts cochés, artistes suivis, préférences changés depuis une date
- `PUT /v1/me/sync` : envoi d'un lot de changements
- `GET /v1/me/export` : export RGPD

**Appareils et notifications**
- `PUT /v1/devices/{token}` : enregistre un appareil, ses rubriques et ses festivals suivis (marche sans compte)
- `DELETE /v1/devices/{token}`

**Mesure d'audience**
- `POST /v1/events` : lot d'événements anonymes

**Réactions (après le serveur, ADR-007)**
- `GET /v1/reactions?articles=` : compteurs publics
- `PUT` et `DELETE /v1/articles/{key}/reactions/{reaction}`

**Social (après le serveur, ADR-008)**
- `GET` et `PUT /v1/me/profile` ; `PUT` et `DELETE /v1/me/going/{festivalId}` ; `GET /v1/festivals/{id}/participants`
- `/v1/friends`, `/v1/friend-requests`, `/v1/invitations`, `/v1/blocks`, `/v1/reports` : détail dans l'ADR-008

**Phase 2**
- `POST /v1/iap/transactions` : vérification d'un achat (App Store Server API)
- `POST /v1/iap/notifications` : notifications serveur d'Apple (v2)
- `GET /v1/premium/lineups` : programmations en avance (premium seulement)
- `GET /v1/contests`, `POST /v1/contests/{id}/entries`
- `POST /v1/admin/day-messages`, `PUT /v1/admin/promotions/{id}` : rôle `admin` (équipe Esprit Festivalier)

### Authentification et droits

- Rôles : `user`, `photographer` (phase 3), `admin`.
- Le statut premium vient de la table `entitlement`, mise à jour seulement par les achats vérifiés et les notifications d'Apple. L'app ne décide jamais seule.
- Sessions : 30 jours glissants ; révoquées à la suppression du compte.

---

## Couverture des NFR

### NFR-001 : démarrage et navigation

**Solution :** démarrage sur le cache local, sans attendre le réseau ; index léger (`festivals.json`) pour la liste, détail chargé à la demande ; images redimensionnées par le pipeline.

**Validation :** mesure du démarrage à froid avec XCTest (`XCTApplicationLaunchMetric`) sur iPhone 12 ; profilage avec Instruments sur 500 festivals.

### NFR-002 : réseau faible

**Solution :** `CachedFestivalSource` (cache puis mise à jour) ; `URLSession` avec un délai de 10 s ; manifeste versionné pour ne télécharger que ce qui change.

**Validation :** tests avec Network Link Conditioner (profil « Very Bad Network »).

### NFR-003 : hors ligne

**Solution :** fiches favorites et images dans Application Support ; rappels en notifications locales ; plan du festival enregistré comme image.

**Validation :** test manuel en mode avion sur un favori ; test unitaire du stockage.

### NFR-004 : sécurité

**Solution :** secrets dans `wrangler secret` et les secrets GitHub ; jetons dans le trousseau ; reçus vérifiés côté serveur ; contenus premium seulement par l'API authentifiée ; limitation de débit sur l'authentification et `/v1/events`.

**Validation :** analyse des secrets dans la CI (gitleaks) ; tests des droits sur chaque route.

### NFR-005 : RGPD

**Solution :** position seulement sur l'appareil ; événements sans identifiant ; consentements séparés stockés dans les préférences ; export et suppression par l'API ; pas de SDK publicitaire.

**Validation :** relecture du manifeste de confidentialité (`PrivacyInfo.xcprivacy`) et des étiquettes App Store à chaque version.

### NFR-006 : accessibilité

**Solution :** composants `EFDesign` accessibles par défaut (libellés, Dynamic Type, zones de 44 pt) ; contrôle du contraste des thèmes partenaires.

**Validation :** Accessibility Inspector, audit automatique (`performAccessibilityAudit`) dans les tests d'interface.

### NFR-007 : direction artistique

**Solution :** tokens uniques dans `EFDesign`, alignés sur `docs/design/direction-artistique.md` ; mode clair et sombre par le catalogue d'assets.

**Validation :** aperçus SwiftUI des composants en clair et en sombre.

### NFR-008 : sources interchangeables

**Solution :** interfaces dans `EFDomain`, implémentations dans `EFData`, choix par configuration ; contrats JSON Schema.

**Validation :** un même jeu de tests passe sur `MockFestivalSource` et `SnapshotFestivalSource` (avec des fichiers de test) ; un test montre qu'on change de source sans changer le modèle de vue.

### NFR-009 : qualité du code

**Solution :** Swift Testing pour `EFKit`, Vitest pour l'API, pytest pour le pipeline ; SwiftLint ; CI obligatoire sur chaque PR.

**Validation :** CI verte exigée avant fusion.

### NFR-010 : plateformes

**Solution :** iOS 17 minimum ; contrats hors Swift (`contracts/`) ; l'app Android lira le même instantané et la même API.

**Validation :** génération des modèles d'exemple depuis les schémas dans la CI.

### NFR-011 : localisation

**Solution :** catalogue de chaînes (`Localizable.xcstrings`) ; formats de date et de distance du système.

**Validation :** lancement en pseudo-langue pour repérer les textes codés en dur.

### NFR-012 : coût

**Solution :** catalogue en fichiers statiques (R2 : sortie gratuite) ; Worker et D1 dans l'offre gratuite, puis Workers Paid à 5 $/mois.

**Estimation à 10 000 utilisateurs actifs par mois :** moins de 10 €/mois, hors compte Apple Developer et nom de domaine.

---

## Sécurité

- **Authentification :** Sign in with Apple (obligatoire si une connexion tierce existe) et code par e-mail, gérés par Better Auth. Pas de mot de passe.
- **Droits :** rôles simples (`user`, `photographer`, `admin`) vérifiés par un middleware Hono.
- **Chiffrement :** HTTPS partout (TLS géré par Cloudflare) ; D1 et R2 chiffrés au repos par Cloudflare ; trousseau iOS pour les jetons.
- **Bonnes pratiques :** validation Zod de chaque entrée ; requêtes SQL paramétrées ; limitation de débit ; journaux sans données personnelles ; dépôt public, donc aucun secret ni URL d'administration dans le code.

---

## Montée en charge et performance

- Catalogue : CDN, donc pas de limite pratique.
- API : les Workers montent en charge seuls ; D1 suffit pour moins de 100 000 comptes.
- Notifications : envois par lots depuis la tâche planifiée ; si on dépasse quelques milliers d'envois par passage, on passe par Cloudflare Queues.
- Cache : HTTP sur R2 (`Cache-Control` court sur `manifest.json`, long sur les fichiers versionnés) ; cache disque dans l'app.

---

## Fiabilité

- **Disponibilité :** catalogue lisible même si l'API tombe, et l'app marche sur son cache. Pas d'objectif chiffré au-delà de ce que donne Cloudflare.
- **Sauvegarde :** D1 Time Travel (retour à n'importe quel moment des 7 derniers jours en offre gratuite, 30 jours en offre payante) ; l'instantané se régénère depuis le dépôt et les sources.
- **Surveillance :** journaux Workers ; alerte (e-mail) si la construction nocturne de l'instantané échoue ; rapports de plantage par Xcode Organizer.

---

## Développement

### Organisation du dépôt

```
ios/
  EspritFestivalier.xcodeproj
  EspritFestivalier/          # app : écrans, navigation, AppEnvironment
  EFKit/                      # package Swift : EFDomain, EFData, EFDesign
api/                          # Cloudflare Worker (Hono, Better Auth, D1)
  src/  migrations/  test/
data/                         # pipeline Python de l'instantané
  build_snapshot.py  mocks/  tests/
contracts/
  snapshot/*.schema.json
  openapi.yaml
docs/
```

### Tests

- `EFKit` : tests unitaires (filtres, conflits, distance, conversion de chaque source, synchronisation) ; c'est là que vit la logique.
- App : tests d'interface sur les parcours clés, avec la source `mock` et `-resetDemoState` (chaque test part du scénario). Chaque PR lance un jeu court de 4 tests (`ci.yml`) ; la suite complète tourne chaque nuit sur `main` (`nightly.yml`, décision de Clément du 2026-12-09).
- API : Vitest dans l'environnement Workers, base D1 locale.
- Pipeline : pytest sur la fusion et la validation.

### CI/CD

- **PR :** build iOS et tests `EFKit`, tests de l'API, tests du pipeline, recherche de secrets.
- **Fusion sur `main` :** déploiement de l'API ; envoi TestFlight à la demande (déclenchement manuel).
- **Chaque nuit :** construction et publication de l'instantané.

### Environnements

| Env. | App | Données | API |
|---|---|---|---|
| Local | `mock` | JSON embarqué | `wrangler dev` |
| Bêta | `snapshot` | R2 `staging` | Worker `staging` |
| Production | `snapshot`, puis `backoffice` | R2 `prod` | Worker `prod` |

---

## Traçabilité

### FR

| FR | Composants |
|---|---|
| FR-001 Liste | App, EFDomain (filtres), sources, pipeline |
| FR-002 Filtres | EFDomain (filtres, distance), App |
| FR-003 Carte | App (`MKMapView`, regroupement) |
| FR-004 Fiche | App, sources (détail), cache |
| FR-005 Billetterie | App (lien UTM), API `events` |
| FR-006 Programmations | LineupSource, pipeline |
| FR-007 Compte | Better Auth, trousseau |
| FR-008 Favoris | Stockage local, synchronisation, API `me` |
| FR-009 Timetable | EFDomain (conflits), notifications locales, API `me` |
| FR-010 Notifs favoris | API `notify`, `device`, APNs |
| FR-011 Articles | RSSArticleSource (liste), ArticleContentSource (texte) |
| FR-012 Notifs articles | API `notify` (RSS), `device` |
| FR-013 Rédaction | App (lien externe) |
| FR-014 Premium | StoreKit 2, API `iap`, `entitlement` |
| FR-015 Avance | API `premium/lineups` (hors instantané) |
| FR-016 Artistes | MusicKit, ArtistSource, API `me`, `notify` |
| FR-017 Autour de moi | App (position et calcul sur l'appareil) |
| FR-018 Réductions | API (code réservé au premium), `events` |
| FR-019 Fiche partenaire | PartnerTheme (données), EFDesign |
| FR-020 Mises en avant | PartnerTheme, `promotion` |
| FR-021 Messages jour J | API `admin/day-messages`, APNs |
| FR-022 Concours | API `contests` (tirage côté serveur, journalisé) |
| FR-023 Galeries | R2, rôle `photographer` (phase 3) |
| FR-024 Photos par QR | Jeton QR signé et renouvelé, API (phase 3) |
| FR-025 Passeport | App (position ou QR), API (phase 3) |
| FR-026 Mesure | Analytics Engine, `POST /v1/events` |
| FR-027 Article complet | ArticleContentSource, lecteur HTML, cache (ADR-007) |
| FR-028 Liens internes | SiteLink, `OpenURLAction`, Route |
| FR-029 Auteurs | AuthorSource, KnownAuthors |
| FR-030 Réactions | ReactionService ; plus tard API `reactions`, D1 `reaction` |
| FR-031 Archives | Lecteur de cartes (pages `/category/<slug>/`) |
| FR-032 Pages liste | Lecteur de cartes, écran « liste d'articles » |
| FR-033 à FR-035 (plus tard) | Voir ADR-007, « Autres manques » |
| FR-036 Lectures | File d'événements locale, puis `POST /v1/events` (Analytics Engine) |
| FR-037 « J'y vais ! » | `SocialService` (`going.json`), `SocialModel`, favoris ; plus tard API `me/going` |
| FR-038 Profil social | `Pseudo`, `SocialService` ; plus tard D1 `profile` |
| FR-039 Amis | `SocialService`, règles `SocialRules` ; plus tard D1 `friendship`, `friend_request` |
| FR-040 Lien ou QR | `FriendLink`, schéma d'URL, Core Image |
| FR-041 Pseudo | `SocialService.search` |
| FR-042 Numéro | `PhoneNumber`, sélecteur de contact d'iOS ; plus tard empreinte à clé, SMS |
| FR-043 Participants | `SocialService.participants` ; plus tard API `participants` |
| FR-044 Invitations | `SocialService`, `SocialRules` ; plus tard D1 `invitation` |
| FR-045 Notifs du social | `SocialEvent`, notifications locales ; plus tard APNs |
| FR-046 Bloquer, signaler | `SocialService` ; plus tard D1 `block`, `report`, rôle `admin` |
| FR-047 Export, suppression | `LocalDataExport`, `AccountModel` ; plus tard API `export`, `delete-user` |

### NFR

| NFR | Solution | Validation |
|---|---|---|
| NFR-001 | Cache au démarrage, index léger | Mesure de démarrage XCTest |
| NFR-002 | Cache puis mise à jour, manifeste | Network Link Conditioner |
| NFR-003 | Application Support, notifs locales | Test en mode avion |
| NFR-004 | Secrets hors dépôt, vérif. serveur | gitleaks, tests de droits |
| NFR-005 | Position locale, événements anonymes | Relecture confidentialité |
| NFR-006 | Composants accessibles, contrôle contraste | Audit d'accessibilité |
| NFR-007 | Tokens `EFDesign` | Aperçus clair et sombre |
| NFR-008 | Interfaces de sources | Mêmes tests sur 2 sources |
| NFR-009 | Tests et CI | CI verte |
| NFR-010 | Contrats partagés | Validation des schémas |
| NFR-011 | Catalogue de chaînes | Pseudo-langue |
| NFR-012 | Statique + serverless | Facture mensuelle |

---

## Décisions (ADR)

### ADR-001 : SwiftUI natif, iOS 17 minimum

- ✓ Observation, API récentes, Swift 6.
- ✗ iOS 16 exclu ; carte avec regroupement via UIKit.

### ADR-002 : catalogue public en fichiers statiques, pas en API

- ✓ Rapide, presque gratuit, marche même si l'API tombe, facile à remplacer par le back-office.
- ✗ Mise à jour au plus toutes les quelques heures (suffisant pour un annuaire) ; les contenus premium passent forcément par l'API.

### ADR-003 : API en TypeScript (Hono + Better Auth) plutôt qu'en FastAPI — **acceptée (option A, 2026-11-25)**

Better Auth est une bibliothèque TypeScript ; il ne tourne pas dans FastAPI. Trois options :

| Option | Pour | Contre |
|---|---|---|
| **A. Tout en TypeScript sur Workers (recommandé)** | Better Auth natif avec D1 ; un seul langage et un seul déploiement ; Workers en TypeScript bien rodé | Pas de Python côté API |
| B. FastAPI en Python Workers + Better Auth dans un Worker TypeScript à part | Garde FastAPI | Deux services à faire communiquer pour vérifier les sessions ; Python Workers encore en bêta |
| C. FastAPI + une autre solution d'auth en Python | Tout en Python | Renonce à Better Auth ; Python Workers en bêta, ou hébergement hors Cloudflare |

Python reste utilisé pour le pipeline de données (option A comprise).

### ADR-004 : local d'abord pour les données personnelles

- ✓ Hors ligne natif, app utile sans compte, conflits simples (le plus récent gagne).
- ✗ Rare perte d'une modification faite sur deux appareils en même temps ; acceptable ici.

### ADR-005 : notifications APNs envoyées depuis le Worker — **confirmée (2026-12-11)**

- ✓ Pas de service tiers, pas de donnée chez un tiers.
- ✗ APNs exige HTTP/2 et une signature ES256. Vérifié le 2026-12-11 : le Worker de staging a envoyé une notification reçue sur un iPhone (clé APNs « production seulement »). Le repli FCM est abandonné.

### ADR-006 : la position ne quitte jamais l'appareil (exception pour le Radar : ADR-009)

- ✓ RGPD simple, confiance des utilisateurs.
- ✗ Pas de statistiques de position côté serveur ; FR-026 se limite à des données agrégées (région déclarée, pas de position).

### ADR-009 : Radar de potes — exception à ADR-006 — **acceptée (2026-12-09)**

- ✓ Retrouver ses amis dans la foule sans réseau : Bluetooth (rôle « trouvable » en arrière-plan, écran Radar au premier plan), jeton tournant de 15 min, UWB en option. La position GPS peut aller à un ami, chiffrée, par Bluetooth seulement, jamais vers un serveur. Détail : `docs/radar-de-potes-cadrage-2026-12-09.md`.
- ✗ Deux iPhone en arrière-plan ne se trouvent pas de façon fiable ; mode Bluetooth en arrière-plan à justifier à la revue App Store ; coût en batterie à mesurer (spike STORY-086).

### ADR-010 : sources de données réelles et robot de programmation — **acceptée (2026-12-09)**

Constat (2026-12-09) : aucune source libre ne donne à la fois les festivals, les dates, les programmations, les horaires et les annulations. Les API qui ont les programmations (JamBase, Songkick, Bandsintown) sont payantes ou réservées aux partenaires.

- **Sources :** liste du ministère (annuaire de base), API DATAtourisme (pas la plateforme Diffuseur, qui ferme en octobre 2027 ; quota de 1 000 requêtes par heure), API OpenAgenda, Wikidata, MusicBrainz. Les services commerciaux passent par leur API officielle ou par un accord, jamais par aspiration.
- **Robot de programmation :** un seul robot pour tous les sites. Il lit la page programmation et un modèle Claude (Haiku) la convertit en JSON. Il ne garde que les artistes dont le nom figure dans la page, et note l'année d'édition : une ancienne édition n'est jamais présentée comme à venir. Essai du 2026-12-09 sur 20 festivals : 12 programmations lues, aucun nom inventé, 4 sites morts.
- **Lancement :** chaque nuit sur le Mac de Clément (launchd) au lieu de GitHub Actions, le temps de valider le robot ; hébergé ensuite. Les fichiers restent sur le Mac tant que le compte Cloudflare R2 n'existe pas.
- **Format :** dates exactes ou période du ministère (`period`), site et description facultatifs. Le modèle Swift `Festival` exige encore dates, site et description : à assouplir en STORY-007.
- ✓ Des milliers de festivals réels au lieu de 5 ; petits festivals compris ; aucune source payante sauf l'API Claude.
- ✗ Le robot dépend du HTML des sites (pages en JavaScript illisibles) et coûte des appels à l'API Claude ; le Mac doit être allumé la nuit ; un tiers des sites de la liste de 2019 sont morts (adresses à retrouver par Wikidata et DATAtourisme). Détail : PR 1 à 5 du plan, STORY-004, 005, 098, 099, 006.

### ADR-007 : application complète, contenu natif — **proposée (2026-11-25), décisions produit du même jour intégrées**

- ✓ Articles lus en entier, auteurs et réactions dans l'app ; le site n'est plus une sortie obligée. Détail dans la section suivante.
- ✗ Sans API, l'app lit le HTML du site : un changement de gabarit peut casser la lecture. Mesures : repères à un seul endroit, fixtures dorées, garde-fou nocturne, repli sur l'extrait. À remplacer par un flux du site dès qu'il existe.

### ADR-008 : social — « J'y vais ! », amis, invitations (mock d'abord) — **proposée (2026-12-03), décisions produit du même jour intégrées**

- ✓ Les écrans complets existent tout de suite, derrière `SocialService` ; le Worker remplacera le service simulé sans toucher aux écrans (NFR-008). Rien ne part vers un serveur. Détail dans la section « Social (ADR-008) ».
- ✗ Deux vrais téléphones ne peuvent pas devenir amis avant le serveur. Les amis simulés ne peuvent pas paraître dans une version App Store. Le social ajoute des données personnelles entre utilisateurs : modération, blocage et RGPD à tenir côté serveur.

---

## Application complète, contenu natif (ADR-007)

**Direction produit (Clément, 2026-11-25) :** l'app est complète, pas un prolongement du site. Articles lus en entier, réactions, pages des auteurs ; aucune fonction ne renvoie simplement vers esprit-festivalier.fr.

### Constats (vérifiés le 2026-11-25 sur 2 articles et 1 page auteur)

- **Pas d'API :** `/wp-json/…` et `/api/…` répondent 404. Le flux `/feed/` ne porte que des extraits (pas de `content:encoded`, pas de crédit photo, pas de marque « sponsorisé »).
- **Le site n'est plus un WordPress** (il reste des classes `wp-block-image`) : HTML rendu côté serveur, simple et propre. Le contenu appartient à l'association.
- **Page article :**
  - JSON-LD `NewsArticle` : titre, résumé, auteur (nom, URL), dates de publication et de modification, image, rubrique, mots-clés, nombre de mots, artistes cités (`mentions`, `/artiste/<slug>/`).
  - `main#contenu article` → `header.article-head` : `a.cat` (rubrique), `a.festival-tag` (`/festival/<slug>/`, quand l'article parle d'un festival), `h1.article-title`, `p.article-chapo`, `.byline` (avatar en initiales ou image `/_avatar/…`, « Par <a href="/author/<slug>/"> », `time[datetime]`, durée de lecture), `figure.article-cover` + `figcaption`.
  - `div.article-body` jusqu'à `div.read-end` : `p` avec `strong`, `em`, `a` ; intertitres en `h3` (avec `id`) **ou** en paragraphe tout en gras ; `figure.wp-block-image` + `figcaption` ; `img` seule ; `aside.read-also` (« Lire aussi » → un article).
  - Après le texte : `div.tags` (`/tag/…`, `/artiste/…`), `aside.author-box` (avatar, nom, une ligne de présentation), `section.related` (« Articles connexes », cartes `article.card`).
  - Crédits dans `figcaption`, en texte libre : « Orelsan / Mano Le Bris @manoverso », « Vald @odieuxboby », « Christophe Maé - (c)Mr Brainwash », « Marguerite - ©MG ».
  - La feuille de style définit `.sponsored-tag` et `.sponsored-line` : `.sponsored-tag` est la marque des contenus sponsorisés : vue le 2026-12-03 sur une carte de la page de Marlo Kerleroux (`<span class="sponsored-tag">Collaboration commerciale</span>` dans `p.meta`, article « Ouest Park 2026 »). `.sponsored-line` est la marque d'une page d'article sponsorisé : `<p class="sponsored-line">Collaboration commerciale avec …</p>` après `div.byline`, vue le 2026-12-03 sur l'article « Ouest Park 2026 » du site en ligne.
  - Images redimensionnées par le site : seulement `?w=240`, `320`, `480`, `720`, `960` et `1600` (toute autre largeur renvoie l'original, 3 à 4 Mo).
- **Page auteur** `/author/<slug>/` : `div.author-head` (avatar, `h1`, « 1 article »), cartes `article.card` (même composant que les articles connexes), JSON-LD `ProfilePage`. **Pas de bio** sur la page : la ligne de présentation n'existe que dans `aside.author-box` des articles. **Réseaux :** la page de Marlo Kerleroux porte un lien Instagram (vérifié le 2026-12-03) ; les autres auteurs vus n'en ont pas. **Pagination** (vérifiée le 2026-12-03) : `/author/<slug>/page/N/`, avec `rel="next"` sauf sur la dernière page (4 pages, 39 articles pour cet auteur).

### 1. Contenu des articles

**Interface (`EFDomain`, NFR-008) :**

```swift
public protocol ArticleContentSource: Sendable {
    /// `url` : l'adresse de l'article sur le site (flux, lien interne, notification).
    func content(at url: URL) async throws -> ArticleContent
}
```

Séparée de `ArticleSource` : aujourd'hui la liste vient du flux et le texte de la page. Un futur flux du site pourra implémenter les deux.

**Modèle en blocs :**

```swift
public struct ArticleContent: Sendable, Codable, Hashable {
    public let key: ArticleKey          // numéro en fin d'adresse (« …-10675/ »), sinon le chemin
    public let url: URL
    public let title: String
    public let chapo: String?
    public let category: Article.Category
    public let author: AuthorRef?       // slug, nom, avatar, présentation (author-box)
    public let festival: FestivalRef?   // slug, nom (a.festival-tag)
    public let publishedAt: Date
    public let modifiedAt: Date?
    public let readingMinutes: Int?
    public let cover: ArticleImage?
    public let blocks: [ArticleBlock]
    public let tags: [SiteLink]         // mots-clés et artistes
    public let related: [ArticleSummary]
    public let isSponsored: Bool
    public let parserVersion: Int
}

public enum ArticleBlock: Sendable, Codable, Hashable {
    case paragraph([InlineRun])
    case heading(level: Int, [InlineRun])
    case image(ArticleImage)            // url, largeur, hauteur, alt, légende, auteur du crédit
    case quote([InlineRun], source: String?)
    case list(ordered: Bool, items: [[InlineRun]])
    case embed(Embed)                   // fournisseur (YouTube, Spotify, Instagram, autre), url, titre
    case readAlso(ArticleSummary)
    case separator
}

/// Texte à plat : un paragraphe devient un seul `AttributedString`, rendu par un `Text`.
public struct InlineRun: Sendable, Codable, Hashable {
    public let text: String
    public var bold = false
    public var italic = false
    public var link: URL?
}
```

**Implémentations (`EFData`) :**

| Source | Usage |
|---|---|
| `SitePageArticleContentSource` | Bêta : télécharge la page et la lit |
| `MockArticleContentSource` | Tests, aperçus, démo sans réseau (JSON embarqué) |
| `CachedArticleContentSource` | Enveloppe n'importe quelle source : copie disque, puis mise à jour |
| `FeedArticleContentSource` (plus tard) | Flux du site (voir « Flux du site, plus tard ») |

**Lecture du HTML : choix.**

| Option | Pour | Contre |
|---|---|---|
| `XMLParser` (déjà utilisé pour le flux) | Dans Foundation | Refuse le HTML5 réel (`<img>` sans fermeture, `&nbsp;`, attributs sans guillemets) : toute la page échoue |
| `XMLDocument` (XPath) | Requêtes simples | N'existe pas sur iOS (macOS seulement) |
| libxml2 (`htmlReadMemory`) | Tolérant, rapide, présent sur le système | API C : module map, pointeurs non sûrs, pas d'API Swift officielle ; pénible en Swift 6 strict |
| `NSAttributedString(html:)` | Une ligne | Passe par WebKit : thread principal, lent (centaines de ms), peut charger des ressources ; perd figures, légendes et blocs ; ignore la DA et Dynamic Type |
| `WKWebView` avec la CSS de l'app | Rendu fidèle, vite fait | Pas natif : VoiceOver, Dynamic Type, hors ligne, réactions, liens internes à recoller ; c'est le site dans une boîte |
| SwiftSoup (tiers) | Parseur HTML5 complet, sélecteurs CSS | Dépendance tierce à suivre, pour une région de page connue |
| **Petit lecteur HTML tolérant en Swift (choisi)** | Aucune dépendance ; ne lit que `main#contenu` ; testé par `swift test` sans simulateur ; `Sendable`, hors du thread principal | Environ 300 lignes à maintenir ; HTML exotique réduit à du texte |

**Pourquoi :** le site produit un HTML simple, et on ne lit qu'une région connue. Il suffit de découper balises, texte et entités, avec quelques règles de tolérance : éléments vides (`img`, `br`, `hr`, `source`, `wbr`), `p` et `li` fermés implicitement, commentaires ignorés, `script`, `style` et `svg` sautés, fermeture orpheline ignorée. Le décodeur d'entités de `RSSArticleSource` est réutilisé (sorti dans un fichier commun). Si le lecteur maison ne suffit plus : SwiftSoup derrière la même interface.

**Règles de lecture :**
- **Métadonnées depuis le JSON-LD** (plus stable qu'un gabarit visuel) ; HTML seulement pour le reste : chapô, corps, légendes, festival, présentation de l'auteur, connexes, sponsorisé.
- **Corps :** de `div.article-body` à `div.read-end`. Élément inconnu → son texte dans un paragraphe : rien ne disparaît en silence.
- **Intertitres :** `h2` à `h4` ; un paragraphe court (moins de 120 caractères) entièrement en gras devient un intertitre de niveau 3.
- **Photos :** les photographes sont membres de l'association ; leurs photos paraissent dans l'app, toujours avec leur crédit (décision du 2026-11-25).
- **Images :** adresse absolue sur le site, à l'affichage la plus petite de ces largeurs ≥ largeur affichée × échelle de l'écran, `?w=1600` en plein écran ; largeur et hauteur gardées pour réserver la place (pas de saut à l'affichage).
- **Contenus tiers** (`iframe` YouTube, Spotify, Instagram…) : jamais chargés dans l'article (traceurs tiers, NFR-005). Carte « Vidéo YouTube » avec titre et fournisseur ; toucher ouvre l'app concernée ou une feuille Safari.
- **Sécurité :** l'app ne télécharge que des adresses `https://esprit-festivalier.fr/…` ; tout autre hôte reste un lien externe. Délai de 10 s (NFR-002).

**Repères versionnés à un seul endroit :** `SiteTemplate.v1` dans `EFData` liste les repères ci-dessus et porte `parserVersion`. Un changement de gabarit = une nouvelle version et de nouvelles fixtures, rien ailleurs.

**Robustesse :**
- **Fixtures dorées :** 5 extraits réels de `main#contenu` (live report, programmation avec images, interview, guide avec liste, article sponsorisé), environ 20 Ko chacun, dans les tests `EFData`, comparés à un JSON attendu.
- **Garde-fou nocturne :** un job GitHub Actions lit les 3 derniers articles du flux avec le lecteur ; e-mail d'alerte si un repère manque (titre, corps, auteur). On apprend le changement de gabarit avant les utilisateurs.
- **Contrôle à l'exécution :** titre absent ou corps vide = échec, jamais un article à moitié vide.

**Cache hors ligne :**
- `CachedArticleContentSource` rend la copie disque tout de suite, puis recharge si elle a plus d'une heure (même principe que `CachedFestivalSource`, NFR-002).
- JSON lu rangé dans `Caches/articles/<key>.json` (le système peut le vider : on retélécharge) ; 100 articles au plus, les plus anciens partent.
- Copie d'une autre `parserVersion` : rechargée si le réseau est là, affichée telle quelle sinon.
- Images : `URLCache` de 100 Mo sur disque. Articles « à lire plus tard » (FR-033, plus tard) : JSON et images dans Application Support, comme les fiches favorites (`OfflineImage`).
- Préchargement des 5 premiers articles du flux seulement sur un réseau ni coûteux ni restreint (Wi-Fi sans mode données réduites) (`allowsExpensiveNetworkAccess = false`, `allowsConstrainedNetworkAccess = false`).

**Échec : jamais d'ouverture silencieuse de Safari.**
- Hors ligne sans copie : extrait du flux, « Article complet indisponible hors ligne », « Réessayer ».
- Lecture impossible : extrait, « Impossible d'afficher cet article dans l'app », « Réessayer », et un lien secondaire explicite « Ouvrir sur le site ↗ » (seule sortie, choisie par l'utilisateur). L'échec est compté sans identifiant (`article_parse_failed` et version du lecteur, FR-026).

**Liens internes :**
- `SiteLink` (`EFDomain`) classe une adresse du site : article (`/<slug>-<numéro>/`), festival (`/festival/<slug>/`), auteur (`/author/<slug>/`), artiste (`/artiste/<slug>/`), rubrique (`/category/<slug>/`), mot-clé (`/tag/<slug>/`), autre page, externe. Une seule fonction, testée sur les adresses des fixtures.
- Le lecteur pose une `OpenURLAction` dans l'environnement SwiftUI : un lien du site devient une `Route` ; un lien externe (contenu d'un tiers) s'ouvre dans une feuille Safari.
- Destinations : article → E11 par adresse (nouvelle route `articleURL`) ; festival → E5 si le slug est dans le catalogue ; auteur → E16 ; artiste → E8 si l'artiste est connu (nom normalisé) ; rubrique → onglet Articles filtré. Festival hors catalogue, artiste inconnu, mot-clé → liste des articles de cette page du site (même lecteur de cartes `article.card` que les auteurs, FR-032). Réalisé (STORY-059) : `ArticleListRef` (festival, artiste, mot-clé, rubrique ; `address(page:)`, pages `/page/<n>/` seulement pour mot-clé et rubrique), `ArticleListSource` / `SitePageArticleListSource` (titre = premier `h1.page-title` de `main#contenu`, `rel=next` = page suivante, `article` sans `.card` = illisible), `ArticleListModel` (page par page, aperçu de 3), `ReaderDestination.articleList`, `Route.articleList`. Une rubrique que l'app connaît ouvre toujours l'onglet Articles filtré ; Safari reste pour les sites externes. Lancement DEBUG : `-articleListSource mock`.
- Adresses du site : `/<slug>-<numéro>/` pour un article (pas `/article/{id}`, corrigé dans ce document, l'UX et le sprint plan), `/festival/<slug>/` pour un festival. Liens universels : plus tard (FR-034).

**Flux du site, plus tard :** rien n'est demandé à l'équipe du site pour l'instant (décision du 2026-11-25). On précisera le besoin quand la lecture du HTML aura tourné un moment (pistes : texte complet dans le flux, flux JSON, marque stable « sponsorisé », `apple-app-site-association`). Une réponse se brancherait par une nouvelle implémentation de `ArticleContentSource`, sans toucher aux écrans.

### 2. Auteurs

```swift
public protocol AuthorSource: Sendable {
    func author(slug: String, page: Int) async throws -> AuthorProfile
}

public struct AuthorProfile: Sendable, Codable, Hashable {
    public let slug: String
    public let name: String
    public let avatarURL: URL?          // sinon initiales (même rendu que ArtistAvatar)
    public let bio: String?             // absente de la page aujourd'hui
    public let links: [URL]             // liens externes de l'en-tête, s'il y en a un jour
    public let articleCount: Int?
    public let articles: [ArticleSummary]
    public let hasMore: Bool
}
```

- `SitePageAuthorSource` lit `div.author-head` et les cartes `article.card`. Le lecteur de cartes est partagé avec les articles connexes et les autres pages liste (FR-032).
- **Présentation de l'auteur :** la page n'en a pas ; l'écran reçoit celle de l'`aside.author-box` de l'article d'où l'on vient (`AuthorRef.bio`) et l'affiche tout de suite, avant la liste.
- **Écran E16** : depuis la signature, le bloc auteur en fin d'article, un crédit photo, une carte d'article.
- **Crédits photo → auteur :** un index local `KnownAuthors` (slug ↔ nom), nourri par les signatures, les blocs auteur et les cartes déjà lus. Si une légende contient le nom d'un auteur connu (casse et accents ignorés, mots entiers), le crédit devient un lien vers E16. Sinon, la légende reste du texte. Pas de devinette sur les pseudos (`@manoverso`).
- `MockAuthorSource` sur JSON embarqué.

### 3. Réactions

**Proposition produit :**
- 5 réactions fixes en emoji, positives seulement (contenu bénévole : pas de 👎 ni de 😡) : ❤️ J'adore, 🔥 Ça chauffe, 👏 Bravo, 🤩 Waouh, 💡 Instructif (décision du 2026-11-25). Clés neutres (`love`, `fire`, `clap`, `wow`, `insight`) : l'emoji n'est que le rendu. VoiceOver lit le libellé, jamais le nom de l'emoji.
- Une réaction active par utilisateur et par type ; plusieurs types possibles sur un même article ; toucher à nouveau retire.
- **Sans compte :** on réagit tout de suite ; l'état est gardé sur l'appareil (ADR-004).
- **Compteurs :** pas de faux chiffres. Avant le serveur, la bêta montre seulement ta réaction ; la source `mock` montre des compteurs de démo avec la mention « Données de démonstration » (`DemoCaption`).

**Interface :**

```swift
public enum Reaction: String, CaseIterable, Codable, Sendable { case love, fire, clap, wow, insight }

public struct ReactionSummary: Sendable, Equatable {
    public let counts: [Reaction: Int]?   // nil : pas encore de compteurs
    public let mine: Set<Reaction>
}

public protocol ReactionService: Sendable {
    func summary(for article: ArticleKey) async throws -> ReactionSummary
    func set(_ reaction: Reaction, active: Bool, on article: ArticleKey) async throws -> ReactionSummary
}
```

- **Maintenant :** `LocalReactionService` (fichier JSON dans Application Support ; compteurs `nil`, ou de démo en `mock`).
- **Plus tard :** `RemoteReactionService` garde la même règle : l'appareil fait foi pour « mine », le serveur ne donne que les compteurs ; les envois partent par la file de synchronisation existante.

**Serveur (esquisse, rien à coder maintenant) :**
- `GET /v1/reactions?articles=10675,10672` → `{ "10675": { "love": 12, "fire": 3 } }`, public, cache CDN de 60 s.
- `PUT` et `DELETE /v1/articles/{key}/reactions/{reaction}` : idempotents. Votant = session Better Auth si connecté, sinon un identifiant d'installation aléatoire (UUID gardé dans le trousseau, envoyé seulement à ces routes).
- Connecté : les réactions passent aussi dans `/v1/me/sync` (nouveau type `reaction`) pour suivre l'utilisateur sur ses appareils.

```sql
CREATE TABLE reaction (
  article_key TEXT NOT NULL,
  reaction    TEXT NOT NULL CHECK (reaction IN ('love','fire','clap','wow','insight')),
  voter       TEXT NOT NULL,   -- 'u:' || userId, ou 'i:' || HMAC(secret, installId)
  created_at  INTEGER NOT NULL,
  PRIMARY KEY (article_key, reaction, voter)
);
```

Les compteurs viennent d'un `COUNT(*) … GROUP BY` sur la clé primaire, derrière le cache de 60 s. Une table de compteurs viendra si D1 peine.

**Abus :**
- Clé primaire : un vote par votant, par réaction et par article.
- Limitation de débit (binding Rate Limiting des Workers) : 30 changements par minute par votant et par adresse IP.
- Réinstaller l'app crée un nouveau votant anonyme : plafond assumé, sans enjeu (aucun gain attaché aux compteurs). Si besoin : App Attest pour les votants anonymes, ou compteur « avec compte » seulement.
- Clés d'articles validées (numéro de 1 à 9 chiffres) ; réactions hors liste refusées (contrainte `CHECK`).

**Vie privée (NFR-005) :**
- Réagir est une action explicite : pas de consentement en plus, mention dans la politique de confidentialité.
- L'identifiant d'installation est aléatoire, haché côté serveur avec un secret, jamais relié aux événements de mesure d'audience (qui restent sans identifiant).
- Réactions comprises dans l'export et la suppression du compte ; votes anonymes effacés avec l'identifiant (« Réinitialiser » dans le Profil).
- Étiquettes App Store et `PrivacyInfo.xcprivacy` mis à jour quand le serveur arrive (interactions avec le produit).

### 4. Lectures d'articles (FR-036)

- Décision du 2026-11-25 : l'app compte les lectures, sans identifiant d'utilisateur ni d'appareil, agrégées par article et par jour.
- Événement `article_view` (clé de l'article, jour) au premier affichage du texte complet ; au plus un par article et par jour sur l'appareil (le dédoublonnage reste local, rien d'identifiant ne part).
- Respecte le choix de mesure d'audience (NFR-005), comme les autres événements de FR-026.
- **Maintenant :** file d'événements locale (mock), la même que celle du clic billetterie (STORY-016).
- **Plus tard :** envoi par lots par `POST /v1/events` (STORY-030) vers Analytics Engine ; export par article et par période pour la rédaction.

### 5. Inventaire des sorties de l'app

| Où | Aujourd'hui | Décision |
|---|---|---|
| E11 Article, « Lire l'article complet » | Feuille Safari en mode lecture (`ArticleView`) | **Remplacer** : texte complet natif (FR-027) |
| E11 Article, liens dans le texte | (pas de texte complet) | **Remplacer** : liens du site routés dans l'app (FR-028) ; liens tiers en feuille Safari |
| E11 Article, « Partager » | `ShareLink` vers l'adresse du site | **Garder** (FR-011) |
| E5 Fiche, « Lire sur Esprit Festivalier ↗ » | `Link` : ouvre l'app Safari, hors de l'app | **Remplacer** : section « Articles » de la fiche (articles du festival, FR-032) |
| E5 Fiche, « Billets ↗ » | Feuille Safari avec UTM | **Garder** : l'app ne vend jamais de billets (FR-005) |
| E5 Fiche, « Itinéraire » | Plans (`maps.apple.com`) | **Garder** |
| E12 Profil, « Esprit Festivalier » (`/a-propos/`) | Feuille Safari | **Garder** pour l'instant ; écran natif plus tard (FR-035, Could) |
| E12 Profil, « Rejoins la rédaction » (`/recrutements/`) | Feuille Safari | **Garder** pour l'instant : c'est un formulaire de candidature, hors du rôle de l'app (FR-013) ; voir questions |
| E12 Profil, « Ouvrir Réglages » | Réglages iOS | **Garder** |
| E12 Profil, « Exporter mes données » | Feuille de partage | **Garder** |
| E8 Artiste, Apple Music (UX) | Pas encore codé | **Garder** quand il viendra (autre app, contenu tiers) |

Écarts relevés : le code a « Lire sur Esprit Festivalier » sur la fiche, absent de l'UX ; l'UX prévoit une section « Articles » sur la fiche (FR-004), absente du code ; l'UX dit « Lire sur le site » en E11, le code « Lire l'article complet ».

### 6. Autres manques pour une app complète (décisions de Clément, 2026-11-25)

| Sujet | Pourquoi | Décision |
|---|---|---|
| FR-031 Archives par rubrique (au-delà des ~20 articles du flux) | Le flux ne montre que les derniers articles ; le site en a plus de 10 000 | **Must, MVP** |
| FR-032 Pages liste du site dans l'app (festival, artiste, mot-clé, rubrique) | Destination des liens internes ; articles d'un festival sur sa fiche (critère de FR-004) | **Must, MVP** |
| FR-036 Lectures d'articles comptées, anonymes | Chiffres de lecture pour la rédaction | **Must, MVP** (locale d'abord) |
| FR-033 À lire plus tard, hors ligne | Lire dans le train ou dans la file d'entrée (NFR-003) | Plus tard (Should) |
| FR-034 Liens universels du site | Un lien partagé ou reçu ouvre l'app, pas le site | Plus tard (Should) |
| FR-035 À propos natif | Dernière page « vitrine » renvoyée vers le site | Plus tard (Could) |
| Recherche dans les articles | Dépend d'une page de recherche du site (non vérifiée) ou d'un futur flux | Non décidé (Could, après vérification) |
| Suivre un auteur (notification à chaque article) | Fidélise ; demande le serveur (`notify`) | Non décidé (Could) |
| Commentaires | Pas de modération possible pour l'association ; le PRD exclut le fil social | **Exclu (Won't)** |

### 7. Composants touchés

- `EFDomain` : `ArticleContentSource`, `ArticleContent`, `ArticleBlock`, `SiteLink`, `AuthorSource`, `AuthorProfile`, `ReactionService`, `Reaction`.
- `EFData` : `HTMLReader` (lecteur tolérant), `SiteTemplate.v1`, `SitePageArticleContentSource`, `SitePageAuthorSource`, lecteur de cartes (pages liste et archives), `CachedArticleContentSource`, `KnownAuthors`, `LocalReactionService`, événement `article_view` dans la file locale, mocks.
- `EFDesign` : `ReactionBar`, `AuthorBlock`, `ArticleBlockView`.
- App : E11 réécrit, E16, routes `articleURL`, `author`, `siteListing` ; `OpenURLAction` du lecteur.
- CI : garde-fou nocturne du gabarit.

## Social : J'y vais, amis, invitations (ADR-008)

**Direction produit (Clément, 2026-12-03) :** « J'y vais ! » sur un festival ; amis par lien ou QR code, pseudo, numéro ; les amis qui y vont par leur nom, les autres en nombre ; inviter un ami. Mock d'abord, serveur plus tard (ADR-003, option A). Exigences : FR-037 à FR-047.

### 1. Décisions prises ici

| Sujet | Décision | Pourquoi |
|---|---|---|
| Compte | « J'y vais ! » sans compte, sur l'appareil ; amis, noms et invitations avec compte et pseudo | ADR-004 et FR-007 : la connexion n'est demandée que pour l'action qui l'exige |
| Favori et « J'y vais ! » | « J'y vais ! » ajoute le favori ; jamais l'inverse | Le favori reste privé ; rien ne devient visible sans un geste clair. Hors ligne, rappels et Mes festivals restent portés par les favoris : pas de second circuit |
| Devenir amis | Toujours une demande, toujours acceptée par celui qui la reçoit, pour les trois moyens | Un lien se transfère ; une seule règle à expliquer et à tester |
| Refus | Silencieux (demande et invitation) ; pas de second envoi | Ni pression ni relance |
| Identité | Pseudo unique et nom affiché ; avatar à initiales ; pas de photo ni de texte libre | Presque rien à modérer ; ce n'est pas un chat |
| Liste d'amis | Privée | Minimisation (NFR-005) |
| QR code | L'app l'affiche ; le scan se fait avec l'appareil photo de l'iPhone | Pas d'autorisation caméra ni de lecteur à écrire. À vérifier sur un appareil : l'appareil photo ouvre bien un lien `espritfestivalier://` |
| Numéro | Un numéro à la fois, tapé ou choisi dans le sélecteur d'iOS ; jamais le carnet d'adresses | Aucune autorisation contacts ; aucun numéro de tiers envoyé en masse |
| Inviter | Seulement à un festival où l'on va soi-même | « X t'invite » veut dire « X y va » |
| Activité des amis | Pas de notification « Léa va au Hellfest » | Ce serait un fil d'activité (hors périmètre) |
| Avant le serveur, hors données de démonstration | Seul « J'y vais ! » s'affiche ; amis, nombre et invitations masqués | Pas de faux chiffres ni de faux amis (même règle que les réactions, ADR-007) |

### 2. Modèle du domaine (`EFDomain`)

```swift
/// Ce que les autres voient de quelqu'un. `id` est le `userId` de la session.
public struct SocialProfile: Sendable, Codable, Hashable, Identifiable {
    public let id: String
    public let pseudo: Pseudo
    public let displayName: String        // 1 à 30 caractères
}

/// 3 à 20 caractères, [a-z0-9_.], commence par une lettre, finit par une lettre ou un chiffre.
public struct Pseudo: Sendable, Codable, Hashable { public init?(_ text: String) }

/// E.164. `06 12 34 56 78` devient `+33612345678` ; sinon `+` et 8 à 15 chiffres.
public struct PhoneNumber: Sendable, Codable, Hashable { public init?(_ text: String) }

/// `espritfestivalier://ami/<code>` ; plus tard aussi une adresse https.
public struct FriendLink: Sendable, Hashable { public let code: String; public init?(code: String); public init?(url: URL); public var url: URL }

public struct MyProfile: Sendable, Codable, Equatable {
    public let profile: SocialProfile
    public let friendCode: String         // aléatoire, se réinitialise
    public let findableByPseudo: Bool     // vrai par défaut
    public let hasVerifiedPhone: Bool     // le numéro lui-même n'est pas relu
}

/// Même forme qu'un favori : la plus récente gagne, `deleted` distingue « retiré » de « jamais mis ».
public struct GoingEntry: Sendable, Codable, Hashable {
    public let festivalId: Festival.ID
    public let updatedAt: Date
    public let deleted: Bool
}

public struct Participants: Sendable, Equatable {
    public let friends: [SocialProfile]   // mes amis qui y vont ; jamais un non-ami
    public let total: Int?                // tous les participants, moi compris ; nil : pas de compteur
    public let isDemo: Bool
}

public enum Relation: Sendable, Equatable { case none, requestSent, requestReceived, friend, me }
public struct Person: Sendable, Equatable { public let profile: SocialProfile; public let relation: Relation }
public struct Friend: Sendable, Equatable { public let profile: SocialProfile; public let since: Date }

public struct FriendRequest: Sendable, Codable, Hashable, Identifiable {
    public enum Via: String, Codable, Sendable { case link, pseudo, phone }
    public let id: String
    public let from: SocialProfile
    public let via: Via
    public let sentAt: Date
}

public enum FriendTarget: Sendable, Hashable { case code(String), pseudo(Pseudo), phone(PhoneNumber) }

public struct Invitation: Sendable, Codable, Hashable, Identifiable {
    public enum Status: String, Codable, Sendable { case pending, accepted, declined }
    public let id: String
    public let festivalId: Festival.ID
    public let from: SocialProfile
    public let to: SocialProfile
    public let sentAt: Date
    public let status: Status             // pour celui qui a invité, `declined` est rendu `pending`
}

public enum ReportReason: String, Codable, Sendable, CaseIterable { case name, harassment, impersonation, other }

/// Ce qui déclenche une notification (FR-045). Jamais un refus, un retrait ni un blocage.
public enum SocialEvent: Sendable, Equatable {
    case invitationReceived(Invitation)
    case friendRequestReceived(FriendRequest)
    case friendRequestAccepted(SocialProfile)
    case invitationAccepted(by: SocialProfile, festivalId: Festival.ID)
}

public enum SocialError: Error, Equatable {
    case signedOut, noProfile, invalidPseudo, pseudoTaken, invalidPhone, wrongCode
    case unknownCode, notFriends, notGoing, festivalEnded, alreadyInvited, alreadyGoing, offline, rateLimited
}
```

### 3. Invariants

Écrits une fois, en fonctions pures dans `EFDomain` (`SocialRules`), testés sans stockage ; le service simulé les applique aujourd'hui, le Worker les appliquera à son tour.

1. **Pas de soi-même :** ni demande, ni amitié, ni invitation, ni blocage vers son propre compte.
2. **Amitié symétrique, après acceptation seulement.** Une amitié est une paire non ordonnée, rangée une seule fois.
3. **Une demande en attente par paire au plus.** Une demande de B vers A alors que A → B attend vaut acceptation.
4. **Refus silencieux :** le demandeur lit toujours `requestSent` ; il ne peut pas renvoyer la demande. Celui qui a refusé peut, lui, demander plus tard.
5. **Les noms sont pour les amis :** `participants` ne rend que des amis ; `total` ≥ nombre d'amis rendus (+ 1 si j'y vais).
6. **Invitation :** vers un ami ; pour un festival non terminé ; où celui qui invite va ; où l'invité ne va pas ; une seule par (inviteur, invité, festival), pour toujours.
7. **Accepter une invitation, c'est « J'y vais ! »** pour ce festival. Dire « J'y vais ! » sans passer par la carte accepte aussi les invitations en attente pour ce festival.
8. **« J'y vais ! » entraîne le favori** (règle de l'app, dans `SocialModel`) ; retirer le favori retire « J'y vais ! » après confirmation.
9. **Ne plus y aller** annule mes invitations en attente pour ce festival. **Retirer un ami** supprime l'amitié des deux côtés et les invitations en attente entre les deux.
10. **Bloquer** est noté d'un seul côté et agit des deux : plus d'amitié, de demande ni d'invitation ; aucun des deux ne trouve l'autre ni ne le reçoit par son nom. Un bloqué reste compté dans `total`.
11. **Pseudo unique** sans tenir compte de la casse ; pseudos réservés refusés.
12. **Sans profil :** seuls `going`, `setGoing` et `participants` (total seul) répondent ; le reste lève `signedOut` ou `noProfile`.
13. **Le numéro ne révèle rien :** `requestFriend(.phone)` répond de la même façon qu'un compte existe ou non.

### 4. Interface

```swift
public protocol SocialService: Sendable {
    // Moi
    func me() async throws -> MyProfile?                                   // nil : pas de profil
    func saveProfile(pseudo: Pseudo, displayName: String) async throws -> MyProfile
    func setFindableByPseudo(_ findable: Bool) async throws -> MyProfile
    func resetFriendCode() async throws -> MyProfile
    func sendPhoneCode(to phone: PhoneNumber) async throws
    func verifyPhone(_ phone: PhoneNumber, code: String) async throws -> MyProfile
    func removePhone() async throws -> MyProfile

    // J'y vais (sans compte aussi)
    func going() async throws -> [GoingEntry]
    func setGoing(_ going: Bool, festival: Festival.ID) async throws
    func participants(of festival: Festival.ID) async throws -> Participants

    // Amis
    func friends() async throws -> [Friend]
    func requests() async throws -> (received: [FriendRequest], sent: [Person])
    func search(pseudoPrefix: String) async throws -> [Person]             // 3 caractères au moins, 20 au plus
    func person(code: String) async throws -> Person                       // lien ou QR code
    func requestFriend(_ target: FriendTarget) async throws
    func answer(request id: FriendRequest.ID, accept: Bool) async throws
    func cancelRequest(to id: SocialProfile.ID) async throws
    func removeFriend(_ id: SocialProfile.ID) async throws
    func festivals(of friend: SocialProfile.ID) async throws -> [Festival.ID]

    // Invitations
    func invitations() async throws -> (received: [Invitation], sent: [Invitation])
    func invite(_ friends: [SocialProfile.ID], to festival: Festival.ID) async throws
    func answer(invitation id: Invitation.ID, going: Bool) async throws

    // Sécurité
    func blocked() async throws -> [SocialProfile]
    func setBlocked(_ blocked: Bool, _ id: SocialProfile.ID) async throws
    func report(_ id: SocialProfile.ID, reason: ReportReason) async throws

    // Nouveautés à notifier, rendues une seule fois
    func events() async throws -> [SocialEvent]
}
```

- **Une seule interface**, une méthode par route du futur Worker (tableau de la partie 6) : l'écrire revient à écrire le contrat.
- `requestFriend` prend un code, un pseudo ou un numéro, jamais un identifiant brut : le serveur sait ainsi par quel moyen la personne a été trouvée et respecte « On peut me trouver par… ».
- `going` appartient au service, comme `mine` pour les réactions : l'appareil fait foi pour mes propres « J'y vais ! », le serveur n'ajoute que les autres.
- `events` sert les notifications locales aujourd'hui ; avec le serveur, les mêmes cas arrivent par APNs et `events` rattrape ce qui a été manqué.

### 5. Service simulé (`EFData`, maintenant)

`MockSocialService` (acteur), pour toutes les sources tant que le serveur n'existe pas.

- **Fichiers**, dans `Application Support/EspritFestivalier` (le dossier que la suppression du compte efface déjà) : `going.json` (`LocalJSONFile<GoingEntry>`, même forme que `favorites.json`) et `social.json` (profil, amis, demandes, invitations, blocages, signalements, événements déjà rendus, compte propriétaire).
- **Personnes simulées :** `social-demo.json` embarqué, à côté du catalogue de démonstration. 12 personnes : identifiant, pseudo, nom affiché, code d'ami, numéro dans la plage réservée à la fiction (06 39 98 00 00 à 06 39 98 99 99), festivals de démonstration où elles vont, et deux réponses fixées, `acceptsRequests` et `acceptsInvitations`.
- **Scénario à la création du profil :** 3 amis, 1 demande reçue, 1 invitation reçue d'un ami à un festival où je ne vais pas ; les événements correspondants sont rendus par `events`.
- **Réponses simulées :** une demande ou une invitation envoyée à une personne simulée reçoit sa réponse fixée dès que l'horloge injectée dépasse `sentAt + answerDelay` (30 s dans l'app, 0 dans les tests), à la lecture suivante.
- **Déterministe :** aucune valeur aléatoire ; horloge `now` injectée ; `total` = nombre stable tiré de l'identifiant du festival (la fonction des compteurs de démonstration des réactions, à partager) + moi ; les amis simulés qui y vont sont déjà dans ce nombre, il ne dépend pas de mon profil ; `isDemo` vrai. Mon code d'ami vient de mon `userId` et d'un compteur de réinitialisation.
- **Numéro :** code de démonstration `000000`, comme `MockAuthService.demoCode` ; aucun SMS, aucun appel réseau.
- **Signalement :** rangé dans `social.json`, jamais envoyé ; l'écran le dit.
- **Session :** le service lit le `userId` de `AuthService`. Sans session : règle 12. Un autre compte se connecte sur l'appareil : `social.json` repart du scénario ; `going.json` reste.
- **Suppression du compte :** `AccountModel` appelle `reset()` avant l'effacement et `reload()` après, comme pour les réactions.

`PhoneNumber` ne connaît que la France et le format international : pas de bibliothèque de numéros ; une personne à l'étranger tape son numéro avec le `+`.

### 6. App

- `SocialModel` (`@MainActor @Observable`, dans `EFData` comme `ReactionsModel` : la cible de l'app n'a pas de tests ; `FavoritesModel` s'y relie par le protocole `FavoriteSetting`) : festivals où je vais, profil, amis, demandes, invitations ; il applique la règle 8 avec `FavoritesModel` et passe les `SocialEvent` à `NotificationsModel`. Il se recharge au lancement, au retour au premier plan et au tirer-pour-rafraîchir.
- `AppEnvironment.social` ; les écrans ne connaissent que `SocialModel` et `SocialService`.
- **Lien d'ami :** schéma `espritfestivalier` déclaré dans `Info.plist` (`CFBundleURLTypes`), `onOpenURL` dans `RootView`, lecture par `FriendLink` → onglet Amis, E20. QR code : `CIFilter.qrCodeGenerator` (Core Image, aucune dépendance). STORY-074 : `FriendLink` existait ; il gagne `init?(code:)` (lettres et chiffres ASCII seulement) et `url`, et `init?(url:)` refuse aussi requête et fragment. `MyLinkModel` (« Mon QR », partage par `ShareLink`, réinitialisation) et `FriendLinkOpener` (ouvre le lien, garde le dernier pour `resume()`) sont dans `EFData` ; `RootView.onOpenURL` appelle l'opener et choisit l'onglet Amis. En DEBUG, `-openURL <url>` fait la même chose au lancement.
- **Contact :** `CNContactPickerViewController` ; l'app ne reçoit que le contact choisi ; pas de `NSContactsUsageDescription`.
- **Notifications :** deux nouveaux types, « Invitations » et « Amis », dans les réglages existants ; elles partent tout de suite, hors du budget des 64 rappels programmés.
- **Export :** `LocalDataExport` gagne une partie `social` (FR-047).
- **Routes :** pas de `Route.friends` : E18 est l'onglet Amis (`AppTab.friends`), que E21 ouvre par `showFriends` ; E17, E19, E20, E21 et E22 sont des feuilles.

### 7. Serveur (plus tard, rien à coder maintenant)

| Méthode de `SocialService` | Route |
|---|---|
| `me`, `saveProfile`, `setFindableByPseudo` | `GET`, `PUT /v1/me/profile` |
| `resetFriendCode` | `POST /v1/me/friend-code` |
| `sendPhoneCode`, `verifyPhone`, `removePhone` | `POST /v1/me/phone/code`, `POST /v1/me/phone/verify`, `DELETE /v1/me/phone` |
| `going`, `setGoing` | `GET /v1/me/going`, `PUT` et `DELETE /v1/me/going/{festivalId}` (idempotents ; aussi dans `/v1/me/sync`, type `going`) |
| `participants` | `GET /v1/festivals/{id}/participants` → `{ "total": 128, "friends": [...] }` ; sans session : `total` seul |
| `friends`, `removeFriend`, `festivals(of:)` | `GET /v1/friends`, `DELETE /v1/friends/{userId}`, `GET /v1/friends/{userId}/going` |
| `requests`, `requestFriend`, `answer(request:)`, `cancelRequest` | `GET`, `POST /v1/friend-requests` (`{ "code" }`, `{ "pseudo" }` ou `{ "phone" }`), `POST /v1/friend-requests/{id}/accept` ou `/decline`, `DELETE /v1/friend-requests/{userId}` |
| `search`, `person(code:)` | `GET /v1/people?pseudo=`, `GET /v1/people/by-code/{code}` |
| `invitations`, `invite`, `answer(invitation:)` | `GET`, `POST /v1/invitations` (`{ "festivalId", "userIds" }`), `POST /v1/invitations/{id}/accept` ou `/decline` |
| `blocked`, `setBlocked`, `report` | `GET /v1/blocks`, `PUT` et `DELETE /v1/blocks/{userId}`, `POST /v1/reports` |
| `events` | `GET /v1/me/events?since=` ; les mêmes cas en push APNs (ADR-005) |

**Tables D1 (esquisse) :** `profile` (user_id, pseudo unique, display_name, findable_by_pseudo, phone_hmac unique ou nul, friend_code unique), `going` (user_id, festival_id, updated_at, deleted), `friend_request` (from, to, via, status ; unique par paire ordonnée), `invitation` (from, to, festival_id, status ; unique sur les trois), `block` (blocker, blocked), `report` (reporter, reported, reason, created_at).

```sql
CREATE TABLE friendship (
  user_a     TEXT NOT NULL,
  user_b     TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_a, user_b),
  CHECK (user_a < user_b)          -- une paire, une ligne : pas d'amitié avec soi, pas de doublon
);
```

**Règles tenues par le serveur, jamais par l'app seule :**
- Les règles 1 à 13 ; l'app n'est pas crue.
- `participants.friends` = `going` ∩ amis, moins les blocages. Aucune route ne rend la liste des participants.
- `total` : `COUNT(*)` derrière un cache de 60 s, comptes seulement (un « J'y vais ! » sans compte reste sur l'appareil et n'est pas compté).
- Une demande refusée et une invitation refusée gardent leur ligne (`declined`) : c'est elle qui empêche le second envoi.

**Numéro de téléphone :**
- Mon numéro n'est gardé que sous la forme `HMAC-SHA256(secret, E.164)`, le secret dans `wrangler secret`. Un simple hachage ne protège pas : il y a trop peu de numéros possibles, on les retrouve tous par essais.
- Confirmation par un code SMS avant toute mise en service : sans elle, n'importe qui prendrait le numéro d'un autre et recevrait ses demandes d'amis.
- Recherche : le numéro voyage en TLS, le serveur calcule l'empreinte, compare et oublie. Jamais gardé s'il ne correspond à personne ; jamais écrit dans les journaux.
- Réponse identique avec ou sans compte (règle 13) ; 20 recherches par jour et par compte.
- Import du carnet d'adresses : exclu. S'il venait un jour : consentement séparé, empreintes à clé, rien de gardé pour les numéros sans compte.

**Abus :**
- Limitation de débit (binding Rate Limiting) : recherche par pseudo 30 par minute ; 50 demandes en attente par compte ; 50 invitations par jour.
- Codes d'ami : 10 caractères aléatoires tirés par le serveur ; `by-code` limité par adresse IP.
- Signalements : rôle `admin`, e-mail à l'association, actions « renommer » et « fermer le compte » ; un pseudo retiré par la modération ne peut pas être repris par son auteur.

### 8. Vie privée (NFR-005)

- **Maintenant :** tout reste sur l'appareil ; aucune donnée du social ne part. Pas d'autorisation caméra ni contacts.
- **Minimisation :** pas de photo, pas de texte libre, pas de carnet d'adresses, pas de position, pas de date de naissance. Liste d'amis privée. Noms des participants réservés aux amis, règle tenue par le serveur.
- **Consentements :** créer un profil et dire « J'y vais ! » sont des gestes explicites, expliqués sur E22 ; le numéro de téléphone a son propre consentement, coupé par défaut et retirable.
- **Suppression du compte :** profil (pseudo libéré), « J'y vais ! », amitiés, demandes, invitations, blocages et empreinte du numéro effacés avec `delete-user`. Les signalements reçus contre ce compte sont gardés 12 mois sans son identité.
- **Export :** profil, « J'y vais ! », amis (pseudo, date), demandes, invitations, blocages.
- **Avec le serveur :** politique de confidentialité, étiquettes App Store (coordonnées : numéro ; identifiants ; contenu de l'utilisateur) et `PrivacyInfo.xcprivacy` mis à jour ; registre des traitements de l'association complété ; modération sous 24 h, attendue par Apple pour tout contenu d'utilisateur.

### 9. Composants touchés

- `EFDomain` : `Social.swift` (types de la partie 2), `SocialRules`, `SocialService`.
- `EFData` : `MockSocialService`, `social-demo.json`, `LocalDataExport` (partie `social`).
- `EFDesign` : `GoingButton`, `AvatarStack`, `PersonRow`, `InvitationCard`, `FriendQRCode`.
- `EFData` : `SocialModel`, `FavoriteSetting`. App : `AppEnvironment.social`, E5 (bloc « Qui y va »), E9 (invitations), E12 (amis, réglages), E17 à E22, `Route.friends`, schéma d'URL, `AccountModel` (effacement, export), `NotificationsModel` (deux types).
- Plus tard : `RemoteSocialService`, routes et tables du Worker, push APNs.

### 10. Décisions de Clément (2026-12-03)

Clément a validé les cinq recommandations ci-dessous le 2026-12-03 : elles sont décidées.

1. **Version App Store avant le serveur.** Apple refuse les démonstrations et les contenus factices sur l'App Store (règles 2.1 et 2.2) : des amis simulés n'y passeront pas. **Recommandation :** TestFlight montre le social simulé ; la version App Store ne garde que « J'y vais ! » (personnel), et le reste s'ouvre avec le serveur.
2. **Numéro de téléphone : SMS de confirmation.** Le vrai service a besoin d'un SMS par numéro confirmé, donc d'un prestataire et d'un coût par envoi (NFR-012, moins de 20 € par mois). **Recommandation :** ouvrir le vrai service avec le lien, le QR code et le pseudo ; le numéro en dernier (STORY-082), une fois un budget SMS accepté.
3. **Modération.** Qui reçoit les signalements, à quelle adresse, et qui peut fermer un compte sous 24 h ? **Recommandation :** une adresse de l'association, lue par Clément au début, et le rôle `admin` du Worker.
4. **Âge minimum.** En France, le consentement numérique est à 15 ans. **Recommandation :** une case « J'ai 15 ans ou plus » à la création du profil (E22), sans date de naissance ; à faire relire avec la politique de confidentialité.
5. **Adresse du lien d'ami.** `espritfestivalier://` ne s'ouvre que si l'app est installée et ne devient pas un lien dans toutes les messageries. Un lien `https://esprit-festivalier.fr/ami/<code>` demande un fichier sur le site (FR-034), et rien n'est demandé à l'équipe du site pour l'instant. **Recommandation :** schéma de l'app maintenant ; lien https en une seule demande au site avec FR-034, quand le serveur arrive.

---

## Risques techniques

| Risque | Mesure |
|---|---|
| Envoi APNs impossible depuis un Worker | Levé le 2026-12-11 : essai réussi depuis le Worker, pas de FCM |
| Données ouvertes sans dates exactes | Mocks pour 3 à 5 festivals de démo ; le back-office complétera |
| Limites de MusicBrainz (1 req/s) | Appels seulement dans le pipeline nocturne, avec cache |
| Limite de 64 notifications locales | Programmer les 64 plus proches, compléter à chaque ouverture |
| Le social simulé est pris pour du vrai (testeurs, validation Apple) | « Données de démonstration » sur chaque écran ; masqué hors démonstration et en version App Store avant le serveur (ADR-008, question 1) |
| Le social réel expose des données entre utilisateurs | Règles tenues par le serveur, tests de droits sur chaque route, noms réservés aux amis, numéro en empreinte à clé (ADR-008) |
| Le gabarit du site change et casse la lecture des articles | Repères dans `SiteTemplate`, fixtures dorées, garde-fou nocturne, repli sur l'extrait ; demander un flux au site (ADR-007) |

---

## Prochaines étapes

1. Design UX des écrans du MVP (`/create-ux-design`).
2. Sprint planning (`/sprint-planning`) : epics 1 à 4. Le premier sprint commence par le socle (EPIC-001) et l'essai APNs.

---

*Créé avec la méthode BMAD v6, phase 3 (Solutioning).*

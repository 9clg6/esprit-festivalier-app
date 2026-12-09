# Cadrage : Radar de potes

**Date :** 2026-12-09 · **Demande :** Clément (« retrouver ses potes dans la foule quand on n'a plus de réseau, avec le Bluetooth ») · **Statut :** décidé le 2026-12-09 (Clément : « fais ce que tu veux » → recommandations retenues, section 6). Identifiants proposés : FR-049, ADR-009, EPIC-008 (social), STORY-086 à STORY-092 (non planifiées).

## 1. Le besoin

Dans un festival, le réseau mobile sature. Les messages ne partent plus et on ne retrouve plus ses amis. Le Radar dit si un ami est près de moi, et de quel côté chercher. Il ne demande ni réseau ni serveur au moment où on cherche.

**Hors périmètre :** messagerie hors ligne, maillage (mesh) entre téléphones, suivi d'inconnus, position sur une carte vue par d'autres.

## 2. Ce que la plateforme permet (vérifié le 2026-12-09)

| Fait | Conséquence | Source |
|---|---|---|
| En arrière-plan, iOS ignore le nom local ; les UUID de service vont dans une zone « overflow », visible seulement par un iPhone qui scanne **explicitement** cet UUID. Les détections en arrière-plan sont regroupées et plus espacées. | Un ami peut rester **trouvable** écran verrouillé. Pas de données dans l'annonce : l'identité se lit par une connexion GATT. | Apple, *Core Bluetooth Background Processing* (archive) |
| Deux iPhone **tous deux** en arrière-plan ne se détectent pas de façon fiable (rapports de développeurs ; Apple n'en dit rien). | **Celui qui cherche ouvre l'app** (écran Radar au premier plan). Celui qu'on cherche peut garder le téléphone en poche. À confirmer par le spike. | lists.apple.com bluetooth-dev 2013-10 ; forums Apple 8702 |
| La distance tirée du RSSI n'est pas fiable ; le corps humain atténue fortement le 2,4 GHz. Vrais positifs 0,54 à 0,65 sous 2,5 m. | Pas de mètres affichés : des **niveaux** (tout près, proche, dans le coin, hors de portée) et une **tendance** (plus chaud, plus froid). | arXiv 2101.09075 ; arXiv 2005.13754 |
| Nearby Interaction (UWB) donne distance et direction entre deux iPhone 11 ou plus récents. Le jeton d'échange passe par le canal de l'app (donc BLE possible). Session suspendue dès que l'app passe en arrière-plan. | **Dernier mètre** en option : flèche précise si les deux amis ouvrent le Radar et ont la puce UWB. | WWDC21 10165 ; WWDC22 10008 ; Apple Platform Security |
| Multipeer Connectivity ne marche pas en arrière-plan. Bridgefy (mesh) : suivi possible et pas d'authenticité, même après correctifs. | Ni Multipeer ni mesh. | forums Apple 836124 ; Albrecht et al., USENIX Security 2022 |
| Find My (réseau hors ligne d'Apple) n'est ouvert qu'aux accessoires MFi, pas aux personnes. | Pas de raccourci par Find My. | Apple, Find My FAQ |
| Android ne sait pas lire la zone « overflow » d'iOS. | Android (plus tard) ne trouvera un iPhone que si l'app iPhone est ouverte. | forums Apple 837516 |
| Pas de mesure de batterie trouvée sur iPhone ; sur Android, un scan continu coûte environ 200 mW, l'annonce bien moins. | Scan seulement écran Radar ouvert ; annonce seulement quand « trouvable » est actif. Mesure au spike. | non vérifié sur iPhone |

## 3. Proposition

**Deux rôles, deux états :**
- **Trouvable** (opt-in, coupé par défaut) : le téléphone annonce un UUID fixe de l'app et répond à la lecture d'un jeton. Il marche en arrière-plan. On l'active pour un festival où « J'y vais ! » ; il s'arrête seul à la fin du festival, ou à la main.
- **Je cherche** : l'écran Radar, au premier plan, scanne, se connecte à chaque appareil de l'app, lit son jeton et garde ceux de mes amis.

**Identité sans traçage :** chaque utilisateur a une clé Radar, donnée à ses amis quand l'amitié est confirmée (en ligne). Le jeton annoncé change toutes les 15 minutes : `HMAC(clé, créneau)`, comme les identifiants tournants de GAEN. Un inconnu voit un jeton aléatoire ; seul un ami le reconnaît. Bloquer ou retirer un ami fait tourner ma clé.

**Écran Radar :** liste des amis détectés, chacun avec un niveau (tout près, proche, dans le coin) et une tendance. Le tri se fait par proximité. Un ami hors de portée affiche « vu il y a 4 min ». Pas de carte. Bascule sur la flèche UWB quand c'est possible. Bouton « Faire sonner » (Could) : l'ami trouvable reçoit une vibration locale.

**Démonstration d'abord (ADR-008) :** tant que le social est simulé, le Radar a un mode démo qui montre des amis simulés, avec la mention « Données de démonstration ». Le vrai Radar suppose des clés échangées entre vrais comptes, donc le serveur social (STORY-079, STORY-080).

## 4. Stories proposées

| Story | Points | Priorité | Contenu |
|---|---|---|---|
| STORY-086 Spike Radar (go / no-go) | 3 | Must | Deux iPhone, build debug, clés en dur. Mesurer : détection « premier plan ↔ arrière-plan écran verrouillé » et « arrière-plan ↔ arrière-plan », délai de première détection, RSSI à 1, 5, 20 et 50 m avec et sans foule, batterie par heure en mode trouvable. Rapport chiffré. |
| STORY-087 Clé Radar et jeton tournant | 3 | Must | `EFDomain` : clé, créneaux de 15 min, reconnaissance parmi mes amis, rotation au blocage. Tests unitaires. |
| STORY-088 Mode trouvable | 5 | Must | Périphérique BLE en arrière-plan (`bluetooth-peripheral`), opt-in par festival, arrêt automatique, autorisation Bluetooth, réglage dans E12, partie de l'export. |
| STORY-089 Écran Radar | 5 | Must | Scan au premier plan, lecture GATT, niveaux et tendance, « vu il y a », mode démo, VoiceOver (niveau annoncé), haptique. |
| STORY-090 Dernier mètre UWB | 5 | Could | Jeton Nearby Interaction échangé en GATT ; flèche et distance si les deux ont l'écran Radar ouvert. |
| STORY-091 Faire sonner | 2 | Could | Écriture GATT « ping », vibration locale chez l'ami, limitée à une par minute. |
| STORY-092 Flèche par position | 3 | Should | Sans UWB : l'ami trouvable donne sa position GPS chiffrée (clé Radar) en GATT ; flèche et distance approchée. Exception ADR-006 (ADR-009). |

**Ordre :** 086 d'abord. Si le spike montre qu'un ami en poche n'est pas trouvé en moins de 30 s à 20 m, on s'arrête et on rediscute.

## 5. Risques

- **Arrière-plan iOS** (élevé) : le rôle « trouvable » repose sur un comportement qu'Apple décrit mal. C'est l'objet du spike.
- **Revue App Store** (moyen) : mode Bluetooth en arrière-plan à justifier (règle 2.5.4) ; consentement explicite (5.1.1). Texte d'autorisation clair et démo pour le relecteur.
- **Batterie** (moyen) : un festivalier garde sa batterie pour la journée. Mesurer au spike ; l'annonce doit coûter moins de 2 % par heure (cible à valider).
- **Foule** (moyen) : des centaines d'appareils trouvables, une connexion GATT pour chacun. Garder en cache les appareils déjà lus pendant le créneau, et lire en priorité les signaux forts.
- **Fausse confiance** (faible) : « tout près » à travers une foule peut vouloir dire 10 m. Le texte reste prudent, sans mètres.

## 6. Décisions (2026-12-09)

1. **Position entre amis : ADR-006 assouplie pour le Radar seulement (ADR-009).** La position GPS peut aller d'un téléphone à un ami, chiffrée avec la clé Radar, par Bluetooth seulement, pendant que « trouvable » est actif. Elle ne va jamais vers un serveur et n'est pas gardée chez l'ami au-delà du créneau en cours. Ailleurs dans l'app, ADR-006 reste entière.
2. **Calendrier :** STORY-086 (spike) et le mode démo de STORY-089 peuvent passer avant le serveur social. Le reste attend STORY-079 et STORY-080 (vraies amitiés, échange des clés).
3. **Android :** accepté. Au départ, un Android ne trouve un iPhone que si l'app de l'iPhone est ouverte.

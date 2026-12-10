# Confidentialité : brouillon (STORY-032)

Brouillon du 2026-12-10, à faire relire avant publication sur esprit-festivalier.fr. L'identité, le contact et les sous-traitants viennent des mentions légales du site (mise à jour du 17 octobre 2026). Le reste suit l'usage courant (CNIL), marqué « usage courant ».

## 1. Politique de confidentialité (texte pour le site)

### Qui est responsable

Esprit Festivalier, association loi 1901 (n° W291014235, SIREN 879 260 602), 7 impasse de Kermeur, 29490 Guipavas. Contact, y compris pour tes données : contact@esprit-festivalier.fr.

### Ce que l'app garde sur ton téléphone seulement

- **Tes favoris, ta timetable et tes rappels.** Ils restent sur l'appareil tant que tu n'as pas de compte.
- **Ta position.** Elle sert à trouver les festivals autour de toi et ne quitte jamais le téléphone.
- **Tes contacts.** Ils ne sont lus que si tu touches « Retrouver mes contacts ». Seuls les numéros, sans les noms, sont comparés une fois avec ceux des festivaliers qui veulent être trouvés par leur numéro. Rien n'est gardé et personne n'est prévenu.

### Ce que nous recevons si tu crées un compte

- **Ton adresse e-mail**, par « Se connecter avec Apple » (Apple peut la masquer) ou par un code reçu par e-mail.
- **Un identifiant de compte**, créé par nous, et l'identifiant que te donne Apple si tu passes par Apple.
- **Ton profil public** : pseudo et nom affiché, que voient les autres festivaliers.
- **Ce que tu choisis de partager** : festivals où tu dis « J'y vais ! », amis, invitations.
- **Ton numéro de téléphone**, seulement si tu actives « Être trouvé par mon numéro ». Ce consentement est séparé, coupé par défaut, et tu peux le retirer à tout moment.
- **Le jeton de notification** de ton appareil, si tu acceptes les notifications.

### Mesure d'audience

Nous comptons, sans aucun identifiant d'utilisateur ni d'appareil, les vues de fiches festival, les ajouts en favori, les clics vers la billetterie, l'usage des codes de réduction et les lectures d'articles, au jour près. Ces chiffres servent à la rédaction. Tu peux couper cette mesure dans Profil (« Mesure d'audience anonyme »).

### Ce que nous ne faisons pas

- Pas de publicité ciblée, pas de traceur publicitaire tiers.
- Pas de revente ni de partage de tes données.

### Où vont les données

Les données du compte sont hébergées par Cloudflare (Workers, D1, R2), dans l'Union européenne quand le service le permet. Les e-mails de code partent par Resend. Les notifications passent par Apple (APNs). La boîte de l'association est chez Google (Google Workspace).

### Combien de temps

- Compte : jusqu'à sa suppression ; effacé des sauvegardes sous 30 jours (usage courant). Un compte inactif pendant 3 ans est supprimé, après un e-mail d'avertissement (usage courant, CNIL).
- Sessions : 30 jours.
- Mesure d'audience : les événements n'ont aucun identifiant ; les totaux par jour sont gardés 25 mois (usage courant, CNIL).
- Messages envoyés à l'association : le temps de te répondre (comme sur le site).

### Tes droits

Depuis Profil, tu peux exporter tes données (fichier JSON) et supprimer ton compte, avec toutes ses données. Pour tout autre droit (accès, rectification, opposition, limitation), écris à contact@esprit-festivalier.fr ; réponse sous un mois. Tu peux aussi saisir la CNIL (cnil.fr).

### Âge minimum

Il faut avoir 15 ans ou plus pour créer un compte (âge du consentement numérique en France). La création du profil demande de le confirmer, sans date de naissance. Sans compte, l'app s'utilise à tout âge.

## 2. Infos de confidentialité pour App Store Connect

| Catégorie Apple | Donnée | Liée à l'utilisateur | Pistage | Usage |
|---|---|---|---|---|
| Coordonnées | Adresse e-mail | Oui | Non | Fonctionnement de l'app (compte) |
| Coordonnées | Numéro de téléphone (optionnel) | Oui | Non | Fonctionnement de l'app (être trouvé par ses amis) |
| Identifiants | Identifiant d'utilisateur | Oui | Non | Fonctionnement de l'app |
| Contenu de l'utilisateur | Pseudo, nom affiché, « J'y vais ! », amis | Oui | Non | Fonctionnement de l'app |
| Utilisation | Interactions avec le produit (mesure d'audience) | Non | Non | Analyses |

Non déclarées :

- La position, qui reste sur l'appareil.
- Les contacts, comparés une fois puis jamais gardés.

« Pistage » vaut Non partout : aucune donnée n'est croisée avec celles d'autres entreprises.

## 3. Déjà en place

- `ios/EspritFestivalier/PrivacyInfo.xcprivacy` : pas de pistage, UserDefaults (CA92.1).
- Export JSON et suppression du compte depuis Profil (mock jusqu'à STORY-021).
- Textes d'autorisation de la position et des contacts (`ios/project.yml`).

## 4. Écarts à trancher

- **Hébergeur.** Le site est chez Microsoft Azure (France Centre) ; l'architecture de l'app prévoit Cloudflare. Si le serveur de l'app passe chez Azure, changer la section « Où vont les données ».
- **E-mails.** Le site envoie par Azure Communication Services ; STORY-021 prévoit Resend.
- **Case « 15 ans ou plus ».** Pas encore dans l'app : à ajouter à la création du profil (E22).
- **Politique sur le site.** Le site n'a pas de page de politique de confidentialité (`/politique-de-confidentialite/` donne 404) ; celle-ci peut y être publiée et liée depuis le pied de page.

## 5. À mettre à jour quand le serveur arrive

- Manifeste et infos App Store, si une donnée nouvelle part vers le serveur.
- Hébergeur, durées et sous-traitants réels (section 1).

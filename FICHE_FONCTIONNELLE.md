# Fiche fonctionnelle — Karibu Dagoni

> **Plateforme** : Karibu Dagoni — plateforme SaaS multi-tenant de gestion de l'aide à domicile à Mayotte (pointages géolocalisés de terrain, bénéficiaires, paie, forfaits, abonnements).
> **Objectif du document** : décrire de manière exhaustive les fonctionnalités de la plateforme et le principe de fonctionnement de chacune, pour les trois espaces utilisateurs : **Super Admin** (plateforme), **Tenant Admin** (entreprise cliente) et **Employés** (application mobile).
> **Sources analysées** : `api-laravel/` (Laravel 13, API REST), `Karibu-client/` (React 19 + TanStack Start, web), `mobile/` (Flutter, app Android/Web). Générée le 08/10/2026, actualisée le 09/10/2026 (consolidation du système d'anomalies de pointage).

---

## 1. Vue d'ensemble de la plateforme

### 1.1 But métier

Karibu Dagoni digitalise la chaîne complète de l'intervention à domicile pour les structures d'aide à la personne à Mayotte :

1. **Terrain** : un employé se rend chez un **bénéficiaire** et pointe son arrivée puis son départ, avec géolocalisation, signatures (employé + bénéficiaire) et photo.
2. **Contrôle** : la plateforme détecte automatiquement les anomalies (retard, signature manquante, GPS imprécis ou incohérent, durée anormale, départ oublié, chevauchement de missions, modification après clôture de paie), les fait traiter par la hiérarchie avec traçabilité (résolution ou justification), et fournit tableaux de bord et rapports.
3. **Paie** : les pointages sont transformés minute par minute en rubriques de paie canoniques (heures normales, nuit, dimanche, férié, complémentaires, supplémentaires, déplacement, IK…), puis exportés vers le logiciel de paie du tenant (Sage 100, Silae, CSV générique).
4. **Modèle économique** : SaaS par abonnement — forfaits mensuels avec options activables, facturation des entreprises, pilotage par la plateforme (MRR, suspension, renouvellement).

### 1.2 Le principe multi-tenant

- **Un seul backend, une seule base de données**, cloisonnement par colonne `tenant_id`.
- Chaque **entreprise cliente** (tenant) dispose de ses propres : comptes utilisateurs, bénéficiaires, pointages, paramètres de paie, factures, abonnement.
- Le cloisonnement est automatique : un trait Eloquent (`BelongsToTenant`) filtre toutes les requêtes sur le `tenant_id` de l'utilisateur connecté. Le **super_admin** est le seul à traverser tous les tenants (il désigne sa cible via un paramètre `tenant_id`).
- Chaque tenant a un **forfait** (Starter 29 €, Pro 49 €, Business 99 €, Entreprise sur devis) dont dépendent les **options** activables (SMS, rapports avancés, export PDF, géolocalisation, accès API). Deux garde-fous distincts : les **permissions** disent QUI peut faire quoi, les **options** disent si le tenant a SOUSCRIT à la fonctionnalité.

### 1.3 Les trois rôles

| Rôle | Espace | Portée |
|---|---|---|
| **super_admin** | Web (`/dashboard`…) | Plateforme entière : tenants, forfaits, abonnements, facturation globale, audit, RGPD, paramètres techniques. Seul rôle sans `tenant_id`. |
| **tenant_admin** | Web (`/dashboard`…) + partie de la mobile app | Son entreprise : équipe, employés, bénéficiaires, pointages, paie, rapports, webhooks, paramètres, facturation de son abonnement. |
| **employee** | **Application mobile** | Son compte et ses propres pointages : pointer arrivée/départ, consulter sa feuille de temps mensuelle, gérer son profil. |

> Note : le code de l'app mobile embarque aussi les espaces admin tenant et super admin (routés par rôle), mais l'espace cible de l'app est l'**employé de terrain** — c'est cet espace qui est détaillé en section 4.

### 1.4 Architecture technique (résumé)

| Couche | Technologie | Rôle |
|---|---|---|
| API | Laravel 13 / PHP 8.3, JWT + refresh tokens, MySQL | Toute la logique métier, multi-tenancy, permissions, options |
| Web | React 19 + TanStack Start, Tailwind 4 (design system « Karibu Dagoni ») | Espaces super admin et tenant admin |
| Mobile | Flutter 3 (Riverpod, go_router, SQLite, flutter_map) | Espace employé (terrain), Android + Web |

Fuseau horaire métier : **Indian/Mayotte (UTC+3)**, fixé côté serveur — volontairement indépendant du fuseau du téléphone de l'employé.

---

## 2. Espace SUPER ADMIN — pilotage de la plateforme

Accès : client web, rôle `super_admin` (les mêmes écrans existent dans l'app mobile). Séparation des espaces faite côté client par le rôle, et réellement garantie par l'API (`/admin/*`).

### 2.1 Tableau de bord plateforme

- **Fonctionnalités** : 4 KPI (entreprises clientes total + nouvelles du mois, abonnements actifs + taux d'activation, forfaits disponibles, **MRR** + croissance), graphique « Revenu récurrent mensuel », donut du portefeuille (actives / en essai / suspendues), liste des dernières entreprises avec forfait et date de renouvellement, barres des forfaits les plus souscrits, **export CSV** du rapport.
- **Principe** : agrégation des données de tous les tenants en lecture seule. Le MRR (Monthly Recurring Revenue) est la métrique directrice du pilotage commercial : il est calculé à partir des abonnements actifs et de leurs forfaits, avec historique et taux de croissance.

### 2.2 Gestion des entreprises (tenants)

- **Fonctionnalités** : liste avec recherche, filtres par statut, export CSV ; KPI total/actives/inactives. **Création** (modal) : nom, SIRET (14 chiffres), adresse, code tenant, forfait, date d'expiration, statut, **référent** (prénom, nom, e-mail, téléphone obligatoires) + bloc « Configuration paie » (logiciel cible, mode de gestion, horaires de nuit). **Modification** du détail (dont le référent, avec renvoi d'invitation si ses champs changent). **Suspension / réactivation** en ligne.
- **Principe** : la création provisionne **en une transaction** le tenant ET le compte `tenant_admin` du référent — **sans mot de passe**. Le référent reçoit un code **OTP** par e-mail/SMS, se connecte, définit son mot de passe : aucun identifiant ne circule jamais en clair. La suspension est un *soft delete* (les données sont conservées et restaurables). À terme, un tenant supprimé est **anonymisé** 2 ans plus tard (RGPD, voir 2.8).

### 2.3 Impersonation (prise de contrôle)

- **Fonctionnalités** : depuis la fiche d'une entreprise, le super admin peut « devenir » le tenant_admin de ce tenant pour voir exactement ce que voit le client.
- **Principe** : émission d'un **jeton JWT dédié de 10 minutes**, tracé dans le journal d'audit (champ `impersonated_by`). Durée courte = diagnostic rapide du support sans compromettre le compte réel. (Présent dans l'API et l'app mobile ; non câblé dans le web.)

### 2.4 Forfaits et catalogue commercial

- **Fonctionnalités** : cartes des forfaits (prix/mois, « Sur devis » si 0 €, limites employés/administrateurs/bénéficiaires, nombre d'entreprises actives, badge populaire) ; **créer / modifier / supprimer** un forfait (nom, prix, limites, description) ; matrice comparative des fonctionnalités ; export CSV ; gestion des **options attachées à chaque forfait**.
- **Principe** : catalogue piloté par l'API (`/plans`). Grille par défaut : Starter 29 € (pdf_export), Pro 49 € (+ advanced_reports, geolocation), Business 99 € (+ sms), Entreprise sur devis (+ api_access). Les options sont le mécanisme de monétisation modulaire : une fonctionnalité technique n'est disponible pour un tenant que si son forfait l'inclut (middleware `option:slug`, sinon `OPTION_NOT_AVAILABLE`).

### 2.5 Abonnements

- **Fonctionnalités** : KPI et tableau des souscriptions (entreprise, forfait, statut Actif/En attente/Suspendu, prochain renouvellement) ; création/modification ; filtres (suspendus) ; export de la facturation ; pilotage **par tenant** : changer de forfait, renouveler, suspendre, réactiver ; liste des abonnements arrivant à échéance (`expiring`).
- **Principe** : un abonnement lie un tenant à un forfait avec un statut de cycle de vie (`active | suspended | expired | terminated`). Le pilotage par tenant est privilégié au CRUD brut : c'est le centre de commande du revenu récurrent.

### 2.6 Facturation globale

- **Fonctionnalités** : émission, modification, suppression de factures et de leurs lignes (montants HT/TTC) ; passage d'une facture en **impayé** (`overdue`).
- **Principe** : côté plateforme, le super admin émet les factures de ses clients ; côté tenant, le client ne peut que consulter ses factures et les **payer** (`POST /invoices/{id}/pay` → statut `paid`). Chaque transition émet un webhook (`invoice.paid`, `invoice.overdue`) pour intégrer la compta externe.

### 2.7 Analytics

- **Fonctionnalités** : `MRR`, `ARR`, MRR moyen par tenant, historique et croissance ; répartition du portefeuille par forfait (parts, MRR par forfait).
- **Principe** : indicateurs calculés à la volée depuis les abonnements actifs — alimentent la prise de décision commerciale (quel forfait pousse, où concentrer les relances d'échéances).

### 2.8 RGPD et cycle de vie des données

- **Fonctionnalités** : liste et traitement des **demandes d'accès/effacement** (types `export | deletion`, statuts `pending | in_progress | processed | rejected`) ; téléchargement de l'export JSON du demandeur ; **anonymisation manuelle** d'un tenant ; anonymisation planifiée.
- **Principe** : deux mécanismes distincts. (1) Les **demandes utilisateur** sont traitées par un job asynchrone (`ProcessGdprRequestJob`) : export structuré ou anonymisation du compte. (2) Les **tenants supprimés** sont anonymisés automatiquement **2 ans** après leur suppression (commande planifiée mensuelle) : comptes, bénéficiaires et noms de pointages sont anonymisés, les **pièces comptables sont conservées** (obligation légale), l'opération est idempotente.

### 2.9 Journal d'audit

- **Fonctionnalités** : tableau paginé côté serveur (25/page) : horodatage, action (badges colorés par catégorie : authentification, abonnements, tenants, plateforme, RGPD), acteur (ou « Système »), cible, IP ; filtres par action, type de cible, plage de dates ; **détail en modal** (dont « impersonné par »).
- **Principe** : journal **en ajout seul** (aucune modification/suppression possible), écrit par un service central (`AuditLogger`) à chaque action sensible : connexions réussies/échouées, OTP, changements de mot de passe, changements d'abonnement, impersonation, anonymisation. L'audit est la source de vérité en cas de litige.

### 2.10 Paramètres plateforme

- **Fonctionnalités** : configuration **SMTP** complète (hôte, port, sécurité, identifiants chiffrés, expéditeur) avec **test d'envoi** ; **mode OTP** (`stub | twilio | email`) ; credentials **Twilio** (chiffrés) ; coordonnées de contact. Un sous-ensemble est public (`GET /admin/settings/public` : mode OTP, coordonnées — lu par les pages de connexion et l'app mobile).
- **Principe** : tous les paramètres sensibles sont **chiffrés en base** (casts chiffrés d'un modèle `PlatformSetting` à ligne unique). Le mode OTP pilote le canal d'envoi des codes : stub (logs locaux, dev), e-mail (défaut), Twilio (SMS, comptes sans adresse routable). Aucun credential ne transite par le front.

### 2.11 Rôles et permissions (lecture seule)

- **Fonctionnalités** : consultation des rôles et de la matrice des ~40 permissions (module, ressource, portée).
- **Principe** : la matrice des permissions est une **source de vérité figée** seedée en base (`PermissionMatrixSeeder`, mise en cache), non éditable par l'API : les droits sont versionnés avec le code. Trois portées : `full` (tout le tenant), `own_account` (son compte), `public` (sans auth).

---

## 3. Espace TENANT ADMIN — gestion de son entreprise

Accès : client web (rôle `tenant_admin`) ; une partie existe aussi dans l'app mobile (dashboard, pointages, employés, bénéficiaires, rapports, paramètres). Toutes les routes sont préfixées `/tenant/*` et cloisonnées par `tenant_id`.

### 3.1 Tableau de bord tenant

- **Fonctionnalités** : 4 KPI (heures pointées du mois, interventions réalisées/prévues + taux, équipe active, anomalies ouvertes), graphiques (heures de la semaine, répartition des statuts de pointage, réalisé vs prévu), « Équipe sur le terrain » en temps réel, derniers pointages, export CSV.
- **Principe** : vue opérationnelle du jour/le mois pour le responsable : où en est la production de soins aujourd'hui, et y a-t-il des anomalies **ouvertes** à traiter — le KPI ne compte que les missions du mois ayant au moins une anomalie non traitée, il redescend donc à zéro quand tout est traité. Source : `GET /tenant/dashboard`.

### 3.2 Équipe de gestion et employés

- **Fonctionnalités** : deux listes distinctes — **Équipe** (comptes `tenant_admin`) et **Employés** (rôle `employee`). Recherche + filtres par statut (actifs / inactifs / invitations). **Création/modification** : identité (prénom, nom, téléphone format international, e-mail), rôle, et **bloc « Configuration paie »** : matricule (`payroll_number`), type de contrat (temps plein/partiel), **quota d'heures** + période (hebdo/mensuel — base de calcul des heures complémentaires/supplémentaires), établissement, et **heure de début standard** (optionnelle — prime sur celle du tenant pour mesurer le retard : horaires décalés, nuit). **Désactivation** (le compte devient inactif, les pointages sont conservés) et **suppression définitive**.
- **Principe** : la création se fait **sans mot de passe** : le nouveau membre reçoit un code OTP (e-mail/SMS), se connecte, définit son mot de passe au premier passage (politique : 12 caractères min pour un admin, 10 pour un employé). Les champs paie sont saisis **une seule fois à la création du compte** car ils servent directement au moteur de ventilation (le quota détermine la frontière H_COMP/H_SUP). Un compte ne peut pas se supprimer lui-même ; la désactivation émet un webhook `employee.deactivated`.

### 3.3 Bénéficiaires

- **Fonctionnalités** : CRUD (nom, prénom, téléphone, adresse, notes 2000 car.) avec recherche et filtres ; désactivation/réactivation ; gestion de la **signature de référence**.
- **Principe** : le bénéficiaire est la personne suivie à domicile — la « ressource » du pointage. La liste est accessible à **tous les rôles** (l'employé la consulte sur mobile pour choisir qui il visite). La **signature de référence** peut être collectée sur le terrain par n'importe quel utilisateur authentifié (`PUT …/signature`) : elle sert de base de comparaison documentaire. Aucune suppression en UI web (elle existe dans l'API) : on désactive pour préserver l'historique.

### 3.4 Pointages

- **Fonctionnalités** : liste de tous les pointages du tenant avec filtres (dates, employé, bénéficiaire, statut lu de l'API : Complet / En cours / Anomalie / Non commencé), **export CSV**, **détail en tiroir latéral** : résumé, horaires, **anomalies (type, message, statut de traitement) avec actions « Résoudre » et « Justifier »** — la justification exige une note, la résolution laisse une trace facultative, carte OpenStreetMap avec position GPS, photos d'arrivée/départ, signatures. La même carte d'anomalies, avec les mêmes actions, existe dans l'app mobile (espace admin). Côté API : correction des pointages et gestion complète des anomalies (`/pointages/{id}/anomalies`, résolution par `POST .../resolve`, filtre par statut).
- **Principe** : la **saisie** des pointages se fait sur le terrain (mobile) — le web est l'outil de **supervision et de traitement**. Les anomalies sont détectées par un moteur déclaratif (`AnomalyDetector`, classe pure) complété de constats de situation côté service — **huit types** : `late_arrival` (vs heure de début + seuil de retard, l'heure de début pouvant être surchargée par employé), `missing_signature` (si exigé par les paramètres), `imprecise_geolocation` (précision > 200 m si géoloc exigée), `implausible_geolocation` (coordonnées fournies mais hors de Mayotte — le (0,0) des capteurs inclus), `abnormal_duration` (< seuil tenant `min_duration_minutes`, défaut 60), `missing_departure` (balayage planifié), `overlapping_mission` (deux missions de l'employé dont les intervalles se croisent) et `closed_period_modification` (correction d'un pointage d'un mois clôturé en paie — constat d'audit). **Une anomalie ne refuse jamais le pointage** ; elle naît `open`, puis est **résolue** (le fait est corrigé) ou **justifiée** (le gestionnaire tranche, note obligatoire) — dernière anomalie ouverte traitée, le statut du pointage redevient `completed`/`in_progress`. Toute **correction d'un pointage rejoue la détection** : les constats automatiques devenus inapplicables sont levés (note système « Levée par correction »), ceux résolus mais toujours détectés sont rouverts, et une justification humaine n'est jamais écrasée. Enfin, le retard d'une arrivée synchronisée tardivement hors-ligne est jugé sur l'heure affichée au pointage (`arrival_captured_*`), retenue uniquement si elle tombe le jour civil de la réception — l'heure officielle reste l'horodatage serveur. Le balayage quotidien (21h30 UTC, fin de journée à Mayotte) repasse en revue les missions ouvertes de la veille, par lots, et est rejouable sans doublon (index unique pointage × type).

### 3.5 Paie — du pointage au fichier du logiciel de paie

Cœur métier du back-office. Pipeline complet en 7 onglets :

| Module | Fonctionnalités | Principe |
|---|---|---|
| **Rubriques** | CRUD des codes de paie (code, libellé, type) | Catalogue canonique du tenant : `H_NORM, H_NUIT, H_DIM, H_FERIE, H_COMP, H_SUP, H_DEPLAC, IK, H_ASTREINTE, ABS_*`. C'est le vocabulaire de paie partagé par tous les exports. |
| **Mappings** | Correspondance rubrique → code du logiciel cible, par logiciel (générique/Sage 100/Silae) | Couche d'indirection qui rend l'export indépendant du logiciel : changer de logiciel de paie = changer le mapping, pas les données. |
| **Dossiers de paie** | CRUD des entités juridiques (numéro, établissements) avec pièces jointes | Rattache les employés à des établissements réels ; les fichiers (pdf/csv/xlsx) restent attachés au dossier. |
| **Ventilation** | Choix période + employé → **Aperçu** (sans écriture) puis **« Générer les lignes »** (fige en base) | Moteur `AllocationEngine` (fonction pure, déterministe) : découpage **minute par minute**, partition exclusive **férié > dimanche > nuit (21h–6h paramétrable) > normale** ; quota hebdo/mensuel (H_COMP jusqu'au quota, H_SUP au-delà) ; vacations à cheval sur deux mois rattachées calendairement ; `H_DEPLAC` entre deux interventions distantes de < 60 min ; garde-fou vacation > 16 h (inversion arrivée/départ probable). L'aperçu permet de valider avant d'écrire ; la génération est **idempotente** (unicité tenant+employé+période+code). |
| **Lignes de paie** | Lignes figées : filtres, **ajout manuel, modification, suppression** (quantité en minutes) | Une fois la ventilation figée, le gestionnaire ajuste au cas par cas (absences, indemnités, régularisations) avant export. |
| **Profils d'export** | CRUD (nom, format csv/fixed_width/xlsx, encodage, séparateur, décimales, en-tête, mapping de colonnes) ; création assistée depuis des **gabarits** | Le profil décrit le « dialecte » du fichier attendu par le logiciel cible ; les gabarits prêts à l'emploi (CSV générique, Sage 100 largeur fixe, Silae XLSX) accélèrent la mise en route. |
| **Export** | Période + profil → génération → fichier retourné en **base64** avec avertissements → téléchargement | L'export ne fait que **projeter les lignes figées à travers le mapping + le profil** : le fichier sortant est directement importable dans le logiciel de paie. Webhook `export.ready`. |

- **Périodes** : le cycle est clôturé par la **fermeture de période** (`Y-m`, statut `open | closed`) : la fermeture fige le mois (`closed_at`) et émet `period.closed`. Séquence type d'un mois : aperçu → génération → ajustements manuels → export → clôture.

### 3.6 Rapports

- **Fonctionnalités** : **rapport mensuel PDF** à la volée (statistiques globales, par employé, retards, heures hebdo — option `pdf_export`) ; **rapports personnalisés** sur plage libre (dates, sélection d'employés, format PDF/XLSX, inclusion signatures/statistiques — option `advanced_reports`) traités par **job asynchrone** avec suivi de statut et téléchargement authentifié.
- **Principe** : deux régimes selon le coût — le mensuel est instantané (Dompdf), le personnalisé est asynchrone (file d'attente + `report_jobs`) car il peut agréger beaucoup de données. Rétention courte des fichiers (purge horaire) : les rapports portent des **signatures et des noms de bénéficiaires** → minimisation des données sensibles au repos.

### 3.7 Facturation de son abonnement

- **Fonctionnalités** : consultation de la liste et du détail de ses factures (lignes, montants HT/TTC, statuts `pending | paid | cancelled | overdue`) ; **paiement** d'une facture (`POST /invoices/{id}/pay`).
- **Principe** : le tenant est un client de la plateforme. Il voit uniquement ses propres factures (le super_admin, toutes). Le paiement est enregistré par l'API (intégration de passerelle de paiement prévue — permission `checkout.fake.use` de paiement simulé présente dans la matrice sans route correspondante à ce jour).

### 3.8 Webhooks sortants

- **Fonctionnalités** (web, **tenant_admin uniquement** — le super_admin n'y a pas accès) : CRUD d'abonnements à des événements (URL avec validation contre le réseau interne, secret HMAC régénérable, filtre par événements) ; **journal de livraison** (`pending | success | failed`).
- **Principe** : la plateforme **pousse** les événements métier vers les systèmes du tenant (compta, RH, supervision) plutôt que de les faire interroger. Livraison asynchrone (`DeliverWebhookJob`) avec signature HMAC pour authentifier l'appelant. 12 événements émis : `pointage.arrival`, `pointage.departure`, `invoice.paid`, `invoice.overdue`, `employee.invited`, `employee.deactivated`, `tenant.created/updated/cancelled/restored/anonymized`, `period.closed`, `export.ready`.

### 3.9 Paramètres de l'entreprise

- **Fonctionnalités** : identité (nom, SIRET, adresse, e-mail, téléphone, fuseau horaire) ; exigences de pointage : **signature obligatoire**, **géolocalisation obligatoire**, **heure de début standard** + **seuil de retard** (minutes) + **durée minimale d'une mission** (minutes) — ces cinq paramètres pilotent directement la détection d'anomalies ; notifications SMS ; paramètres paie (logiciel cible, mode de gestion, horaires de nuit, profil d'export par défaut) ; **logo** (upload base64) ; **clé API publique** (générée une seule fois en clair, seul le hash est conservé) pour intégrations tierces ; **options désactivables** (le tenant peut retirer des options comprises dans son forfait) ; consultation de son abonnement courant.
- **Principe** : un formulaire unique alimenté par `GET /tenant/settings`. Le forfait, le statut et le MRR restent **côté plateforme** : le tenant administre son exploitation, pas son contrat commercial. La clé API matérialise la frontière d'intégration : accès par permission `api.v1.access` + option `api_access` (les routes `/v1/*` publiques sont prévues, non implémentées dans ce backend).

---

## 4. Espace EMPLOYÉ — application mobile (Flutter)

Accès : app mobile (Android/Web), rôle `employee`. C'est l'outil de terrain : tout est pensé pour un usage à une main, en déplacement, sur des réseaux dégradés, avec l'heure de Mayotte comme référence unique. Shell à 3 onglets : **Accueil / Feuille / Profil**.

### 4.1 Connexion

- **Fonctionnalités** : deux flux commutables — **mot de passe** (e-mail + mot de passe) et **OTP** (identifiant e-mail ou téléphone → code à 6 chiffres → connexion), destiné à la première connexion, aux codes d'invitation et au « mot de passe oublié ». Détails soignés : cooldown de renvoi 30 s, champ vidé sur code faux, verrouillage après trop d'essais, bascule identifiant e-mail ↔ numéro, toggle thème clair/sombre sur l'écran.
- **Principe** : **double parcours émettant exactement le même jeton** — l'API ne fait pas de différence fonctionnelle entre les deux. L'OTP part par **e-mail** (canal principal) ou **SMS** (comptes sans adresse routable) selon le mode configuré par la plateforme ; le mode est lu publiquement (`GET /admin/settings/public`) avant même de se connecter. Anti-énumération : la réponse est identique que le compte existe ou non. Code 6 chiffres, **5 min de validité, 5 tentatives max**, stocké haché en cache côté serveur. Identifiant historique : le **téléphone** reste accepté en legacy.

### 4.2 Onboarding (invitation / réinitialisation)

- **Fonctionnalités** : déclenché automatiquement si le compte est en statut `invited` ou `password_reset_required`. Invitation complète en 2 étapes (stepper) : (1) prénom/nom + mot de passe (min 8, confirmé) ; (2) **signature de référence tracée au doigt** + **case de consentement RGPD obligatoire**. Variante simple pour la seule réinitialisation de mot de passe.
- **Principe** : l'ordre des opérations est contraignant — `PATCH /auth/profile` (identité + signature digitalisée), puis `PUT /gdpr/consent`, puis **en dernier** `POST /auth/change-password` : celui-ci **révoque toutes les sessions** et fournit le nouveau couple de jetons. Un compte invité ne peut rien faire d'autre avant d'avoir terminé.

### 4.3 Accueil et statut du jour

- **Fonctionnalités** : salutation personnalisée ; **carte « Statut du jour »** (badge : Prêt à pointer / En cours / Terminé / Anomalie, avec heures d'arrivée/départ du jour, bouton Actualiser) ; **gros bouton circulaire « Pointer »** (180 px) qui mène directement à l'arrivée ou au départ selon le statut ; raccourci « Voir ma feuille de suivi » ; bandeaux contextuels : **« N'oubliez pas de pointer votre départ ! »** (si arrivée sans départ et heure ≥ 17 h, avec bouton « Pointer maintenant ») et **bandeau rouge d'échec de synchro** (pointages définitivement refusés par le serveur, avec consigne de ressaisie) ; pastille d'état de synchronisation dans l'en-tête.
- **Principe** : l'accueil répond à la seule question qui compte sur le terrain — *« où j'en suis aujourd'hui ? »* — en un coup d'œil, avec une cible tactile généreuse pour gants/usage hâtif. Le bouton unique supprime toute ambiguïté : l'app sait si l'employé doit arriver ou partir.

### 4.4 Pointage d'arrivée

- **Fonctionnalités** (écran dédié) :
  1. **Localisation** : permission GPS, position courante (timeout 5 s) ; en cas d'échec, **position de repli Mamoudzou** (-12,78 ; 45,22) avec avertissement. **Recherche d'adresse** en autocomplete via l'API publique `api-adresse.data.gouv.fr` (base d'adresses nationales, biaisée sur Mayotte), bouton « Utiliser ma position ». Carte `flutter_map` avec rayon de précision GPS ; si l'option tenant `geolocation` est désactivée, simple mention « Position enregistrée ».
  2. **Heure et date** pré-remplies avec l'**heure civile de Mayotte** (indépendante du fuseau du téléphone) ; date bornée J-30 / J+1. Ces deux valeurs affichées sont transmises en métadonnée (`arrival_captured_time` / `arrival_captured_date`), figées au moment de la validation — y compris dans la file hors-ligne, qui les rejoue telles quelles.
  3. **Bénéficiaire** (optionnel) : liste des bénéficiaires actifs du tenant.
  4. **Photo** : appareil photo (1280×960, qualité 70) convertie en base64 — **réservée à l'arrivée**.
  5. **Signature de l'employé** : pad tactile exporté en PNG base64.
  6. **Validation** → `POST /pointages/arrival`.
- **Principe** : preuve de présence multi-factorielle — **où** (GPS + adresse), **quand** (horodatage serveur), **qui** (signature employé), **pour qui** (bénéficiaire + sa signature nominative), **quoi** (photo du contexte). Les données lourdes (photo ≤ 2 Mo, signature ≤ 200 ko) passent en base64 avec plafonds adaptés aux réseaux de Mayotte. **L'heure officielle n'est jamais celle du téléphone** : le serveur horodate à la réception. L'écran transmet quand même l'heure affichée au pointage — métadonnée **non certifiée** que le serveur ne prend en compte que pour décider d'appliquer la règle de retard quand la synchronisation a traîné (et uniquement le jour civil de la réception) ; elle ne touche ni l'heure de paie ni l'horodatage officiel. Un seul pointage ouvert par employé/jour ; une journée terminée permet une nouvelle mission.

### 4.5 Pointage de départ

- **Fonctionnalités** : même écran, **sans la photo** ; validation → `POST /pointages/departure`.
- **Principe** : le serveur **retrouve tout seul la mission ouverte** de l'employé (pas d'identifiant à saisir) — une session = une arrivée puis un départ. Les erreurs `NO_OPEN_POINTAGE` / `POINTAGE_ALREADY_CLOSED` (409) couvrent les cas de double saisie. La durée est calculée par la base, pas par le client.

### 4.6 Mode hors ligne et synchronisation

- **Fonctionnalités** : si le réseau est absent au moment du pointage, la mission est enregistrée **localement** (SQLite, identifiant provisoire `local-<millis>`, statut `pending`) dans une file d'attente. Au retour du réseau (`connectivity_plus`), un **moteur de synchro** vide la file **dans l'ordre** : une arrivée avant son départ, et l'identifiant serveur du départ est réécrit dès que l'arrivée est acceptée. Erreur réseau → pause en préservant l'ordre ; erreur applicative → **3 tentatives puis archivage en échec**, signalé par le bandeau rouge « n'entreront pas en paie, ressaisissez la mission ».
- **Principe** : **le terrain ne s'arrête jamais** — la mission réelle prime sur la connectivité. Les données de référence (employés, bénéficiaires) sont aussi cachées localement. La file ordonnée garantit la cohérence des couples arrivée/départ ; le payload figé au moment du pointage — dont l'heure capturée — est rejoué tel quel à la synchro, sans rien recalculer ; l'archivage après 3 échecs évite une file bloquée par une donnée invalide tout en signalant explicitement la perte à l'utilisateur.

### 4.7 Feuille de suivi mensuelle

- **Fonctionnalités** : 4 KPI (jours travaillés, absences calculées vs jours ouvrés lun-ven, total d'heures, moyenne/jour), **calendrier mensuel** des pointages, tableau Date/Arrivée/Départ/Durée + ligne Total. Source : `GET /pointages/mine?month=` (le serveur ne renvoie pas les lourds base64 en liste).
- **Principe** : transparence salariale de base — l'employé voit exactement ce que la plateforme a enregistré pour lui avant que cela ne parte en paie. Le mois civil courant est le périmètre par défaut ; le cache local SQLite sert d'abord, l'API en rafraîchit.

### 4.8 Signature et envoi de la feuille de temps

- **Fonctionnalités** : depuis la feuille, « Signer la feuille de temps » → récapitulatif (total du mois) → « Confirmer et envoyer » → **demande de rapport PDF mensuel** de sa propre production (`POST /tenant/reports`, job asynchrone) → écran de confirmation « La feuille de temps a été signée et envoyée ».
- **Principe** : l'envoi de la feuille est un **acte formel de validation** mensuel par l'employé de ses propres heures — il déclenche la génération d'un document PDF horodaté avec statistiques et signatures. (Écart actuel : le pad de signature a été retiré de cet écran — la « signature » est matérialisée par l'appel authentifié.)

### 4.9 Profil et sécurité de session

- **Fonctionnalités** : avatar, nom, téléphone, badge de rôle ; **édition prénom/nom** ; **changement de mot de passe** (actuel + nouveau + confirmation, min 8 caractères) ; **déconnexion** avec boîte de confirmation. Sécurité transverse : **verrou de session après 30 min d'inactivité** (toute interaction tactile compte comme activité), rafraîchissement proactif du jeton à 50 min, purge locale complète à la déconnexion.
- **Principe** : auto-service strictement borné — l'e-mail et le téléphone ne sont **pas** modifiables depuis le profil (changement d'e-mail = workflow dédié en deux temps avec code de vérification envoyé à la nouvelle adresse + alerte à l'ancienne). Le changement de mot de passe **révoque toutes les sessions** (partout, tous appareils) et persiste le nouveau couple de jetons. Les jetons : accès 60 min + refresh 30 jours avec **rotation à chaque usage**, `device_id` suivi — la gestion des appareils connectés existe côté API (`/auth/sessions`).

---

## 5. Fonctions transversales

### 5.1 Sécurité

- JWT maison (accès 60 min non stocké côté serveur) + refresh token 30 jours **stocké haché** en base, rotation à chaque usage.
- Double limitation de débit : globale + par route sensible (login 10/min, OTP 5/min…), **429 calculé par utilisateur authentifié plutôt que par IP** (plusieurs tenants peuvent partager une IP à Mayotte).
- Rotation de mot de passe imposée (`password_reset_required`) avant tout accès API quand la plateforme l'exige.
- Headers/réponses uniformisés : enveloppe `data`/`error` avec `code`, erreurs JSON cohérentes.

### 5.2 Notifications

- **E-mails transactionnels** : OTP, changement d'e-mail (code + alerte), test SMTP. Canal principal.
- **SMS** : contrat `SmsSender` avec 3 modes (stub logs / Twilio / e-mail de secours) — pour les comptes dont l'adresse n'est pas routable.
- **Push** : le `fcm_token` est stocké sur le profil (`PATCH /auth/profile`) pour les clients, mais **aucun envoi push n'est implémenté** ni dans le backend ni dans les apps (prévu).

### 5.3 RGPD côté utilisateur

- Consentement explicite (`PUT /gdpr/consent`, tout rôle) : horodaté, adresse IP, révocable.
- Chaque utilisateur peut demander l'accès à ses données ou leur effacement ; les demandes sont traitées par job asynchme (export JSON téléchargeable / anonymisation).

### 5.4 Tâches planifiées (commandes console)

| Commande | Calendrier | Rôle |
|---|---|---|
| `pointages:scan-anomalies` | Quotidien 21:30 UTC (fin de journée à Mayotte) | Bascule en anomalie (`missing_departure`) les missions restées ouvertes, par lots, tous tenants ; `--date=AAAA-MM-JJ` rejoue un jour donné (format validé) |
| `reports:purge` | Horaire | Purge les rapports (données sensibles : signatures, noms de bénéficiaires) |
| `tenants:anonymize-trashed --days 730` | Mensuel le 1er à 03:00 | Anonymisation RGPD des tenants supprimés depuis 2 ans |

### 5.5 Journal d'audit (tous rôles)

Toute action sensible (login, OTP, changement de mot de passe, impersonation, modifications d'abonnement/tenant, RGPD) est écrite en ajout seul avec acteur, rôle, tenant, cible, IP. Lecture réservée au super_admin.

---

## 6. Matrice synthétique — qui fait quoi

| Fonctionnalité | Super Admin | Tenant Admin | Employé (mobile) |
|---|:---:|:---:|:---:|
| Dashboard & analytics plateforme (MRR) | ✔ | — | — |
| Gestion tenants (création, suspension, impersonation, anonymisation) | ✔ | — | — |
| Forfaits, options, abonnements (pilotage) | ✔ | — | — |
| Facturation globale (émission, impayés) | ✔ | — | — |
| Journal d'audit, paramètres plateforme, demandes RGPD | ✔ | — | — |
| Dashboard d'exploitation (son entreprise) | (✔ impersonné) | ✔ | — |
| Équipe & employés (CRUD + champs paie + invitations) | ✔ | ✔ | — |
| Bénéficiaires (CRUD) | ✔ | ✔ | lecture |
| Pointages : saisie terrain (arrivée/départ) | — | — | ✔ |
| Pointages : consultation, correction, anomalies | ✔ | ✔ | ses fiches |
| Paie : ventilation, lignes, profils, exports | ✔ | ✔ | — |
| Rapports PDF/XLSX | ✔ | ✔ | sa feuille mensuelle |
| Factures de son abonnement (consultation, paiement) | — | ✔ | — |
| Webhooks sortants | — | ✔ | — |
| Paramètres entreprise (logo, clé API, exigences de pointage) | ✔ | ✔ | — |
| Profil, mot de passe, sessions, consentement RGPD | ✔ | ✔ | ✔ |

---

## 7. Écarts et points de vigilance relevés

1. **Surface API > surface UI** : plusieurs capacités du backend n'ont pas (encore) d'écran : paiement de factures et webhooks côté web, invitations dédiées, gestion des sessions/appareils, changement d'e-mail, CRUD/correction de pointages côté web, périodes de paie, routes publiques `/v1/*` par clé API (prévues, non implémentées).
2. **Boutons factices identifiés** (notice locale sans appel API) : suspension d'abonnement en ligne, « Changer forfait »/« Renouveler » dans la fiche entreprise, désactivation d'employé, suppression dans l'équipe web.
3. **App mobile** : embarque aussi les espaces admin tenant et super admin (y compris l'impersonation) ; pas de notifications push, pas de biométrie (l'icône empreinte du bouton « Pointer » est décorative), pas de demandes de congés/planning/paie consultable — fonctionnalités inexistantes dans le code.
4. **Écrans orphelins** : capture de la signature de référence d'un bénéficiaire (`BeneficiaireSignatureScreen`) non routée ; le pad de signature de l'écran « Signer la feuille » retiré.
5. **Données de démo** : seeding par défaut sans tenant de démonstration (rôles + catalogue + compte ops uniquement) ; un `DemoSeeder` opt-in (− voir issue #1) peuple une vitrine réaliste. Les anciens noms du template (« Lagon Care », `lagoncare.fr`) ont été renommés « Karibu Dagoni » partout (comptes démo web inclus) ; seule la métaphore visuelle du lagon (Mayotte) subsiste comme description de la palette, sans nom de marque.
6. **Nommage** : ancien rôle `tenant_manager` fusionné dans `tenant_admin` (traces en docblocks).
7. **Détection d'anomalies (consolidée le 09/10/2026)** : huit constats paramétrables, traitement tracé (ouverte/résolue/justifiée) depuis le web et l'app mobile, re-détection rejouée à toute correction, statut du pointage recalculé, unicité garantie en base (index unique pointage × type), balayage par lots et rejouable. Vigilances résiduelles : les compteurs de retards des **rapports mensuels** restent calculés au niveau tenant (divergence possible avec les heures de début surchargées par employé) ; la levée d'un **chevauchement de missions** exige une correction de la mission qui porte le constat (la re-détection ne concilie que le pointage corrigé) ; le formulaire web des **paramètres** utilise encore des clés legacy pour le bloc identité (seul `min_duration_minutes` y est branché sur sa vraie clé API).

---

*Fiche générée le 08/10/2026 à partir de l'analyse du code source de `api-laravel`, `Karibu-client` et `mobile` ; actualisée le 09/10/2026 après consolidation du système d'anomalies. Comportements décrits = comportement effectif du code au moment de l'analyse.*

# Plan de traitement des dettes — Karibu V2

Établi le 15/11/2026 d'après la fiche fonctionnelle (§7) et l'analyse du code.
Portée : client web (`Karibu-client/`) et mobile (`mobile/`).

## Client web (`Karibu-client/`)

### P0 — Correctifs de fiabilité

1. **Fallback mock silencieux** (`src/api/hooks/safe-hooks.ts`)
   - Tout échec API sert des données de démo en `status: "success"` avec seulement
     `isUsingFallback: true`. Un écran peut paraître fonctionnel sur des données fausses.
   - Plan : en production, état d'erreur explicite à la place du fallback ; les mocks
     ne restent servis que derrière `VITE_ENABLE_MOCK_AUTH=true`. Bannière visible
     quand `isUsingFallback`.
2. **Boutons factices** (fiche §7.2)
   - Suspension d'abonnement en ligne, « Changer forfait »/« Renouveler » (fiche
     entreprise), désactivation d'employé, suppression dans l'équipe.
   - Plan : brancher sur les mutations existantes (`src/api/hooks/mutations.ts`) ;
     où l'API manque, retirer le bouton plutôt que garder une notice locale.

### P1 — Surfaces API sans UI

3. Écrans manquants, par valeur métier :
   - Paiement d'une facture (`POST /invoices/{id}/pay`) ;
   - Webhooks sortants (CRUD + journal de livraison) ;
   - Correction/CRUD de pointages côté web et périodes de paie (fermeture) ;
   - Puis : invitations, gestion des sessions/appareils, changement d'e-mail.
4. Formulaire paramètres : rebrancher le bloc identité sur les vraies clés
   `GET/PATCH /tenant/settings` (clés legacy actuelles, fiche §7.7).

### P2 — Finitions

5. ~~Données héritées du template (« Lagon Care ») → harmoniser en « Karibu Dagoni »~~ — **fait** : renommage complet (comptes démo, design system web/mobile, docs) ; la métaphore du lagon reste une description visuelle documentée dans `FICHE_IDENTITE_VISUELLE.md`.
6. Compteurs de retards des rapports mensuels alignés sur l'heure de début par
   employé (correctif API + revue UI).

## Mobile (`mobile/`)

### P0 — Tests

1. **Golden tests en échec** : `test/failures/` contient 4 échecs (gallery et
   login, dark et light). Plan : `flutter test`, régénérer les goldens si l'écart
   est voulu (thème), sinon corriger le code. Puis ajouter `flutter test` au job
   CI mobile (aujourd'hui limité à `analyze`).

### P1 — Cohérence et fonctionnalités

2. ~~Écran orphelin `BeneficiaireSignatureScreen`~~ — **fait** (phase 2) : route
   `/admin/beneficiaires/:id/signature` + bouton sur la carte bénéficiaire.
3. Notifications push — **cadré** (voir `CADRAGE_PUSH` ci-dessous) : le
   `fcm_token` est stocké côté API mais aucun envoi n'existe backend ni mobile.
4. Signature de la feuille de temps : rétablir le pad ou officialiser le flux
   actuel (appel authentifié) dans la fiche et l'UI.

### P2 — Périmètre nouveau ou cosmétique

5. Icône empreinte décorative sur le bouton « Pointer » : implémenter `local_auth`
   ou retirer l'icône.
6. Congés / planning / paie consultable : fonctionnalités inexistantes — à
   spécifier (backend d'abord), pas de la dette au sens strict.

## Cadrage — notifications push (chantier transverse)

**Constat** : `fcm_token` stocké sur le profil utilisateur (`PATCH /auth/profile`)
côté API, mais aucun envoi push n'est implémenté ni dans le backend ni dans les
apps (fiche fonctionnelle §5.2, « prévu »).

**Périmètre proposé** :
1. *Backend* : service `PushNotificationService` (contrat type `SmsSender`,
   3 modes : stub log / FCM HTTP v1 / désactivé), branché sur les événements
   métier existants : `missing_departure` (rappel 17 h), anomalie ouverte sur
   un pointage de l'employé.
2. *Mobile* : package `firebase_messaging`, enregistrement du token au login
   (et à chaque refresh FCM), permission iOS/Android, écran de réception en
   tête des 3 onglets.
3. *Données* : colonne `push_enabled` par utilisateur (opt-in), conservation
   du token à la déconnexion (mais invalidation côté serveur).

**Non-périmètre (v1)** : push riche (actions), topics transverses, Web Push.

## Séquencement

| Phase | Contenu | Critère de sortie |
|---|---|---|
| 1 | Web P0 (mocks + boutons) + mobile P0 (goldens) | ✅ fait — plus aucune donnée fausse possible en prod ; CI mobile complète |
| 2 | Web P1 (factures → webhooks → pointages/périodes → paramètres) + mobile P1 (écran orphelin, push cadré) | ✅ fait — parité UI/API sur le parcours tenant |
| 3 | P2 des deux côtés | Dette résiduelle = choix produit documentés |

# Karibu Dagoni — API Laravel

API de la plateforme Karibu Dagoni (gestion de l'aide à domicile à Mayotte :
pointages géolocalisés et signés, bénéficiaires, paie, facturation, abonnements).

- Client web : `../Karibu-client/` (React + TanStack Start)
- Application mobile : `../mobile/` (Flutter)
- Spécifications : `../FICHE_FONCTIONNELLE.md`, `../PLAN_DETTES.md`

## Prérequis

- PHP 8.3+ avec `pdo_mysql` (les migrations utilisent des expressions MySQL,
  ex. `timestampdiff` en colonne générée : SQLite ne suffit pas pour les tests)
- MySQL 8
- Composer 2

## Installation locale

```bash
cp .env.example .env
php artisan key:generate
php artisan migrate
php artisan db:seed          # rôles, catalogue des forfaits, compte ops uniquement
php artisan serve            # http://127.0.0.1:8000 (l'API répond sous /api)
```

Au premier démarrage, le compte opérateur `ops@karibu-dagoni.test` se connecte
par code OTP e-mail : il faut donc un transport e-mail réel avant la première
connexion (voir la checklist ci-dessous). En développement local,
`MAIL_MAILER=log` écrit les codes dans `storage/logs/laravel.log`.

## Données de démonstration (opt-in)

```bash
php artisan db:seed --class=DemoSeeder
```

Crée une entreprise cliente complète pour les démonstrations : référent avec mot
de passe de démonstration connu, employés avec configuration paie,
bénéficiaires, 2–3 semaines de pointages terminés, anomalies dans les trois
états (ouverte/résolue/justifiée), une période de paie ouverte, une facture
payée et une en attente. Le seeder est idempotent (rejouable) et refuse de
tourner en production (`APP_ENV=production`). Il n'est jamais appelé par
`DatabaseSeeder`.

Identifiants de démonstration (côté tenant) :

- Référent : `referent@demo.karibu-dagoni.test` / `DemoPassword123!`
- Employés (connexion OTP par e-mail ou téléphone, sans mot de passe) :
  `fatima.mbae@demo.karibu-dagoni.test`, `ibrahim.abdou@demo.karibu-dagoni.test`,
  `sitti.halima@demo.karibu-dagoni.test`

## Tests

```bash
php artisan test
# Base dédiée requise (voir phpunit.xml : karibu_dagoni_test, utilisateur
# renseigné par DB_USERNAME/DB_PASSWORD, comme en CI).
```

## Variables d'environnement (production)

| Variable | Rôle |
|---|---|
| `APP_URL` | URL publique de l'API (génération des liens) |
| `MAIL_MAILER` | `smtp` en production (jamais `log` : les OTP ne partiraient pas) |
| `MAIL_HOST`, `MAIL_PORT`, `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_SCHEME` | Serveur SMTP |
| `MAIL_FROM_ADDRESS`, `MAIL_FROM_NAME` | Expéditeur (défaut `no-reply@karibu-dagoni.yt`) |
| `CORS_ALLOWED_ORIGINS` | Origines du backoffice web, séparées par des virgules |
| `TRUSTED_PROXIES` | `*` derrière le reverse proxy seul chemin d'accès, sinon IP/CIDR du proxy |
| `QUEUE_CONNECTION` | `database` (ou redis) : les rapports et webhooks sont traités par le worker |
| `WEBHOOKS_ALLOW_HTTP` | `false` en production (HTTPS imposé pour les webhooks sortants) |

Le compte SMTP peut aussi être enregistré en base depuis l'écran
« Serveur email » du backoffice (`/plateforme`) : il prime alors sur
l'environnement. Un expéditeur factice (`example.…`) ou un transport
« log/array » **sans** SMTP enregistré fait échouer le démarrage en production
(`ProductionMailGuard`) plutôt que de laisser la plateforme tourner sans
pouvoir envoyer les codes de connexion.

## Checklist de mise en production

1. `.env` : `APP_ENV=production`, `APP_DEBUG=false`, `APP_KEY` générée,
   `APP_URL` publique.
2. E-mail : `MAIL_MAILER=smtp` + `MAIL_HOST/PORT/USERNAME/PASSWORD` +
   `MAIL_FROM_ADDRESS` sur le domaine de la plateforme — **avant** la première
   connexion OTP. Alternative ou complément : compte SMTP dans
   `/plateforme`, puis bouton « envoyer un e-mail de test ».
3. `CORS_ALLOWED_ORIGINS` limité aux origines réelles du backoffice ;
   `TRUSTED_PROXIES` réglé sur le reverse proxy exposant l'API.
4. Base : `php artisan migrate --force`, puis `php artisan db:seed`
   (ne pas lancer `DemoSeeder`).
5. Worker de files : `php artisan queue:work` supervisé (systemd/supervisor),
   indispensable pour les rapports de pointages et la livraison des webhooks.
6. Scheduler : cron `* * * * * php artisan schedule:run` — il porte
   `reports:purge` (horaire), `pointages:scan-anomalies` (quotidien 21 h 30,
   balayage des missions ouvertes) et `tenants:anonymize-trashed` (mensuel,
   anonymisation RGPD des anciens clients).
7. Stockage des rapports (`REPORTS_DISK`) : disque privé, jamais servi
   publiquement (signatures et noms de bénéficiaires).
8. Vérifier au démarrage : l'application refuse de démarrer tant que la
   configuration e-mail est incomplète ; l'écran `/plateforme` affiche une
   alerte tant qu'aucun SMTP n'est enregistré.

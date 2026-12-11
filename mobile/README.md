# Karibu Dagoni — application mobile (Flutter)

Application terrain des employés (pointage arrivée/départ avec GPS, photo et
signatures), des administrateurs de tenant et du super-admin. Elle parle à
l'API Laravel (`../api-laravel/`) ; le client web est dans `../Karibu-client/`.

## Démarrage

Prérequis : Flutter stable, Android SDK (émulateur ou appareil), et une API
joignable depuis l'appareil.

```bash
flutter pub get
flutter run                                  # émulateur Android : API sur l'hôte
flutter run --dart-define=KARIBU_API_URL=https://api.example.yt/api
flutter analyze && flutter test --exclude-tags golden
flutter build apk --debug                    # APK de debug (vérifié en CI)
```

## URL de l'API

Résolution de l'URL de base (premier trouvé gagne) :

1. **Réglage de profil « Serveur »** : champ dans Profil → Serveur, persisté
   sous la clé `karibu.apiUrl`. Utile pour pointer un téléphone physique vers
   le poste de développement sans recompiler. Pris en compte au prochain
   lancement de l'app (l'URL est résolue au démarrage).
2. **`--dart-define=KARIBU_API_URL=...`** à la compilation
   (`flutter run/build --dart-define=KARIBU_API_URL=https://…/api`).
   **Obligatoire pour les builds release** qui doivent viser autre chose que
   le défaut.
3. Défaut : `http://10.0.2.2:8000/api` — soit l'API Laravel servie sur le
   poste hôte (`php artisan serve` dans `../api-laravel/`), vue depuis
   l'émulateur Android. Sur appareil physique, ce défaut ne marche pas :
   utilisez le réglage de profil ou `--dart-define` avec l'IP LAN du poste.

En développement avec `MAIL_MAILER=log` côté API, les codes OTP sont écrits
dans `api-laravel/storage/logs/laravel.log`.

## Données de démonstration

```bash
# côté API : https://… (voir ../api-laravel/README.md)
php artisan db:seed --class=DemoSeeder
```

Employés de démo (connexion OTP par e-mail, sans mot de passe initial) :
`fatima.mbae@demo.karibu-dagoni.test`, `ibrahim.abdou@demo.karibu-dagoni.test`,
`sitti.halima@demo.karibu-dagoni.test`.

## Vérification sur émulateur (procédure)

Vérifiée le 11/12/2026 sur émulateur Android (`flutter emulators`), API locale
seedée (`DemoSeeder`, `MAIL_MAILER=log`), APK debug installé par `adb` :

- [x] Premier login OTP d'un employé sans mot de passe, puis création du mot
      de passe (écran « Nouveau mot de passe ») et arrivée sur l'accueil.
      Cette passe a trouvé et corrigé un blocage réel : l'onboarding
      envoyait le profil avant le mot de passe, que l'API refuse tant que
      `password_reset_required` est levé — l'ordre des appels est désormais
      mot de passe d'abord (`completeOnboarding`).
- [x] Écran « Pointer l'arrivée » : position GPS de l'émulateur
      (`adb emu geo fix <lng> <lat>`) résolue en adresse (géocodage :
      Mamoudzou), liste des bénéficiaires du tenant, sélection fonctionnelle.
- [ ] Pointage arrivée complet (photo + signatures), départ, feuille de
      suivi mensuelle, en ligne puis hors ligne (sync) : **non terminé** —
      l'émulateur de cette machine a planté trois fois (segfault
      SwiftShader) pendant la passe. À finir sur émulateur stable ou
      appareil physique (issue #6 restée ouverte pour ce reliquat).
- [ ] Appareil physique (non disponible pendant cette passe).

CI (`.github/workflows/ci.yml`, job mobile) : `flutter analyze`,
`flutter test --exclude-tags golden`, `flutter build apk --debug`.

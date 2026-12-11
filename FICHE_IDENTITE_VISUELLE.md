# Fiche d'identité visuelle — Karibu Dagoni

> **Plateforme** : Karibu Dagoni — gestion de l'aide à domicile à Mayotte (pointages, bénéficiaires, forfaits, entreprises, employés, abonnements).
> **Objectif du document** : référencer l'identité visuelle existante (web) pour guider la refonte du design de l'application mobile.
> **Sources analysées** : `Karibu-client/src/styles.css` (design system « Karibu Dagoni »), `__root.tsx`, composants UI (shadcn/Radix + Tailwind v4), assets `public/`.

---

## 1. Marque & positionnement

| Élément | Valeur |
|---|---|
| Nom | **Karibu Dagoni** (« Karibu » = bienvenue en swahili ; « Dagoni » = merci en shimaore) |
| Baseline | « Gestion de l'aide à domicile à Mayotte » |
| Univers | Santé / services à la personne, dimension locale et humaine (Mayotte, lagon) |
| Ton | Professionnel, rassurant, technologique mais chaleureux |

**Métaphore directrice** : le **lagon** (design system nommé *Karibu Dagoni*) — profondeur bleu nuit, transparences aquatiques, halos lumineux diffus.

---

## 2. Logotype & assets

| Fichier | Description |
|---|---|
| `public/logo.png` / `logo-removebg-preview.png` | Logo principal (677×369, fond transparent disponible) |
| `public/login_image-removebg-preview.png` | Illustration de connexion (500×500, fond transparent) |
| `public/montre_a_gousset.glb` | **Élément signature 3D** : montre à gousset animée (héros de la page d'accueil, `PocketWatchScene`) — symbole du temps, du soin et du lien intergénérationnel |
| `favicon.ico` | Icône de favori |

> ⚠️ À valider visuellement : les codes couleurs exacts du logo doivent être extraits (pipette) pour aligner la palette mobile. L'élément « montre à gousset » est un marqueur de marque fort à conserver ou réinterpréter en mobile.

---

## 3. Palette de couleurs — « Karibu Dagoni » (Material 3, thèmes sombre & clair)

Système de tokens Material 3 complet. **Thème sombre natif** (`color-scheme: dark`) et **thème clair « Karibu clair »** (attribut `data-theme="light"` sur `<html>`), commutables via un sélecteur Soleil/Lune (Lucide) — préférence persistée (`karibu-theme`), choix explicite prioritaire sur `prefers-color-scheme`, application avant premier rendu (script anti-flash).

### Couleurs de rôle principales
| Rôle | Hex | Usage |
|---|---|---|
| Primary | `#9cc8ff` | Bleu clair lagunaire — actions, focus, ring |
| Primary container | `#1d4f80` | Conteneurs bleu profond |
| Secondary | `#8be6bd` | **Vert lagon** — accents secondaires |
| Secondary container | `#176b4a` | Vert profond |
| Tertiary | `#d3b5ff` | **Lavande/violet** — troisième axe chromatique |
| Tertiary container | `#5b3f85` | Violet profond |
| Error | `#ffb4ab` / container `#7f2d2d` | Erreurs |
| Warning container | `#52450a` / on `#ffe08a` | Avertissements |

### Surfaces (hiérarchie M3)
| Token | Hex |
|---|---|
| Background | `#090d1a` |
| Surface | `#101729` |
| Surface container low → highest | `#111a2d` → `#2b3853` |
| On-background / On-surface | `#edf2ff` (blanc bleuté) |
| On-surface variant | `#aab6cc` |
| Outline / Border | `#7f8ca6` / `#34415c` |

### Arrière-plan signature (body)
Dégradé fixe 135° : `#080c17 → #10172a → #0b1121`, rehaussé de :
- halo radial bleu `rgba(48,104,170,.28)` en haut-gauche,
- halo radial violet `rgba(121,67,174,.20)` en haut-droite,
- deux orbes floutées (blur 100px, opacité 0.7) : bleu `rgba(54,129,214,.24)` et violet `rgba(146,76,198,.20)`.

### Thème clair « Karibu clair » (mêmes rôles, interprétation claire)
| Rôle | Hex |
|---|---|
| Primary / on-primary | `#2f638f` / `#ffffff` |
| Secondary / on-secondary | `#186f4d` / `#ffffff` |
| Tertiary / on-tertiary | `#5d4387` / `#ffffff` |
| Error / container | `#903a33` / `#ffdad6` |
| Background / on-background | `#f2f7fd` / `#111c30` |
| Surface / containers | `#fbfdff` → `#e2eaf3` (hiérarchie M3 complète) |
| On-surface variant | `#44536d` |
| Outline / border | `#73829c` / `#c5d2e2` |
| Verre (glass) | remplissages blancs translucides (50–88 %), filets encre `rgba(38,70,110,…)` |

Interprétation : **lagon azur saturé** (dégradé body `#d2e4f8 → #e4eefb → #cddff5`, halos bleu `rgba(52,106,182,.30)` et violet `rgba(147,104,212,.17)`), **verre dépoli translucide** — remplissages blancs 20–50 % laissant le dégradé transparaître (blur 40px + saturate 140%), filets encre `rgba(32,62,100,.20)`, arête supérieure lumineuse, ombres aériennes bleutées — textes navy. Grille animée et orbes conservées avec une encre plus pâle ; contrastes texte ≥ 4.5:1 validés sur les composites translucides.

---

## 4. Typographie

| Élément | Valeur |
|---|---|
| Police unique | **Inter** (400 / 500 / 600 / 700), fallback `system-ui, sans-serif` |
| Display LG | 28/36 px — 600 |
| Headline LG (et mobile) | 22/30 px — 600 |
| Headline MD | 18/26 px — 500 |
| Body LG | 16/24 px — 400 |
| Body MD | 14/20 px — 400 |
| Label MD | 14/20 px — 500 |
| Caption | 12/16 px — 400 |

*(La landing racine `styles.css` mentionne « Outfit, Inter » — Outfit semble héritée/non chargée ; Inter est la police effective.)*

---

## 5. Formes, espacement & élévation

| Élément | Valeur |
|---|---|
| Rayons | Modérés : `radius-lg` 8 px, `radius-xl` 12 px ; modales à 24 px |
| Espacement | Base 4 px — xs 8 — sm 16 — gutter 20 — md 24 — lg 32 — xl 48 |
| Conteneur max | 1680 px |
| Élévation | Ombres profondes (jusqu'à `0 28px 80px rgba(0,0,0,.48)`) |
| Effet verre | **Glassmorphism** systématique : `backdrop-filter: blur(40px) saturate(140%)` + bordures `rgba(195,224,255,.16)` + reflets internes `inset 0 1px 0 rgba(255,255,255,.12)` |
| Surfaces | Dégradés subtils blanc translucide (≈ 2–10 % d'opacité) sur fond sombre |

---

## 6. Composants & interaction

- **Bibliothèque** : shadcn/ui (Radix) — ~45 composants (button, card, dialog, drawer, sheet, sidebar, sonner/toast, chart, calendar…).
- **Icônes** : `lucide-react` (trait fin, style linéaire).
- **Champs de formulaire** : fond bleu nuit profond `rgba(8,13,27,.72)`, bordure bleutée, focus ring `rgba(156,200,255,.14→.8)` — jamais de fond blanc.
- **Transitions** : 180 ms ease sur couleurs/ombres/transformations.
- **Animations** : `hero-rise` (montée + fade 18 px) ; respect de `prefers-reduced-motion`.
- **Décor ambiant** : `AnimatedGridBackground` (grille animée).
- **Scrollbars** masquées ; overscroll désactivé.

---

## 7. Recommandations pour la refonte mobile

1. **Conserver le thème sombre lagunaire** comme identité par défaut ; le thème clair « Karibu clair » est désormais disponible côté web (voir § 3) et peut servir de référence pour une option claire mobile.
2. **Palette** : mapper les tokens M3 directement vers un thème Material 3 (Compose) ou vers `ThemeData` Flutter — la nomenclature est déjà conforme.
3. **Verre dépoli** : privilégier un verre *léger* (blur 20–30 px) sur mobile pour la performance ; réserver le blur 40 px aux modales.
4. **Signature** : réinterpréter la montre à gousset 3D en illustration/lottie d'onboarding et de connexion ; conserver les orbes bleu/violet comme fonds d'écrans d'accueil.
5. **Typo** : Inter (ou variable Inter) ; conserver l'échelle — elle est déjà calibrée mobile (headline-mobile = headline-lg).
6. **Navigation mobile** : remplacer la sidebar (web) par une bottom-bar ; tokens sidebar → réutiliser en drawer.
7. **À produire** : charte couleur du logo validée (pipette sur `logo.png`), version monochrome du logo, icône app (adaptive icon), splash screen reprenant dégradé + halo.
8. **Accessibilité** : vérifier contrastes des verts/secondaires sur fond sombre ; le couple `#9cc8ff` / `#090d1a` passe largement (≈ 10:1).

---

*Fiche générée le 10/09/2026 à partir de l'analyse du code source de `Karibu-client`.*

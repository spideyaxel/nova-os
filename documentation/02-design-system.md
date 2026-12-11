# 02 — NOVA Desktop : contrat visuel

Ce document fixe la direction artistique à partir des 4 références fournies
(bureau macOS, Réglages, Finder, Centre de contrôle). Il décrit **ce qui doit être
reproduit en esprit**, et **ce qui ne doit pas être copié**.

## 1. Règle d'or : inspiration, pas reproduction

| On reproduit la logique | On ne reproduit jamais |
|---|---|
| Hiérarchie visuelle, densité, grille | Le logo Apple, la pomme, le wordmark « macOS » |
| Verre dépoli, profondeur, ombres douces | Les fonds d'écran Apple (Sequoia/Tahoe) |
| Barre supérieure unique et globale | Les icônes SF Symbols (propriétaires) |
| Dock flottant avec magnification | Les noms « Finder », « Spotlight », « Control Center » |
| Feux tricolores à gauche des fenêtres | Les polices San Francisco / SF Pro |
| Réglages à sidebar + panneaux groupés | Les captures d'écran des réglages Apple |

Toutes les ressources (logo, icônes, wallpapers, curseurs, son) sont **produites
pour NOVA OS**.

## 2. Ce que montrent les 4 références (relevé)

### Référence 1 — Bureau
- Barre supérieure pleine largeur, très fine, fond translucide, texte 13 px.
- À gauche : logo, puis menus texte (`Finder`, `File`, `Edit`, `View`, `Go`,
  `Window`, `Help`) — pas d'icônes dans les menus.
- À droite : batterie, Wi-Fi, recherche, centre de contrôle (icône
  « deux interrupteurs »), puis date/heure sur **une seule ligne**.
- Dock : rectangle arrondi flottant, détaché du bord, fond translucide clair,
  coins très arrondis, icônes ~64 px, espacement serré, séparateur vertical avant
  la corbeille.
- Aucune barre des tâches, aucune icône sur le bureau.

### Référence 2 — Réglages
- Fenêtre arrondie (~24 px de rayon), fond sombre `#1E1E1E`-ish, sans bordure dure.
- Feux tricolores en haut à gauche (rouge/jaune/vert), 12 px, espacés de 8 px.
- Sidebar ~300 px : champ de recherche arrondi en haut, puis liste d'items avec
  icône colorée + libellé, item actif en surbrillance bleue pleine largeur.
- Panneau droit : sections titrées (`Appearance`, `Theme`), cartes empilées,
  séparateurs 1 px, lignes label/valeur avec chevron ou contrôle à droite.
- Contrôles visuels : vignettes d'aperçu sélectionnables, pastilles de couleur
  circulaires, segmented control « Always / Auto ».

### Référence 3 — Finder
- Mode clair : fond blanc, sidebar gris très clair `#F5F5F7`.
- Trafic lights + toolbar avec navigation (`<` `>`), titre de dossier centré,
  boutons d'action à droite dans des pastilles arrondies, champ de recherche
  circulaire isolé.
- Sidebar à sections (`Favorites`, `Locations`), icônes monochromes, item actif
  en gris.
- Liste principale : lignes de 28 px, icône + nom + chevron `>`.
- Barre de chemin en bas : `Macintosh HD › Users › macos`, icônes + chevrons.

### Référence 4 — Centre de contrôle
- Panneau flottant ancré sous la barre supérieure, coins ~22 px.
- **Glassmorphism** : dégradé bleu translucide, flou d'arrière-plan marqué,
  bordure interne claire 1 px.
- Grille 2 colonnes de tuiles ; tuiles larges (Wi-Fi, Bluetooth, AirDrop) avec
  pastille d'icône ronde à gauche, titre + sous-titre à droite.
- Tuiles carrées pour les bascules simples (mode avion, AirPlay, Focus).
- Carte « Now Playing » avec artwork et boutons de transport.
- Bloc « Display » pleine largeur avec slider horizontal à extrémités soleil.
- Indicateur micro actif en orange dans la barre.

## 3. Tokens NOVA

Les valeurs ci-dessous sont la **source de vérité** ; `branding/tokens/nova.tokens.json`
en est la traduction machine.

### 3.1 Couleurs — identité

| Token | Clair | Sombre | Usage |
|---|---|---|---|
| `accent` | `#4B5BF5` | `#7B8CFF` | actions, sélection, focus |
| `accent-soft` | `#E7E9FE` | `#232A5C` | fonds de sélection |
| `aurora` | `#35E0C8` | `#4BEFD8` | accents secondaires, états actifs |
| `plasma` | `#7B5CFF` | `#9C86FF` | dégradés de marque |
| `stellar` | `#4C8DFF` | `#6BA3FF` | liens, informations |
| `solar` | `#FFB020` | `#FFC24D` | avertissements, micro actif |
| `danger` | `#FF453A` | `#FF6961` | destruction, feux de fermeture |
| `success` | `#34C759` | `#4CD964` | états OK, feux de zoom |

### 3.2 Couleurs — surfaces

| Token | Clair | Sombre |
|---|---|---|
| `bg-base` | `#F5F5F7` | `#0E1016` |
| `bg-surface` | `#FFFFFF` | `#181B23` |
| `bg-elevated` | `#FFFFFF` | `#21252F` |
| `bg-sidebar` | `#F0F0F2` | `#14171E` |
| `border` | `rgba(0,0,0,.08)` | `rgba(255,255,255,.10)` |
| `text-primary` | `#1D1D1F` | `#F2F3F7` |
| `text-secondary` | `#6E6E73` | `#A0A4B0` |
| `text-tertiary` | `#8E8E93` | `#71768A` |

Contraste : `text-primary` sur `bg-surface` ≥ 12:1 ; `text-secondary` ≥ 4.5:1
(vérifié, pas estimé — voir `tests/check-contrast.mjs`).

### 3.3 Rayons

| Token | Valeur | Usage |
|---|---|---|
| `radius-window` | `12px` (24 @2x) | fenêtres |
| `radius-card` | `10px` | cartes de réglages, tuiles de liste |
| `radius-tile` | `18px` | tuiles du control center |
| `radius-pill` | `999px` | recherche, segmented, badges |
| `radius-dock` | `22px` | dock |

### 3.4 Espacement (base 4)

`2, 4, 6, 8, 12, 16, 20, 24, 32, 40, 48`

### 3.5 Typographie

Police San Francisco = **propriétaire, interdite**. Substituts libres retenus :

| Rôle | Police | Licence |
|---|---|---|
| UI / texte | **Inter** | SIL OFL 1.1 |
| Titres / display | **Inter Display** (variante optique) | SIL OFL 1.1 |
| Monospace | **JetBrains Mono** | SIL OFL 1.1 |
| Chiffres tabulaires | Inter `tnum` | SIL OFL 1.1 |

| Style | Taille / interligne / graisse |
|---|---|
| `large-title` | 26 / 32 / 700 |
| `title` | 17 / 22 / 600 |
| `body` | 13 / 18 / 400 |
| `body-emphasis` | 13 / 18 / 600 |
| `caption` | 11 / 14 / 400 |
| `menubar` | 13 / 16 / 500 |
| `dock-label` | 10 / 12 / 500 |

### 3.6 Effets

| Token | Valeur |
|---|---|
| `blur-shell` | rayon 24 px, 3 passes (approx. `qsb` + `MultiEffect`) |
| `blur-dock` | rayon 32 px, saturation +20 % |
| `shadow-window` | `0 18px 48px rgba(0,0,0,.28), 0 2px 6px rgba(0,0,0,.18)` |
| `shadow-dock` | `0 10px 30px rgba(0,0,0,.22)` |
| `border-highlight` | `inset 0 1px 0 rgba(255,255,255,.55)` |

### 3.7 Mouvement

| Token | Durée | Courbe |
|---|---|---|
| `motion-instant` | 90 ms | `cubic-bezier(.2,.9,.3,1)` |
| `motion-hover` | 160 ms | `cubic-bezier(.2,.9,.3,1)` |
| `motion-open` | 260 ms | `cubic-bezier(.32,.72,0,1)` |
| `motion-window` | 320 ms | `cubic-bezier(.22,1,.36,1)` |
| `motion-dock-magnify` | spring(stiffness 380, damping 30) | — |

**Règle de stabilité :** toute animation doit être coupée par
`NOVA_EFFECTS_LEVEL=minimal` et respecter
`org.gnome.desktop.interface enable-animations` équivalent NOVA.

### 3.8 Grille et dimensionnement

| Élément | Valeur |
|---|---|
| Barre supérieure | 28 px (24 @1x logique de macOS, arrondi NOVA) |
| Dock — hauteur icônes | 56 px, marge basse 12 px |
| Dock — magnification max | ×1.55, portée ±3 icônes |
| Fenêtre — barre de titre | 38 px |
| Feux de circulation | 12 px, écart 8 px, marge gauche 12 px |
| Sidebar réglages | 300 px |
| Item de liste | 28 px |
| Marge de contenu | 20 px |

## 4. Structure d'écran

```
┌──────────────────────────────────────────────────────────────┐
│ TOPBAR 28px : [logo] Menus …        [réseau][CC][heure]      │
├──────────────────────────────────────────────────────────────┤
│                                                              │
│                    Zone applications                         │
│                                                              │
│                    ┌──── DOCK ────┐                          │
└────────────────────┴──────────────┴──────────────────────────┘
```

## 5. Priorité de finition

Ordre d'implémentation, une fois le système de base amorçable :

1. Tokens + thème clair/sombre + Inter embarquée
2. Barre supérieure fonctionnelle (menus réels branchés sur les apps)
3. Dock (lancement, indicateurs, magnification)
4. Décoration de fenêtres + gestion du focus (labwc)
5. Control Center (Wi-Fi/BT/volume/luminosité réels via D-Bus + PipeWire)
6. Launcher
7. Notifications (freedesktop notification server)
8. Applications NOVA

Aucune de ces étapes n'a de sens avant que la phase 5 (image amorçable) soit
validée sur matériel réel.

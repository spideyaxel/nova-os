# 05 — Construction via GitHub Actions ARM64

Décision retenue : le build s'exécute sur le runner **`ubuntu-24.04-arm`** de
GitHub. Ce runner est un **vrai aarch64** (4 vCPU, 16 Gio), donc le livre
`arm64-13.1-systemd` s'applique tel quel, sans cross-compilation ni émulation.

## Pourquoi ce choix

| Critère | Valeur |
|---|---|
| Architecture | `aarch64` native → conforme au chapitre 2.2 du livre |
| GCC disponible | 13.3 ≤ 16.2.0 (limite du livre) |
| Binutils | 2.42 ≤ 2.47 |
| Noyau | 6.8 ≥ 5.10 |
| Coût | gratuit sur dépôt public |
| Durée LFS complète | 2 à 4 h (limite GitHub : 6 h) |
| Artefact | `.img.xz` téléchargeable → flash microSD → test sur Pi réel |

## Le piège traité : 14 Gio par défaut

Un runner hébergé ne dispose que d'environ **14 Gio** libres. Un build NOVA
complet en réclame **40 à 60**. Sans action, le build meurt à mi-parcours avec
un `No space left on device` qui n'a rien à voir avec le vrai problème.

`scripts/ci/free-disk-space.sh` supprime les toolchains préinstallées inutiles
(.NET, Android SDK, GHC, Swift, hostedtoolcache, Conda…) et **échoue
volontairement** si moins de 40 Gio sont récupérés. Le workflow ne démarre donc
jamais un build qui ne pourra pas finir.

## Utilisation

Actions → **build-arm64** → *Run workflow*.

| Paramètre | Valeurs | Effet |
|---|---|---|
| `board` | `rpi5`, `rpi4` | cible, détermine noyau / dtb / firmware |
| `stage` | `prepare` | host-check + sources + disque + toolchain (≈ 1 h) |
| | `temporary-tools` | + chapitre 6 (≈ 2 h) |
| | `full` | + système + noyau + image (≈ 4 h) |
| `disk_gb` | `8` par défaut | taille du rootfs |

### Attente actuelle

- `prepare` et `temporary-tools` **doivent réussir** : l'infrastructure est
  complète jusqu'au chapitre 6.
- `full` **échoue volontairement** aujourd'hui, à l'étape chapitre 8 :
  `système incomplet : 79 recette(s) manquante(s)`.
  C'est le comportement correct : le script refuse de produire une image à
  partir d'un système partiel.

## Sorties

| Artefact | Contenu | Rétention |
|---|---|---|
| `NOVA-OS-<board>` | `NOVA-OS-<board>.img.xz`, `MANIFEST`, `kernel-<board>.config` | 14 j |
| `logs-<board>-<stage>` | `output/logs/*.log`, inventaire chapitre 8 | 7 j |

## Après téléchargement

```bash
xz -dc NOVA-OS-rpi5.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
sync
```

Puis boot sur le Pi, écran HDMI + console série (`console=serial0,115200`).

## Ce que la CI ne prouve pas

Un build vert prouve que **les fichiers sont produits**, pas qu'ils **démarrent**.
La validation de démarrage exige un Raspberry Pi physique. Tant que le
`login:` de NOVA n'a pas été observé sur matériel réel, l'image reste
« non testée » au sens du projet — et le workflow l'écrit dans son résumé.

## Cache des sources

`sources/cache` est mis en cache avec une clé dérivée de
`hashFiles('sources/manifest/*.tsv')`. Un changement de version dans le
manifeste invalide le cache automatiquement : impossible de réutiliser
silencieusement un tarball d'une autre version.

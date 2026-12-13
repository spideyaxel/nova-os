# NOVA OS

Distribution GNU/Linux indépendante pour ARM64 / Raspberry Pi, construite depuis
les sources selon le livre **Linux From Scratch ARM64 (systemd)**, avec son propre
environnement de bureau **NOVA Desktop** (Qt 6 / QML sur labwc + Wayland).

- **Cible** : Raspberry Pi 4 / 5 (aarch64, UEFI-free, boot firmware officiel)
- **Base** : LFS `arm64-13.1-systemd` (publié le 2026-09-01)
- **Init** : systemd
- **Desktop** : NOVA Desktop (Qt 6 / QML), compositeur labwc, Wayland
- **Paquets** : NOVA Package Manager (`nova-pkg`) — phase ultérieure

> État actuel : **image construite par CI** - le run `build-arm64` #32 sur
> `ubuntu-24.04-arm` a produit `NOVA-OS-rpi5.img` (13 Gio) et son `.img.xz`
> (2,1 Gio), sha256 `cfff58c8…`. Elle n'a pas encore été testée sur un
> Raspberry Pi réel (voir `documentation/04-progress.md`).

---

## 1. Pourquoi un hôte de build ARM64

Le livre `arm64-13.1-systemd` est un livre **natif** : le chapitre 5 construit une
toolchain dans `$LFS/tools` avec `LFS_TGT=aarch64-lfs-linux-gnu`, sans préfixe
`--target` croisé. Il exige un hôte `aarch64` avec GCC ≤ 16.2.0 et Binutils ≤ 2.47.

Le poste de développement actuel est Windows 11 / AMD64, sans WSL, sans Docker,
sans GCC. Il ne peut donc pas compiler NOVA OS directement.

Trois options valides sont détaillées dans `documentation/01-build-architecture.md` :

| Option | Hôte | Vitesse | Recommandé pour |
|---|---|---|---|
| A | Raspberry Pi 5 (8 Go) sous Debian/Ubuntu ARM64 | Réelle, lente (~15–25 h) | Vérité terrain, débogage matériel |
| B | VM ARM64 cloud (Hetzner CAX, Oracle A1, GH Actions `ubuntu-24.04-arm`) | Réelle, rapide (~1–2 h) | Itérations CI |
| C | WSL2 x86_64 + `qemu-user-static` + chroot ARM64 | Réelle, très lente (×5–8) | Démarrage local sans matériel |

**Option retenue : GitHub Actions ARM64.** Le runner `ubuntu-24.04-arm` est un
vrai aarch64, donc le livre s'applique sans cross-compilation. Voir
`documentation/05-ci-build.md` et `.github/workflows/build-arm64.yml`.

**Aucune de ces options ne produit un résultat « simulé »** : dans les trois cas
la toolchain, le noyau et le rootfs sont réellement compilés pour aarch64.

---

## 2. Arborescence

```
nova/                      ← racine du dépôt (= NOVA-OS)
├── toolchain/             env de cross/native toolchain, sysroot de travail
├── sources/               manifestes, cache de tarballs, patches
│   ├── manifest/          lfs-packages.tsv, lfs-patches.tsv, nova-extra.tsv
│   ├── cache/             tarballs téléchargés (git-ignoré)
│   └── patches/           patches NOVA spécifiques
├── kernel/                configs noyau Raspberry Pi, patches, DTBs
├── boot/                  firmware, config.txt, cmdline.txt par modèle
├── rootfs/                squelette du rootfs + overlay NOVA
├── init/                  units systemd de base
├── system/                configuration système (sysctl, udev, PAM)
├── packages/              recettes de build par paquet LFS
├── package-manager/       nova-pkg (phase 6)
├── desktop/               NOVA Desktop (shell, dock, topbar, …)
├── applications/          NOVA Files, Settings, Terminal, Store, Monitor
├── branding/              logo, icônes, fonds d'écran, design tokens
├── configs/               configs système livrées dans l'image
├── scripts/               pipeline de build
├── tests/                 tests de vérification
├── image-builder/         assemblage de NOVA-OS.img
├── documentation/         analyse, architecture, design system, journaux
└── output/                images produites (git-ignoré)
```

---

## 3. Pipeline de build

Chaque étape est un script indépendant, idempotent et loggé dans
`output/logs/<étape>.log`. Aucune étape ne prétend réussir : elles échouent
explicitement.

```bash
make host-check      # 00 — vérifie les prérequis LFS de l'hôte
make sources         # 10 — télécharge + vérifie (MD5) + pin les tarballs
make disk            # 20 — crée le disque loop (FAT32 boot + ext4 root)
make toolchain       # 30 — chapitre 5 : binutils, gcc, headers, glibc, libstdc++
make temp-tools      # 40 — chapitre 6 : outils temporaires dans $LFS/tools
make chroot          # 50 — entre dans le chroot (interactif)
make system          # 60 — chapitre 8 : construction du système final
make kernel          # 80 — noyau Raspberry Pi + modules + DTBs
make image           # 90 — assemble output/NOVA-OS.img (+ .img.xz)
```

### Prérequis hôte

```bash
sudo apt install -y build-essential bison gawk gcc g++ m4 make patch perl \
  python3 texinfo xz-utils wget curl git bc libssl-dev
```

Puis :

```bash
export NOVA_ROOT=/chemin/vers/nova
sudo -E bash scripts/00-host-check.sh
```

### Sans matériel ARM : GitHub Actions

```bash
gh workflow run build-arm64 -f board=rpi5 -f stage=prepare
gh run watch
gh run download --name NOVA-OS-rpi5     # une fois le stage "full" vert
```

Le runner `ubuntu-24.04-arm` est un vrai aarch64 : le livre s'applique tel quel.
`scripts/ci/free-disk-space.sh` traite la contrainte des 14 Gio par défaut.
Détails : `documentation/05-ci-build.md`.

---

## 4. Chaîne de démarrage Raspberry Pi

```
[GPU firmware (start4.elf / start5.elf)]  ← boot/firmware/ (officiel RPi)
        ↓ charge
[config.txt]        ← boot/config.txt.<modèle>
[kernel8.img]       ← kernel/ (linux-6.x rpi, bcm2711/bcm2712)
[initramfs]         (optionnel, ext4 sur USB/NVMe)
        ↓
[cmdline.txt] root=/dev/mmcblk0p2 rootfstype=ext4
        ↓
[systemd] default.target → nova-desktop.target
```

Chaque modèle a son propre `config.txt` : **ne jamais** supposer que Pi 4 et Pi 5
partagent les mêmes fichiers de démarrage.

| Modèle | SoC | Kernel | DTBs | Firmware |
|---|---|---|---|---|
| Pi 4B | BCM2711 | `kernel8.img` | `bcm2711-rpi-4-b.dtb` | `start4.elf`, `fixup4.dat` |
| Pi 5 | BCM2712 | `kernel_2712.img` | `bcm2712-rpi-5-b.dtb` | `start5.elf` |

---

## 5. NOVA Desktop

Contrat visuel : `documentation/02-design-system.md` (issu des 4 références
fournies). Jetons de design : `branding/tokens/nova.tokens.json`.

Stack : Qt 6.8 LTS + QtQuick + Qt Wayland, compositeur **labwc**, protocoles
`wlr-layer-shell`, `wlr-foreign-toplevel-management`, `ext-workspace`.

Aucun code desktop n'est encore écrit : la priorité est un système Linux qui
démarre. Voir `documentation/01-build-architecture.md` §5.

---

## 6. Règles du projet

1. Jamais de résultat inventé. Un build qui n'a pas tourné n'est pas « OK ».
2. Une étape = un commit logique.
3. Toute version de paquet vient du manifeste, jamais d'un `latest`.
4. Toute image produite est hashée (SHA-256) dans `output/MANIFEST`.
5. Pas de Buildroot, pas de Yocto, pas de Debian/Ubuntu comme base.

---

## 7. Licence

Code NOVA : MIT. Composants tiers : leurs licences respectives (GPL, LGPL, MIT).
Les ressources Apple ne sont pas utilisées ; l'identité visuelle est originale.

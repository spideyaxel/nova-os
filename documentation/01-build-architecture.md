# 01 — Architecture de build et de démarrage

## 1. Décisions structurantes

| # | Décision | Justification |
|---|---|---|
| D1 | Base = LFS `arm64-13.1-systemd` (publié 2026-09-01) | Seule référence qui produit un système ARM64 réellement construit depuis les sources |
| D2 | Init = **systemd 261.2** | Le livre fournit les units, udev et la gestion des services |
| D3 | Hôte de build = **Linux aarch64 natif** | Le livre n'est pas un livre croisé : `LFS_TGT=aarch64-lfs-linux-gnu` sur hôte aarch64 |
| D4 | Disque = image GPT : **p1 FAT32 (boot) + p2 ext4 (root)** | Format imposé par le firmware Raspberry Pi |
| D5 | Firmware = dépôt officiel `raspberrypi/firmware` | Interdiction de réécrire le firmware propriétaire |
| D6 | Noyau = `raspberrypi/linux` branche `rpi-6.12.y` | Support Pi 4 (BCM2711) et Pi 5 (BCM2712) |
| D7 | Desktop = Qt 6 + labwc (Wayland) | Voir §5 |
| D8 | Package manager = développé **après** stabilisation | Exigence du cahier des charges §6 |

## 2. Choix de l'hôte de build

### Option A — Raspberry Pi 5 (8 Go) comme hôte

C'est la **vérité terrain** : l'hôte est déjà aarch64, les tests matériels sont
immédiats, et un build réussi sur la cible ne peut pas être un artefact de
cross-compilation.

```bash
# Sur Raspberry Pi OS 64-bit ou Ubuntu 24.04 arm64
sudo apt install build-essential bison gawk gcc g++ m4 make patch perl \
                 python3 texinfo xz-utils wget curl git bc libssl-dev
```

- Durée LFS complète : ~15–25 h (Pi 5), ~35–50 h (Pi 4)
- Coût : le matériel cible, déjà nécessaire de toute façon
- Risque : SD card lente → utiliser un SSD USB 3 ou NVMe

### Option B — VM ARM64 cloud (recommandé pour itérer)

| Fournisseur | Offre | Remarque |
|---|---|---|
| GitHub Actions | runner `ubuntu-24.04-arm` (public) | gratuit sur dépôt public, 4 vCPU, 16 Go |
| Hetzner | CAX11 (2 vCPU ARM, 4 Go) | ~4 €/mois, rapide |
| Oracle Cloud | A1.Flex (jusqu'à 4 OCPU, 24 Go) | free tier ARM |

Avantage : build en 1–2 h, reproductible, et l'artefact (`NOVA-OS.img.xz`) est
téléchargeable puis flashé sur la microSD pour test réel sur Pi.

### Option C — WSL2 x86_64 + émulation ARM64

```powershell
wsl --install -d Ubuntu-24.04          # nécessite une élévation (UAC)
```

Puis, dans Ubuntu :

```bash
sudo apt install qemu-user-static binfmt-support debootstrap
sudo update-binfmts --enable qemu-aarch64
sudo debootstrap --arch=arm64 --variant=minbase noble /srv/a64 \
     http://ports.ubuntu.com/ubuntu-ports
sudo chroot /srv/a64 /bin/bash
```

- Réel, mais **×5 à ×8 plus lent** (émulation d'instructions)
- Nécessite les droits admin Windows pour installer WSL
- Utile pour valider les scripts avant de louer une VM ARM

> **Non retenu : cross-compilation « maison » depuis x86_64.** Ce serait possible
> (CLFS-style : `--target=aarch64-lfs-linux-gnu` avec un sysroot complet), mais on
> s'écarterait du livre, et chaque écart est une source de bugs silencieux
> (headers, `crt1.o`, TLS, détection de features par GCC). Le projet gagne en
> fiabilité en restant fidèle au livre.

## 3. Partitionnement et géométrie du disque

```
Offset 0            Secteur 0                     GPT
├─ p1  FAT32  512 Mio   label NOVA_BOOT   (firmware + kernel8.img + DTBs + overlays)
└─ p2  ext4   reste     label NOVA_ROOT   (/)
```

- Le firmware Pi lit **uniquement** la première partition FAT32.
- `root=` dans `cmdline.txt` référence `PARTUUID` (stable) et non `/dev/mmcblk0p2`
  (qui change selon le support : SD, USB, NVMe).
- `e2fsprogs` avec `-O ^has_journal` **non** : on garde le journal, la fiabilité
  prime sur le gain d'écriture.

## 4. Chaîne de démarrage, modèle par modèle

### Raspberry Pi 4B (BCM2711)

| Fichier | Rôle |
|---|---|
| `bootcode.bin` | chargeur première étape (Pi 4 : en EEPROM, fichier ignoré) |
| `start4.elf` | firmware GPU |
| `fixup4.dat` | patch mémoire du firmware |
| `kernel8.img` | noyau aarch64 |
| `bcm2711-rpi-4-b.dtb` | device tree de la carte |
| `overlays/` | `disable-bt.dtbo`, `vc4-kms-v3d.dtbo`, … |

### Raspberry Pi 5 (BCM2712)

| Fichier | Rôle |
|---|---|
| `start5.elf` | firmware GPU (Pi 5 n'utilise plus `bootcode.bin`) |
| `kernel_2712.img` | noyau spécifique BCM2712 |
| `bcm2712-rpi-5-b.dtb` | device tree |
| `dtoverlay=` dans `config.txt` | le Pi 5 refuse certains overlays Pi 4 |

**Règle du projet :** `boot/config.txt.<model>` et `boot/cmdline.txt.<model>` sont
des fichiers distincts, générés par `image-builder/build-image.sh` selon
`NOVA_BOARD`. Aucun fichier n'est partagé implicitement.

## 5. NOVA Desktop — stack technique

```
┌──────────────────────────────────────────────────────┐
│ NOVA Shell (Qt 6 / QML)                             │
│  topbar · dock · launcher · control-center · notifs  │
├──────────────────────────────────────────────────────┤
│ QtWaylandClient / layer-shell-qt                     │
├──────────────────────────────────────────────────────┤
│ labwc (compositeur wlroots)                          │
│  wlr-layer-shell · foreign-toplevel-management       │
│  ext-workspace · xdg-output · idle-inhibit           │
├──────────────────────────────────────────────────────┤
│ Wayland EGL · Mesa V3D (vc4/v3d) · KMS               │
└──────────────────────────────────────────────────────┘
```

Pourquoi **labwc** et pas un compositeur écrit de zéro : wlroots fournit déjà
DRM/KMS, session, multi-écran, XWayland et le protocole layer-shell. Réécrire
cette couche n'apporte aucune valeur et mettrait en péril la stabilité
(exigence §8 du cahier des charges : « ne jamais sacrifier la stabilité »).

Ce qui est développé par NOVA, et qui constitue l'identité du produit :
shell, dock, topbar, launcher, control center, notifications, gestion de
fenêtres décorative, thème, icônes, applications.

### Adaptations matérielles

| Cible | RAM typique | Mode |
|---|---|---|
| Pi 5 8 Go | 8 Go | effets complets : blur, ombres, animations 60 fps |
| Pi 4 4 Go | 4 Go | blur désactivé, ombres statiques, animations 30 fps |
| Pi 4 2 Go | 2 Go | `nova.desktop.effects=minimal`, pas de composition GPU |

Détection : variable `NOVA_EFFECTS_LEVEL` (`full|reduced|minimal`), définie par
un service systemd au boot d'après `/proc/device-tree/model` et `MemTotal`.

## 6. Roadmap par phases vérifiables

| Phase | Contenu | Critère de sortie (vérifiable) |
|---|---|---|
| **0** | Dépôt, manifestes, scripts, doc | `make host-check` passe sur hôte ARM64 |
| **1** | Chapitre 5 : toolchain | `$LFS_TGT-gcc --version` fonctionne, `ldd` OK |
| **2** | Chapitre 6 : outils temporaires | chroot accessible, bash fonctionnel |
| **3** | Chapitre 8 : système final | `chroot $LFS /bin/bash` + `systemctl` |
| **4** | Chapitre 9/10 : config + noyau | boot jusqu'à `login:` (série HDMI) |
| **5** | Image + firmware Pi | `NOVA-OS.img` démarre sur Pi réel |
| **6** | Base graphique (Mesa, Qt, labwc) | `labwc` démarre en KMS/DRM |
| **7** | NOVA Shell (topbar, dock) | session Wayland utilisable |
| **8** | Applications NOVA | Files/Settings/Terminal fonctionnels |
| **9** | nova-pkg + dépôt | `nova-pkg install` sur dépôt signé |

Chaque phase doit être **observée**, pas supposée. Le journal de build est
`output/logs/<phase>.log`, et `output/MANIFEST` accumule les hashs d'artefacts.

## 7. Ce que le projet ne fera pas

- Réécrire le noyau Linux, GRUB, le firmware Raspberry Pi ou GCC.
- Utiliser Debian/Ubuntu/Raspberry Pi OS comme base de rootfs.
- Utiliser Buildroot ou Yocto.
- Produire un ISO x86 présenté comme image Raspberry Pi.
- Prétendre qu'une image démarre sans test sur matériel réel.

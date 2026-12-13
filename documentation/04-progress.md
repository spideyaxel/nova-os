# 04 — Journal d'avancement (état réel)

> Ce fichier est la source de vérité sur ce qui a été **fait**, **vérifié** et
> **pas encore fait**. Il est mis à jour à chaque phase. Aucune case n'est
> cochée sans preuve d'exécution.

Dernière mise à jour : 2026-12-11

---

## Phase 0 — Infrastructure : FAITE (partiellement vérifiée)

| Livrable | État | Preuve |
|---|---|---|
| Analyse du poste | ✅ réelle | commandes exécutées, `documentation/00-host-analysis.md` |
| Architecture de build | ✅ écrite | `documentation/01-build-architecture.md` |
| Design system (4 références) | ✅ écrit | `documentation/02-design-system.md` |
| Jetons de design | ✅ **vérifiés** | `node tests/check-tokens.mjs` → 12 ratios conformes |
| Arborescence du dépôt | ✅ créée | 19 dossiers de premier niveau |
| Manifeste LFS (90 paquets + 9 patches) | ✅ réel | extrait de `linuxfromscratch.org`, MD5 inclus |
| Pins noyau/firmware | ✅ réels | `raspberrypi/linux@7e257d1`, `firmware@73879f6` (2026-12-10) |
| Scripts de pipeline (00→90) | ✅ écrits | non exécutés — pas d'hôte Linux |
| CI GitHub Actions ARM64 | ✅ écrite | `ci.yml` + `build-arm64.yml`, non déclenchée |
| Nettoyage disque runner (14→40 Gio) | ✅ écrit | `scripts/ci/free-disk-space.sh` |
| Recettes chapitre 6 | ✅ 17/17 écrites | commandes extraites du livre |
| Recettes chapitre 8 | ⬜ 0/79 | ordre défini dans `packages/ch08/ORDER.tsv` |

---

## Ce qui a été vérifié par exécution

1. **Poste de développement** — architecture, RAM, disque, outils : mesurés.
   Conclusion : `AMD64`, sans WSL/GCC → **incapable de compiler NOVA OS**.
2. **Connectivité des sources** — 5 sources officielles répondent `200`.
3. **Manifeste** — 90 paquets, 9 patches, 5 sans MD5 upstream (épinglés TOFU).
4. **Jetons de design** — contraste WCAG calculé, 12/12 conformes, thème clair
   et sombre.
5. **Versions du livre** — `gcc-16.2.0`, `binutils-2.47`, `glibc-2.44`,
   `systemd-261.2`, `linux-7.1.8`, publié le 2026-09-01.

## Ce qui n'a PAS été exécuté

- Aucun script shell n'a été lancé : ils exigent `bash`, `make`, `gcc`, root
  et un noyau Linux. Le poste est Windows et non élevé.
- Aucune source n'a été téléchargée (le manifeste est prêt, pas le cache).
- Aucune ligne de code NOVA Desktop n'existe encore.
- Aucune image n'a été produite, donc **aucun démarrage n'a été observé**.

---

## Prochaines étapes, dans l'ordre

| # | Action | Bloquant ? |
|---|---|---|
| 1 | ~~Choisir l'hôte de build~~ → **GitHub Actions ARM64** | ✅ décidé |
| 2 | Pousser le dépôt sur GitHub (public) et lancer `build-arm64` stage `prepare` | non |
| 3 | Valider `make sources` (90 + 2 tarballs) sur runner réel | non |
| 4 | Valider `make toolchain` puis `make temp-tools` | non |
| 5 | Écrire les 79 recettes chapitre 8 | oui pour `make system` |
| 6 | Lancer stage `full` → obtenir `NOVA-OS.img.xz` | — |
| 7 | Flasher et **observer le `login:` sur Pi réel** | — |
| 8 | Phase 6 : Mesa + Qt + labwc | après boot validé |

---

## Décisions techniques prises

| Décision | Raison |
|---|---|
| Rester fidèle au livre LFS plutôt que cross-compiler depuis x86 | chaque écart est un bug silencieux (TLS, crt1.o, détection de features) |
| `defconfig` Raspberry Pi + fragments, jamais un `.config` manuel | une defconfig manuelle de SoC casse des centaines d'options |
| Un `config.txt` par modèle, PARTUUID dans `cmdline.txt` | le nom du périphérique change (SD/USB/NVMe) |
| Inter/Inter Display/JetBrains Mono au lieu de SF Pro | SF Pro est propriétaire ; Inter est OFL |
| labwc plutôt qu'un compositeur maison | wlroots fournit DRM/KMS/session ; stabilité prioritaire |
| Scripts qui échouent fort, avec tampons d'idempotence | reprise après 6 h de build sans tout refaire |

---

## Risques identifiés

| Risque | Impact | Mitigation |
|---|---|---|
| Build ch. 8 = 79 recettes à écrire | plusieurs jours de travail | ordre + format déjà figés, runner opérationnel |
| `sed '6031s/$add_dir//'` dépend du numéro de ligne | cassant si la version change | épinglé sur binutils-2.47 exactement |
| Pi 5 : `vc4-kms-v3d` encore évolutif | pas de Wayland accéléré | marqué « à valider » dans `config.txt.rpi5` |
| OneDrive comme racine de build | corruption / lenteur | `nova_guard_workspace` avertit, `NOVA_BUILD_ROOT` dédié |
| 96 Go libres seulement | build desktop Qt impossible | workspace sur disque séparé recommandé |

---

## 2026-12-11 — Build automatisé sur GitHub Actions (ARM64 réel)

### Ce qui a changé
- `scripts/45-chapter7.sh` + `packages/ch07/` : chapitre 7 complet (7.5
  répertoires FHS, 7.6 /etc/passwd /etc/group /etc/hosts /etc/mtab + tester +
  journaux, 7.7-7.13 gettext/bison/perl/zlib/mpdecimal/texinfo/util-linux,
  7.14 nettoyage). `packages/ch07/ORDER.tsv` : 7 recettes.
- `packages/ch08/` : 80 recettes + ORDER (8 patches LFS en manifeste,
  référencées dans les recettes ; `glibc-fhs` et `glibc-upstream` sont
  appliquées en chapitre 5 *et* chapitre 8 ; les patches `sysvinit` /
  `sysklogd` ont été retirés puisque NOVA OS choisit systemd, pas sysvinit).
- Chapitre 7 = chapitre absent jusqu'ici : sans lui, le chroot n'avait ni make,
  ni /etc/passwd, ni tester → chapitre 8 impossible.
- Sources hors image : `scripts/20-prepare-disk.sh` rassemble tous les
  tarballs/patches dans un répertoire hôte et les monte en bind sur
  $LFS/sources. Mode `--attach` pour reprendre une image existante ; plus de
  trap qui détachait le loop device. Fin de image : démontage des montages
  virtuels, du bind sources, puis du rootfs.
- `20-prepare-disk.sh` : image GPT p1 FAT32 `NOVA_BOOT` 4 MiB→516 MiB +
  p2 ext4 `NOVA_ROOT`, `root=PARTUUID=`, rien dans l'image hors le rootfs.
- `scripts/00-host-check.sh` : version scanner réécrit (premier x.y[.z], pas le
  dernier) ; FAILs "version illisible" corrigés.
- `scripts/90-finalize.sh` : contrôles bloquants alignés sur l'ordre réel
  (/etc/fstab écrit par build-image avec le PARTUUID ; /etc/os-release présent).
- `image-builder/build-image.sh` : démontage complet avant umount $LFS ;
  kernel/DTB/firmware exigés réellement (pas de faux .img) ; sorties
  NOVA-OS-<board>.img + .img.xz + MANIFEST sha256.
- Kernel : `raspberrypi/linux` rpi-6.18.y @ 7e257d16..., firmware @ 73879f6c... ;
  bcm2712_defconfig (rpi5) / bcm2711_defconfig (rpi4) + fragments ;
  kernel_2712.img / kernel8.img + bcm2712-rpi-5-b.dtb / bcm2711-rpi-4-b.dtb +
  overlays ; Pi4 ≠ Pi5, rien n'est interchangeable.
- CI : `.github/workflows/build-arm64.yml` `ubuntu-24.04-arm`, disk_gb, cache
  sources + image (reprise `.nova-stamps`), chapitre 7 + 8 + 9 + 11 + noyau +
  image, démontage, artifacts image + logs. `ci.yml` shellcheck corrigé
  (SC2034/SC2154 exclusions documentées, corrections réelles SC2115/SC2164...).
- Binutils 2.47 · GCC 16.2.0 · glibc 2.44 · systemd 261.2 · Perl 5.44 ·
  Python 3.14 · Linux (LFS) 7.1.8 ; noyau RPi rpi-6.18.y.

### Tests
- `tests/run-all.sh` : 23 PASS / 0 FAIL (repo).
- `bash -n` : 114 scripts, 0 erreur.
- shellcheck local (0.10.0) `-S warning` : 0 problème (hors exclusions listées).
- CI `.github/workflows/ci.yml` : succès.
- **Build ARM64 complet : RÉUSSI par le run CI build-arm64 #32**
  (`ubuntu-24.04-arm`, carte rpi5, rootfs 12 Gio) :
  - chapitres 5, 6, 7, 8, 9, 11, noyau Raspberry Pi et assemblage d'image
  - image brute 13 Gio, 2 partitions (1: FAT32 NOVA_BOOT, 2: ext4 NOVA_ROOT)
  - `NOVA-OS-rpi5.img.xz` : 2,1 Gio
  - sha256 de `NOVA-OS-rpi5.img` :
    `cfff58c8d13551d3738e5001b51c540db069117fabd49123312fc1ddf77c4a29`
  - artifact GitHub : `NOVA-OS-rpi5` (2,2 Go annoncés par l'API)
  - cmdline : `root=PARTUUID=afc6dcd8-0fd8-4040-a39b-4849f097aa6f`
  - **vérifié localement** : `.img.xz` 2 221 663 552 octets, sha256
    `f7657b58…` = manifeste ; décompression complète en flux, sha256 de
    l'image = `cfff58c8…` = manifeste (les deux MATCH)
  - **réserve** : ce run est une reprise sur image cache. Chapitre 6 :
    1 construit (ncurses), 16 ignorés ; chapitre 8 : **0 construit,
    80 ignorés** (tampons hérités des runs précédents) ; chapitre 9/11 en
    quelques secondes. Le noyau est bien compilé par ce run, mais le rootfs
    vient d'un empilement de builds antérieurs, pas d'une reconstruction
    complète vérifiée. Une reconstruction propre (cache vidé) reste à faire
    avant de considérer l'image comme reproductible.

## 2026-12-13 (soir) — image BCM2711 pour Pi 400

- Support Pi 400 : le Pi 400 est un BCM2711 (comme le Pi 4B). Le firmware
  BCM2711 choisit maintenant son DTB parmi `bcm2711-rpi-4-b.dtb`,
  `bcm2711-rpi-400.dtb` et `bcm2711-rpi-cm4.dtb` (`config.txt` rpi4 sans
  `device_tree` forcé, couche `[pi400]` existante).
- Run CI `build-arm64` `rpi4` / stage `image` : **SUCCÈS**
  (`restore_board=rpi5` : rootfs finalisé repris du cache, noyau BCM2711
  recompilé, image réassemblée ; aucune étape 5→11 rejouée).
- `NOVA-OS-rpi4.img.xz` : 2 237 982 392 octets, sha256
  `4d92df2a7f6c3641cfbe2c435455fc4fd814d03d07405fb831084900bb007575`
  (conforme au manifeste ; CRC xz vérifié à la décompression).
- Partition boot inspectée : `kernel8.img`, DTB 4B/400/CM4, `start4.elf`,
  `fixup4.dat`, overlays, `config.txt` sans `device_tree`, cmdline
  `root=PARTUUID=afc6dcd8-0fd8-4040-a39b-4849f097aa6f`.
- Même réserve que pour rpi5 : rootfs issu du cache (chapitre 8 non
  reconstruit), **pas encore démarré sur matériel réel**.

### Pas encore vérifié
- Image `.img` produite par CI mais **non testée sur matériel réel**.
- `nova-pkg`, NOVA Desktop Qt/QML, apps, branding runtime : phases suivantes.
- Boot hardware RPi4/Pi5 : requiert une carte physique + test `nova login:`.
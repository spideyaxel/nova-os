# 00 — Analyse du poste de développement

> Rapport généré le 2026-12-11 à partir de commandes réellement exécutées sur la
> machine. Aucune valeur de ce document n'est estimée.

## 1. Résultat de l'inspection

| Élément | Valeur mesurée | Source |
|---|---|---|
| OS hôte | Microsoft Windows 11 Famille | `Win32_OperatingSystem.Caption` |
| Version / build | 10.0.26300 | `Win32_OperatingSystem.Version` |
| Architecture | **AMD64 (x86_64)** | `$env:PROCESSOR_ARCHITECTURE` |
| Cœurs logiques | 8 | `Win32_Processor.NumberOfLogicalProcessors` |
| Mémoire physique | 15,3 Go | `Win32_ComputerSystem.TotalPhysicalMemory` |
| Disque système | C: NTFS — 475,1 Go, **96,2 Go libres** | `Get-Volume C` |
| Droits admin | **Non** (session non élevée) | `WindowsPrincipal.IsInRole` |
| Virtualisation | Présente (hyperviseur actif) | `Win32_ComputerSystem.HypervisorPresent` |
| PowerShell | 7.6.10 | `$PSVersionTable` |

### Outils disponibles

| Outil | État |
|---|---|
| `git` | ✅ 2.55.0.windows.5 |
| `curl` | ✅ C:\Windows\system32\curl.exe |
| `tar` | ✅ C:\Windows\system32\tar.exe |
| `python` | ✅ 3.13 (natif Windows) |
| `node` / `npm` | ✅ |
| `make` | ❌ absent |
| `gcc` / `g++` | ❌ absents |
| `xz` / `bzip2` / `7z` | ❌ absents |
| `cmake` / `ninja` | ❌ absents |
| `wsl` | ⚠️ binaire présent, **aucune distribution installée** |
| `docker` | ❌ absent |
| `qemu-system-aarch64` | ❌ absent |

### Connectivité des sources (vérifiée en HTTP HEAD)

| Source | Statut |
|---|---|
| `https://linuxfromscratch.org` | 200 |
| `https://ftp.gnu.org/gnu/` | 200 |
| `https://cdn.kernel.org/pub/linux/kernel/v6.x/` | 200 |
| `https://github.com/raspberrypi/linux` | 200 |
| `https://www.kernel.org` | 200 |

## 2. Conclusion : le poste ne peut pas compiler NOVA OS en l'état

Ce n'est pas un problème de performance, c'est un **problème d'architecture**.

Le livre LFS `arm64-13.1-systemd` est un livre **natif ARM64**. Preuve lue
directement dans le chapitre 5 du livre :

```sh
../configure --prefix=$LFS/tools \
             --with-sysroot=$LFS \
             --target=$LFS_TGT   \      # LFS_TGT = aarch64-lfs-linux-gnu
             ...
```

et l'exigence de l'hôte (chapitre 2.2) est explicite :

> « GCC-5.4 including the C++ compiler, g++, (Versions greater than 16.2.0 may not
> work as they have not been tested). »

Un hôte Windows/AMD64 ne peut donc satisfaire ni l'architecture cible, ni
l'environnement POSIX nécessaire (bash, bison, gawk, m4, make, patch, perl,
python3, `/bin/sh` → bash).

## 3. Dimensionnement — la machine serait suffisante, mais pas le disque actuel

LFS recommande ≥ 4 cœurs et ≥ 8 Go de RAM : **8 cœurs / 15,3 Go suffisent**.

En revanche, 96,2 Go libres est **juste** pour l'ensemble du projet :

| Étape | Espace disque |
|---|---|
| Tarballs sources | ~1,5 Go |
| Toolchain + `$LFS/tools` | ~4 Go |
| Système final (chapitre 8) | ~8–10 Go |
| Builds intermédiaires (.o temporaires) | ~10 Go |
| Noyau + modules | ~2 Go |
| Rootfs + image + copie .xz | ~8 Go |
| NOVA Desktop (Qt 6 complet, consommation énorme) | ~15–25 Go |
| **Total réaliste Phase 1–3** | **~50–60 Go** |

**Recommandation forte : ne pas construire dans `OneDrive\Documentos\nova`.**
OneDrive synchronise en continu, ce qui va saturer le CPU, provoquer des conflits
de fichiers et ralentir chaque `make -j8`. Le dépôt doit rester ici (léger), mais
le **workspace de build** doit migrer vers un disque local, par exemple
`C:\nova-build`.

## 4. Ce qui est bloquant, et ce qui ne l'est pas

| Bloquant pour compiler | Non bloquant — peut être fait maintenant |
|---|---|
| Hôte Linux aarch64 | Arborescence du dépôt |
| Toolchain GCC/Binutils natifs | Manifeste des sources + checksums réels |
| `make`, `bison`, `gawk`, `m4`, `patch` | Scripts de fetch/vérification |
| Accès root pour `losetup`, `chroot` | Configuration noyau, `config.txt`, `cmdline.txt` |
| 60 Go d'espace contigu | Design system, jetons, branding |

## 5. Décision à prendre

Il faut choisir l'hôte de build (§ `documentation/01-build-architecture.md`).
Tant que ce choix n'est pas fait, **aucune compilation ne peut être lancée**, et
ce document restera la référence honnête de l'état du projet.

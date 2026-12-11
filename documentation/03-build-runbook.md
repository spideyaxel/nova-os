# 03 — Runbook de construction

Procédure réelle, dans l'ordre, avec ce qui est attendu à chaque étape et les
échecs typiques. Rien ici n'a été exécuté sur le poste Windows actuel
(voir `00-host-analysis.md`) : ce runbook s'exécute sur un hôte Linux aarch64.

---

## 0. Se préparer (une fois)

```bash
# dépôt
git clone <repo> nova && cd nova

# outils hôte (Debian/Ubuntu arm64)
sudo apt update
sudo apt install -y build-essential bison gawk gcc g++ m4 make patch perl \
     python3 texinfo xz-utils curl git bc libssl-dev \
     parted dosfstools e2fsprogs rsync

# espace de travail HORS OneDrive
export NOVA_BUILD_ROOT=/srv/nova-build
sudo mkdir -p "$NOVA_BUILD_ROOT"
sudo chown "$USER" "$NOVA_BUILD_ROOT"
```

**Vérification :**

```bash
make host-check
```
Attendu : aucune ligne `FAIL`. Les `WARN` sur l'espace disque sont acceptables
jusqu'à 30 Gio, pas en dessous.

---

## 1. Sources (≈ 15 min, ~1,5 Go)

```bash
make sources          # 91 paquets + 9 patches LFS
make sources-extra    # noyau rpi-6.18.y + firmware Raspberry Pi
```

Attendu : `toutes les sources sont présentes et vérifiées.`

Échecs typiques :

| Symptôme | Cause | Correction |
|---|---|---|
| `MD5 invalide` | miroir corrompu ou proxy qui réécrit | supprimer le fichier dans `sources/cache/lfs/` et relancer |
| `pas de MD5 upstream … TOFU` | tarball hébergé par LFS (bootscripts, sysvinit) | normal, le SHA-256 est épinglé au premier téléchargement |
| `SHA-256 différent de l'épinglage TOFU` | le fichier a changé en amont | **ne pas contourner** : vérifier manuellement avant de mettre à jour `lfs-tufo.tsv` |

---

## 2. Disque cible (≈ 1 min)

```bash
sudo -E NOVA_BOARD=rpi5 NOVA_DISK_SIZE_GB=8 make disk
```

Attendu : deux partitions créées, montées sur `/mnt/nova` et
`/mnt/nova/boot/firmware`, `output/disk-rpi5.env` écrit avec les PARTUUID.

> Le montage doit rester actif pendant tout le build. Ne pas redémarrer.

---

## 3. Compte de build et arborescence (≈ 1 min)

```bash
sudo -E make build-user
```

Attendu : `/mnt/nova/usr`, `/bin -> usr/bin`, compte `lfs` avec
`~/.bashrc` contenant `LFS_TGT=aarch64-lfs-linux-gnu`.

**Vérification :**

```bash
sudo -u lfs -i bash -c 'echo $LFS_TGT; nproc'
```

---

## 4. Toolchain (≈ 1 h 30 sur Pi 5, ≈ 3 h sur Pi 4)

```bash
sudo -E make toolchain
```

Sous-étapes : binutils (pass 1) → gcc (pass 1) → headers → glibc → libstdc++.

Attendu à la fin :

```
aarch64-lfs-linux-gnu-gcc (GCC) 16.2.0
aarch64-lfs-linux-gnu-ld (GNU Binutils) 2.47
Phase 1 terminée — toolchain opérationnelle.
```

Échecs typiques :

| Symptôme | Cause | Correction |
|---|---|---|
| `gcc-pass1` échoue sur `mpfr` | tarball mpfr/gmp/mpc absent de `$LFS/sources` | relancer `make sources` |
| `glibc` échoue sur `libc.so` | hôte non aarch64 | revenir à `documentation/01-build-architecture.md` |
| `configure: error: cannot run C compiled programs` | GCC hôte > 16.2.0 | utiliser un conteneur avec GCC 16.2.0 |

---

## 5. Outils temporaires (≈ 1 h)

```bash
sudo -E make temp-tools
```

17 recettes du chapitre 6, extraites fraîchement à chaque fois.

Attendu : `construits : 17   ignorés : 0   échecs : 0`

Reprise possible : `--only 09-grep` ou `--force` sur un paquet précis.

---

## 6. Chroot (chapitre 7)

```bash
sudo -E make chroot
```

Attendu : prompt `(nova chroot) root:/#`, `bash --version` répondant 5.3,
`/nova` accessible (dépôt bind-monté).

Sortie : `exit`. Les montages restent ; `--umount` pour les libérer.

---

## 7. Système final (chapitre 8 — le plus long : 3 à 6 h)

```bash
sudo -E make system
```

Tant que les 79 recettes ne sont pas toutes écrites, le script s'arrête
volontairement :

```
système incomplet : N recette(s) manquante(s).
```

Inventaire :

```bash
sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/60-build-system.sh --check"
```

Le script n'écrit `system.incomplete` que s'il y a un échec réel ; il ne
déclare jamais un système valide partiellement.

---

## 8. Configuration (chapitre 9)

```bash
sudo -E make config
```

Attendu : réseau `systemd-networkd`, DNS, fuseau `Europe/Paris`,
`/etc/udev/rules.d/60-nova-backlight.rules`, `/etc/sysctl.d/60-nova.conf`.

---

## 9. Nettoyage (chapitre 11)

```bash
sudo -E make finalize          # développement : symboles conservés
sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/90-finalize.sh --strip"
```

---

## 10. Noyau (≈ 40 min sur Pi 5)

```bash
sudo -E NOVA_BOARD=rpi5 make kernel
```

Attendu :

```
CONFIG_CGROUPS=y
...
image installée : /mnt/nova/boot/firmware/kernel_2712.img
device tree installé : bcm2712-rpi-5-b.dtb
overlays installés : N fichiers
firmware installé : start5.elf
```

Le script **échoue** si une option critique de systemd manque après fusion des
fragments — c'est volontaire : un noyau sans cgroup ne démarre pas systemd.

---

## 11. Image (≈ 5 min + compression)

```bash
sudo -E NOVA_BOARD=rpi5 make image
```

Attendu :

```
image prête : output/NOVA-OS-rpi5.img
sha256  : <64 hex>
à écrire : output/NOVA-OS-rpi5.img.xz
```

Fichiers de sortie :

- `output/NOVA-OS-rpi5.img`
- `output/NOVA-OS-rpi5.img.xz`
- `output/MANIFEST` (hashs)
- `output/kernel-rpi5.config`

---

## 12. Écriture et test matériel

```bash
xz -dc output/NOVA-OS-rpi5.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
```

Puis :

1. Insérer la carte, alimenter le Pi, écran HDMI branché.
2. Observer la console série si disponible (`console=serial0,115200`).
3. Ce qui doit apparaître : firmware → noyau → `systemd` → `nova login:`.

**Tant que ce `login:` n'a pas été vu sur un Pi réel, l'image n'est pas
« amorçable » au sens du projet.**

Journal attendu en cas de succès :

```
[    0.000000] Booting Linux on physical CPU 0x0000000000
[    0.000000] Linux version 6.18.x-nova ...
systemd 261.2 running in system mode
Reached target Multi-User System.
nova login:
```

---

## 13. Dépannage matériel

| Symptom | Piste |
|---|---|
| Écran noir, aucune activité LED | `config.txt` : vérifier `kernel=` et le nom du `.dtb` |
| `Kernel panic - not syncing: VFS: Unable to mount root fs` | PARTUUID erroné dans `cmdline.txt` |
| Redémarrage en boucle | alimentation insuffisante (Pi 5 : 5 V / 5 A) |
| Boot mais pas de réseau | interface non `e*` → adapter `10-nova-dhcp.network` |
| `start4.elf not found` | firmware non copié → relancer `make kernel` après `make sources-extra` |

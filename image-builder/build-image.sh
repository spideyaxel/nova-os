#!/usr/bin/env bash
# NOVA OS — Phase 5 / étape 90
# Assemble l'image finale amorçable : firmware + noyau + device trees +
# config.txt + cmdline.txt + rootfs ext4, puis produit NOVA-OS.img et .img.xz.
#
#   sudo -E NOVA_BOARD=rpi5 bash image-builder/build-image.sh
#   sudo -E NOVA_BOARD=rpi5 bash image-builder/build-image.sh --no-compress
#
# Prérequis : le rootfs doit avoir été construit (60-build-system.sh) et le
# noyau installé (80-build-kernel.sh). Le script REFUSE de produire une image
# si les fichiers de démarrage indispensables sont absents : il ne fabrique
# jamais un fichier .img qui « a l'air » valide mais ne démarre pas.

set -uo pipefail

NOVA_STEP="90-build-image"
# shellcheck source=../scripts/lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../scripts/lib/common.sh"
nova_log_init

require_root
require_cmd lsblk blkid mount umount sha256sum xz

LFS="${LFS:-/mnt/nova}"
NOVA_BOARD="${NOVA_BOARD:-rpi5}"
BOOTDIR="$LFS/boot/firmware"
COMPRESS=1
[[ "${1:-}" == "--no-compress" ]] && COMPRESS=0

IMG="${NOVA_OUTPUT}/NOVA-OS-${NOVA_BOARD}.img"
BOOT_TMPL="$NOVA_ROOT/boot/config.txt.${NOVA_BOARD}"
CMDLINE_TMPL="$NOVA_ROOT/boot/cmdline.txt.tmpl"

mountpoint -q "$LFS" || die "$LFS n'est pas monté (scripts/20-prepare-disk.sh)"

# ---------------------------------------------------------------------------
log_step "Contrôle des prérequis de démarrage"

case "$NOVA_BOARD" in
    rpi4) KERNEL="kernel8.img"
          # Pi 4B et Pi 400 : les deux DTB doivent être présents (le firmware
          # choisit selon le modèle, config.txt ne force pas device_tree).
          DTB="bcm2711-rpi-4-b.dtb bcm2711-rpi-400.dtb"
          FW="start4.elf fixup4.dat" ;;
    rpi5) KERNEL="kernel_2712.img";    DTB="bcm2712-rpi-5-b.dtb"; FW="" ;;
    *) die "NOVA_BOARD invalide : $NOVA_BOARD" ;;
esac

missing=0
for f in "$KERNEL" $DTB $FW; do
    if [[ -f "$BOOTDIR/$f" ]]; then
        log_ok "$f"
    else
        log_error "manquant : $BOOTDIR/$f"
        missing=$((missing + 1))
    fi
done
[[ -d "$BOOTDIR/overlays" ]] || { log_error "overlays/ absent"; missing=$((missing + 1)); }

# Le rootfs doit contenir les binaires essentiels, sinon l'image est un fantôme
for f in /usr/bin/bash /usr/lib/systemd/systemd /etc/os-release; do
    [[ -e "$LFS$f" ]] || { log_error "rootfs incomplet : $f absent"; missing=$((missing + 1)); }
done

if (( missing > 0 )); then
    die "$missing prérequis manquant(s) — image NON générée.
   Construire d'abord : make system puis make kernel"
fi
log_ok "prérequis de démarrage présents"

# ---------------------------------------------------------------------------
log_step "Installation des fichiers de démarrage"

install -Dm644 "$BOOT_TMPL" "$BOOTDIR/config.txt"
log_ok "config.txt ($NOVA_BOARD)"

# PARTUUID réel de la partition root, écrite dans cmdline.txt
ROOT_DEV="$(findmnt -no SOURCE --target "$LFS")"
ROOT_PARTUUID="$(blkid -s PARTUUID -o value "$ROOT_DEV" 2>/dev/null || true)"
[[ -n "$ROOT_PARTUUID" ]] || die "PARTUUID introuvable pour $ROOT_DEV"

sed "s/{{ROOT_PARTUUID}}/${ROOT_PARTUUID}/" "$CMDLINE_TMPL" \
    | grep -v '^#' | grep -v '^$' | tr -d '\n' > "$BOOTDIR/cmdline.txt"
printf '\n' >> "$BOOTDIR/cmdline.txt"
log_ok "cmdline.txt (root=PARTUUID=$ROOT_PARTUUID)"

# marqueur d'identité lu par le shell NOVA au démarrage
cat > "$BOOTDIR/nova-board" <<EOF
board=${NOVA_BOARD}
soc=${NOVA_BOARD}
kernel=${KERNEL}
dtb=${DTB}
generated=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF

# ---------------------------------------------------------------------------
log_step "Configuration du rootfs"

BOOT_PARTUUID="$(blkid -s PARTUUID -o value "$(findmnt -no SOURCE --target "$BOOTDIR")" 2>/dev/null || true)"

mkdir -p "$LFS/etc"
cat > "$LFS/etc/fstab" <<EOF
# NOVA OS — /etc/fstab (généré)
# Les PARTUUID sont stables entre cartes SD, clés USB et NVMe.
PARTUUID=${ROOT_PARTUUID}  /               ext4  defaults,noatime  0 1
PARTUUID=${BOOT_PARTUUID}  /boot/firmware  vfat  defaults,noatime  0 2
EOF
log_ok "/etc/fstab"

cat > "$LFS/etc/os-release" <<'EOF'
NAME="NOVA OS"
PRETTY_NAME="NOVA OS 0.1 (Nebula)"
ID=nova
ID_LIKE=linux
VERSION="0.1"
VERSION_ID="0.1"
VERSION_CODENAME=nebula
HOME_URL="https://nova-os.local"
SUPPORT_URL="https://nova-os.local/support"
BUG_REPORT_URL="https://nova-os.local/issues"
EOF
log_ok "/etc/os-release"

echo "nova" > "$LFS/etc/hostname"
cat > "$LFS/etc/hosts" <<'EOF'
127.0.0.1   localhost
::1         localhost
127.0.1.1   nova
EOF
log_ok "/etc/hostname + /etc/hosts"

# ---------------------------------------------------------------------------
log_step "Synchronisation et démontage"
sync

# Les systèmes de fichiers virtuels du chroot (scripts/50-enter-chroot.sh) sont
# encore montés sous $LFS à ce stade. Il faut les retirer AVANT $LFS, sinon le
# noyau refuse le démontage et aucune image ne peut être produite.
for p in nova run sys proc dev/pts dev/shm dev; do
    if mountpoint -q "$LFS/$p" 2>/dev/null; then
        umount -l "$LFS/$p" 2>/dev/null && log_info "démonté \$LFS/$p" || true
    fi
done

# Le répertoire des sources est un bind mount de l'hôte (scripts/20-prepare-disk.sh) :
# tant qu'il est monté, le noyau refuse de démonter $LFS ("target is busy").
if mountpoint -q "$LFS/sources" 2>/dev/null; then
    umount "$LFS/sources" || umount -l "$LFS/sources" || die "démontage de \$LFS/sources impossible"
    log_info "sources hôte démontées"
fi

mountpoint -q "$BOOTDIR" && umount "$BOOTDIR" || true
sync
umount "$LFS" || die "démontage du rootfs impossible (fichier encore ouvert ?)"
log_ok "systèmes de fichiers démontés"

# ---------------------------------------------------------------------------
log_step "Vérification de l'image"
[[ -f "$IMG" ]] || die "image absente : $IMG"

SIZE_H="$(du -h "$IMG" | cut -f1)"
log_info "image : $IMG ($SIZE_H)"

# Vérifie que la table de partitions est lisible et contient nos 2 partitions
PARTS="$(parted -s "$IMG" unit MiB print 2>/dev/null | awk '/^ [0-9]/{print $1":"$5}')"
log_info "partitions : $PARTS"
[[ "$(echo "$PARTS" | wc -l)" -ge 2 ]] || die "table de partitions invalide"

SHA="$(sha256sum "$IMG" | cut -d' ' -f1)"

# ---------------------------------------------------------------------------
XZ_NAME=""
if [[ $COMPRESS -eq 1 ]]; then
    log_step "Compression xz (peut prendre plusieurs minutes)"
    XZ_NAME="${IMG}.xz"
    if [[ -f "$XZ_NAME" ]]; then rm -f "$XZ_NAME"; fi
    xz -T0 -9 --check=crc32 -k -c "$IMG" > "$XZ_NAME" || die "compression xz échouée"
    XZ_SHA="$(sha256sum "$XZ_NAME" | cut -d' ' -f1)"
    log_ok "$XZ_NAME ($(du -h "$XZ_NAME" | cut -f1))"
fi

# ---------------------------------------------------------------------------
log_step "Manifeste"
{
    printf '# NOVA OS — artefacts produits\n'
    printf '# date : %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    printf '# board: %s\n\n' "$NOVA_BOARD"
    printf '%-40s %s\n' "$(basename -- "$IMG")" "$SHA"
    [[ -n "$XZ_NAME" ]] && printf '%-40s %s\n' "$(basename -- "$XZ_NAME")" "$XZ_SHA"
} >> "$NOVA_OUTPUT/MANIFEST"

log_ok "image prête : $IMG"
log_info "sha256  : $SHA"
if [[ -n "$XZ_NAME" ]]; then
    log_info "à écrire : $XZ_NAME"
    log_info "commande : xz -dc $XZ_NAME | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync"
fi
log_warn "Cette image n'a PAS été testée sur matériel réel par ce script."
log_warn "Le démarrage doit être vérifié sur un Raspberry Pi $NOVA_BOARD avant toute annonce."

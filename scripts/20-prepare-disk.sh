#!/usr/bin/env bash
# NOVA OS — Phase 1 / étape 20
# Crée le disque cible : image GPT, p1 FAT32 (boot firmware), p2 ext4 (root),
# puis monte p2 sur $LFS pour que le livre LFS construise dedans.
#
#   sudo -E NOVA_BOARD=rpi5 NOVA_DISK_SIZE_GB=8 bash scripts/20-prepare-disk.sh
#   sudo -E bash scripts/20-prepare-disk.sh --reset   # DÉTRUIT l'image existante
#
# Le montage est conservé pour les étapes suivantes ; démonter avec
#   sudo bash scripts/20-prepare-disk.sh --umount

set -uo pipefail

NOVA_STEP="20-prepare-disk"
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

require_root
require_cmd parted losetup mkfs.vfat mkfs.ext4 mount findmnt

NOVA_BOARD="${NOVA_BOARD:-rpi5}"
NOVA_DISK_SIZE_GB="${NOVA_DISK_SIZE_GB:-8}"
LFS="${LFS:-/mnt/nova}"
IMG="${NOVA_OUTPUT}/NOVA-OS-${NOVA_BOARD}.img"
BOOT_MNT="${LFS}/boot/firmware"
ACTION="build"

case "${1:-}" in
    --reset)  ACTION="reset" ;;
    --umount) ACTION="umount" ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    "") ;;
    *) die "option inconnue : $1" ;;
esac

export LFS

# ---------------------------------------------------------------------------
loop_device_for() {
    losetup -j "$IMG" 2>/dev/null | cut -d: -f1 | head -n1
}

do_umount() {
    local loop
    loop="$(loop_device_for)"
    for m in "$BOOT_MNT" "$LFS"; do
        if mountpoint -q "$m"; then
            log_info "démontage $m"
            umount "$m" || umount -l "$m" || true
        fi
    done
    if [[ -n "$loop" ]]; then
        log_info "détachement $loop"
        losetup -d "$loop" || true
    fi
}

if [[ "$ACTION" == "umount" ]]; then
    do_umount
    log_ok "disque démonté."
    exit 0
fi

# ---------------------------------------------------------------------------
if [[ "$ACTION" == "reset" ]]; then
    log_warn "suppression de l'image existante : $IMG"
    do_umount
    rm -f "$IMG"
fi

if [[ -f "$IMG" ]]; then
    die "l'image existe déjà : $IMG
   -> utiliser --reset pour la recréer, ou --umount pour libérer les montages."
fi

mkdir -p "$LFS" "$BOOT_MNT"

# ---------------------------------------------------------------------------
log_step "Création de l'image $NOVA_BOARD (${NOVA_DISK_SIZE_GB} Gio)"

truncate -s "${NOVA_DISK_SIZE_GB}G" "$IMG" || die "truncate impossible"

# GPT + 2 partitions. La première doit être FAT32 : c'est la seule que le
# firmware Raspberry Pi sait lire au boot.
parted -s "$IMG" \
    mklabel gpt \
    mkpart NOVA_BOOT fat32 4MiB 516MiB \
    mkpart NOVA_ROOT ext4 516MiB 100% \
    set 1 esp on \
    || die "parted a échoué"

# PARTUUID reproductibles : utile pour cmdline.txt stable entre cartes.
sgdisk --randomize-guids "$IMG" >/dev/null 2>&1 || true

LOOP="$(losetup --find --show --partscan "$IMG")" || die "losetup impossible"
log_info "loop device : $LOOP"
trap 'losetup -d "$LOOP" 2>/dev/null || true' EXIT

# udev peut mettre un instant à exposer les partitions
for _ in {1..20}; do [[ -b "${LOOP}p1" && -b "${LOOP}p2" ]] && break; sleep 0.25; done
[[ -b "${LOOP}p1" ]] || die "partition 1 introuvable (${LOOP}p1)"
[[ -b "${LOOP}p2" ]] || die "partition 2 introuvable (${LOOP}p2)"

log_step "Formatage"
run_logged "mkfs.vfat p1" mkfs.vfat -F 32 -n NOVA_BOOT -s 8 "${LOOP}p1" || die "mkfs.vfat a échoué"
run_logged "mkfs.ext4 p2" mkfs.ext4 -q -L NOVA_ROOT -m 1 -E lazy_itable_init=1 "${LOOP}p2" || die "mkfs.ext4 a échoué"

log_step "Montage sur $LFS"
mount "${LOOP}p2" "$LFS" || die "montage root impossible"
mkdir -p "$BOOT_MNT"
mount "${LOOP}p1" "$BOOT_MNT" || die "montage boot impossible"

BOOT_PARTUUID="$(blkid -s PARTUUID -o value "${LOOP}p1")"
ROOT_PARTUUID="$(blkid -s PARTUUID -o value "${LOOP}p2")"
[[ -n "$ROOT_PARTUUID" ]] || die "PARTUUID root introuvable"

cat > "${NOVA_OUTPUT}/disk-${NOVA_BOARD}.env" <<EOF
# Généré par scripts/20-prepare-disk.sh — ne pas éditer à la main
NOVA_IMAGE=${IMG}
NOVA_LOOP=${LOOP}
NOVA_BOOT_PARTUUID=${BOOT_PARTUUID}
NOVA_ROOT_PARTUUID=${ROOT_PARTUUID}
NOVA_BOARD=${NOVA_BOARD}
EOF

log_ok "disque prêt"
log_info "root PARTUUID : $ROOT_PARTUUID"
log_info "boot PARTUUID : $BOOT_PARTUUID"
log_info "prochaine étape : sudo -E bash scripts/05-create-build-env.sh"

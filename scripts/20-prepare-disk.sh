#!/usr/bin/env bash
# NOVA OS — Phase 1 / étape 20
# Crée (ou ré-attache) le disque cible : image GPT, p1 FAT32 (firmware),
# p2 ext4 (root), puis monte p2 sur $LFS pour que le livre construise dedans.
#
#   sudo -E NOVA_BOARD=rpi5 NOVA_DISK_SIZE_GB=8 bash scripts/20-prepare-disk.sh
#   sudo -E bash scripts/20-prepare-disk.sh --attach   # reprend une image existante
#   sudo -E bash scripts/20-prepare-disk.sh --reset    # DÉTRUIT l'image existante
#   sudo -E bash scripts/20-prepare-disk.sh --umount   # libère les montages
#
# Les sources du livre ne sont PAS stockées dans l'image : elles sont
# rassemblées dans un répertoire hôte puis montées en bind sur $LFS/sources.
# Sans cela, 1,2 Gio de tarballs et 3 Gio de répertoires de compilation
# s'accumuleraient dans une image de 8 Gio, qui déborderait en plein chapitre 8.
#
# Le montage est conservé pour les étapes suivantes ; démonter avec --umount.

set -uo pipefail

NOVA_STEP="20-prepare-disk"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

require_root
require_cmd parted losetup mkfs.vfat mkfs.ext4 mount findmnt blkid

NOVA_BOARD="${NOVA_BOARD:-rpi5}"
NOVA_DISK_SIZE_GB="${NOVA_DISK_SIZE_GB:-8}"
LFS="${LFS:-/mnt/nova}"
IMG="${NOVA_OUTPUT}/NOVA-OS-${NOVA_BOARD}.img"
BOOT_MNT="${LFS}/boot/firmware"
STAGE="${NOVA_SRC_STAGE:-/var/tmp/nova-sources}"
ACTION="build"

case "${1:-}" in
    --reset)  ACTION="reset" ;;
    --attach) ACTION="attach" ;;
    --umount) ACTION="umount" ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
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
    # Les sources montées en bind doivent partir AVANT le reste : sinon le
    # noyau refuse de démonter $LFS ("target is busy").
    if mountpoint -q "$LFS/sources" 2>/dev/null; then
        umount "$LFS/sources" || umount -l "$LFS/sources" || true
        log_info "sources démontées de $LFS/sources"
    fi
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

# Rassemble tous les tarballs et patches du manifeste dans un répertoire hôte.
# Liens physiques quand c'est possible (instantané, aucun espace consommé),
# copie sinon.
populate_stage() {
    local src n=0
    mkdir -p "$STAGE"
    # *.zip : sqlite-doc-*.zip (le livre l'extrait pour les pages html).
    for src in "$NOVA_CACHE"/lfs/*.tar.* "$NOVA_CACHE"/lfs/*.tar "$NOVA_CACHE"/lfs/*.zip "$NOVA_SOURCES"/patches/lfs/*.patch; do
        [[ -f "$src" ]] || continue
        n=$((n + 1))
        [[ -f "$STAGE/$(basename -- "$src")" ]] && continue
        cp -al "$src" "$STAGE/" 2>/dev/null || cp -a "$src" "$STAGE/"
    done
    log_info "sources rassemblées : $n fichier(s) dans $STAGE"
    # Nombre attendu = lignes des deux manifestes (paquets + patches).
    local expected
    expected=$(( $(grep -vc '^#' "$NOVA_MANIFEST/lfs-packages.tsv" 2>/dev/null || echo 0) \
                + $(grep -vc '^#' "$NOVA_MANIFEST/lfs-patches.tsv" 2>/dev/null || echo 0) ))
    if (( n < expected )); then
        log_warn "$n/$expected fichiers seulement : lancer 'make sources' avant le build"
    fi
}

mount_stage() {
    populate_stage
    mkdir -p "$LFS/sources"
    if ! mountpoint -q "$LFS/sources" 2>/dev/null; then
        mount --bind "$STAGE" "$LFS/sources" || die "bind mount des sources impossible"
        # Les recettes écrivent dans /sources/.nova-work : le bind doit être
        # accessible en écriture par le compte lfs et par root dans le chroot.
        chmod 1777 "$LFS/sources" 2>/dev/null || true
    fi
    log_ok "sources montées sur $LFS/sources"
}

write_env() {
    local boot_uuid root_uuid
    boot_uuid="$(blkid -s PARTUUID -o value "${LOOP}p1")"
    root_uuid="$(blkid -s PARTUUID -o value "${LOOP}p2")"
    [[ -n "$root_uuid" ]] || die "PARTUUID root introuvable"
    cat > "${NOVA_OUTPUT}/disk-${NOVA_BOARD}.env" <<EOF
# Généré par scripts/20-prepare-disk.sh — ne pas éditer à la main
NOVA_IMAGE=${IMG}
NOVA_LOOP=${LOOP}
NOVA_BOOT_PARTUUID=${boot_uuid}
NOVA_ROOT_PARTUUID=${root_uuid}
NOVA_BOARD=${NOVA_BOARD}
EOF
}

# ---------------------------------------------------------------------------
if [[ "$ACTION" == "umount" ]]; then
    do_umount
    log_ok "disque démonté."
    exit 0
fi

if [[ "$ACTION" == "reset" ]]; then
    log_warn "suppression de l'image existante : $IMG"
    do_umount
    rm -f "$IMG"
fi

# ---------------------------------------------------------------------------
# Mode reprise : l'image existe déjà (cache CI ou build précédent).
# On la ré-attache SANS la reformater : les 6 heures de compilation déjà
# effectuées restent valides.
# ---------------------------------------------------------------------------
if [[ -f "$IMG" && "$ACTION" != "reset" ]]; then
    if [[ "$ACTION" == "build" ]]; then
        log_warn "image existante : $IMG"
        log_info "reprise (--attach) — utiliser --reset pour repartir de zéro"
    fi
    LOOP="$(loop_device_for)"
    if [[ -z "$LOOP" ]]; then
        LOOP="$(losetup --find --show --partscan "$IMG")" || die "losetup impossible"
    fi
    log_info "loop device : $LOOP"
    for _ in {1..20}; do [[ -b "${LOOP}p1" && -b "${LOOP}p2" ]] && break; sleep 0.25; done
    [[ -b "${LOOP}p1" ]] || die "partition 1 introuvable (${LOOP}p1)"
    [[ -b "${LOOP}p2" ]] || die "partition 2 introuvable (${LOOP}p2)"

    # Agrandissement à la demande : une image de 6 Gio déborde au chapitre 8
    # ("No space left on device" pendant l'installation de GCC). Si la
    # partition 2 est plus petite que l'image, on étend le fichier si besoin,
    # puis la partition, puis ext4. Aucune donnée n'est perdue : les tampons
    # des chapitres déjà construits restent valides. La condition porte sur la
    # PARTITION (pas sur le fichier) : une exécution interrompue après
    # truncate mais avant resizepart doit pouvoir reprendre.
    p2_bytes="$(blockdev --getsize64 "${LOOP}p2" 2>/dev/null || echo 0)"
    img_bytes="$(stat -c %s "$IMG")"
    want_bytes=$(( NOVA_DISK_SIZE_GB * 1024 * 1024 * 1024 ))
    if (( want_bytes > img_bytes )); then
        log_step "Agrandissement du fichier image : $(( img_bytes / 1024 / 1024 / 1024 )) Gio -> ${NOVA_DISK_SIZE_GB} Gio"
        mountpoint -q "$LFS" && umount "$LFS" || true
        mountpoint -q "$BOOT_MNT" && umount "$BOOT_MNT" || true
        truncate -s "${NOVA_DISK_SIZE_GB}G" "$IMG" || die "truncate (agrandissement) impossible"
        losetup -c "$LOOP" 2>/dev/null || true
        img_bytes="$want_bytes"
    fi
    if (( img_bytes > p2_bytes + 16*1024*1024 )); then
        log_step "Agrandissement de la partition racine : $(( p2_bytes / 1024 / 1024 / 1024 )) Gio -> ~$(( img_bytes / 1024 / 1024 / 1024 )) Gio"
        mountpoint -q "$LFS" && umount "$LFS" || true
        mountpoint -q "$BOOT_MNT" && umount "$BOOT_MNT" || true
        # Le GPT de secours est resté à l'ancienne fin du disque après le
        # truncate : sans sgdisk -e, parted refuse de redimensionner.
        if command -v sgdisk >/dev/null 2>&1; then
            sgdisk -e "$LOOP" >>"$_nova_logfile" 2>&1 || log_warn "sgdisk -e a échoué (GPT secondaire)"
        fi
        if ! parted -s "$LOOP" resizepart 2 100% >>"$_nova_logfile" 2>&1; then
            tail -n 5 "$_nova_logfile" >&2
            die "resizepart 2 impossible"
        fi
        partx -u "$LOOP" 2>/dev/null || partprobe "$LOOP" 2>/dev/null || true
        for _ in {1..20}; do [[ -b "${LOOP}p2" ]] && break; sleep 0.25; done
        e2fsck -f -y "${LOOP}p2" >>"$_nova_logfile" 2>&1 || true
        resize2fs "${LOOP}p2" >>"$_nova_logfile" 2>&1 || die "resize2fs impossible"
        log_ok "partition racine agrandie"
    fi

    mkdir -p "$LFS" "$BOOT_MNT"
    mountpoint -q "$LFS"         || mount "${LOOP}p2" "$LFS" || die "montage root impossible"
    mountpoint -q "$BOOT_MNT"    || mount "${LOOP}p1" "$BOOT_MNT" || die "montage boot impossible"
    mount_stage
    write_env
    log_ok "image ré-attachée"
    log_info "root PARTUUID : $(blkid -s PARTUUID -o value "${LOOP}p2")"
    log_info "espace disponible : $(df -h "$LFS" | tail -n1 | awk '{print $4}')"
    exit 0
fi

# ---------------------------------------------------------------------------
log_step "Création de l'image $NOVA_BOARD (${NOVA_DISK_SIZE_GB} Gio)"

mkdir -p "$LFS" "$BOOT_MNT" "$NOVA_OUTPUT"
truncate -s "${NOVA_DISK_SIZE_GB}G" "$IMG" || die "truncate impossible"

# GPT + 2 partitions. La première doit être FAT32 : c'est la seule que le
# firmware Raspberry Pi sait lire au boot.
parted -s "$IMG" \
    mklabel gpt \
    mkpart NOVA_BOOT fat32 4MiB 516MiB \
    mkpart NOVA_ROOT ext4 516MiB 100% \
    set 1 esp on \
    || die "parted a échoué"

LOOP="$(losetup --find --show --partscan "$IMG")" || die "losetup impossible"
log_info "loop device : $LOOP"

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
mount_stage

write_env

log_ok "disque prêt"
log_info "root PARTUUID : $(blkid -s PARTUUID -o value "${LOOP}p2")"
log_info "boot PARTUUID : $(blkid -s PARTUUID -o value "${LOOP}p1")"
log_info "prochaine étape : sudo -E bash scripts/25-setup-build-user.sh"

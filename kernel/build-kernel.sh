#!/usr/bin/env bash
# NOVA OS — Phase 4 / étape 80
# Compile le noyau Raspberry Pi + modules + device trees pour la carte ciblée.
#
#   sudo -E NOVA_BOARD=rpi5 bash kernel/build-kernel.sh
#   sudo -E NOVA_BOARD=rpi4 bash kernel/build-kernel.sh --menuconfig
#
# Base de configuration : defconfig OFFICIELLE du SoC, puis fusion des
# fragments NOVA. On ne réécrit jamais une defconfig à la main : le SoC
# dépend de centaines d'options choisies par les mainteneurs Raspberry Pi.
#
# Sorties :
#   $LFS/boot/firmware/kernel8.img        (rpi4)
#   $LFS/boot/firmware/kernel_2712.img    (rpi5)
#   $LFS/boot/firmware/*.dtb + overlays/
#   $LFS/lib/modules/<release>/

set -uo pipefail

NOVA_STEP="80-build-kernel"
# shellcheck source=../scripts/lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../scripts/lib/common.sh"
nova_log_init

require_root
require_cmd make tar find patch
require_cmd flex bison bc

LFS="${LFS:-/mnt/nova}"
NOVA_BOARD="${NOVA_BOARD:-rpi5}"
KSRC="${KSRC:-$NOVA_ROOT/kernel/linux}"
BUILD="${BUILD:-$NOVA_ROOT/kernel/build-$NOVA_BOARD}"
BOOTDIR="$LFS/boot/firmware"

MENUCONFIG=0
[[ "${1:-}" == "--menuconfig" ]] && MENUCONFIG=1

mountpoint -q "$LFS" || die "$LFS n'est pas monté"

# ---------------------------------------------------------------------------
# Table des cibles : chaque modèle a SA defconfig, SON image, SON dtb.
# ---------------------------------------------------------------------------
case "$NOVA_BOARD" in
    rpi4)
        SOC="bcm2711"; DEFCONFIG="bcm2711_defconfig"
        IMAGE_NAME="kernel8.img"
        # BCM2711 = Pi 4B, Pi 400 et CM4 : les trois DTB sont installés et
        # le firmware choisit celui du modèle (config.txt ne force rien).
        DTB="bcm2711-rpi-4-b.dtb bcm2711-rpi-400.dtb bcm2711-rpi-cm4.dtb"
        FIRMWARE="start4.elf fixup4.dat"
        ;;
    rpi5)
        SOC="bcm2712"; DEFCONFIG="bcm2712_defconfig"
        IMAGE_NAME="kernel_2712.img"
        DTB="bcm2712-rpi-5-b.dtb"
        # Le Pi 5 demarre depuis lEEPROM de la carte : il ny a PAS de
        # start5.elf/fixup5.dat dans le depot firmware officiel (verifie au
        # commit epingle). Seuls kernel, dtb, config.txt et cmdline.txt
        # sont necessaires sur la partition de boot.
        FIRMWARE=""
        ;;
    *) die "NOVA_BOARD invalide : '$NOVA_BOARD' (valeurs : rpi4, rpi5)" ;;
esac

FRAG_BASE="$NOVA_ROOT/kernel/config/fragments/nova-base.config"
FRAG_SOC="$NOVA_ROOT/kernel/config/fragments/nova-${NOVA_BOARD}.config"

log_step "Noyau $NOVA_BOARD ($SOC)"
log_info "defconfig   : $DEFCONFIG"
log_info "fragments   : nova-base.config + nova-${NOVA_BOARD}.config"
log_info "image       : $IMAGE_NAME"
log_info "device tree : $DTB"

# ---------------------------------------------------------------------------
# Sources
# ---------------------------------------------------------------------------
if [[ ! -f "$KSRC/Makefile" ]]; then
    log_info "sources noyau absentes dans $KSRC — extraction"
    tb="$(find "$NOVA_CACHE/extra" -maxdepth 1 -name 'linux-rpi-*.tar.gz' 2>/dev/null | head -n1)"
    [[ -n "$tb" ]] || die "tarball noyau absent. Lancer : make sources-extra"
    rm -rf "$NOVA_ROOT/kernel/.extract"; mkdir -p "$NOVA_ROOT/kernel/.extract"
    tar -xf "$tb" -C "$NOVA_ROOT/kernel/.extract"
    src="$(find "$NOVA_ROOT/kernel/.extract" -mindepth 1 -maxdepth 1 -type d | head -n1)"
    rm -rf "$KSRC"; mv "$src" "$KSRC"
    log_ok "noyau extrait dans $KSRC"
fi

cd "$KSRC" || die "cd $KSRC"

# ---------------------------------------------------------------------------
log_step "Configuration"
make ARCH=arm64 "$DEFCONFIG" >>"$_nova_logfile" 2>&1 || die "$DEFCONFIG a échoué"

# merge_config.sh -m : fusionne sans relancer de build, puis olddefconfig
"$KSRC/scripts/kconfig/merge_config.sh" -m -O "$KSRC" \
    "$KSRC/.config" "$FRAG_BASE" "$FRAG_SOC" >>"$_nova_logfile" 2>&1 \
    || die "fusion des fragments impossible"

make ARCH=arm64 olddefconfig >>"$_nova_logfile" 2>&1 || die "olddefconfig a échoué"

# Contrôle : les options critiques doivent être réellement actives après fusion
log_step "Contrôle des options critiques"
crit_missing=0
for opt in CONFIG_CGROUPS CONFIG_CGROUP_BPF CONFIG_MEMCG CONFIG_NAMESPACES \
           CONFIG_SECCOMP_FILTER CONFIG_TMPFS CONFIG_DEVTMPFS CONFIG_AUTOFS_FS \
           CONFIG_FHANDLE CONFIG_OVERLAY_FS CONFIG_EXT4_FS; do
    if grep -q "^${opt}=y" .config; then
        log_ok "$opt=y"
    else
        log_error "$opt manquant ou désactivé"
        crit_missing=$((crit_missing + 1))
    fi
done
(( crit_missing == 0 )) || die "$crit_missing option(s) critique(s) absente(s) — systemd ne démarrerait pas."

if [[ $MENUCONFIG -eq 1 ]]; then
    log_info "ouverture de menuconfig (sauvegarder puis quitter)"
    make ARCH=arm64 menuconfig
    make ARCH=arm64 olddefconfig
fi

cp -v .config "$NOVA_OUTPUT/kernel-${NOVA_BOARD}.config" | tail -n1

# ---------------------------------------------------------------------------
log_step "Compilation (jobs : $(nproc))"
JOBS="$(nproc)"
make ARCH=arm64 -j"$JOBS" Image modules dtbs >>"$_nova_logfile" 2>&1 \
    || { tail -n 40 "$_nova_logfile" >&2; die "échec de compilation du noyau"; }
log_ok "Image + modules + dtbs compilés"

# ---------------------------------------------------------------------------
log_step "Installation"
install -Dm644 arch/arm64/boot/Image "$BOOTDIR/$IMAGE_NAME"
log_ok "image installée : $BOOTDIR/$IMAGE_NAME"

KREL="$(make -s ARCH=arm64 kernelrelease)"
log_info "release : $KREL"
make -s ARCH=arm64 INSTALL_MOD_PATH="$LFS" modules_install >>"$_nova_logfile" 2>&1 \
    || die "modules_install a échoué"

# Device trees + overlays : le firmware en a besoin au boot
if [[ -d arch/arm64/boot/dts/broadcom ]]; then
    for d in $DTB; do
        install -Dm644 "arch/arm64/boot/dts/broadcom/$d" "$BOOTDIR/$d" \
            || die "dtb $d introuvable"
        log_ok "device tree installé : $d"
    done
fi

DTSDIR="arch/arm64/boot/dts/overlays"
if [[ -d "$DTSDIR" ]]; then
    mkdir -p "$BOOTDIR/overlays"
    find "$DTSDIR" -name '*.dtbo' -exec install -Dm644 {} "$BOOTDIR/overlays/" \;
    log_ok "overlays installés : $(find "$BOOTDIR/overlays" -name '*.dtbo' | wc -l) fichiers"
fi

# Firmware : jamais compilé par NOVA, copié depuis le dépôt officiel
FW_TAR="$(find "$NOVA_CACHE/extra" -maxdepth 1 -name 'rpi-firmware-*.tar.gz' 2>/dev/null | head -n1)"
if [[ -n "$FW_TAR" ]]; then
    tmpf="$(mktemp -d)"
    tar -xf "$FW_TAR" -C "$tmpf"
    fwroot="$(find "$tmpf" -mindepth 1 -maxdepth 1 -type d | head -n1)"
    for f in $FIRMWARE; do
        found="$(find "$fwroot/boot" -maxdepth 1 -name "$f" 2>/dev/null | head -n1)"
        if [[ -n "$found" ]]; then
            install -Dm644 "$found" "$BOOTDIR/$f"
            log_ok "firmware installé : $f"
        else
            log_warn "firmware introuvable dans le dépôt : $f"
        fi
    done
    # bootcode.bin : uniquement utile aux Pi antérieurs au Pi 4
    [[ -f "$fwroot/boot/bootcode.bin" ]] && install -Dm644 "$fwroot/boot/bootcode.bin" "$BOOTDIR/bootcode.bin"
    rm -rf "$tmpf"
else
    log_warn "dépôt firmware absent du cache — exécuter 'make sources-extra'"
fi

# ---------------------------------------------------------------------------
log_step "Bilan noyau"
log_info "release   : $KREL"
log_info "image     : $BOOTDIR/$IMAGE_NAME ($(du -h "$BOOTDIR/$IMAGE_NAME" | cut -f1))"
log_info "modules   : $LFS/lib/modules/$KREL"
log_ok "Noyau $NOVA_BOARD prêt."

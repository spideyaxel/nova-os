#!/usr/bin/env bash
# NOVA OS — Phase 3 / étape 50 (livre : chapitre 7)
# Prépare et ouvre le chroot de construction.
#
#   sudo -E bash scripts/50-enter-chroot.sh              # shell interactif
#   sudo -E bash scripts/50-enter-chroot.sh --run "make -j8"
#   sudo -E bash scripts/50-enter-chroot.sh --umount
#
# Ce que fait le script :
#   7.2  remise de la propriété root:root sur l'arborescence
#   7.3  montage des systèmes de fichiers virtuels du noyau
#   7.4  création des fichiers de profil, puis chroot

set -uo pipefail

NOVA_STEP="50-enter-chroot"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

require_root

LFS="${LFS:-/mnt/nova}"
export LFS

RUN_CMD=""
DO_UMOUNT=0
while (($#)); do
    case "$1" in
        --run)    RUN_CMD="${2:-}"; shift 2 ;;
        --umount) DO_UMOUNT=1; shift ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) die "option inconnue : $1" ;;
    esac
done

mountpoint -q "$LFS" || die "$LFS n'est pas monté (scripts/20-prepare-disk.sh)"

# ---------------------------------------------------------------------------
umount_virtual() {
    local p
    for p in nova run sys proc dev/pts dev/shm dev; do
        if mountpoint -q "$LFS/$p" 2>/dev/null; then
            umount -l "$LFS/$p" 2>/dev/null && log_info "démonté $LFS/$p"
        fi
    done
}
if [[ $DO_UMOUNT -eq 1 ]]; then
    umount_virtual
    log_ok "systèmes de fichiers virtuels démontés."
    exit 0
fi

# ---------------------------------------------------------------------------
log_step "7.2 Propriété de l'arborescence"

chown -R root:root \
    "$LFS"/{usr,var,etc,var,tools,boot} 2>/dev/null || true
log_ok "propriété root:root appliquée"

# ---------------------------------------------------------------------------
log_step "7.3 Systèmes de fichiers virtuels"

mkdir -pv "$LFS"/{dev,proc,sys,run}

mount_virtual() {
    local src="$1" dst="$2" opts="${3:-}"
    if mountpoint -q "$LFS/$dst" 2>/dev/null; then
        log_info "$LFS/$dst déjà monté"
        return 0
    fi
    mkdir -p "$LFS/$dst"
    if [[ -n "$opts" ]]; then
        mount -v -t "$opts" "$src" "$LFS/$dst"
    else
        mount -v --bind "$src" "$LFS/$dst"
    fi
}

mount_virtual /dev        dev
mount_virtual /dev/pts    dev/pts
mount_virtual /dev/shm    dev/shm
[[ -L "$LFS/dev/fd"   ]] || ln -sv /proc/self/fd   "$LFS/dev/fd"
[[ -L "$LFS/dev/stdin" ]] || ln -sv /proc/self/fd/0 "$LFS/dev/stdin"
[[ -L "$LFS/dev/stdout" ]] || ln -sv /proc/self/fd/1 "$LFS/dev/stdout"
[[ -L "$LFS/dev/stderr" ]] || ln -sv /proc/self/fd/2 "$LFS/dev/stderr"

mount_virtual proc        proc  proc
mount_virtual sysfs       sys   sysfs
mount_virtual tmpfs       run   tmpfs

# Rend le dépôt NOVA accessible dans le chroot sous /nova (recettes + scripts)
mkdir -p "$LFS/nova"
mount_virtual "$NOVA_ROOT" nova

# Les tarballs du livre sont attendus dans /sources à l'intérieur du chroot
[[ "$(readlink -f "$LFS/sources")" == "$(readlink -f "$LFS/nova/../sources" 2>/dev/null)" ]] || true

# Le Raspberry Pi conserve son firmware dans /boot/firmware : déjà monté par
# 20-prepare-disk.sh, on ne le remonte pas.

log_ok "montages prêts"

# ---------------------------------------------------------------------------
log_step "7.4 Fichiers de profil du système"

cat > "$LFS/etc/profile" <<'EOF'
# NOVA OS — profil système global
export PATH=/usr/local/bin:/usr/bin:/usr/sbin

if [ "$(id -u)" -eq 0 ]; then
    PS1='\u:\w\$ '
else
    PS1='\u@\h:\w\$ '
fi

umask 022
EOF

cat > "$LFS/etc/bash.bashrc" <<'EOF'
# NOVA OS — bashrc système
[ -n "$PS1" ] || return 0
EOF

mkdir -pv "$LFS/etc/profile.d"
cat > "$LFS/etc/profile.d/bash_completion.sh" <<'EOF'
# complétion bash (activée quand le paquet est présent)
if [ -f /usr/share/bash-completion/bash_completion ]; then
    . /usr/share/bash-completion/bash_completion
fi
EOF

cat > "$LFS/etc/profile.d/nova-toolchain.sh" <<'EOF'
# Contexte de build à l'intérieur du chroot
export LFS=/mnt/nova
export MAKEFLAGS="-j$(nproc)"
export NOVA_BUILD_STAGE="${NOVA_BUILD_STAGE:-system}"
EOF

# Dictionnaire des locales : évite les avertissements de tous les programmes
install -dm755 "$LFS/usr/lib/locale"
cat > "$LFS/etc/locale.conf" <<'EOF'
LANG=C.UTF-8
EOF

log_ok "profils créés"

# ---------------------------------------------------------------------------
if [[ -n "$RUN_CMD" ]]; then
    log_step "Exécution dans le chroot : $RUN_CMD"
    chroot "$LFS" /usr/bin/env -i \
        HOME=/root \
        TERM="${TERM:-xterm}" \
        PS1='(nova chroot) \u:\w\$ ' \
        PATH=/usr/bin:/usr/sbin \
        MAKEFLAGS="-j$(nproc)" \
        /bin/bash --login -c "$RUN_CMD"
    rc=$?
    log_info "code retour : $rc"
    exit "$rc"
fi

log_step "Ouverture du shell chroot (taper 'exit' pour sortir)"
log_info "les montages restent actifs : sudo -E bash scripts/50-enter-chroot.sh --umount"

exec chroot "$LFS" /usr/bin/env -i \
    HOME=/root \
    TERM="${TERM:-xterm}" \
    PS1='(nova chroot) \u:\w\$ ' \
    PATH=/usr/bin:/usr/sbin \
    MAKEFLAGS="-j$(nproc)" \
    /bin/bash --login

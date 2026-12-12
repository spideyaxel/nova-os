#!/usr/bin/env bash
# NOVA OS — Phase 1 / étape 25 (livre : chapitre 4)
# Prépare l'environnement de build : arborescence LFS, compte non privilégié
# `lfs`, profil d'environnement reproductible.
#
#   sudo -E bash scripts/25-setup-build-user.sh
#
# À exécuter APRÈS 20-prepare-disk.sh (le rootfs doit être monté) et AVANT
# 30-build-toolchain.sh.

set -uo pipefail

NOVA_STEP="25-setup-build-user"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

require_root
require_cmd groupadd useradd chown ln

LFS="${LFS:-/mnt/nova}"
export LFS

mountpoint -q "$LFS" || die "$LFS n'est pas monté. Lancer d'abord scripts/20-prepare-disk.sh"

log_step "Arborescence LFS dans $LFS"

# Chapitre 4.2 : hiérarchie minimale, /bin /lib /sbin fusionnés dans /usr
mkdir -pv "$LFS"/{etc,var} "$LFS"/usr/{bin,lib,sbin} "$LFS"/boot/firmware

for i in bin lib sbin; do
    if [[ ! -L "$LFS/$i" ]]; then
        ln -sv usr/"$i" "$LFS/$i"
    fi
done

# aarch64 : pas de /lib64 (contrairement à x86_64)
mkdir -pv "$LFS/tools"

log_step "Compte de build non privilégié"

if ! getent group lfs >/dev/null; then
    groupadd lfs
    log_ok "groupe lfs créé"
else
    log_info "groupe lfs déjà présent"
fi

if ! id -u lfs >/dev/null 2>&1; then
    useradd -s /bin/bash -g lfs -m -k /dev/null lfs
    log_ok "utilisateur lfs créé"
else
    log_info "utilisateur lfs déjà présent"
fi

log_step "Transfert de propriété"

# -R : les sous-répertoires créés par root dans le chroot (par ex.
# /usr/include/asm installe par glibc) resteraient sinon root-owned, et le
# chapitre 5 (compte lfs) echouerait en "Permission denied" a la reprise.
chown -R lfs "$LFS"/{usr,var,etc,tools} 2>/dev/null | tail -n1 || true
# /boot/firmware est une partition FAT : elle ne porte pas de propriétaire
# UNIX. On ne tente pas de chown dessus (échouerait sous pipefail + set -e).
# Les fichiers que NOVA y dépose sont installés en root, c'est sans objet.
chmod -v a+wt "$LFS/sources" 2>/dev/null || true

# Dossier de travail des tarballs, accessible en écriture au compte lfs
mkdir -p "$LFS/sources"
chown -v lfs "$LFS/sources" | tail -n1 || true
chmod -v a+wt "$LFS/sources"

log_step "Profil d'environnement du compte lfs"

LFS_HOME="$(getent passwd lfs | cut -d: -f6)"

cat > "$LFS_HOME/.bash_profile" <<'EOF'
exec env -i HOME=$HOME TERM=$TERM PS1='\u:\w\$ ' /bin/bash
EOF

cat > "$LFS_HOME/.bashrc" <<'EOF'
# Environnement de build NOVA OS — livre LFS arm64-13.1-systemd, chapitre 4.4
set +h
umask 022
LFS=/mnt/nova
LC_ALL=POSIX
LFS_TGT=$(uname -m)-lfs-linux-gnu
PATH=/usr/bin
if [ ! -L /bin ]; then PATH=/bin:$PATH; fi
PATH=$LFS/tools/bin:$PATH
CONFIG_SITE=$LFS/usr/share/config.site
export LFS LC_ALL LFS_TGT PATH CONFIG_SITE

# Parallélisme : nproc, plafonné pour ne pas saturer un Pi 4
NOVA_JOBS=${NOVA_JOBS:-$(nproc)}
MAKEFLAGS="-j${NOVA_JOBS}"
export NOVA_JOBS MAKEFLAGS

# Journalisation du build
NOVA_LOGS=/mnt/nova/var/log/nova-build
mkdir -p "$NOVA_LOGS" 2>/dev/null || true
EOF

chown lfs:lfs "$LFS_HOME/.bash_profile" "$LFS_HOME/.bashrc"
mkdir -p "$LFS/var/log/nova-build"
chown -R lfs:lfs "$LFS/var/log"

log_ok "environnement prêt"
cat <<EOF

  Compte de build : lfs
  Rootfs          : $LFS
  Tarballs        : $LFS/sources
  Toolchain       : $LFS/tools

  Étape suivante :
    sudo -E bash scripts/30-build-toolchain.sh

EOF

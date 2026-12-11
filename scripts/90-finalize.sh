#!/usr/bin/env bash
# NOVA OS — Phase 4 / étape 90 (livre : chapitre 11)
# Nettoyage final, à l'INTÉRIEUR du chroot.
#
#   sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/90-finalize.sh"
#   ... --run "bash /nova/scripts/90-finalize.sh --strip"
#
# L'option --strip réduit la taille du rootfs mais supprime les symboles de
# débogage : à n'utiliser QUE sur une image de production, jamais pendant le
# développement du desktop.

set -uo pipefail

NOVA_STEP="90-finalize"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

if [[ ! -e /nova ]]; then
    die "exécuter dans le chroot :
   sudo -E bash scripts/50-enter-chroot.sh --run 'bash /nova/scripts/90-finalize.sh'"
fi

STRIP=0
[[ "${1:-}" == "--strip" ]] && STRIP=1

# ---------------------------------------------------------------------------
log_step "Suppression de la toolchain temporaire"
if [[ -d /tools ]]; then
    rm -rf /tools
    log_ok "/tools supprimé (la toolchain croisée ne doit pas rester sur le système cible)"
else
    log_info "/tools déjà absent"
fi

# ---------------------------------------------------------------------------
log_step "Nettoyage des fichiers de build"
find /usr/lib /usr/libexec -name '*.la' -delete 2>/dev/null || true
log_ok "fichiers .la supprimés"

rm -rf /tmp/* /var/tmp/* 2>/dev/null || true
rm -rf /usr/src/* 2>/dev/null || true
log_ok "/tmp, /var/tmp et /usr/src nettoyés"

# ---------------------------------------------------------------------------
log_step "Réduction optionnelle des binaires"
if [[ $STRIP -eq 1 ]]; then
    log_info "suppression des symboles de débogage"
    # On ne touche pas aux bibliothèques qui portent des symboles nécessaires
    # au chargement dynamique (libc, ld-linux, libpthread).
    while IFS= read -r -d '' f; do
        strip --strip-unneeded "$f" 2>/dev/null || true
    done < <(find /usr/bin /usr/sbin /usr/libexec -type f -perm -u+x -print0 2>/dev/null)
    log_ok "binaires allégés"
else
    log_info "strip ignoré (mode développement) — relancer avec --strip en production"
fi

# ---------------------------------------------------------------------------
log_step "Métadonnées de build"

mkdir -p /etc/nova
cat > /etc/nova/build-info <<EOF
# Informations sur la construction de cette image
NOVA_BASE=lfs-arm64-13.1-systemd
NOVA_TOOLCHAIN=gcc-16.2.0/binutils-2.47/glibc-2.44
NOVA_INIT=systemd-261.2
NOVA_BUILD_DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ)
NOVA_BUILD_HOST=$(uname -m)
NOVA_BUILD_KERNEL=$(uname -r)
NOVA_STRIPPED=${STRIP}
EOF
log_ok "/etc/nova/build-info"

# ---------------------------------------------------------------------------
log_step "Contrôles de cohérence"

checks_failed=0
# /etc/fstab est écrit par image-builder/build-image.sh, APRÈS cette étape :
# son PARTUUID n'existe qu'une fois la partition créée. Il ne peut donc pas
# figurer dans les contrôles bloquants ici (il l'est dans build-image.sh).
for f in /bin/bash /usr/bin/env /usr/lib/systemd/systemd /etc/os-release; do
    if [[ -e "$f" ]]; then
        log_ok "$f"
    else
        log_error "$f absent"
        checks_failed=$((checks_failed + 1))
    fi
done

for f in /etc/fstab /usr/lib/os-release; do
    [[ -e "$f" ]] || log_warn "$f absent à ce stade (attendu : écrit par build-image.sh)"
done

(( checks_failed == 0 )) || die "$checks_failed fichier(s) essentiel(s) manquant(s)"

du -sh /usr /etc /var 2>/dev/null | tee -a "$_nova_logfile"

log_ok "nettoyage terminé."
log_info "sortir du chroot ('exit'), puis : sudo -E bash scripts/20-prepare-disk.sh --umount"
log_info "puis : sudo -E NOVA_BOARD=rpiX bash image-builder/build-image.sh"

#!/usr/bin/env bash
# NOVA OS — Phase 2 / étape 40 (livre : chapitre 6)
# Construit les outils temporaires croisés. Chaque paquet est une recette
# versionnée dans packages/ch06/<NN-nom>/recipe.sh, fidèle au livre.
#
#   sudo -E bash scripts/40-build-temp-tools.sh
#   sudo -E bash scripts/40-build-temp-tools.sh --only 09-grep
#   sudo -E bash scripts/40-build-temp-tools.sh --force
#
# Les sources sont TOUJOURS extraites fraîches : aucun état résiduel d'un
# build précédent ne peut influencer le résultat.

set -uo pipefail

NOVA_STEP="40-build-temp-tools"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

LFS="${LFS:-/mnt/nova}"
export LFS
SRC="$LFS/sources"
# Tampons HORS de /tools (voir 30-build-toolchain.sh).
STAMPS="$LFS/var/lib/nova/stamps/temporary"
mkdir -p "$STAMPS"
if [[ -d "$LFS/tools/.nova-stamps" ]]; then
    cp -an "$LFS/tools/.nova-stamps/." "$STAMPS/" 2>/dev/null || true
fi
RECIPES="$NOVA_ROOT/packages/ch06"

FORCE=0
ONLY=""
while (($#)); do
    case "$1" in
        --force) FORCE=1; shift ;;
        --only)  ONLY="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) die "option inconnue : $1" ;;
    esac
done

# ---------------------------------------------------------------------------
if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    id -u lfs >/dev/null 2>&1 || die "compte lfs absent"
    chown -R lfs "$NOVA_OUTPUT/logs" 2>/dev/null || true
    exec su lfs -c "LFS='$LFS' NOVA_ROOT='$NOVA_ROOT' NOVA_OUTPUT='$NOVA_OUTPUT' \
        NOVA_LOGS='$NOVA_LOGS' NOVA_CACHE='$NOVA_CACHE' \
        bash '$NOVA_ROOT/scripts/40-build-temp-tools.sh' $([ $FORCE -eq 1 ] && echo --force) $([ -n "$ONLY" ] && echo "--only $ONLY")"
fi

[[ "$(id -un)" == "lfs" ]] || die "doit tourner sous le compte lfs"
require_cmd make tar
mountpoint -q "$LFS" || die "$LFS n'est pas monté"
mkdir -p "$STAMPS" "$SRC"

# shellcheck disable=SC1091
. "$HOME/.bashrc"

log_info "LFS_TGT = $LFS_TGT"
log_info "jobs    = ${NOVA_JOBS:-$(nproc)}"

WORK="$SRC/.nova-work"
FAILED=0
BUILT=0
SKIPPED=0

log_step "Chapitre 6 — outils temporaires ($(ls -1 "$RECIPES" | wc -l) recettes)"

for dir in "$RECIPES"/*/; do
    name="$(basename -- "$dir")"
    recipe="${dir}recipe.sh"
    [[ -f "$recipe" ]] || continue

    if [[ -n "$ONLY" && "$name" != *"$ONLY"* ]]; then
        SKIPPED=$((SKIPPED + 1)); continue
    fi

    if [[ $FORCE -eq 0 && -f "$STAMPS/$name" ]]; then
        log_info "$name : déjà construit"
        SKIPPED=$((SKIPPED + 1)); continue
    fi

    # (re)charger la recette dans un sous-shell pour isoler les variables
    NOVA_NAME=""; NOVA_VERSION=""; NOVA_TARBALL=""
    # shellcheck disable=SC1090
    . "$recipe"

    [[ -n "$NOVA_TARBALL" ]] || die "$name : NOVA_TARBALL non défini"
    if [[ ! -f "$SRC/$NOVA_TARBALL" ]]; then
        if [[ -f "$NOVA_CACHE/lfs/$NOVA_TARBALL" ]]; then
            cp "$NOVA_CACHE/lfs/$NOVA_TARBALL" "$SRC/"
        else
            die "$name : source absente ($NOVA_TARBALL) — lancer make sources"
        fi
    fi

    log_step "$name — $NOVA_NAME $NOVA_VERSION"
    rm -rf "${WORK:?}"
    mkdir -p "$WORK"
    if ! tar -xf "$SRC/$NOVA_TARBALL" -C "$WORK"; then
        log_error "$name : extraction impossible"
        FAILED=$((FAILED + 1)); continue
    fi

    srcdir="$(find "$WORK" -mindepth 1 -maxdepth 1 -type d | head -n1)"
    [[ -d "$srcdir" ]] || { log_error "$name : répertoire source introuvable"; FAILED=$((FAILED + 1)); continue; }

    topdir="$(pwd)"
    cd "$srcdir" || { log_error "$name : cd impossible"; FAILED=$((FAILED + 1)); continue; }

    # Processus bash -e dédié : set -e garanti, échec isolé du runner.
    df -h "$LFS" | tail -n1 >>"$_nova_logfile"
    printf 'set -e\ncd "$1" || exit 1\nsource "$2"\nnova_build\n' > "$WORK/.build.sh"
    # '|| nova_rc=$?' : sans ce garde, set -e tuerait le runner parent dès le
    # premier échec, avant la capture, et aucune ligne [ fail ] ne serait écrite.
    nova_rc=0
    bash "$WORK/.build.sh" "$srcdir" "$recipe" >>"$_nova_logfile" 2>&1 || nova_rc=$?
    if [[ $nova_rc -eq 0 ]]; then
        touch "$STAMPS/$name"
        log_ok "$name"
        BUILT=$((BUILT + 1))
    else
        log_error "$name - échec"
        tail -n 25 "$_nova_logfile" >&2
        FAILED=$((FAILED + 1))
    fi

    unset -f nova_build
    cd "$topdir" || exit 1
done

rm -rf "${WORK:?}"

# ---------------------------------------------------------------------------
log_step "Bilan chapitre 6"
log_info "construits : $BUILT   ignorés : $SKIPPED   échecs : $FAILED"

if (( FAILED > 0 )); then
    die "$FAILED paquet(s) en échec — le chroot ne sera pas cohérent."
fi

# ---------------------------------------------------------------------------
# Nettoyage pré-chapitre 7
# ---------------------------------------------------------------------------
log_step "Vérification des binaires croisés"
for b in bash coreutils sed grep tar xz make; do
    if [[ -e "$LFS/usr/bin/$b" || -e "$LFS/usr/sbin/$b" || -e "$LFS/usr/bin/$b.br" ]]; then
        log_ok "$b présent"
    else
        log_warn "$b introuvable dans \$LFS/usr/bin"
    fi
done

log_ok "Phase 2 terminée."
log_info "étape suivante : bash scripts/50-enter-chroot.sh"

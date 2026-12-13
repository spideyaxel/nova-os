#!/usr/bin/env bash
# NOVA OS — Phase 3 / étape 60 (livre : chapitre 8)
# Construit le système final, à l'INTÉRIEUR du chroot.
#
#   sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/60-build-system.sh"
#   ... --run "bash /nova/scripts/60-build-system.sh --check"     # liste l'état
#   ... --run "bash /nova/scripts/60-build-system.sh --only 30-shadow"
#   ... --run "bash /nova/scripts/60-build-system.sh --force"
#
# Honnêteté du résultat : si une seule recette de ORDER.tsv est absente ou
# échoue, le script termine en erreur et écrit /var/log/nova-build/system.incomplete.
# Aucun « système complet » n'est déclaré sans que les 79 recettes aient réussi.

set -uo pipefail

NOVA_STEP="60-build-system"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

# ---------------------------------------------------------------------------
# Garde-fou : ce script ne doit s'exécuter que dans le chroot
# ---------------------------------------------------------------------------
if [[ ! -d /nova/packages ]]; then
    die "exécuter dans le chroot :
   sudo -E bash scripts/50-enter-chroot.sh --run 'bash /nova/scripts/60-build-system.sh'"
fi

ORDER="/nova/packages/ch08/ORDER.tsv"
RECIPES="/nova/packages/ch08"
WORK="/sources/.nova-work"
STAMPS="/var/lib/nova/stamps"
mkdir -p "$STAMPS" "$(dirname "$WORK")"

[[ -f "$ORDER" ]] || die "manifeste d'ordre absent : $ORDER"

FORCE=0; ONLY=""; CHECK=0
while (($#)); do
    case "$1" in
        --force) FORCE=1; shift ;;
        --only)  ONLY="${2:-}"; shift 2 ;;
        --check) CHECK=1; shift ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) die "option inconnue : $1" ;;
    esac
done

log_info "jobs = ${MAKEFLAGS:-$(nproc)}"
log_info "work = $WORK"

# ---------------------------------------------------------------------------
# Passe 1 : inventaire
# ---------------------------------------------------------------------------
declare -a ENTRIES=()
MISSING=()
while IFS=$'\t' read -r nn slug pkg; do
    [[ -z "${nn:-}" || "$nn" == \#* ]] && continue
    ENTRIES+=("${nn}:${slug}:${pkg}")
    [[ -f "$RECIPES/${nn}-${slug}/recipe.sh" ]] || MISSING+=("${nn}-${slug}")
done < "$ORDER"

log_step "Chapitre 8 — système final"
log_info "recettes déclarées : ${#ENTRIES[@]}"
log_info "recettes présentes : $(( ${#ENTRIES[@]} - ${#MISSING[@]} ))"

if (( ${#MISSING[@]} > 0 )); then
    log_warn "recettes absentes (${#MISSING[@]}) :"
    printf '  - %s\n' "${MISSING[@]}" | tee -a "$_nova_logfile"
fi

if [[ $CHECK -eq 1 ]]; then
    echo
    printf '%-4s %-14s %-12s %s\n' "N°" "PAQUET" "RECETTE" "ÉTAT"
    for e in "${ENTRIES[@]}"; do
        IFS=':' read -r nn slug pkg <<<"$e"
        if [[ -f "$RECIPES/${nn}-${slug}/recipe.sh" ]]; then
            if [[ -f "$STAMPS/${nn}-${slug}" ]]; then st="construit"; else st="à faire"; fi
            printf '%-4s %-14s %-12s %s\n' "$nn" "$pkg" "présente" "$st"
        else
            printf '%-4s %-14s %-12s %s\n' "$nn" "$pkg" "ABSENTE" "-"
        fi
    done
    exit 0
fi

if (( ${#MISSING[@]} > 0 )); then
    die "système incomplet : ${#MISSING[@]} recette(s) manquante(s).
   Utiliser --check pour l'inventaire. Aucun build partiel n'est déclaré valide."
fi

# ---------------------------------------------------------------------------
# Passe 2 : construction
# ---------------------------------------------------------------------------
BUILT=0; SKIPPED=0; FAILED=0
declare -a FAILED_NAMES=()

for e in "${ENTRIES[@]}"; do
    IFS=':' read -r nn slug pkg <<<"$e"
    rid="${nn}-${slug}"
    recipe="$RECIPES/${rid}/recipe.sh"

    if [[ -n "$ONLY" && "$rid" != *"$ONLY"* ]]; then
        SKIPPED=$((SKIPPED + 1)); continue
    fi

    if [[ $FORCE -eq 0 && -f "$STAMPS/$rid" ]]; then
        log_info "$rid : déjà construit"
        SKIPPED=$((SKIPPED + 1)); continue
    fi

    NOVA_NAME=""; NOVA_VERSION=""; NOVA_TARBALL=""
    # shellcheck disable=SC1090
    . "$recipe"

    [[ -n "${NOVA_TARBALL:-}" ]] || die "$rid : NOVA_TARBALL non défini"
    [[ -f "/sources/$NOVA_TARBALL" ]] || die "$rid : source absente /sources/$NOVA_TARBALL"

    log_step "$rid — ${NOVA_NAME:-$pkg} ${NOVA_VERSION:-}"

    rm -rf "${WORK:?}"; mkdir -p "$WORK"
    if ! tar -xf "/sources/$NOVA_TARBALL" -C "$WORK"; then
        log_error "$rid : extraction impossible"
        FAILED=$((FAILED + 1)); FAILED_NAMES+=("$rid"); continue
    fi

    srcdir="$(find "$WORK" -mindepth 1 -maxdepth 1 -type d | head -n1)"
    [[ -d "$srcdir" ]] || { FAILED=$((FAILED + 1)); FAILED_NAMES+=("$rid"); continue; }

    pushd "$srcdir" >/dev/null || { FAILED=$((FAILED + 1)); continue; }

    # La recette tourne dans un PROCESSUS bash -e dédié (pas une fonction du
    # script parent) : impossible que set -e soit neutralisé par un contexte
    # conditionnel, et un échec ne peut pas tuer le runner. L'espace disque
    # est journalisé avant chaque paquet (débogage ENOSPC).
    df -h / | tail -n1 >>"$_nova_logfile"
    printf 'set -e\ncd "$1" || exit 1\nsource "$2"\nnova_build\n' > "$WORK/.build.sh"
    # '|| nova_rc=$?' : sans ce garde, set -e tuerait le runner parent dès le
    # premier échec, avant la capture, et aucune ligne [ fail ] ne serait écrite.
    nova_rc=0
    bash "$WORK/.build.sh" "$srcdir" "$recipe" >>"$_nova_logfile" 2>&1 || nova_rc=$?
    if [[ $nova_rc -eq 0 ]]; then
        touch "$STAMPS/$rid"
        log_ok "$rid"
        BUILT=$((BUILT + 1))
    else
        log_error "$rid — échec"
        tail -n 30 "$_nova_logfile" >&2
        FAILED=$((FAILED + 1)); FAILED_NAMES+=("$rid")
    fi

    unset -f nova_build
    popd >/dev/null || exit 1
done

rm -rf "${WORK:?}"

# ---------------------------------------------------------------------------
log_step "Bilan chapitre 8"
log_info "construits : $BUILT   ignorés : $SKIPPED   échecs : $FAILED"

if (( FAILED > 0 )); then
    printf '%s\n' "${FAILED_NAMES[@]}" > /var/log/nova-build/system.incomplete
    die "$FAILED paquet(s) en échec : ${FAILED_NAMES[*]}"
fi

rm -f /var/log/nova-build/system.incomplete
log_ok "système final construit. Étape suivante : configuration (70-system-config.sh)"

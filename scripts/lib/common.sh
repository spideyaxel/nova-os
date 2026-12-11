#!/usr/bin/env bash
# NOVA OS — helpers partagés par tous les scripts de build.
# Sourcer ce fichier, ne pas l'exécuter directement.
#
#   . "$(dirname "$0")/lib/common.sh"
#
# Toutes les fonctions respectent le principe du projet : échouer fort,
# ne jamais masquer une erreur, journaliser chaque action.

# shellcheck shell=bash

set -euo pipefail

# ---------------------------------------------------------------------------
# Résolution des chemins
# ---------------------------------------------------------------------------

# scripts/lib/common.sh -> racine = ../..
_nova_lib_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
NOVA_ROOT="${NOVA_ROOT:-$(cd -- "${_nova_lib_dir}/../.." && pwd)}"
export NOVA_ROOT

NOVA_OUTPUT="${NOVA_OUTPUT:-${NOVA_ROOT}/output}"
NOVA_LOGS="${NOVA_LOGS:-${NOVA_OUTPUT}/logs}"
NOVA_SOURCES="${NOVA_SOURCES:-${NOVA_ROOT}/sources}"
NOVA_CACHE="${NOVA_CACHE:-${NOVA_SOURCES}/cache}"
NOVA_MANIFEST="${NOVA_MANIFEST:-${NOVA_SOURCES}/manifest}"

export NOVA_OUTPUT NOVA_LOGS NOVA_SOURCES NOVA_CACHE NOVA_MANIFEST

mkdir -p "$NOVA_OUTPUT" "$NOVA_LOGS" "$NOVA_CACHE"

# ---------------------------------------------------------------------------
# Couleurs (désactivées si pas de TTY)
# ---------------------------------------------------------------------------

if [[ -t 1 ]] && [[ "${NO_COLOR:-}" == "" ]]; then
    C_RESET=$'\033[0m'; C_BOLD=$'\033[1m'
    C_RED=$'\033[31m'; C_GREEN=$'\033[32m'; C_YELLOW=$'\033[33m'
    C_BLUE=$'\033[34m'; C_CYAN=$'\033[36m'
else
    C_RESET=''; C_BOLD=''
    C_RED=''; C_GREEN=''; C_YELLOW=''; C_BLUE=''; C_CYAN=''
fi

# ---------------------------------------------------------------------------
# Journalisation
# ---------------------------------------------------------------------------

_nova_step="${NOVA_STEP:-$(basename -- "${0:-nova}") .sh}"
_nova_logfile="${NOVA_LOGS}/$(date +%Y%m%d-%H%M%S)-${_nova_step// /_}.log"

nova_log_init() {
    : > "$_nova_logfile"
    ln -sfn "$_nova_logfile" "${NOVA_LOGS}/latest.log" 2>/dev/null || true
    log_info "journal : $_nova_logfile"
}

log_info()  { printf '%s[ info ]%s %s\n' "$C_BLUE"  "$C_RESET" "$*" | tee -a "$_nova_logfile"; }
log_ok()    { printf '%s[  ok  ]%s %s\n' "$C_GREEN" "$C_RESET" "$*" | tee -a "$_nova_logfile"; }
log_warn()  { printf '%s[ warn ]%s %s\n' "$C_YELLOW" "$C_RESET" "$*" | tee -a "$_nova_logfile" >&2; }
log_error() { printf '%s[ fail ]%s %s\n' "$C_RED"   "$C_RESET" "$*" | tee -a "$_nova_logfile" >&2; }
log_step()  { printf '\n%s==> %s%s\n' "$C_BOLD$C_CYAN" "$*" "$C_RESET" | tee -a "$_nova_logfile"; }

die() {
    log_error "$*"
    log_error "arrêt du build. journal complet : $_nova_logfile"
    exit 1
}

# ---------------------------------------------------------------------------
# Vérifications
# ---------------------------------------------------------------------------

require_cmd() {
    local c
    for c in "$@"; do
        command -v "$c" >/dev/null 2>&1 || die "commande requise absente : $c"
    done
}

require_root() {
    [[ "${EUID:-$(id -u)}" -eq 0 ]] || die "cette étape doit être exécutée en root (sudo -E)"
}

require_env() {
    local v
    for v in "$@"; do
        [[ -n "${!v:-}" ]] || die "variable d'environnement requise non définie : $v"
    done
}

# Compare deux versions semver-like : nova_ver_ge 6.12.0 5.10
nova_ver_ge() {
    local a="$1" b="$2"
    [[ "$(printf '%s\n%s\n' "$b" "$a" | sort -V | head -n1)" == "$b" ]]
}

# ---------------------------------------------------------------------------
# Exécution journalisée
# ---------------------------------------------------------------------------

# run_logged <label> <commande...>
run_logged() {
    local label="$1"; shift
    log_info "$label"
    printf '\n$ %s\n' "$*" >> "$_nova_logfile"
    if ! "$@" >>"$_nova_logfile" 2>&1; then
        log_error "$label — échec"
        log_error "20 dernières lignes :"
        tail -n 20 "$_nova_logfile" >&2
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------------------
# Téléchargement robuste
# ---------------------------------------------------------------------------

# nova_download <url> <dest> [retries]
nova_download() {
    local url="$1" dest="$2" retries="${3:-3}" i
    if [[ -s "$dest" ]]; then
        log_info "déjà présent : $(basename -- "$dest")"
        return 0
    fi
    mkdir -p "$(dirname -- "$dest")"

    # Repli miroir pour les sources GNU : mirrors.kernel.org <-> ftp.gnu.org.
    local alt="" u
    if [[ "$url" == *mirrors.kernel.org/gnu/* ]]; then
        alt="${url/mirrors.kernel.org/ftp.gnu.org}"
    elif [[ "$url" == *ftp.gnu.org/gnu/* ]]; then
        alt="${url/ftp.gnu.org/mirrors.kernel.org}"
    fi
    local -a urls=("$url")
    [[ -n "$alt" ]] && urls+=("$alt")

    local n=${#urls[@]}
    for u in "${urls[@]}"; do
        for ((i = 1; i <= retries; i++)); do
            log_info "téléchargement ($i/$retries) $(basename -- "$dest")  [$u]"
            rm -f "$dest.part"
            # Téléchargement FRAIS à chaque essai (pas de reprise
            # --continue-at -, qui échoue si le serveur ne gère pas les plages
            # ou si un .part incomplet traîne). Un transfert immobile 60 s est
            # abandonné (--speed-time/--speed-limit) ; max-time 300 borne.
            if curl --fail --location --retry 1 --retry-delay 2 \
                    --connect-timeout 20 --max-time 300 \
                    --speed-time 60 --speed-limit 1024 \
                    --output "$dest.part" "$u" >>"$_nova_logfile" 2>&1; then
                mv -f "$dest.part" "$dest"
                return 0
            fi
            sleep 2
        done
        if (( n > 1 )); then
            log_warn "$(basename -- "$dest") : échec $u, repli $alt"
        fi
    done
    rm -f "$dest.part"
    log_error "échec du téléchargement : $url"
    return 1
}

# nova_verify_md5 <file> <expected>
nova_verify_md5() {
    local f="$1" want="$2" got
    got="$(md5sum "$f" | cut -d' ' -f1)"
    [[ "$got" == "$want" ]]
}

nova_sha256() {
    sha256sum "$1" | cut -d' ' -f1
}

mkfs_size_human() {
    numfmt --to=iec-i --suffix=B "$1" 2>/dev/null || echo "$1"
}

# ---------------------------------------------------------------------------
# Garde-fou système de fichiers
# ---------------------------------------------------------------------------

# Refuse de construire dans un dossier synchronisé (OneDrive, Dropbox, iCloud)
# ou sur un montage réseau : les builds massifs y sont corrompus ou très lents.
nova_guard_workspace() {
    local p="$1"
    case "$p" in
        *OneDrive*|*Dropbox*|*iCloud*|*/Google\ Drive/*)
            log_warn "workspace dans un dossier synchronisé : $p"
            log_warn "les builds de plusieurs dizaines de Go y sont déconseillés."
            log_warn "définir NOVA_BUILD_ROOT=/srv/nova-build ou /var/tmp/nova-build"
            ;;
    esac
    local fs
    fs="$(stat -f -c %T "$p" 2>/dev/null || echo unknown)"
    case "$fs" in
        nfs*|cifs|smb*|fuse*|9p) die "système de fichiers réseau non supporté : $fs" ;;
    esac
}

export -f log_info log_ok log_warn log_error log_step die require_cmd \
            require_root require_env nova_ver_ge run_logged nova_download \
            nova_verify_md5 nova_sha256 2>/dev/null || true

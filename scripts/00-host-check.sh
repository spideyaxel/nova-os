#!/usr/bin/env bash
# NOVA OS — Phase 0 / étape 00
# Vérifie que l'hôte satisfait réellement les exigences du livre
# Linux From Scratch arm64-13.1-systemd, chapitre 2.2.
#
# Usage :  sudo -E bash scripts/00-host-check.sh
# Sortie : code 0 si tout est conforme, 1 sinon. Aucun test n'est simulé.

set -uo pipefail

NOVA_STEP="00-host-check"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

FAIL=0
WARN=0
declare -a ROWS=()

pass() { ROWS+=("PASS|$1|$2"); }
warn() { ROWS+=("WARN|$1|$2"); WARN=$((WARN + 1)); }
fail() { ROWS+=("FAIL|$1|$2"); FAIL=$((FAIL + 1)); }

# Extrait la PREMIÈRE suite numérique x.y[.z] d'une sortie de commande.
# Matching shell pur (BASH_REMATCH) : pas de tube `grep | head`, qui
# (1) renverrait 1 quand rien n'est trouvé et (2) pourrait recevoir SIGPIPE,
# l'un comme l'autre tuant le script sous `set -euo pipefail`.
first_version() {
    local in
    in="$(cat)"
    if [[ "$in" =~ [0-9]+\.[0-9]+(\.[0-9]+)? ]]; then
        printf '%s' "${BASH_REMATCH[0]}"
    fi
    return 0
}

# check_ver <label> <commande de version> <minimum> [maximum] [clé]
check_ver() {
    local label="$1" cmd="$2" min="$3" max="${4:-}"
    local raw ver
    if ! raw="$(eval "$cmd" 2>/dev/null)"; then
        fail "$label" "absent"
        return
    fi
    # Toute la sortie est analysée : `perl -v` place son numéro de version
    # sur la deuxième ligne, pas la première.
    ver="$(printf '%s\n' "$raw" | first_version)"
    if [[ -z "$ver" ]]; then
        warn "$label" "version illisible : ${raw:0:40}"
        return
    fi
    if ! nova_ver_ge "$ver" "$min"; then
        fail "$label" "$ver < $min requis"
        return
    fi
    if [[ -n "$max" ]] && ! nova_ver_ge "$max" "$ver"; then
        warn "$label" "$ver > $max (non testé par le livre)"
        return
    fi
    pass "$label" "$ver"
}

log_step "NOVA OS — vérification de l'hôte de build"

# ---------------------------------------------------------------------------
# 1. Architecture
# ---------------------------------------------------------------------------
arch="$(uname -m)"
kernel="$(uname -r)"
if [[ "$arch" == "aarch64" || "$arch" == "arm64" ]]; then
    pass "architecture" "$arch"
else
    fail "architecture" "$arch — le livre arm64-13.1-systemd exige un hôte aarch64"
fi

# ---------------------------------------------------------------------------
# 2. Exigences logicielles (chapitre 2.2 du livre)
# ---------------------------------------------------------------------------
if [[ "$(readlink -f /bin/sh 2>/dev/null)" == *bash* ]]; then
    pass "/bin/sh -> bash" "$(readlink -f /bin/sh)"
else
    fail "/bin/sh -> bash" "$(readlink -f /bin/sh 2>/dev/null || echo '?')"
fi

check_ver "bash"        "bash --version"                    "3.2"
check_ver "binutils"    "ld --version"                      "2.13.1" "2.47"
check_ver "bison"       "bison --version"                   "2.7"
check_ver "coreutils"   "cp --version"                      "8.1"
check_ver "diffutils"   "diff --version"                    "2.8.1"
check_ver "findutils"   "find --version"                    "4.2.31"
check_ver "gawk"        "gawk --version"                    "4.0.1"
check_ver "gcc"         "gcc --version"                     "5.4"   "16.2.0"
check_ver "g++"         "g++ --version"                     "5.4"   "16.2.0"
check_ver "grep"        "grep --version"                    "2.5.1"
check_ver "gzip"        "gzip --version"                    "1.3.12"
check_ver "m4"          "m4 --version"                      "1.4.10"
check_ver "make"        "make --version"                    "4.0"
check_ver "patch"       "patch --version"                   "2.5.4"
check_ver "perl"        "perl -v"                           "5.8.8"
check_ver "python3"     "python3 --version"                 "3.4"
check_ver "sed"         "sed --version"                     "4.1"
check_ver "tar"         "tar --version"                     "1.22"
check_ver "xz"          "xz --version"                      "5.0.0"
check_ver "texinfo"     "makeinfo --version"                "5.0"

# yacc et awk doivent pointer vers bison / gawk
if command -v yacc >/dev/null 2>&1; then
    pass "yacc présent" "$(command -v yacc)"
else
    fail "yacc" "absent — lier bison : update-alternatives --install /usr/bin/yacc yacc \$(command -v bison) 100"
fi

awk_path="$(readlink -f "$(command -v awk 2>/dev/null)" 2>/dev/null || echo none)"
if [[ "$awk_path" == *gawk* ]]; then
    pass "awk -> gawk" "$awk_path"
else
    warn "awk -> gawk" "$awk_path (gawk recommandé)"
fi

# ---------------------------------------------------------------------------
# 3. Noyau hôte
# ---------------------------------------------------------------------------
if nova_ver_ge "${kernel%%-*}" "5.10"; then
    pass "noyau hôte" "$kernel"
else
    fail "noyau hôte" "$kernel < 5.10 requis par glibc"
fi

if [[ -r /proc/config.gz ]]; then
    if zgrep -q '^CONFIG_UNIX98_PTYS=y' /proc/config.gz 2>/dev/null; then
        pass "CONFIG_UNIX98_PTYS" "y"
    else
        warn "CONFIG_UNIX98_PTYS" "non vérifiable / absent"
    fi
elif [[ -r "/boot/config-$kernel" ]]; then
    if grep -q '^CONFIG_UNIX98_PTYS=y' "/boot/config-$kernel" 2>/dev/null; then
        pass "CONFIG_UNIX98_PTYS" "y"
    else
        warn "CONFIG_UNIX98_PTYS" "non vérifiable / absent"
    fi
else
    warn "CONFIG_UNIX98_PTYS" "config noyau non accessible"
fi

# ---------------------------------------------------------------------------
# 4. Ressources
# ---------------------------------------------------------------------------
cores="$(nproc 2>/dev/null || echo 1)"
mem_kb="$(awk '/MemTotal/{print $2}' /proc/meminfo 2>/dev/null || echo 0)"
mem_gb=$((mem_kb / 1024 / 1024))

if (( cores >= 4 )); then pass "cœurs CPU" "$cores"; else warn "cœurs CPU" "$cores (< 4, build très lent)"; fi
if (( mem_gb >= 8 )); then pass "mémoire" "${mem_gb} Gio"; else warn "mémoire" "${mem_gb} Gio (< 8 Gio)"; fi

BUILD_ROOT="${NOVA_BUILD_ROOT:-/srv/nova-build}"
if [[ -d "$BUILD_ROOT" ]]; then
    free_gb="$(df -BG --output=avail "$BUILD_ROOT" 2>/dev/null | tail -n1 | tr -dc '0-9')"
else
    free_gb="$(df -BG --output=avail "$NOVA_ROOT" 2>/dev/null | tail -n1 | tr -dc '0-9')"
    BUILD_ROOT="$NOVA_ROOT"
fi
if (( ${free_gb:-0} >= 60 )); then
    pass "espace disque" "${free_gb} Gio libres sur $BUILD_ROOT"
elif (( ${free_gb:-0} >= 30 )); then
    warn "espace disque" "${free_gb} Gio libres (60 Gio+ recommandés)"
else
    fail "espace disque" "${free_gb:-0} Gio libres (30 Gio minimum)"
fi

# ---------------------------------------------------------------------------
# 5. Outils de build NOVA
# ---------------------------------------------------------------------------
for t in curl git md5sum sha256sum parted losetup mount chroot \
         mkfs.vfat mkfs.ext4 rsync xz tar; do
    if command -v "$t" >/dev/null 2>&1; then
        pass "outil $t" "$(command -v "$t")"
    else
        fail "outil $t" "absent"
    fi
done

# ---------------------------------------------------------------------------
# 6. Contexte privilégié
# ---------------------------------------------------------------------------
if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    pass "privilèges" "root"
else
    fail "privilèges" "root requis pour losetup / chroot / mount"
fi

# ---------------------------------------------------------------------------
# Rapport
# ---------------------------------------------------------------------------
log_step "Résultat"
printf '%-6s %-22s %s\n' "ÉTAT" "COMPOSANT" "DÉTAIL"
printf '%-6s %-22s %s\n' "------" "----------------------" "------------------------------"
for r in "${ROWS[@]}"; do
    IFS='|' read -r st name detail <<<"$r"
    case "$st" in
        PASS) printf '%s%-6s%s %-22s %s\n' "$C_GREEN"  "$st" "$C_RESET" "$name" "$detail" ;;
        WARN) printf '%s%-6s%s %-22s %s\n' "$C_YELLOW" "$st" "$C_RESET" "$name" "$detail" ;;
        FAIL) printf '%s%-6s%s %-22s %s\n' "$C_RED"    "$st" "$C_RESET" "$name" "$detail" ;;
    esac
done | tee -a "$_nova_logfile"

echo
if (( FAIL > 0 )); then
    log_error "$FAIL échec(s), $WARN avertissement(s) — hôte non conforme."
    exit 1
fi
log_ok "hôte conforme ($WARN avertissement(s)). Étape suivante : make sources"

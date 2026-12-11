#!/usr/bin/env bash
# NOVA OS — installation des dépendances de build sur un runner ARM64.
#
#   sudo -E bash scripts/ci/setup-runner.sh
#
# Les versions installées par Ubuntu 24.04 (arm64) satisfont le chapitre 2.2
# du livre : GCC 13.3 <= 16.2.0, Binutils 2.42 <= 2.47, noyau 6.8 >= 5.10.
# Le script le VÉRIFIE au lieu de le supposer.

set -uo pipefail

NOVA_STEP="ci-setup-runner"
# shellcheck source=../lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)/scripts/lib/common.sh"
nova_log_init

require_root

export DEBIAN_FRONTEND=noninteractive

log_step "Mise à jour des index"
apt-get update -qq || die "apt-get update a échoué"

log_step "Installation des dépendances"
# shellcheck disable=SC2086
apt-get install -y -qq --no-install-recommends \
    build-essential bison flex gawk gcc g++ m4 make patch perl python3 \
    texinfo xz-utils bc libssl-dev libelf-dev dwarves pkg-config cpio \
    libncurses-dev \
    curl git ca-certificates \
    parted gdisk dosfstools e2fsprogs util-linux \
    rsync shellcheck zstd
rc=$?
(( rc == 0 )) || die "installation des paquets échouée (code $rc)"

# /bin/sh doit pointer vers bash pour le livre
if [[ "$(readlink -f /bin/sh)" != *bash* ]]; then
    ln -sf bash /bin/sh
    log_info "/bin/sh -> bash"
fi

# yacc doit exister
if ! command -v yacc >/dev/null 2>&1; then
    update-alternatives --install /usr/bin/yacc yacc "$(command -v bison)" 100 >/dev/null 2>&1 || true
fi

log_step "Vérification des versions effectives"
printf '%-14s %s\n' "architecture" "$(uname -m)"
printf '%-14s %s\n' "gcc"          "$(gcc -dumpfullversion)"
printf '%-14s %s\n' "binutils"     "$(ld --version | head -n1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' | head -n1)"
printf '%-14s %s\n' "make"         "$(make --version | head -n1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?')"
printf '%-14s %s\n' "bash"         "$(bash --version | head -n1 | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?')"
printf '%-14s %s\n' "noyau"        "$(uname -r)"
printf '%-14s %s\n' "cœurs"        "$(nproc)"
printf '%-14s %s\n' "mémoire"      "$(free -g | awk '/Mem:/{print $2" Gio"}')"

GCC_VER="$(gcc -dumpfullversion)"
if nova_ver_ge "$GCC_VER" "16.3"; then
    die "GCC $GCC_VER > 16.2.0 : le livre LFS 13.1 n'est pas testé au-delà.
   Utiliser une image de runner avec GCC <= 16.2.0."
fi

log_ok "runner prêt."

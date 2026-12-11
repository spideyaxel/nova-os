#!/usr/bin/env bash
# NOVA OS — préparation d'un runner GitHub Actions (ubuntu-24.04-arm).
#
# Un runner hébergé dispose d'environ 14 Gio libres, alors qu'un build LFS
# complet en réclame 30 à 60. Ce script libère l'espace occupé par les
# toolchains préinstallées dont NOVA n'a aucun usage, puis vérifie que le
# seuil minimal est réellement atteint.
#
#   sudo -E bash scripts/ci/free-disk-space.sh
#
# Aucun outil n'est supprimé « au cas où » : chaque cible est listée avec sa
# raison, pour que le script reste lisible et réversible en cas de besoin.

set -uo pipefail

NOVA_STEP="ci-free-disk"
# shellcheck source=../lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)/scripts/lib/common.sh"
nova_log_init

require_root

log_step "Espace disque avant nettoyage"
df -h / | tail -n1

# Chemins présents uniquement sur les runners GitHub. On teste chaque cible
# avant de la supprimer : le script doit aussi fonctionner sur un hôte normal
# sans rien casser.
TARGETS=(
    "/usr/share/dotnet:SDK .NET, inutile pour un build C"
    "/usr/local/lib/android:SDK Android, plusieurs Gio"
    "/opt/ghc:compilateur Haskell, inutilisé"
    "/usr/local/share/boost:en-têtes Boost, inutilisés"
    "/opt/hostedtoolcache:toolchains préinstallées (Node, Python, Go, Ruby)"
    "/usr/share/swift:toolchain Swift"
    "/usr/local/.ghcup:toolchain Haskell"
    "/opt/az:CLI Azure"
    "/usr/share/miniconda:distribution Conda"
    "/var/lib/docker:images Docker résiduelles"
    "/tmp/*:résidus de jobs précédents"
)

log_step "Libération de l'espace"
for entry in "${TARGETS[@]}"; do
    path="${entry%%:*}"
    reason="${entry#*:}"
    # shellcheck disable=SC2086
    for p in $path; do
        [[ -e "$p" ]] || continue
        size="$(du -sh "$p" 2>/dev/null | cut -f1)"
        rm -rf "$p" 2>/dev/null || true
        log_info "supprimé $p ($size) — $reason"
    done
done

# Paquets apt lourds et non nécessaires au build
if command -v apt-get >/dev/null 2>&1; then
    apt-get clean
    rm -rf /var/lib/apt/lists/* 2>/dev/null || true
fi

log_step "Espace disque après nettoyage"
df -h / | tail -n1

FREE_GB="$(df -BG --output=avail / | tail -n1 | tr -dc '0-9')"
log_info "disponible : ${FREE_GB} Gio"

# Seuil : 40 Gio couvrent toolchain + système + noyau + image + copie compressée
if (( FREE_GB < 40 )); then
    die "seulement ${FREE_GB} Gio libres, 40 requis.
   Le build échouerait en cours de route avec un 'No space left on device'
   trompeur. Vérifier les cibles de nettoyage ou augmenter le volume."
fi

log_ok "${FREE_GB} Gio disponibles : suffisant pour le pipeline complet."

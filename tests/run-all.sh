#!/usr/bin/env bash
# NOVA OS — suite de tests du dépôt.
# Ces tests ne compilent RIEN : ils vérifient que le dépôt est cohérent avant
# de lancer un build de plusieurs heures.
#
#   bash tests/run-all.sh

set -uo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

PASS=0; FAIL=0; SKIP=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$*"; PASS=$((PASS+1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$*"; FAIL=$((FAIL+1)); }
skip() { printf '  \033[33mSKIP\033[0m %s\n' "$*"; SKIP=$((SKIP+1)); }

printf '\nNOVA OS — tests du dépôt\n────────────────────────────\n\n'

# ---------------------------------------------------------------------------
printf '1. Structure du dépôt\n'
for d in toolchain sources kernel boot rootfs init system packages \
         package-manager desktop applications branding configs scripts \
         tests image-builder documentation output; do
    [[ -d "$d" ]] && ok "dossier $d" || bad "dossier manquant : $d"
done

# ---------------------------------------------------------------------------
printf '\n2. Manifeste des sources\n'
if bash tests/check-manifest.sh; then ok "manifeste cohérent"; else bad "manifeste incohérent"; fi

# ---------------------------------------------------------------------------
printf '\n3. Syntaxe des scripts\n'
if command -v bash >/dev/null 2>&1; then
    badsyntax=0
    for f in scripts/*.sh scripts/lib/*.sh kernel/*.sh image-builder/*.sh tests/*.sh; do
        [[ -f "$f" ]] || continue
        bash -n "$f" 2>/dev/null || { bad "syntaxe : $f"; badsyntax=$((badsyntax+1)); }
    done
    (( badsyntax == 0 )) && ok "tous les scripts passent 'bash -n'"
else
    skip "bash absent (hôte non Linux)"
fi

# ---------------------------------------------------------------------------
printf '\n4. Couverture des recettes chapitre 8\n'
if command -v awk >/dev/null 2>&1; then
    total=0; present=0
    while IFS=$'\t' read -r nn slug pkg; do
        [[ -z "${nn:-}" || "$nn" == \#* ]] && continue
        total=$((total+1))
        [[ -f "packages/ch08/${nn}-${slug}/recipe.sh" ]] && present=$((present+1))
    done < packages/ch08/ORDER.tsv
    printf '     recettes présentes : %d / %d\n' "$present" "$total"
    if (( present == total )); then ok "chapitre 8 complet"; else skip "chapitre 8 en cours ($present/$total)"; fi
else
    skip "awk absent"
fi

# ---------------------------------------------------------------------------
# Chaque recette déclare NOVA_TARBALL : ce nom doit exister dans le manifeste,
# sinon le build échoue seulement après des heures de compilation
# ("source absente"). Le cas réel : gzip-1.14.tar.gz au lieu de .tar.xz.
printf '\n4b. Sources des recettes vs manifeste\n'
missing=0
for r in packages/ch0*/*/recipe.sh; do
    [[ -f "$r" ]] || continue
    tb="$(sed -nE 's/^NOVA_TARBALL="([^"]+)"/\1/p' "$r" | head -n1)"
    [[ -n "$tb" ]] || continue
    if ! grep -q "^${tb}"$'\t' sources/manifest/lfs-packages.tsv; then
        bad "$(basename -- "$(dirname -- "$r")") : $tb absent du manifeste"
        missing=$((missing + 1))
    fi
done
(( missing == 0 )) && ok "tous les NOVA_TARBALL existent dans le manifeste"

# ---------------------------------------------------------------------------
printf '\n5. Jetons de design\n'
if command -v node >/dev/null 2>&1; then
    if node tests/check-tokens.mjs; then ok "jetons conformes (contraste WCAG)"; else bad "jetons non conformes"; fi
else
    skip "node absent"
fi

# ---------------------------------------------------------------------------
printf '\n6. Interdictions du projet\n'
# Aucun script ne doit utiliser une base Debian/Ubuntu/Raspberry Pi OS ni
# Buildroot/Yocto. On ignore documentation/ (qui en parle pour l'interdire)
# et tests/run-all.sh lui-même (qui contient le motif de recherche).
if grep -rInE '(^|[^a-z])(debootstrap|buildroot|yocto|raspberrypi-os)' \
        --include='*.sh' --include='Makefile' \
        scripts kernel image-builder packages Makefile 2>/dev/null >/dev/null; then
    bad "référence à une base interdite détectée"
else
    ok "aucune base interdite (Debian/Ubuntu/RPi OS, Buildroot, Yocto)"
fi

# ---------------------------------------------------------------------------
printf '\n────────────────────────────\n'
printf 'résultat : %d PASS, %d FAIL, %d SKIP\n\n' "$PASS" "$FAIL" "$SKIP"
(( FAIL == 0 ))

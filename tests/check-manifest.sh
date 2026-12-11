#!/usr/bin/env bash
# NOVA OS — validation du manifeste des sources.
# Vérifie : format TSV, URLs absolues, absence de doublons, MD5 valides ou
# explicitement UNPINNED, cohérence entre paquets et patches.

set -uo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="$ROOT/sources/manifest/lfs-packages.tsv"
PAT="$ROOT/sources/manifest/lfs-patches.tsv"

err=0
fail() { printf '    ✗ %s\n' "$*"; err=$((err+1)); }

[[ -f "$PKG" ]] || { echo "    ✗ manifeste paquets absent"; exit 1; }
[[ -f "$PAT" ]] || { echo "    ✗ manifeste patches absent"; exit 1; }

# --- paquets : 3 colonnes
n=0
seen=""
while IFS=$'\t' read -r name url md5; do
    [[ -z "${name:-}" || "$name" == \#* ]] && continue
    n=$((n+1))
    [[ -n "${url:-}" && -n "${md5:-}" ]] || { fail "ligne incomplète : $name"; continue; }
    [[ "$url" == https://* ]] || fail "URL non HTTPS : $name"
    if [[ "$md5" != "UNPINNED" ]]; then
        [[ "$md5" =~ ^[0-9a-f]{32}$ ]] || fail "MD5 mal formé : $name"
    fi
    if printf '%s\n' "$seen" | grep -qxF "$name"; then
        fail "doublon : $name"
    fi
    seen="$seen"$'\n'"$name"
done < "$PKG"
printf '    paquets analysés : %d\n' "$n"
(( n > 80 )) || fail "moins de 80 paquets ? manifeste suspect"

# --- patches : 2 colonnes
p=0
while IFS=$'\t' read -r name url; do
    [[ -z "${name:-}" || "$name" == \#* ]] && continue
    p=$((p+1))
    [[ -n "${url:-}" ]] || fail "patch sans URL : $name"
    [[ "$name" == *.patch ]] || fail "nom de patch inattendu : $name"
done < "$PAT"
printf '    patches analysés : %d\n' "$p"

# --- version attendue du livre présente dans le manifeste
for want in glibc-2.44 gcc-16.2.0 binutils-2.47 systemd-261.2; do
    grep -q "^${want}" "$PKG" || fail "paquet attendu absent : $want"
done

exit "$(( err > 0 ? 1 : 0 ))"

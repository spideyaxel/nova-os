#!/usr/bin/env bash
# NOVA OS — Phase 0 / étape 10
# Télécharge et VÉRIFIE toutes les sources officielles.
#
#   bash scripts/10-fetch-sources.sh              # paquets + patches LFS
#   bash scripts/10-fetch-sources.sh --extra      # + noyau/firmware Raspberry Pi
#   bash scripts/10-fetch-sources.sh --only gcc-16.2.0
#
# Comportement de vérification :
#   - MD5 publié par le livre  -> vérification stricte, échec si différent
#   - MD5 absent (UNPINNED)    -> le SHA-256 observé est épinglé dans
#                                 sources/manifest/lfs-tufo.tsv (TOFU) puis
#                                 re-vérifié à chaque exécution suivante
#   - Aucun tarball n'est utilisé sans hook de vérification.

set -uo pipefail

NOVA_STEP="10-fetch-sources"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init
nova_guard_workspace "$NOVA_ROOT"

require_cmd curl md5sum sha256sum awk

MODE="lfs"
ONLY=""
while (($#)); do
    case "$1" in
        --extra) MODE="all"; shift ;;
        --only)  ONLY="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) die "option inconnue : $1" ;;
    esac
done

PKG_TSV="${NOVA_MANIFEST}/lfs-packages.tsv"
PAT_TSV="${NOVA_MANIFEST}/lfs-patches.tsv"
EXTRA_TSV="${NOVA_MANIFEST}/nova-extra.tsv"
TUFO_TSV="${NOVA_MANIFEST}/lfs-tufo.tsv"

PKG_DIR="${NOVA_CACHE}/lfs"
PAT_DIR="${NOVA_SOURCES}/patches/lfs"
EXTRA_DIR="${NOVA_CACHE}/extra"
mkdir -p "$PKG_DIR" "$PAT_DIR" "$EXTRA_DIR"

[[ -f "$TUFO_TSV" ]] || { printf '# SHA-256 épinglés au premier téléchargement (TOFU)\n# format: sha256<TAB>filename\n' > "$TUFO_TSV"; }

tufo_get() {  # tufo_get <filename> -> sha256 ou vide
    awk -F'\t' -v f="$1" '$2==f {print $1; exit}' "$TUFO_TSV"
}
tufo_set() {  # tufo_set <sha256> <filename>
    printf '%s\t%s\n' "$1" "$2" >> "$TUFO_TSV"
}

TOTAL=0; OK=0; SKIP=0; BAD=0

# ---------------------------------------------------------------------------
fetch_one() {
    local name="$1" url="$2" md5="$3" destdir="$4" policy="$5"
    local dest="${destdir}/${name}"
    TOTAL=$((TOTAL + 1))

    if [[ -n "$ONLY" && "$name" != *"$ONLY"* ]]; then
        SKIP=$((SKIP + 1)); return 0
    fi

    if [[ -s "$dest" ]]; then
        log_info "présent : $name"
    else
        if ! nova_download "$url" "$dest"; then
            log_error "téléchargement impossible : $name"
            BAD=$((BAD + 1)); return 0
        fi
    fi

    case "$policy" in
        md5)
            if [[ "$md5" == "UNPINNED" ]]; then
                local sha pinned
                sha="$(nova_sha256 "$dest")"
                pinned="$(tufo_get "$name")"
                if [[ -z "$pinned" ]]; then
                    tufo_set "$sha" "$name"
                    log_warn "$name — pas de MD5 upstream, SHA-256 épinglé (TOFU) : ${sha:0:16}…"
                elif [[ "$pinned" != "$sha" ]]; then
                    log_error "$name — SHA-256 différent de l'épinglage TOFU !"
                    log_error "  attendu : $pinned"
                    log_error "  observé : $sha"
                    BAD=$((BAD + 1)); return 0
                fi
                OK=$((OK + 1)); return 0
            fi
            if nova_verify_md5 "$dest" "$md5"; then
                OK=$((OK + 1))
            else
                log_error "$name — MD5 invalide"
                log_error "  attendu : $md5"
                log_error "  observé : $(md5sum "$dest" | cut -d' ' -f1)"
                rm -f "$dest"
                BAD=$((BAD + 1))
            fi
            ;;
        sha)
            local sha2 pinned2
            sha2="$(nova_sha256 "$dest")"
            pinned2="$(tufo_get "$name")"
            if [[ -z "$pinned2" ]]; then
                tufo_set "$sha2" "$name"
                log_warn "$name — SHA-256 épinglé (TOFU) : ${sha2:0:16}…"
                OK=$((OK + 1))
            elif [[ "$pinned2" == "$sha2" ]]; then
                OK=$((OK + 1))
            else
                log_error "$name — SHA-256 non conforme à l'épinglage"
                BAD=$((BAD + 1))
            fi
            ;;
        *) die "policy inconnue : $policy" ;;
    esac
}

# ---------------------------------------------------------------------------
log_step "Sources LFS arm64-13.1-systemd"

while IFS=$'\t' read -r name url md5; do
    [[ -z "${name:-}" || "$name" == \#* ]] && continue
    fetch_one "$name" "$url" "${md5:-UNPINNED}" "$PKG_DIR" md5
done < "$PKG_TSV"

log_step "Patches LFS"
while IFS=$'\t' read -r name url; do
    [[ -z "${name:-}" || "$name" == \#* ]] && continue
    fetch_one "$name" "$url" "" "$PAT_DIR" sha
done < "$PAT_TSV"

# ---------------------------------------------------------------------------
if [[ "$MODE" == "all" ]]; then
    log_step "Sources NOVA (noyau + firmware Raspberry Pi)"
    while IFS=$'\t' read -r xid kind ref url status; do
        [[ -z "${xid:-}" || "$xid" == \#* ]] && continue
        if [[ "$status" != "pinned" ]]; then
            log_warn "$xid — non épinglé (phase ultérieure), ignoré"
            continue
        fi
        case "$kind" in
            git-tarball)
                # ref peut être "branche@sha" ou juste un sha : on ne garde que
                # le sha pour le nom de fichier (pas de '@' ni de '/' dedans).
                sha="${ref##*@}"
                fetch_one "${xid}-${sha:0:12}.tar.gz" "$url" "" "$EXTRA_DIR" sha
                ;;
            release-tarball)
                fetch_one "${xid}-${ref}.tar.xz" "$url" "" "$EXTRA_DIR" sha
                ;;
            *) log_warn "$xid — type inconnu : $kind" ;;
        esac
    done < "$EXTRA_TSV"
fi

# ---------------------------------------------------------------------------
log_step "Bilan"
log_info "traité : $TOTAL   vérifiés : $OK   ignorés : $SKIP   erreurs : $BAD"
du -sh "$PKG_DIR" 2>/dev/null | awk '{print "cache LFS   : "$1}'
du -sh "$EXTRA_DIR" 2>/dev/null | awk '{print "cache NOVA  : "$1}'

if (( BAD > 0 )); then
    die "$BAD source(s) invalide(s) — build interrompu (intégrité non négociable)."
fi
log_ok "toutes les sources sont présentes et vérifiées."

#!/usr/bin/env bash
# NOVA OS — Phase 3 / étape 45 (livre : chapitre 7)
# Entre dans le système et installe les outils supplémentaires nécessaires au
# chapitre 8. Ce script s'exécute À L'INTÉRIEUR du chroot.
#
#   sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/45-chapter7.sh"
#   ... --run "bash /nova/scripts/45-chapter7.sh --check"
#
# Trois blocs, dans l'ordre exact du livre :
#   7.5  création des répertoires FHS
#   7.6  création des fichiers essentiels (/etc/passwd, /etc/group, /etc/hosts)
#   7.7 à 7.13  gettext, bison, perl, zlib, mpdecimal, texinfo, util-linux
#   7.14 nettoyage
#
# Sans cette étape, le chapitre 8 ne peut pas démarrer : il n'y aurait ni
# /usr/bin/make utilisable dans le chroot, ni utilisateur `tester`, ni
# /var/log/btmp.

set -uo pipefail

NOVA_STEP="45-chapter7"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

if [[ ! -d /nova/packages ]]; then
    die "exécuter dans le chroot :
   sudo -E bash scripts/50-enter-chroot.sh --run 'bash /nova/scripts/45-chapter7.sh'"
fi

ORDER="/nova/packages/ch07/ORDER.tsv"
RECIPES="/nova/packages/ch07"
WORK="/sources/.nova-work"
STAMPS="/var/lib/nova/stamps"
mkdir -p "$STAMPS" /sources "$(dirname "$WORK")" 2>/dev/null || true

[[ -f "$ORDER" ]] || die "manifeste absent : $ORDER"

FORCE=0; ONLY=""; CHECK=0
while (($#)); do
    case "$1" in
        --force) FORCE=1; shift ;;
        --only)  ONLY="${2:-}"; shift 2 ;;
        --check) CHECK=1; shift ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) die "option inconnue : $1" ;;
    esac
done

log_info "jobs = ${MAKEFLAGS:-$(nproc)}"

# ---------------------------------------------------------------------------
log_step "7.5 Répertoires FHS"
# Idempotent : mkdir -p ne casse rien si l'arborescence existe déjà.
mkdir -pv /{boot,home,mnt,opt,srv}
mkdir -pv /etc/{opt,sysconfig}
mkdir -pv /lib/firmware
mkdir -pv /media/{floppy,cdrom}
mkdir -pv /usr/{,local/}{include,src}
mkdir -pv /usr/lib/locale
mkdir -pv /usr/local/{bin,lib,sbin}
mkdir -pv /usr/{,local/}share/{color,dict,doc,info,locale,man}
mkdir -pv /usr/{,local/}share/{misc,terminfo,zoneinfo}
mkdir -pv /usr/{,local/}share/man/man{1..8}
mkdir -pv /var/{cache,local,log,mail,opt,spool}
mkdir -pv /var/lib/{color,misc,locate}
ln -sfv /run      /var/run
ln -sfv /run/lock /var/lock
install -dv -m 0750 /root
install -dv -m 1777 /tmp /var/tmp
log_ok "arborescence FHS en place"

# ---------------------------------------------------------------------------
log_step "7.6 Fichiers essentiels"
ln -sfv /proc/self/mounts /etc/mtab

# /etc/hosts : le nom d'hôte est fixe à la construction, il est réécrit par
# l'image finale (image-builder) avec le nom définitif.
cat > /etc/hosts << "EOF"
127.0.0.1  localhost nova
::1        localhost
EOF

# Utilisateurs et groupes : identiques au livre, y compris les comptes
# systemd (76 à 81), qui doivent exister AVANT l'installation de systemd au
# chapitre 8, sinon systemd réaffecte des UID différents à chaque build.
cat > /etc/passwd << "EOF"
root:x:0:0:root:/root:/bin/bash
bin:x:1:1:bin:/dev/null:/usr/bin/false
daemon:x:6:6:Daemon User:/dev/null:/usr/bin/false
messagebus:x:18:18:D-Bus Message Daemon User:/run/dbus:/usr/bin/false
systemd-journal-gateway:x:73:73:systemd Journal Gateway:/:/usr/bin/false
systemd-journal-remote:x:74:74:systemd Journal Remote:/:/usr/bin/false
systemd-journal-upload:x:75:75:systemd Journal Upload:/:/usr/bin/false
systemd-network:x:76:76:systemd Network Management:/:/usr/bin/false
systemd-resolve:x:77:77:systemd Resolver:/:/usr/bin/false
systemd-timesync:x:78:78:systemd Time Synchronization:/:/usr/bin/false
systemd-coredump:x:79:79:systemd Core Dumper:/:/usr/bin/false
uuidd:x:80:80:UUID Generation Daemon User:/dev/null:/usr/bin/false
systemd-oom:x:81:81:systemd Out Of Memory Daemon:/:/usr/bin/false
nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false
EOF

cat > /etc/group << "EOF"
root:x:0:
bin:x:1:daemon
sys:x:2:
kmem:x:3:
tape:x:4:
tty:x:5:
daemon:x:6:
floppy:x:7:
disk:x:8:
lp:x:9:
dialout:x:10:
audio:x:11:
video:x:12:
utmp:x:13:
clock:x:14:
cdrom:x:15:
adm:x:16:
messagebus:x:18:
systemd-journal:x:23:
input:x:24:
mail:x:34:
kvm:x:61:
systemd-journal-gateway:x:73:
systemd-journal-remote:x:74:
systemd-journal-upload:x:75:
systemd-network:x:76:
systemd-resolve:x:77:
systemd-timesync:x:78:
systemd-coredump:x:79:
uuidd:x:80:
systemd-oom:x:81:
wheel:x:97:
users:x:999:
nogroup:x:65534:
EOF

# Compte utilisé par les suites de tests du chapitre 8
echo "tester:x:101:101::/home/tester:/bin/bash" >> /etc/passwd
echo "tester:x:101:" >> /etc/group
install -o tester -d /home/tester

# Journaux attendus par les outils de connexion
touch /var/log/{btmp,lastlog,faillog,wtmp}
chgrp -v utmp /var/log/lastlog 2>/dev/null || true
chmod -v 664 /var/log/lastlog
chmod -v 600 /var/log/btmp
log_ok "/etc/passwd, /etc/group, /etc/hosts, journaux"

# ---------------------------------------------------------------------------
# Construction des outils du chapitre 7
# ---------------------------------------------------------------------------
declare -a ENTRIES=()
MISSING=()
while IFS=$'\t' read -r nn slug pkg; do
    [[ -z "${nn:-}" || "$nn" == \#* ]] && continue
    ENTRIES+=("${nn}:${slug}:${pkg}")
    [[ -f "$RECIPES/${nn}-${slug}/recipe.sh" ]] || MISSING+=("${nn}-${slug}")
done < "$ORDER"

log_step "Chapitre 7 — outils supplémentaires"
log_info "recettes déclarées : ${#ENTRIES[@]}"
if (( ${#MISSING[@]} > 0 )); then
    die "recettes manquantes : ${MISSING[*]}"
fi

if [[ $CHECK -eq 1 ]]; then
    for e in "${ENTRIES[@]}"; do
        IFS=':' read -r nn slug pkg <<<"$e"
        if [[ -f "$STAMPS/${nn}-${slug}" ]]; then st="construit"; else st="à faire"; fi
        printf '%-4s %-12s %s\n' "$nn" "$pkg" "$st"
    done
    exit 0
fi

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
    if [[ ! -d "$srcdir" ]]; then
        log_error "$rid : répertoire source introuvable"
        FAILED=$((FAILED + 1)); FAILED_NAMES+=("$rid"); continue
    fi

    pushd "$srcdir" >/dev/null || { FAILED=$((FAILED + 1)); continue; }

    # Processus bash -e dédié : set -e garanti, échec isolé du runner.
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
        log_error "$rid - échec"
        tail -n 30 "$_nova_logfile" >&2
        FAILED=$((FAILED + 1)); FAILED_NAMES+=("$rid")
    fi

    unset -f nova_build
    popd >/dev/null || exit 1
done

rm -rf "${WORK:?}"

# ---------------------------------------------------------------------------
log_step "Bilan chapitre 7"
log_info "construits : $BUILT   ignorés : $SKIPPED   échecs : $FAILED"

if (( FAILED > 0 )); then
    die "$FAILED paquet(s) en échec : ${FAILED_NAMES[*]}"
fi

# ---------------------------------------------------------------------------
log_step "7.14 Nettoyage"
rm -rf /usr/share/{info,man,doc}/*
find /usr/{lib,libexec} -name '*.la' -delete 2>/dev/null || true

# /tools n'est volontairement PAS supprimé ici : il contient encore le
# compilateur croisé, utile pour diagnostiquer un chapitre 8 qui échoue.
# scripts/90-finalize.sh le retire avant la production de l'image.

log_ok "chapitre 7 terminé."
log_info "étape suivante : bash /nova/scripts/60-build-system.sh"

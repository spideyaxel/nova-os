#!/usr/bin/env bash
# NOVA OS — Phase 1 / étape 30 (livre : chapitre 5)
# Construit la toolchain croisée minimale dans $LFS/tools :
#   binutils (pass 1) -> gcc (pass 1) -> linux headers -> glibc -> libstdc++
#
#   sudo -E bash scripts/30-build-toolchain.sh
#
# Le script se ré-exécute automatiquement sous le compte `lfs` : aucun paquet
# de cette phase ne doit être construit en root.
#
# Idempotence : chaque paquet réussi dépose un tampon dans
#   $LFS/tools/.nova-stamps/<paquet>
# Relancer le script reprend après le dernier tampon. --force ignore les tampons.

set -uo pipefail

NOVA_STEP="30-build-toolchain"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

LFS="${LFS:-/mnt/nova}"
export LFS
SRC="$LFS/sources"
# Tampons HORS de /tools : 90-finalize.sh supprime /tools sur limage
# finale ; si les tampons y vivaient, une reprise aurait reconstruit toute
# la toolchain (et echoue : /usr appartient alors a root).
STAMPS="$LFS/var/lib/nova/stamps/temporary"
mkdir -p "$STAMPS"
# migration des tampons de lancien emplacement
if [[ -d "$LFS/tools/.nova-stamps" ]]; then
    cp -an "$LFS/tools/.nova-stamps/." "$STAMPS/" 2>/dev/null || true
fi

FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

# ---------------------------------------------------------------------------
# Ré-exécution sous le compte lfs
# ---------------------------------------------------------------------------
if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    id -u lfs >/dev/null 2>&1 || die "compte lfs absent : lancer scripts/25-setup-build-user.sh"
    chown -R lfs "$NOVA_OUTPUT/logs" 2>/dev/null || true
    FORCE_ARG=""
    [[ $FORCE -eq 1 ]] && FORCE_ARG="--force"
    log_info "ré-exécution sous le compte lfs"
    exec su lfs -c "LFS='$LFS' NOVA_ROOT='$NOVA_ROOT' NOVA_OUTPUT='$NOVA_OUTPUT' \
        NOVA_LOGS='$NOVA_LOGS' bash '$NOVA_ROOT/scripts/30-build-toolchain.sh' $FORCE_ARG"
fi

[[ "$(id -un)" == "lfs" ]] || die "doit être exécuté en root (ré-exécution auto) ou en lfs"
require_cmd make gcc tar sed patch
mountpoint -q "$LFS" || die "$LFS n'est pas monté"

mkdir -p "$STAMPS" "$SRC"

# Charger le profil du livre (LFS_TGT, PATH, MAKEFLAGS)
# shellcheck disable=SC1091
. "$HOME/.bashrc"

log_info "LFS_TGT   = $LFS_TGT"
log_info "PATH      = $PATH"
log_info "MAKEFLAGS = ${MAKEFLAGS:-<none>}"
log_info "jobs      = ${NOVA_JOBS:-$(nproc)}"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
stamped() { [[ $FORCE -eq 0 && -f "$STAMPS/$1" ]]; }

mark() { touch "$STAMPS/$1"; log_ok "tampon : $1"; }

# unpack <tarball> <repertoire-attendu>
unpack() {
    local tb="$1" dir="$2"
    [[ -d "$SRC/$dir" ]] && rm -rf "${SRC:?}/${dir:?}"
    log_info "extraction $(basename -- "$tb")"
    tar -xf "$SRC/$tb" -C "$SRC" || die "extraction impossible : $tb"
    [[ -d "$SRC/$dir" ]] || die "répertoire attendu absent : $SRC/$dir"
}

# make_j : make respectant MAKEFLAGS du profil
# shellcheck disable=SC2120
make_j() { make ${MAKEFLAGS:-} "$@"; }

needed=(
    "binutils-2.47.tar.xz"
    "gcc-16.2.0.tar.xz" "mpfr-4.2.2.tar.xz" "gmp-6.3.0.tar.xz" "mpc-1.4.1.tar.xz"
    "linux-7.1.8.tar.xz"
    "glibc-2.44.tar.xz" "glibc-fhs-1.patch" "glibc-2.44-upstream_fixes-1.patch"
)
log_step "Synchronisation des sources vers $SRC"
for n in "${needed[@]}"; do
    [[ -f "$SRC/$n" ]] && continue
    if [[ -f "$NOVA_CACHE/lfs/$n" ]]; then
        cp "$NOVA_CACHE/lfs/$n" "$SRC/"
    elif [[ -f "$NOVA_SOURCES/patches/lfs/$n" ]]; then
        cp "$NOVA_SOURCES/patches/lfs/$n" "$SRC/"
    else
        die "source manquante : $n (lancer make sources)"
    fi
done

# ---------------------------------------------------------------------------
# 5.2 — Binutils pass 1
# ---------------------------------------------------------------------------
if stamped binutils-pass1; then
    log_info "binutils-pass1 : déjà construit"
else
    log_step "5.2 Binutils-2.47 (pass 1)"
    unpack binutils-2.47.tar.xz binutils-2.47
    cd "$SRC/binutils-2.47" || die "cd binutils"

    rm -rf build && mkdir -p build && cd build || die "cd build"

    ../configure \
        --prefix="$LFS/tools" \
        --with-sysroot="$LFS" \
        --target="$LFS_TGT" \
        --disable-nls \
        --enable-gprofng=no \
        --disable-werror \
        --enable-new-dtags \
        --enable-default-hash-style=gnu \
        || die "configure binutils-pass1"

    make_j || die "make binutils-pass1"
    make install || die "make install binutils-pass1"
    mark binutils-pass1
fi

# ---------------------------------------------------------------------------
# 5.3 — GCC pass 1
# ---------------------------------------------------------------------------
if stamped gcc-pass1; then
    log_info "gcc-pass1 : déjà construit"
else
    log_step "5.3 GCC-16.2.0 (pass 1)"
    unpack gcc-16.2.0.tar.xz gcc-16.2.0
    cd "$SRC/gcc-16.2.0" || die "cd gcc"

    tar -xf ../mpfr-4.2.2.tar.xz || die "mpfr"
    mv -v mpfr-4.2.2 mpfr
    tar -xf ../gmp-6.3.0.tar.xz || die "gmp"
    mv -v gmp-6.3.0 gmp
    tar -xf ../mpc-1.4.1.tar.xz || die "mpc"
    mv -v mpc-1.4.1 mpc

    # Correctif ARM64 du livre : la lib 64 bits s'appelle lib, pas lib64
    sed -e '/lp64=/s/lib64/lib/' \
        -i.orig gcc/config/aarch64/t-aarch64-linux || die "sed aarch64-linux"

    rm -rf build && mkdir -p build && cd build || die "cd build"

    ../configure \
        --target="$LFS_TGT" \
        --prefix="$LFS/tools" \
        --with-glibc-version=2.44 \
        --with-sysroot="$LFS" \
        --with-newlib \
        --without-headers \
        --enable-default-pie \
        --enable-default-ssp \
        --disable-fixincludes \
        --disable-nls \
        --disable-shared \
        --disable-multilib \
        --disable-threads \
        --disable-libatomic \
        --disable-libgomp \
        --disable-libquadmath \
        --disable-libssp \
        --disable-libvtv \
        --disable-libstdcxx \
        --enable-languages=c,c++ \
        || die "configure gcc-pass1"

    make_j || die "make gcc-pass1"
    make install || die "make install gcc-pass1"

    # En-tête limits.h du compilateur croisé
    cat ../gcc/limitx.h ../gcc/glimits.h ../gcc/limity.h \
        > "$("$LFS_TGT-gcc" -print-file-name=include)/limits.h" \
        || die "génération limits.h"

    mark gcc-pass1
fi

# ---------------------------------------------------------------------------
# 5.4 — Linux API headers
# ---------------------------------------------------------------------------
if stamped linux-headers; then
    log_info "linux-headers : déjà installés"
else
    log_step "5.4 Linux-7.1.8 API headers"
    unpack linux-7.1.8.tar.xz linux-7.1.8
    cd "$SRC/linux-7.1.8" || die "cd linux"

    make mrproper || die "make mrproper"
    make headers || die "make headers"
    find usr/include -type f ! -name '*.h' -delete
    cp -rv usr/include "$LFS/usr" || die "copie headers"
    mark linux-headers
fi

# ---------------------------------------------------------------------------
# 5.5 — Glibc
# ---------------------------------------------------------------------------
if stamped glibc; then
    log_info "glibc : déjà construite"
else
    log_step "5.5 Glibc-2.44"
    unpack glibc-2.44.tar.xz glibc-2.44
    cd "$SRC/glibc-2.44" || die "cd glibc"

    patch -Np1 -i ../glibc-fhs-1.patch || die "patch glibc-fhs"
    patch -Np1 -i ../glibc-2.44-upstream_fixes-1.patch || die "patch glibc upstream"

    rm -rf build && mkdir -p build && cd build || die "cd build"
    echo "rootsbindir=/usr/sbin" > configparms

    ../configure \
        --prefix=/usr \
        --host="$LFS_TGT" \
        --build="$(../scripts/config.guess)" \
        --disable-nscd \
        libc_cv_slibdir=/usr/lib \
        --enable-kernel=5.10 \
        || die "configure glibc"

    make_j || die "make glibc"
    make DESTDIR="$LFS" install || die "make install glibc"

    sed '/RTLDLIST=/s@/usr@@g' -i "$LFS/usr/bin/ldd" || die "sed ldd"

    log_step "Vérifications glibc (informatives)"
    if echo 'int main(){}' | "$LFS_TGT-gcc" -x c - -v -Wl,--verbose &> dummy.log; then
        log_info "compilation de test : OK"
        grep -E -o "$LFS/lib.*/S?crt[1in].*succeeded" dummy.log | head -n3 || true
        grep -B3 "^ $LFS/usr/include" dummy.log | head -n6 || true
    else
        log_error "la compilation de test a échoué"
        tail -n 20 dummy.log
        die "glibc invalide"
    fi
    rm -fv a.out dummy.log

    mark glibc
fi

# ---------------------------------------------------------------------------
# 5.6 — Libstdc++ (depuis les sources de GCC)
# ---------------------------------------------------------------------------
if stamped libstdcxx; then
    log_info "libstdc++ : déjà construite"
else
    log_step "5.6 Libstdc++ de GCC-16.2.0"
    # La source gcc a pu ne pas être extraite dans cette exécution si
    # gcc-pass1 est déjà tamponné (le répertoire de travail /sources est
    # recréé à chaque run). On l'extrait à la demande, avec les mêmes
    # préparations que 5.3 (mpfr/gmp/mpc + correctif aarch64), mais
    # seulement si elles manquent encore.
    [[ -d "$SRC/gcc-16.2.0" ]] || unpack gcc-16.2.0.tar.xz gcc-16.2.0
    cd "$SRC/gcc-16.2.0" || die "cd gcc (libstdc++)"
    if [[ ! -d mpfr ]]; then
        tar -xf ../mpfr-4.2.2.tar.xz && mv -v mpfr-4.2.2 mpfr || die "mpfr"
        tar -xf ../gmp-6.3.0.tar.xz  && mv -v gmp-6.3.0 gmp   || die "gmp"
        tar -xf ../mpc-1.4.1.tar.xz  && mv -v mpc-1.4.1 mpc   || die "mpc"
    fi
    if [[ ! -e gcc/config/aarch64/t-aarch64-linux.orig ]]; then
        sed -e '/lp64=/s/lib64/lib/' -i.orig gcc/config/aarch64/t-aarch64-linux \
            || die "sed aarch64-linux"
    fi
    rm -rf build && mkdir -p build && cd build || die "cd build"

    ../libstdc++-v3/configure \
        --host="$LFS_TGT" \
        --build="$(../config.guess)" \
        CXX="$LFS_TGT-gcc" \
        --prefix=/usr \
        --disable-multilib \
        --disable-nls \
        --disable-libstdcxx-pch \
        --with-gxx-include-dir="/tools/$LFS_TGT/include/c++/16.2.0" \
        || die "configure libstdc++"

    make_j || die "make libstdc++"
    make DESTDIR="$LFS" install || die "make install libstdc++"

    rm -fv "$LFS"/usr/lib/lib{stdc++{,exp,fs},supc++}.la

    mark libstdcxx
fi

# ---------------------------------------------------------------------------
log_step "Contrôle final de la toolchain"
"$LFS_TGT-gcc" --version | head -n1 || die "gcc croisé introuvable"
"$LFS_TGT-ld" --version  | head -n1 || die "ld croisé introuvable"

if [[ -e "$LFS/usr/lib/libc.so" ]]; then
    log_ok "libc.so présent dans $LFS/usr/lib"
else
    log_warn "libc.so absent de $LFS/usr/lib (vérifier glibc)"
fi

log_ok "Phase 1 terminée — toolchain opérationnelle."
log_info "étape suivante : bash scripts/40-build-temp-tools.sh"

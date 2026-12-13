# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="ncurses"
NOVA_VERSION="6.6"
NOVA_TARBALL="ncurses-6.6.tar.gz"

nova_build() {
    rm -rf build && mkdir build
    pushd build || return 1
        ../configure --prefix="$LFS/tools" AWK=gawk
        make -C include
        make -C progs tic
        install progs/tic "$LFS/tools/bin"
    popd || return 1

    ./configure --prefix=/usr                 \
                --host="$LFS_TGT"             \
                --build="$(./config.guess)"   \
                --mandir=/usr/share/man       \
                --with-manpage-format=normal  \
                --with-shared                 \
                --without-normal              \
                --with-cxx-shared             \
                --without-debug               \
                --without-ada                 \
                --without-tests               \
                --disable-stripping           \
                AWK=gawk
    # --without-tests : la démo C++ ne se lie pas contre la libgcc de la
    # toolchain temporaire (symbole _Unwind_* caché) ; elle n'est jamais
    # installée, donc elle n'apporte rien au chroot.
    make
    make DESTDIR="$LFS" install
    # -f : ncurses 6.6 crée déjà ce lien à l'installation ; le livre écrit
    # `ln -sv`, qui échoue sous set -e quand la cible existe.
    ln -sfv libncursesw.so "$LFS/usr/lib/libncurses.so"
    sed -e 's/^#if.*XOPEN.*$/#if 1/' -i "$LFS/usr/include/curses.h"
}

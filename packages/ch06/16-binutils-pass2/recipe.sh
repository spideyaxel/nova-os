# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="binutils"
NOVA_VERSION="2.47"
NOVA_TARBALL="binutils-2.47.tar.xz"

nova_build() {
    sed '6031s/$add_dir//' -i ltmain.sh
    rm -rf build && mkdir -v build
    cd build || return 1
    ../configure --prefix=/usr               \
                 --build="$(../config.guess)" \
                 --host="$LFS_TGT"           \
                 --disable-nls               \
                 --enable-shared             \
                 --enable-gprofng=no         \
                 --disable-werror            \
                 --enable-64-bit-bfd         \
                 --enable-new-dtags          \
                 --enable-default-hash-style=gnu
    make
    make DESTDIR="$LFS" install
    rm -v "$LFS"/usr/lib/lib{bfd,ctf,ctf-nobfd,opcodes,sframe}.{a,la}
}

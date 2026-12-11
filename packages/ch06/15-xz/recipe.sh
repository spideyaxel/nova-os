# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="xz"
NOVA_VERSION="5.8.3"
NOVA_TARBALL="xz-5.8.3.tar.xz"

nova_build() {
    ./configure --prefix=/usr --host="$LFS_TGT" \
                --build="$(build-aux/config.guess)" \
                --disable-static --docdir=/usr/share/doc/xz-5.8.3
    make
    make DESTDIR="$LFS" install
    rm -v "$LFS/usr/lib/liblzma.la"
}

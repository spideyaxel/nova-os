# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="gzip"
NOVA_VERSION="1.14"
NOVA_TARBALL="gzip-1.14.tar.xz"

nova_build() {
    ./configure --prefix=/usr --host="$LFS_TGT"
    make
    make DESTDIR="$LFS" install
}

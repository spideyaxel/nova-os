# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="gawk"
NOVA_VERSION="5.4.1"
NOVA_TARBALL="gawk-5.4.1.tar.xz"

nova_build() {
    sed -i 's/extras//' Makefile.in
    ./configure --prefix=/usr --host="$LFS_TGT" --build="$(build-aux/config.guess)"
    make
    make DESTDIR="$LFS" install
}

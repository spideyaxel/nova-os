# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="bash"
NOVA_VERSION="5.3"
NOVA_TARBALL="bash-5.3.tar.gz"

nova_build() {
    ./configure --prefix=/usr                         \
                --build="$(sh support/config.guess)"  \
                --host="$LFS_TGT"                     \
                --without-bash-malloc                 \
                --docdir=/usr/share/doc/bash-5.3
    make
    make DESTDIR="$LFS" install
    ln -sv bash "$LFS/bin/sh"
}

# NOVA OS — recette chapitre 7 : bison
# Livre LFS arm64-13.1-systemd, chapitre 7.8.
NOVA_NAME="bison"
NOVA_VERSION="3.8.2"
NOVA_TARBALL="bison-3.8.2.tar.xz"

nova_build() {
set -e

./configure --prefix=/usr \
            --docdir=/usr/share/doc/bison-3.8.2

make

make install
}

# NOVA OS — recette chapitre 7 : zlib
# Livre LFS arm64-13.1-systemd, chapitre 7.10.
#
# zlib est nécessaire dès le chapitre 7 pour décompresser / compresser des
# flux dans les outils suivants ; la bibliothèque statique est retirée tout
# de suite car elle ne servira plus.
NOVA_NAME="zlib"
NOVA_VERSION="1.3.2"
NOVA_TARBALL="zlib-1.3.2.tar.gz"

nova_build() {
set -e

./configure --prefix=/usr

make

make install

rm -fv /usr/lib/libz.a
}

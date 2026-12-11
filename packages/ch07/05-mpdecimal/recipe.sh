# NOVA OS — recette chapitre 7 : mpdecimal
# Livre LFS arm64-13.1-systemd, chapitre 7.11.
#
# mpdecimal est requis par Python (chapitre 8) : il doit exister avant,
# sinon Python tombe silencieusement sur une implémentation de secours
# beaucoup plus lente pour les calculs décimaux.
NOVA_NAME="mpdecimal"
NOVA_VERSION="4.0.1"
NOVA_TARBALL="mpdecimal-4.0.1.tar.gz"

nova_build() {
set -e

./configure --prefix=/usr    \
            --disable-static \
            --docdir=/usr/share/doc/mpdecimal-4.0.1

make

make install
}

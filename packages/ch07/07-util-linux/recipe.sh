# NOVA OS — recette chapitre 7 : util-linux
# Livre LFS arm64-13.1-systemd, chapitre 7.13.
#
# Version réduite : les programmes qui dépendent de PAM ou de Python sont
# désactivés, car ni l'un ni l'autre n'existe encore. util-linux complet est
# reconstruit au chapitre 8.
NOVA_NAME="util-linux"
NOVA_VERSION="2.42.2"
NOVA_TARBALL="util-linux-2.42.2.tar.xz"

nova_build() {
set -e

mkdir -pv /var/lib/hwclock

./configure --libdir=/usr/lib     \
            --runstatedir=/run    \
            --disable-chfn-chsh   \
            --disable-login       \
            --disable-nologin     \
            --disable-su          \
            --disable-setpriv     \
            --disable-runuser     \
            --disable-pylibmount  \
            --disable-static      \
            --disable-liblastlog2 \
            --without-python      \
            ADJTIME_PATH=/var/lib/hwclock/adjtime \
            --docdir=/usr/share/doc/util-linux-2.42.2

make

make install
}

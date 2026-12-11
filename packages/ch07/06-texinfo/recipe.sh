# NOVA OS — recette chapitre 7 : texinfo
# Livre LFS arm64-13.1-systemd, chapitre 7.12.
#
# Fournit makeinfo, dont certains scripts de configuration du chapitre 8
# ont besoin. La version complète est réinstallée au chapitre 8.
NOVA_NAME="texinfo"
NOVA_VERSION="7.3"
NOVA_TARBALL="texinfo-7.3.tar.xz"

nova_build() {
set -e

./configure --prefix=/usr

make

make install
}

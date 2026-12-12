# NOVA OS — recette chapitre 7 : Python
# Livre LFS arm64-13.1-systemd, chapitre 7.12.
#
# Python est construit une première fois ici (version minimale, sans pip)
# parce que le chapitre 8 en a besoin très tôt : Ninja, Pkgconf et Meson
# (positions 18-19 et 57) sont des scripts Python, alors que le Python
# « complet » n'est installé qu'à la position 52 du chapitre 8.
#
# Note du livre : l'archive à extraire s'appelle Python-3.14.7.tar.xz
# (majuscule), à ne pas confondre avec python-3.14.7-docs-html.
NOVA_NAME="python"
NOVA_VERSION="3.14.7"
NOVA_TARBALL="Python-3.14.7.tar.xz"

nova_build() {
set -e

./configure --prefix=/usr \
            --enable-shared \
            --without-ensurepip \
            --without-static-libpython

make

# Des modules optionnels (ssl, ...) ne peuvent pas être construits ici :
# leurs dépendances n'existent pas encore. C'est normal, seul l'échec de
# make au niveau racine compte.
make install
}

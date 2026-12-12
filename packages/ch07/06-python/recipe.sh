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

# Dans le livre, OpenSSL n'existe pas encore au chapitre 7 : le module _ssl
# n'est même pas proposé. Sur une image reprise, OpenSSL du chapitre 8 est
# déjà présent ; _ssl est alors compilé mais échoue à l'import
# (undefined symbol: TLSv1_method) et casse `make install` (sharedinstall).
# On retire _ssl de la liste des modules : c'est exactement la configuration
# effective du livre pour ce Python temporaire (il ne fait ni pip ni réseau).
sed -i '/^_ssl /d' Modules/Setup.stdlib

make

# install en SÉRIE (-j1) : avec -j, l'installation des modules partagés
# peut démarrer avant la fin de leur édition de liens.
make -j1 install
}

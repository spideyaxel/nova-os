# NOVA OS — recette chapitre 7 : gettext
# Livre LFS arm64-13.1-systemd, chapitre 7.7.
#
# Ici, gettext n'est PAS installé en entier : seuls les trois binaires
# nécessaires à la construction du reste du système sont copiés dans /usr/bin.
# L'installation complète a lieu au chapitre 8.
#
# --disable-shared : le chapitre 7 n'a pas besoin des bibliothèques partagées,
# et les construire allongerait le build pour rien.
NOVA_NAME="gettext"
NOVA_VERSION="1.0"
NOVA_TARBALL="gettext-1.0.tar.xz"

nova_build() {
set -e

./configure --disable-shared

make

cp -v gettext-tools/src/msgfmt     /usr/bin/
cp -v gettext-tools/src/msgmerge   /usr/bin/
cp -v gettext-tools/src/xgettext   /usr/bin/
}

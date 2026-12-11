# NOVA OS - recette chapitre 8 : sed
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/sed.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="sed"
NOVA_VERSION="4.10"
NOVA_TARBALL="sed-4.10.tar.xz"

nova_build() {
set -e
./configure --prefix=/usr
make
make html
make install
install -vDm644 doc/sed.html -t /usr/share/doc/sed-4.10
}

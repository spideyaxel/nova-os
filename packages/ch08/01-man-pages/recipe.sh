# NOVA OS - recette chapitre 8 : man-pages
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/man-pages.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="man-pages"
NOVA_VERSION="6.18"
NOVA_TARBALL="man-pages-6.18.tar.xz"

nova_build() {
set -e
rm -v man3/crypt*
make -R GIT=false prefix=/usr install
}

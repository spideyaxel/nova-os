# NOVA OS - recette chapitre 8 : attr
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/attr.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="attr"
NOVA_VERSION="2.6.0"
NOVA_TARBALL="attr-2.6.0.tar.gz"

nova_build() {
set -e
./configure --prefix=/usr     \
            --disable-static  \
            --sysconfdir=/etc \
            --docdir=/usr/share/doc/attr-2.6.0
make
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
make check
fi
make install
}

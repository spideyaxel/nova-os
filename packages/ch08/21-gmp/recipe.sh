# NOVA OS - recette chapitre 8 : gmp
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/gmp.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="gmp"
NOVA_VERSION="6.3.0"
NOVA_TARBALL="gmp-6.3.0.tar.xz"

nova_build() {
set -e
sed -i '/long long t1;/,+1s/()/(...)/' configure
./configure --prefix=/usr    \
            --enable-cxx     \
            --disable-static \
            --docdir=/usr/share/doc/gmp-6.3.0
make
make html
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
make check
fi
cat $(find -name '*.log') | grep -c ^PASS
make install
make install-html
}

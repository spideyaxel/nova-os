# NOVA OS - recette chapitre 8 : kbd
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/kbd.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="kbd"
NOVA_VERSION="2.10.0"
NOVA_TARBALL="kbd-2.10.0.tar.xz"

nova_build() {
set -e
patch -Np1 -i /sources/kbd-2.10.0-backspace-1.patch
./configure --prefix=/usr --disable-vlock
make
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
make check
fi
make install
cp -R -v docs/doc -T /usr/share/doc/kbd-2.10.0
}

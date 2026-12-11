# NOVA OS - recette chapitre 8 : tar
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/tar.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="tar"
NOVA_VERSION="1.35"
NOVA_TARBALL="tar-1.35.tar.xz"

nova_build() {
set -e
patch -Np1 -i /sources/tar-1.35-acl_fix-1.patch
FORCE_UNSAFE_CONFIGURE=1  \
./configure --prefix=/usr
make
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
make check
fi
make install
make -C doc install-html docdir=/usr/share/doc/tar-1.35
}

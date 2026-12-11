# NOVA OS - recette chapitre 8 : kmod
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/kmod.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="kmod"
NOVA_VERSION="34.2"
NOVA_TARBALL="kmod-34.2.tar.xz"

nova_build() {
set -e
mkdir -p build
cd       build

meson setup --prefix=/usr ..    \
            --buildtype=release \
            -D manpages=false
ninja
ninja install
}

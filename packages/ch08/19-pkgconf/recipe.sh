# NOVA OS - recette chapitre 8 : pkgconf
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/pkgconf.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="pkgconf"
NOVA_VERSION="3.0.5"
NOVA_TARBALL="pkgconf-3.0.5.tar.xz"

nova_build() {
set -e
tar -xf /sources/meson-1.12.0.tar.gz
mkdir build
cd    build

python3 ../meson-1.12.0/meson.py setup --prefix=/usr --buildtype=release ..
ninja
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
ninja test
fi
ninja install
# Idempotent : une reprise peut réinstaller par-dessus un état partiel
# (lien orphelin /usr/bin/pkg-config laissé par une exécution échouée).
if [[ -d /usr/share/doc/pkgconf ]]; then
    mv /usr/share/doc/pkgconf{,-3.0.5}
fi
ln -sfv pkgconf   /usr/bin/pkg-config
ln -sfv pkgconf.1 /usr/share/man/man1/pkg-config.1
}

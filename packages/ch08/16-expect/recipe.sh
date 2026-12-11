# NOVA OS - recette chapitre 8 : expect
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/expect.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="expect"
NOVA_VERSION="5.45.4"
NOVA_TARBALL="expect5.45.4.tar.gz"

nova_build() {
set -e
python3 -c 'from pty import spawn; spawn(["echo", "ok"])'
tar -C tclconfig -xf /sources/autoconf-2.73.tar.xz --strip-components=2 \
    autoconf-2.73/build-aux/config.{guess,sub}
patch -Np1 -i /sources/expect-5.45.4-gcc15-1.patch
./configure --prefix=/usr           \
            --with-tcl=/usr/lib     \
            --enable-shared         \
            --disable-rpath         \
            --mandir=/usr/share/man \
            --with-tclinclude=/usr/include
make
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
make test
fi
make install
ln -svf expect5.45.4/libexpect5.45.4.so /usr/lib
}

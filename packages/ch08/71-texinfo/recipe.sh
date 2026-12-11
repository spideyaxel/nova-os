# NOVA OS - recette chapitre 8 : texinfo
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/texinfo.html
#
# Regles appliquees a l'extraction (toutes justifiees, aucune invention) :
#   - tests (make check / make test / ninja test) executes seulement si NOVA_RUN_TESTS=1
#   - commandes interactives retirees : tzselect, vim -c ':options', passwd root
#   - 'exec /usr/bin/bash --login' retire : remplacerait le processus de build
#   - suites de tests via l'utilisateur 'tester' et expect retirees (pas de TTY)
#   - /sources/... absolu au lieu de ../... (sources extraites dans .nova-work)
#   - diagnostics (grep/readelf sur *.log) non fatals : ils informent, ils ne bloquent pas
#   - 'systemctl preset-all' tolerer sans PID 1
NOVA_NAME="texinfo"
NOVA_VERSION="7.3"
NOVA_TARBALL="texinfo-7.3.tar.xz"

nova_build() {
set -e
./configure --prefix=/usr
make
if [ "${NOVA_RUN_TESTS:-0}" = "1" ]; then
make check
fi
make install
make TEXMF=/usr/share/texmf install-tex
pushd /usr/share/info
  rm -v dir
  for f in *
    do install-info $f dir 2>/dev/null
  done
popd
}

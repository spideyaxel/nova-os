# NOVA OS - recette chapitre 8 : bash
# Generee depuis le livre LFS arm64-13.1-systemd, page chapitre08/bash.html
#
# Adaptations par rapport au livre, toutes justifiees :
#   - la suite de tests interactive via `expect` et le compte `tester` est
#     retiree : elle exige un TTY et bloquerait un build non interactif.
#   - `exec /usr/bin/bash --login` est retire : cette instruction sert a
#     l'operateur humain pour basculer sur le bash fraichement installe.
#     Executee dans un script de build, elle REMPLACERAIT le processus par
#     un shell interactif et figerait definitivement le pipeline.
NOVA_NAME="bash"
NOVA_VERSION="5.3"
NOVA_TARBALL="bash-5.3.tar.gz"

nova_build() {
set -e
./configure --prefix=/usr             \
            --without-bash-malloc     \
            --with-installed-readline \
            --docdir=/usr/share/doc/bash-5.3

make

make install
}

# Verification post-installation : bash 5.3 installe, /bin/sh pointant dessus.
nova_verify() {
    /usr/bin/bash --version | head -n1 | grep -q "5\.3" || {
        echo "bash 5.3 attendu, obtenu : $(/usr/bin/bash --version | head -n1)"
        return 1
    }
    [[ "$(readlink -f /bin/sh)" == "/usr/bin/bash" ]] || {
        echo "/bin/sh ne pointe pas vers /usr/bin/bash"
        return 1
    }
    return 0
}

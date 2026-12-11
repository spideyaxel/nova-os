# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="diffutils"
NOVA_VERSION="3.12"
NOVA_TARBALL="diffutils-3.12.tar.xz"

nova_build() {
    ./configure --prefix=/usr --host="$LFS_TGT" \
                gl_cv_func_strcasecmp_works=yes \
                --build="$(./build-aux/config.guess)"
    make
    make DESTDIR="$LFS" install
}

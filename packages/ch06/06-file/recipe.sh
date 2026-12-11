# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="file"
NOVA_VERSION="5.48"
NOVA_TARBALL="file-5.48.tar.gz"

nova_build() {
    rm -rf build && mkdir build
    pushd build || return 1
        ../configure --disable-bzlib --disable-libseccomp --disable-xzlib --disable-zlib
        make
    popd || return 1

    ./configure --prefix=/usr --host="$LFS_TGT" --build="$(./config.guess)"
    make FILE_COMPILE="$(pwd)/build/src/file"
    make DESTDIR="$LFS" install
    rm -v "$LFS/usr/lib/libmagic.la"
}

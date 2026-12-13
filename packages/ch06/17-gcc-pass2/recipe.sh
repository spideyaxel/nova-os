# NOVA OS — recette chapitre 6 (livre LFS arm64-13.1-systemd)
# Sourcée par scripts/40-build-temp-tools.sh.
# Contexte garanti : LFS, LFS_TGT, MAKEFLAGS définis ; les sources sont
# extraites fraîches dans $LFS/sources/.nova-work/<srcdir>.
NOVA_NAME="gcc"
NOVA_VERSION="16.2.0"
NOVA_TARBALL="gcc-16.2.0.tar.xz"
NOVA_KEEP_EXTRACTED=1

nova_build() {
    tar -xf "$LFS/sources/mpfr-4.2.2.tar.xz"
    mv -v mpfr-4.2.2 mpfr
    tar -xf "$LFS/sources/gmp-6.3.0.tar.xz"
    mv -v gmp-6.3.0 gmp
    tar -xf "$LFS/sources/mpc-1.4.1.tar.xz"
    mv -v mpc-1.4.1 mpc

    sed -e '/lp64=/s/lib64/lib/' -i.orig gcc/config/aarch64/t-aarch64-linux

    rm -rf build && mkdir -v build
    cd build || return 1
    ../configure --build="$(../config.guess)"  \
                 --host="$LFS_TGT"             \
                 --target="$LFS_TGT"           \
                 --prefix=/usr                 \
                 --with-build-sysroot="$LFS"   \
                 --enable-default-pie          \
                 --enable-default-ssp          \
                 --disable-fixincludes         \
                 --disable-nls                 \
                 --disable-multilib            \
                 --disable-libatomic           \
                 --disable-libgomp             \
                 --disable-libquadmath         \
                 --disable-libsanitizer        \
                 --disable-libssp              \
                 --disable-libvtv              \
                 --enable-languages=c,c++      \
                 CXX_FOR_TARGET="$LFS_TGT-gcc -nostdinc++" \
                 LDFLAGS_FOR_TARGET="-L$PWD/$LFS_TGT/libgcc" \
                 target_configargs=gcc_cv_target_thread_file=posix
    make
    make DESTDIR="$LFS" install
    # -f : reprise après échec sans casser sur un lien déjà présent.
    ln -sfv gcc "$LFS/usr/bin/cc"
}

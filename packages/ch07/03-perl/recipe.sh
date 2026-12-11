# NOVA OS — recette chapitre 7 : perl
# Livre LFS arm64-13.1-systemd, chapitre 7.9.
#
# Perl est construit deux fois dans LFS : une version réduite ici (utilisée
# par les scripts de configuration du chapitre 8), puis la version complète
# au chapitre 8. Les chemins -D privlib/archlib/... sont ceux du livre, ils
# garantissent que le module installé ici et celui du chapitre 8 cohabitent.
NOVA_NAME="perl"
NOVA_VERSION="5.44.0"
NOVA_TARBALL="perl-5.44.0.tar.xz"

nova_build() {
set -e

sh Configure -des                                         \
             -D prefix=/usr                               \
             -D vendorprefix=/usr                         \
             -D useshrplib                                \
             -D privlib=/usr/lib/perl5/5.44/core_perl     \
             -D archlib=/usr/lib/perl5/5.44/core_perl     \
             -D sitelib=/usr/lib/perl5/5.44/site_perl     \
             -D sitearch=/usr/lib/perl5/5.44/site_perl    \
             -D vendorlib=/usr/lib/perl5/5.44/vendor_perl \
             -D vendorarch=/usr/lib/perl5/5.44/vendor_perl

make

make install
}

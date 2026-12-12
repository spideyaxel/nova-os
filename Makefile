# NOVA OS — orchestrateur de build
#
#   make help            liste les cibles
#   make host-check      vérifie l'hôte de build
#   make all             pipeline complet (long : plusieurs heures)
#
# Les variables NOVA_BOARD / NOVA_DISK_SIZE_GB / LFS peuvent être passées :
#   make image NOVA_BOARD=rpi4
#
# Aucune cible ne prétend réussir : chaque script échoue explicitement et
# journalise dans output/logs/.

SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c

NOVA_ROOT     ?= $(CURDIR)
export NOVA_ROOT
export LFS            ?= /mnt/nova
export NOVA_BOARD     ?= rpi5
export NOVA_DISK_SIZE_GB ?= 12
export NOVA_BUILD_ROOT ?= /srv/nova-build

PYTHON ?= python3

.PHONY: help all host-check sources sources-extra disk build-user toolchain \
        temp-tools chroot chapter7 system config finalize kernel image flash-test \
        status clean clean-image lint test

help:
	@printf '\n'
	@printf '  NOVA OS — cibles disponibles\n'
	@printf '  ────────────────────────────────────────────────────────────\n'
	@printf '  %-18s %s\n' "host-check"   "vérifie l'hôte (arch, outils, espace disque)"
	@printf '  %-18s %s\n' "sources"      "télécharge + vérifie les sources LFS"
	@printf '  %-18s %s\n' "sources-extra" "noyau + firmware Raspberry Pi"
	@printf '  %-18s %s\n' "disk"         "crée l'image GPT (FAT32 + ext4)"
	@printf '  %-18s %s\n' "build-user"   "arborescence LFS + compte lfs (ch. 4)"
	@printf '  %-18s %s\n' "toolchain"    "toolchain croisée (ch. 5)"
	@printf '  %-18s %s\n' "temp-tools"   "outils temporaires (ch. 6)"
	@printf '  %-18s %s\n' "chapter7"     "outils supplémentaires dans le chroot (ch. 7)"
	@printf '  %-18s %s\n' "chroot"       "ouvre un shell chroot interactif (diagnostic)"
	@printf '  %-18s %s\n' "system"       "système final (ch. 8)"
	@printf '  %-18s %s\n' "config"       "configuration système (ch. 9)"
	@printf '  %-18s %s\n' "finalize"     "nettoyage final (ch. 11)"
	@printf '  %-18s %s\n' "kernel"       "noyau Raspberry Pi + modules + dtbs"
	@printf '  %-18s %s\n' "image"        "assemble output/NOVA-OS.img"
	@printf '  %-18s %s\n' "status"       "état des étapes (tampons présents)"
	@printf '  %-18s %s\n' "test"         "tests de vérification du dépôt"
	@printf '  %-18s %s\n' "clean"        "supprime les artefacts de build"
	@printf '\n  Variables : NOVA_BOARD=%s LFS=%s\n\n' "$(NOVA_BOARD)" "$(LFS)"

all: host-check sources disk build-user toolchain temp-tools
	@printf '\nÉtapes automatisables terminées.\n'
	@printf 'La suite requiert le chroot : make chroot\n'

host-check:
	@bash scripts/00-host-check.sh

sources:
	@bash scripts/10-fetch-sources.sh

sources-extra:
	@bash scripts/10-fetch-sources.sh --extra

disk:
	@sudo -E bash scripts/20-prepare-disk.sh

build-user:
	@sudo -E bash scripts/25-setup-build-user.sh

toolchain:
	@sudo -E bash scripts/30-build-toolchain.sh

temp-tools:
	@sudo -E bash scripts/40-build-temp-tools.sh

chroot:
	@sudo -E bash scripts/50-enter-chroot.sh

chapter7:
	@sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/45-chapter7.sh"

system:
	@sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/60-build-system.sh"

config:
	@sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/70-system-config.sh"

finalize:
	@sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/90-finalize.sh"

kernel:
	@sudo -E NOVA_BOARD=$(NOVA_BOARD) bash kernel/build-kernel.sh

image:
	@sudo -E NOVA_BOARD=$(NOVA_BOARD) bash image-builder/build-image.sh

status:
	@printf '\n  État NOVA OS (%s)\n  ────────────────────────────────\n' "$(NOVA_BOARD)"
	@printf '  %-22s %s\n' "image disque"   "$$([ -f output/NOVA-OS-$(NOVA_BOARD).img ] && echo présente || echo absente)"
	@printf '  %-22s %s\n' "toolchain"      "$$(ls /mnt/nova/tools/.nova-stamps 2>/dev/null | wc -l) tampon(s)"
	@printf '  %-22s %s\n' "système (ch. 8)" "$$(ls /mnt/nova/var/lib/nova/stamps 2>/dev/null | wc -l) paquet(s)"
	@printf '  %-22s %s\n' "sources LFS"    "$$(ls sources/cache/lfs 2>/dev/null | wc -l) fichier(s)"
	@printf '  %-22s %s\n' "noyau"          "$$([ -f /mnt/nova/boot/firmware/kernel8.img ] || [ -f /mnt/nova/boot/firmware/kernel_2712.img ] && echo compilé || echo absent)"
	@printf '\n'

lint:
	@command -v shellcheck >/dev/null || { echo "shellcheck absent"; exit 1; }
	@shellcheck -x scripts/*.sh scripts/lib/*.sh kernel/*.sh image-builder/*.sh

test:
	@bash tests/run-all.sh

clean:
	@printf 'suppression des artefacts…\n'
	@rm -rf output/logs output/*.img output/*.img.xz kernel/build-* kernel/.extract
	@printf 'conservé : sources/cache (relancer make clean-cache pour l'\''effacer)\n'

clean-cache:
	@rm -rf sources/cache/lfs sources/cache/extra
	@printf 'cache de sources supprimé\n'

clean-image:
	@sudo -E bash scripts/20-prepare-disk.sh --reset

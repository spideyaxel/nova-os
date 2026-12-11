#!/usr/bin/env bash
# NOVA OS — Phase 4 / étape 70 (livre : chapitre 9)
# Configure le système final, à l'INTÉRIEUR du chroot.
#
#   sudo -E bash scripts/50-enter-chroot.sh --run "bash /nova/scripts/70-system-config.sh"
#
# Ce que ce script configure :
#   - réseau (systemd-networkd, DHCP, résolution DNS)
#   - fuseau horaire, horloge, locale
#   - règles udev et sysctl NOVA
#   - units systemd activées (réseau, résolution, getty, journal)
#   - comportements shell (/etc/inputrc, /etc/shells)
#
# Aucun service n'est « activé » sans que son binaire existe : le script
# vérifie la présence de chaque unit avant de l'activer.

set -uo pipefail

NOVA_STEP="70-system-config"
# shellcheck source=lib/common.sh
. "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/lib/common.sh"
nova_log_init

if [[ ! -d /etc ]] || [[ ! -x /usr/bin/bash ]] || [[ ! -e /nova ]]; then
    die "exécuter dans le chroot :
   sudo -E bash scripts/50-enter-chroot.sh --run 'bash /nova/scripts/70-system-config.sh'"
fi

require_cmd systemctl
WARNINGS=0

# ---------------------------------------------------------------------------
enable_unit() {
    local u="$1"
    if systemctl --root=/ enable "$u" >>"$_nova_logfile" 2>&1; then
        log_ok "unit activée : $u"
    else
        log_warn "unit non activable : $u (absente ?)"
        WARNINGS=$((WARNINGS + 1))
    fi
}

# ---------------------------------------------------------------------------
log_step "Réseau — systemd-networkd"

mkdir -p /etc/systemd/network

cat > /etc/systemd/network/10-nova-dhcp.network <<'EOF'
# NOVA OS — configuration réseau par défaut
# DHCP sur toutes les interfaces filaires. Le Wi-Fi est géré par
# NetworkManager en phase 6 (sélection de réseau via le Control Center).
[Match]
Name=e*

[Network]
DHCP=yes
IPv6AcceptRA=yes
EOF

cat > /etc/systemd/network/20-nova-loopback.network <<'EOF'
[Match]
Name=lo

[Network]
Address=127.0.0.1/8
Address=::1/128
EOF

# Résolution DNS : le fichier est un lien géré par systemd-resolved s'il est
# présent, sinon on écrit un resolv.conf statique.
if [[ -x /usr/lib/systemd/systemd-resolved ]]; then
    ln -sfv /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
    log_ok "resolv.conf -> systemd-resolved"
else
    cat > /etc/resolv.conf <<'EOF'
nameserver 1.1.1.1
nameserver 9.9.9.9
EOF
    log_warn "systemd-resolved absent : resolv.conf statique"
    WARNINGS=$((WARNINGS + 1))
fi

enable_unit systemd-networkd.service
[[ -f /usr/lib/systemd/system/systemd-resolved.service ]] && enable_unit systemd-resolved.service

# ---------------------------------------------------------------------------
log_step "Horloge et fuseau horaire"

ln -sfv /usr/share/zoneinfo/Europe/Paris /etc/localtime
echo "Europe/Paris" > /etc/timezone
log_ok "fuseau : Europe/Paris"

# L'heure matérielle d'un Raspberry Pi n'existe pas : NTP au démarrage.
cat > /etc/adjtime <<'EOF'
0.0 0 0.0
0
UTC
EOF

enable_unit systemd-timesyncd.service

# ---------------------------------------------------------------------------
log_step "Locale"

cat > /etc/locale.conf <<'EOF'
LANG=fr_FR.UTF-8
LC_TIME=fr_FR.UTF-8
LC_COLLATE=fr_FR.UTF-8
LC_NUMERIC=fr_FR.UTF-8
EOF
log_ok "locale : fr_FR.UTF-8"

# ---------------------------------------------------------------------------
log_step "Règles udev et sysctl NOVA"

mkdir -p /etc/udev/rules.d /etc/sysctl.d

cat > /etc/udev/rules.d/60-nova-backlight.rules <<'EOF'
# Autorise le groupe video à régler la luminosité (Control Center)
ACTION=="add", SUBSYSTEM=="backlight", RUN+="/bin/chgrp video /sys/class/backlight/%k/brightness"
ACTION=="add", SUBSYSTEM=="backlight", RUN+="/bin/chmod g+w /sys/class/backlight/%k/brightness"
EOF
log_ok "udev : backlight"

cat > /etc/sysctl.d/60-nova.conf <<'EOF'
# NOVA OS — réglages noyau
# Réactivité du bureau sur un SoC modeste
vm.swappiness = 100
vm.vfs_cache_pressure = 50
vm.dirty_writeback_centisecs = 1500

# Sécurité réseau
net.ipv4.conf.all.rp_filter = 1
net.ipv4.tcp_syncookies = 1
net.ipv4.ping_group_range = 0 2147483647

# File descriptors (Qt + Wayland)
fs.inotify.max_user_watches = 524288
fs.inotify.max_user_instances = 1024
EOF
log_ok "sysctl : /etc/sysctl.d/60-nova.conf"

# ---------------------------------------------------------------------------
log_step "Services système"

enable_unit systemd-journald.service
enable_unit systemd-udevd.service
enable_unit systemd-logind.service
enable_unit dbus.service
enable_unit getty@tty1.service
enable_unit serial-getty@ttyAMA0.service

# Cible de démarrage : NOVA démarre en graphique (phase 6+).
# Tant que NOVA Desktop n'existe pas, rester en multi-user est volontaire.
CURRENT_DEFAULT="$(systemctl --root=/ get-default 2>/dev/null || echo unknown)"
log_info "cible par défaut actuelle : $CURRENT_DEFAULT"

# ---------------------------------------------------------------------------
log_step "Shell et terminaux"

cat > /etc/shells <<'EOF'
/bin/sh
/bin/bash
EOF

cat > /etc/inputrc <<'EOF'
# NOVA OS — comportement readline
set bell-style none
set completion-ignore-case on
set show-all-if-ambiguous on
"\e[A": history-search-backward
"\e[B": history-search-forward
EOF
log_ok "/etc/inputrc"

# ---------------------------------------------------------------------------
log_step "Identité NOVA"

mkdir -p /etc/nova
cat > /etc/nova/version <<'EOF'
NOVA_OS_NAME="NOVA OS"
NOVA_OS_VERSION="0.1"
NOVA_OS_CODENAME="Nebula"
NOVA_OS_STAGE="base"
EOF

cat > /etc/issue <<'EOF'

  ███╗   ██╗ ██████╗ ██╗   ██╗ █████╗
  ████╗  ██║██╔═══██╗██║   ██║██╔══██╗
  ██╔██╗ ██║██║   ██║██║   ██║███████║
  ██║╚██╗██║██║   ██║╚██╗ ██╔╝██╔══██║
  ██║ ╚████║╚██████╔╝ ╚████╔╝ ██║  ██║
  ╚═╝  ╚═══╝ ╚═════╝   ╚═══╝  ╚═╝  ╚═╝

  NOVA OS \s \r  —  \l

EOF

# ---------------------------------------------------------------------------
log_step "Bilan configuration"
if (( WARNINGS > 0 )); then
    log_warn "$WARNINGS avertissement(s) — relire le journal avant de continuer"
fi
log_ok "configuration système terminée."
log_info "étape suivante : bash /nova/scripts/90-finalize.sh"

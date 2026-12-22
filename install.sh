#!/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
root=${DESTDIR:-}
lib=$root/usr/local/lib/drives-monitor
etc=$root/etc/drives-monitor
if [[ -z $root ]]; then
    (( EUID == 0 )) || { echo "Run sudo ./install.sh" >&2; exit 1; }
    if ! command -v smartctl >/dev/null; then
        if command -v apt-get >/dev/null; then
            apt-get update
            apt-get install -y smartmontools
        else
            echo "Install smartmontools first" >&2
            exit 1
        fi
    fi
    for cmd in systemctl mountpoint awk df mktemp grep; do command -v "$cmd" >/dev/null; done
fi
install -d -m 0755 "$lib" "$etc" "$root/var/lib/drives-monitor/reports"
if [[ ! -e $etc/config.cfg ]]; then
    install -m 0644 config.example.cfg "$etc/config.cfg"
fi
bash -n "$etc/config.cfg"
install -m 0755 drives-monitor.sh smb-reporter.sh "$lib/"
install -Dm 0644 drives-monitor.service "$root/etc/systemd/system/drives-monitor.service"
if [[ -z $root ]]; then
    systemctl daemon-reload
    systemctl enable drives-monitor.service
    systemctl restart drives-monitor.service
    systemctl is-active drives-monitor.service
    echo "Configuration: $etc/config.cfg"
fi

# Monitor your NAS directly from your file manager

**drives-monitor** is a lightweight Bash service for Linux file servers.
It shows disk usage and optional SMART alerts in the name of a text file
on your network share. No client software is required.

Open the file for a timestamp, a share-to-disk map and a filesystem table.

```text
root(II∙∙∙∙∙∙) sdb1(IIIIII∙∙) sdc1(IIIIIIII).txt
```

<img width="810" height="202" alt="image" src="https://github.com/user-attachments/assets/30b7d12f-3726-406f-89ce-b13834e2a840" />


Each bar has eight positions. The first seven cover 12 percentage points each.
The eighth lights up above 84%. An empty bar means 0% used.
`[--err!--]` means the filesystem could not be identified or measured.

Optional `DRIVE_LABELS` let you use short names such as OS, ARC and PHT
without changing the stable mount paths used for disk measurements.

Optional SMART monitoring replaces the normal filename with
`_!___CHECK_DRIVES_SMART___!_.txt` if a disk fails its health check or the
result is unavailable. A separate Samba helper can report combined capacity
for a group of mounted filesystems.

## Which shares are on the full disk?

`FOLDERS_INFO` is a static map of Samba shares to disks and folders. The
service copies it verbatim into every report, just above the filesystem
table. If `sdc1` is filling up, open the report to see which shares and
folders to check first.

```text
Photos  -> sdb1 -> /mnt/photos
Movies  -> sdc1 -> /mnt/video/Movies
Series  -> sdc1 -> /mnt/video/Series
```

The map is maintained by hand. Usage bars show filesystem usage, so they
cannot tell you which individual share grew.

## Quick start

On Debian or Ubuntu with systemd, run from a trusted checkout.

```bash
sudo ./install.sh
ls -l /var/lib/drives-monitor/reports/
sudoedit /etc/drives-monitor/config.cfg
sudo systemctl restart drives-monitor
sudo journalctl -u drives-monitor -n 30 --no-pager
```

The installer installs smartmontools through apt if missing, enables the
service at boot and starts it immediately. The first install reports usage of
`/` every minute. SMART and Samba integration are opt-in. Reinstalling
preserves the installed configuration and restarts the service.

See [Installation and migration](INSTALLATION.md) for disk selection, Samba,
updates and removal. [Design notes](DESCRIPTION.md) cover failure handling
and limitations. Run `bash tests/smoke.sh` without root for local checks.

## License

drives-monitor is licensed under the [GNU General Public License version 3](LICENSE)
(`GPL-3.0-only`).

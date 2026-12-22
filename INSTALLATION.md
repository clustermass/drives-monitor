# Installation and migration

## Install

Use a Linux server with systemd, Bash, GNU coreutils, mountpoint, awk and
grep. Install Git first if necessary. Replace the URL with your repository.

```bash
git clone <repository-url> drives-monitor
cd drives-monitor
bash tests/smoke.sh
sudo ./install.sh
```

The installer uses apt-get if smartctl is missing. On other distributions
install smartmontools yourself before running it. Scripts are copied to
`/usr/local/lib/drives-monitor`. The checkout can be removed afterwards.

## Choose disks

```bash
lsblk -o NAME,TYPE,SIZE,MOUNTPOINT,MODEL
df -h
sudo smartctl --scan
sudo smartctl -H /dev/sdb
sudoedit /etc/drives-monitor/config.cfg
```

Use your own device in the health check. The configuration is Bash code run
by root and read by Samba when enabled. Keep it root-owned, mode 0644, and
free of secrets. Example for two data volumes and the OS filesystem:

```bash
DRIVES=("/" "/mnt/photos" "/mnt/video")
TARGET_PATH=/var/lib/drives-monitor/reports
SIZE_REFRESH_INTERVAL=60s
SMART_ENABLED_DRIVES=("sdb" "sdc")
SMART_REFRESH_INTERVAL=4320
PHYSICALLY_MOUNTED_DRIVES=("/mnt/photos" "/mnt/video")
FOLDERS_INFO="Photos  -> sdb1 -> /mnt/photos
Movies  -> sdc1 -> /mnt/video/Movies
Series  -> sdc1 -> /mnt/video/Series"
```

- Use exact mount points without trailing slashes, or source names from
  `df` such as `sdb1` or `/dev/mapper/vg-data`. Labels use the last path
  component and accept ASCII letters, digits, dots, underscores, plus and
  minus signs. Prefer stable mount paths when disk names may change.
- Set optional `DRIVE_LABELS` to map exact `DRIVES` entries to short display
  labels. This changes only the report name and summary, not disk lookup.
  Labels must be unique ignoring case, nonempty, and use the ASCII
  characters above. Without an alias, the original basename (or `root`)
  is retained. Short labels help keep the report filename under 255 bytes.
  Keep the `declare -A` in the configuration because Samba also sources it.
- For SMART use whole disks such as `sdb`, not partitions like `sdb1`.
  Leave the array empty to disable checks. The interval is in minutes
  (4320 = three days). The report interval accepts positive integers
  with an optional s, m, h or d suffix. Checks run on report cycles.
- Use a dedicated directory writable only by root. Create it before
  restarting. Share it read-only with trusted users. The report includes
  all filesystems shown by `df -h` and the share map. For a separate mount,
  add `RequiresMountsFor=/your/report/path` under `[Unit]` via
  `sudo systemctl edit drives-monitor`. Remove old reports manually
  when switching directories.

### Optional short labels

```bash
DRIVES=("/" "/mnt/large-archive" "/mnt/photos")
declare -A DRIVE_LABELS=(
    ["/"]="OS"
    ["/mnt/large-archive"]="ARC"
    ["/mnt/photos"]="PHT"
)
```

The stable mount paths are still used for usage checks, while the filename
contains OS, ARC and PHT. An omitted entry retains its normal label.
If the generated filename still exceeds 255 bytes, the report falls back to
`drives-monitor.txt` with the indicators inside.

## Map shares to disks and folders

Use `FOLDERS_INFO` to list one Samba share per line inside the quoted string.
The example above puts Movies and Series on the same partition. When the
`video` bar fills up, the report shows both folders to inspect on `sdc1`.

The service prints this static text in every report. Update it manually
when you move a folder or change a share in Samba. Leave `FOLDERS_INFO=""`
to omit the map.

## Migrate and verify

When migrating, copy selected settings from the old config into the new
template. Drop SERVICE_FOLDER. Leave old logs and timestamps behind.
Stop the old service before pointing both versions at the same directory.
Back up a legacy unit with the same name before installing over it.

```bash
sudo bash -n /etc/drives-monitor/config.cfg
sudo systemctl restart drives-monitor
systemctl status drives-monitor --no-pager
sudo journalctl -u drives-monitor -n 50 --no-pager
ls -l /var/lib/drives-monitor/reports/
```

Check the report timestamp and labels. If SMART warns, inspect the journal
and run smartctl manually. To force a fresh check after troubleshooting:

```bash
sudo systemctl stop drives-monitor
sudo rm -f /var/lib/drives-monitor/smart
sudo systemctl start drives-monitor
```

## Optional Samba capacity reporting

Set PHYSICALLY_MOUNTED_DRIVES to distinct accessible mount points. Test
`/usr/local/lib/drives-monitor/smb-reporter.sh ./` as the share user.
Expect total and available 1 KiB blocks. Add these lines to the relevant
share in smb.conf, validate with `testparm`, then reload Samba.

```ini
dfree command = /usr/local/lib/drives-monitor/smb-reporter.sh
dfree cache time = 60
```

The helper ignores the requested directory and sums the configured list.
A missing mount or empty list returns an error. Avoid counting bind mounts
or shared storage pools twice. Combined free space does not guarantee that
a single large file will fit on its destination.

## Update or uninstall

For updates run `git pull --ff-only` and `sudo ./install.sh` in the checkout.
Compare config.example.cfg with your installed settings after upgrades.

Remove any Samba dfree configuration first and reload Samba. Then run:

```bash
sudo systemctl disable --now drives-monitor
sudo rm /etc/systemd/system/drives-monitor.service
sudo systemctl daemon-reload
sudo rm /usr/local/lib/drives-monitor/{drives-monitor,smb-reporter}.sh
sudo rmdir /usr/local/lib/drives-monitor
```

Configuration, state, reports and smartmontools remain on disk.

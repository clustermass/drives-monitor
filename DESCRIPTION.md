# Design notes

- systemd runs drives-monitor.sh as root for raw device access. It creates
  /var/lib/drives-monitor for persistent state. Diagnostics go to the
  journal. A failed service process is restarted after 15 seconds, with
  a limit of five starts in five minutes.
- Each cycle measures usage and refreshes the report, even if the sum of
  percentages stays constant. Device names match exactly. Mount points
  are checked before calling df to avoid reporting the parent filesystem
  for an absent mount.
- The report is written to a temporary file in the destination, then
  renamed into place. Only the remembered previous report in that same
  directory is removed when its name changes. A crash between operations
  can leave a stale file. Names over 255 bytes fall back to
  drives-monitor.txt with the bars inside.
- smartctl -H reads the overall health indication. It does not start a
  self-test or predict every failure. Nonzero exits and unrecognized
  output trigger a warning. The timestamp, result and disk list survive
  restarts. Changing the list forces a fresh check. Controllers requiring
  custom smartctl flags are unsupported. Checks can wake sleeping disks.
- df may block on unavailable network mounts. Monitor the timestamp if
  freshness matters. Samba totals are computed independently on demand.
- For packaging, DESTDIR=/absolute/staging/path ./install.sh copies files
  without package installation or systemctl calls. The smoke test uses
  this mode, temporary state and simulated disk responses.

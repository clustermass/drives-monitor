#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export DESTDIR=$tmp STATE_DIRECTORY=$tmp/state
./install.sh
cfg=$tmp/etc/drives-monitor/config.cfg
lib=$tmp/usr/local/lib/drives-monitor
mkdir "$tmp/output"
echo "TARGET_PATH='$tmp/output'" >> "$cfg"
./install.sh
run() { "$lib/drives-monitor.sh" "$cfg" --once; }
run
grep -q 'root(' "$tmp/output/"*.txt
cat >> "$cfg" <<'CONFIG'
DRIVES=(sdb1 sdc1 missing)
SMART_ENABLED_DRIVES=(sdb sdc)
CONFIG
export PATH=$tmp:$PATH
cat > "$tmp/smartctl" <<'MOCK'
#!/bin/bash
echo "$2" >> "$DESTDIR/calls"
if [[ $2 == /dev/sdb && ! -f $DESTDIR/pass ]]; then exit 8; fi
echo "SMART overall-health self-assessment test result: PASSED"
MOCK
cat > "$tmp/df" <<'MOCK'
#!/bin/bash
case "$1" in
    --output=source,pcent)
        if [[ -e $DESTDIR/swap ]]; then
            printf '/dev/sdb1 100%%\n/dev/sdc1 0%%\n'
            exit
        fi
        printf '/dev/sdb10 90%%\n/dev/sdb1 0%%\n/dev/sdc1 100%%\n';;
    --output=pcent) printf "Use%%\n0%%\n";;
    -k) printf "Size Avail\n100 40\n";;
    *) echo "mock df";;
esac
MOCK
chmod +x "$tmp/df" "$tmp/smartctl"
run
touch "$tmp/pass"
run
[[ $(wc -l < "$tmp/calls") == 2 ]]
grep -q 'SMART failed' "$tmp/output/_!___CHECK_DRIVES_SMART___!_.txt"
echo "0 1 sdb sdc" > "$STATE_DIRECTORY/smart"
run
files=("$tmp/output/"*)
[[ ${#files[@]} == 1 ]]
[[ ${files[0]##*/} == 'sdb1(∙∙∙∙∙∙∙∙) sdc1(IIIIIIII) missing([--err!--]).txt' ]]
touch "$tmp/swap"
run
files=("$tmp/output/"*)
[[ ${#files[@]} == 1 && ${files[0]##*/} == 'sdb1(IIIIIIII) sdc1(∙∙∙∙∙∙∙∙) missing([--err!--]).txt' ]]
sed -i "s|source /etc|source $tmp/etc|" "$lib/smb-reporter.sh"
echo 'PHYSICALLY_MOUNTED_DRIVES=(/)' >> "$cfg"
[[ $("$lib/smb-reporter.sh" ./) == "100 40" ]]
echo "PHYSICALLY_MOUNTED_DRIVES=('$tmp/output')" >> "$cfg"
if "$lib/smb-reporter.sh" ./; then exit 1; fi
# Test short labels with stable paths. All mount/df calls here are mocked.
cat > "$tmp/mountpoint" <<'MOCK'
#!/bin/bash
exit 0
MOCK
chmod +x "$tmp/mountpoint"
cat >> "$cfg" <<'CONFIG'
DRIVES=("/" "/mnt/very_long_archive_volume_model_ABC" "/mnt/very_long_photos_volume_model_DEF" "/mnt/very_long_media_volume_model_GHI" "/mnt/very_long_software_volume_model_JKL" "/mnt/very_long_music_volume_model_MNO")
SMART_ENABLED_DRIVES=()
declare -A DRIVE_LABELS=()
CONFIG
run
[[ -f "$tmp/output/drives-monitor.txt" ]]
grep -Fq 'very_long_archive_volume_model_ABC(' "$tmp/output/drives-monitor.txt"
cat >> "$cfg" <<'CONFIG'
declare -A DRIVE_LABELS=(
    ["/mnt/very_long_archive_volume_model_ABC"]="ABC"
    ["/mnt/very_long_photos_volume_model_DEF"]="DEF"
    ["/mnt/very_long_media_volume_model_GHI"]="GHI"
    ["/mnt/very_long_software_volume_model_JKL"]="JKL"
    ["/mnt/very_long_music_volume_model_MNO"]="MNO"
)
PHYSICALLY_MOUNTED_DRIVES=(/)
CONFIG
run
files=("$tmp/output/"*)
[[ ${#files[@]} == 1 && ${files[0]##*/} == 'root(∙∙∙∙∙∙∙∙) ABC(∙∙∙∙∙∙∙∙) DEF(∙∙∙∙∙∙∙∙) GHI(∙∙∙∙∙∙∙∙) JKL(∙∙∙∙∙∙∙∙) MNO(∙∙∙∙∙∙∙∙).txt' ]]
[[ $("$lib/smb-reporter.sh" ./) == "100 40" ]]

# Reject invalid and ambiguous labels before running SMART or publishing.
echo 'DRIVE_LABELS["/mnt/very_long_archive_volume_model_ABC"]="bad/name"' >> "$cfg"
if run 2>"$tmp/label-error"; then exit 1; fi
grep -q 'Invalid drive label' "$tmp/label-error"
echo 'DRIVE_LABELS["/mnt/very_long_archive_volume_model_ABC"]="def"' >> "$cfg"
if run 2>"$tmp/label-error"; then exit 1; fi
grep -q 'Duplicate drive label' "$tmp/label-error"
echo 'DRIVE_LABELS["/mnt/very_long_archive_volume_model_ABC"]=""' >> "$cfg"
if run 2>"$tmp/label-error"; then exit 1; fi
grep -q 'Invalid drive label' "$tmp/label-error"
echo "Smoke tests passed"

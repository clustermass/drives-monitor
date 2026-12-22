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
echo "Smoke tests passed"

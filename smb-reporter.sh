#!/bin/bash
set -eu
export LC_ALL=C
source /etc/drives-monitor/config.cfg
(( ${#PHYSICALLY_MOUNTED_DRIVES[@]} )) || exit 1
total=0
free=0
for path in "${PHYSICALLY_MOUNTED_DRIVES[@]}"; do
    mountpoint -q -- "$path" || exit 1
    stats=$(df -k --output=size,avail -- "$path")
    read -r size avail <<< "${stats##*$'\n'}"
    [[ $size =~ ^[0-9]+$ && $avail =~ ^-?[0-9]+$ ]] || exit 1
    total=$((total+size))
    free=$((free+avail))
done
printf '%s %s\n' "$total" "$((free > 0 ? free : 0))"

#!/bin/bash
set -eu
export LC_ALL=C
config=${1:-/etc/drives-monitor/config.cfg}
state=${STATE_DIRECTORY:-/var/lib/drives-monitor}
declare -A DRIVE_LABELS=()
source "$config"

fail() { echo "$*" >&2; exit 1; }
(( ${#DRIVES[@]} )) || fail "Empty DRIVES"
[[ $TARGET_PATH == /* && -d $TARGET_PATH ]] || fail "Missing report directory: $TARGET_PATH"
[[ $SIZE_REFRESH_INTERVAL =~ ^[1-9][0-9]*[smhd]?$ ]] || fail "Invalid SIZE_REFRESH_INTERVAL"
[[ $SMART_REFRESH_INTERVAL =~ ^[1-9][0-9]{0,7}$ ]] || fail "Invalid SMART_REFRESH_INTERVAL"

# Resolve display labels once. Measurement continues to use the original path.
declare -A resolved_labels=() seen_labels=()
for drive in "${DRIVES[@]}"; do
    [[ -n $drive ]] || fail "Empty drive path"
    label=${drive##*/}
    [[ $drive != / ]] || label=root
    label=${DRIVE_LABELS["$drive"]-$label}
    [[ $label =~ ^[a-zA-Z0-9._+-]+$ ]] || fail "Invalid drive label for $drive: $label"
    label_key=${label,,}
    [[ -z ${seen_labels[$label_key]+x} ]] || fail "Duplicate drive label: $label"
    seen_labels["$label_key"]=1
    resolved_labels["$drive"]=$label
done
mkdir -p "$state"
last=0
health=0
if [[ -f $state/smart ]]; then
    read -r last health devices < "$state/smart" || last=0
    if [[ $devices != "${SMART_ENABLED_DRIVES[*]}" || ! $last =~ ^[0-9]+$ || ! $health =~ ^[01]$ ]]; then
        last=0
    fi
fi

check_smart() {
    local now disk result rc
    if (( ! ${#SMART_ENABLED_DRIVES[@]} )); then
        health=0
        rm -f "$state/smart"
        return
    fi
    now=$(date +%s)
    if (( last && now >= last && now-last < SMART_REFRESH_INTERVAL*60 )); then return; fi
    health=0
    for disk in "${SMART_ENABLED_DRIVES[@]}"; do
        disk=/dev/${disk#/dev/}
        rc=0
        result=$(smartctl -H "$disk" 2>&1) || rc=$?
        if (( rc )) || ! grep -Eq 'SMART (overall-health self-assessment test result|Health Status):[[:space:]]+(PASSED|OK)([[:space:]]|$)' <<< "$result"; then
            echo "$disk SMART check failed or unavailable (exit $rc): $result" >&2
            health=1
        fi
    done
    last=$now
    printf '%s %s %s\n' "$last" "$health" "${SMART_ENABLED_DRIVES[*]}" > "$state/smart.tmp"
    mv -T "$state/smart.tmp" "$state/smart"
}

usage_for() {
    local drive=$1
    if [[ $drive == /* && $drive != /dev/* ]]; then
        mountpoint -q -- "$drive" || return 1
        df --output=pcent -- "$drive" | awk 'NR==2 {print $1}'
    else
        awk -v dev="/dev/${drive#/dev/}" '$1==dev {print $2; exit}' <<< "$usage"
    fi
}

publish() {
    local usage drive value label bars summary="" name previous="" temp
    usage=$(df --output=source,pcent)
    for drive in "${DRIVES[@]}"; do
        label=${resolved_labels["$drive"]}
        value=$(usage_for "$drive") || value=""
        if [[ $value =~ ^[0-9]+%$ ]]; then
            value=${value%?}
            bars=$(( (value+11)/12 ))
            (( bars <= 8 )) || bars=8
            printf -v bar '%*s' "$bars" ''
            printf -v blank '%*s' "$((8-bars))" ''
            summary+="${label}(${bar// /I}${blank// /∙}) "
        else
            summary+="${label}([--err!--]) "
        fi
    done
    summary=${summary% }
    name="$summary.txt"
    if (( health )); then
        name="_!___CHECK_DRIVES_SMART___!_.txt"
    elif (( ${#name} > 255 )); then
        name=drives-monitor.txt
    fi
    if [[ -f $state/previous ]]; then
        IFS= read -r previous < "$state/previous" || previous=""
        case "$previous" in
            "$TARGET_PATH/"*) previous=${previous#"$TARGET_PATH/"} ;;
            *) previous="" ;;
        esac
    fi
    temp=$(mktemp -- "$TARGET_PATH/.drives-monitor.XXXXXXXX")
    trap 'rm -f -- "$temp"' EXIT
    {
        date -Is
        if (( health )); then echo "SMART failed or unavailable. Check journalctl -u drives-monitor."; fi
        printf '%s\n%s\n' "$summary" "$FOLDERS_INFO"
        df -h
    } > "$temp"
    chmod 0644 "$temp"
    mv -fT -- "$temp" "$TARGET_PATH/$name"
    trap - EXIT
    if [[ -n $previous && $previous != "$name" && $previous != */* && $previous == *.txt ]]; then
        rm -f -- "$TARGET_PATH/$previous"
    fi
    printf '%s\n' "$TARGET_PATH/$name" > "$state/previous.tmp"
    mv -T "$state/previous.tmp" "$state/previous"
}

while true; do
    check_smart
    publish
    [[ ${2:-} != --once ]] || break
    sleep "$SIZE_REFRESH_INTERVAL"
done

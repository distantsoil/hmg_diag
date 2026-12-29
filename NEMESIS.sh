#!/system/bin/sh
# NEMESIS diagnostics stick.
#
# Gathers what is needed to work out why a unit is misbehaving, and writes it to the
# stick itself - no network, no PC, no ADB. How to use it, what is collected and what is
# in the output: README.md beside this file. READ THAT BEFORE SENDING THE FOLDER ON.
#
# It runs NEMESIS CLI commands, and every one of those does its normal start-up
# housekeeping in /data before doing anything: ensure_dirs() (util.c:145) creates and
# chmods the /data/nemesis tree and rewrites the bin wrappers, and pkg-list/service list
# additionally call seed_core_packages(). So "this changes nothing" is false; what is true
# is that it installs nothing, removes nothing, and writes nothing to /system's contents.
#
# Tools: the forms proven on the unit in this repo are `grep -q` and `grep -i` (boot/compat.sh:80,
# uninstall_nemesis.sh:24, diag_nemesis.sh:28) and plain `grep pattern file`. `grep -l`, repeated
# `-e`, `-n` and `-c` are NOT proven here and are avoided. There is no awk, sed, head, tail,
# find, wc, busybox or stat. `mv` takes no options. `cmp` and `md5` ARE present - the banned
# name is `md5sum`, and tests/pkg_livepatch_check.py:BANNED is the checked list.
#
# Beyond those, only what the unit already ships in PATH is used, and a command that is not
# there shows as its own message in 09-run.err: getprop, ps, ls, cat, cp, mkdir, df, mount,
# id, date, sync, pm, dumpsys, ifconfig, logcat, dmesg. `lsusb` is NOT one of them, so the
# USB tree is read from /sys/bus/usb/devices directly (27-usb-wifi.txt).
export PATH=/data/nemesis/bin:/sbin:/vendor/bin:/system/sbin:/system/bin:/system/xbin

N=/system/xbin/nemesis

# Where to write. The handler runs `sh <full path to the script>` after chdir to the stick
# root (util.c:501-508, usb.c:373), so the script's own directory IS the stick. That is
# exact and needs no subprocess. The /storage/usb* guesswork is gone: /storage/usb0 is
# created by NEMESIS itself (usb.c:659) and left behind after an unmount, so writing there
# on a fallback would write to the unit's own filesystem - and then report success.
OUT=${0%/*}
case "$OUT" in
    "$0"|"") OUT=$PWD ;;
esac
if [ ! -d "$OUT" ]; then
    echo "diagnostics: cannot work out the stick directory from $0" >&2
    exit 1
fi

# A stamp safe for FAT. If date ignores the format it prints something with colons, which
# mkdir rejects; without this the run would end with nothing written at all.
# $D does not exist yet, so these two cannot report to 09-run.err; their failure is handled
# by the case guard below and replaced by a fixed stamp.
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null)
case "$STAMP" in
    *[!0-9-]*) STAMP="" ;;
esac
[ -z "$STAMP" ] && STAMP=$(date +%s 2>/dev/null)
case "$STAMP" in
    *[!0-9-]*) STAMP="" ;;
esac
[ -z "$STAMP" ] && STAMP=00000000-000000

# A unit with no RTC reads 1970, so two runs produce the same stamp; and with the emergency
# marker on the stick, every boot makes another run. Never reuse a directory - mkdir is the
# test, so the loop ends when a name is free rather than when a counter runs out.
D="$OUT/NEMESIS-diag-$STAMP"
n=1
until mkdir "$D" 2>/dev/null; do
    D="$OUT/NEMESIS-diag-$STAMP-$n"
    n=$((n + 1))
    if [ "$n" -gt 500 ]; then
        echo "diagnostics: cannot create a directory under $OUT" >&2
        exit 1
    fi
done

# stderr to the stick as well, so a run that dies half way leaves its own error. Below this
# point no command that matters sends stderr to /dev/null: a failed search must leave its
# message in 09-run.err rather than look like a search that found nothing. The only
# exceptions are the date probes above, the filtered LivePatch probes and the optional
# hardware inventory. Tool output from those probes is not safe to include verbatim.
exec 2>>"$D/09-run.err"

# Written first, before anything else can fail. Present means the script ran; absent means
# it did not, which is itself the answer to "did the stick do anything".
echo "diagnostics started $(date)" > "$D/00-started.txt"
echo "run as: $(id)" >> "$D/00-started.txt"
echo "writing to: $D"
echo "collecting, this takes a minute..."

# Copy one file to the stick. Two arguments only: that is the form proven on the unit
# (boot/migrate.sh:30). Passing a glob plus a directory is not proven and can copy nothing.
copy_one() {
    [ -f "$1" ] || return 0
    cp "$1" "$D/$2" 2>>"$D/09-run.err"
}

# Does this file contain the string? -q is the proven form. Prints nothing, returns a code.
has() {
    grep -q "$2" "$1" 2>>"$D/09-run.err"
}

# 01 - which unit this is. device_ids() (native/pkg.c:310) reads exactly these.
{
    echo "=== date ==="
    date
    echo
    echo "=== identity, as device_ids() reads it (pkg.c:310) ==="
    echo "ro.build.product             = $(getprop ro.build.product)"
    echo "ro.mobis.targetdir           = $(getprop ro.mobis.targetdir)"
    echo "ro.product.model             = $(getprop ro.product.model)"
    echo "ro.product.device            = $(getprop ro.product.device)"
    echo "ro.build.version.release     = $(getprop ro.build.version.release)"
    echo "ro.build.version.incremental = $(getprop ro.build.version.incremental)"
    echo "ro.build.display.id          = $(getprop ro.build.display.id)"
    echo "ro.build.fingerprint         = $(getprop ro.build.fingerprint)"
    echo "persist.sys.swverify         = $(getprop persist.sys.swverify)"
    echo
    echo "=== /system/onebin, the model fallback in the same function ==="
    ls -la /system/onebin
    echo
    echo "=== every property ==="
    echo "NOTE: this dump carries serial numbers, MAC addresses and HMG identifiers."
    echo "      See README.md before sending this folder to anyone."
    echo
    getprop
} > "$D/01-identity.txt" 2>&1

# 02 - is there wireless on board. hasWifi() differs by version: two signals on main
# (MainActivity.java:423), four on 1.17.x (MainActivity.java:506, via #242). Collect the
# superset and label which is which. `grep -l` is not used: it is unproven here.
{
    echo "=== wireless signals ==="
    echo "-- name=\"android.hardware.wifi\", tested by hasWifi() on every version --"
    for f in /system/etc/permissions/*.xml; do
        [ -f "$f" ] || continue
        has "$f" 'name="android.hardware.wifi"' && echo "$f"
    done
    echo
    echo "-- com.hkmc.software.wifi.module, tested by 1.17.x hasWifi() only --"
    for f in /system/etc/permissions/*.xml; do
        [ -f "$f" ] || continue
        has "$f" 'com.hkmc.software.wifi.module' && echo "$f"
    done
    echo
    echo "-- com.hkmc.software.wifihotspot, tested by 1.17.x hasWifi() only --"
    for f in /system/etc/permissions/*.xml; do
        [ -f "$f" ] || continue
        has "$f" 'com.hkmc.software.wifihotspot' && echo "$f"
    done
    echo
    echo "(nothing listed under a heading means the feature file is not there, or grep"
    echo " failed - 09-run.err says which)"
    echo
    echo "-- every permission file, so an unexpected one shows up --"
    ls -la /system/etc/permissions
    echo
    echo "-- /sys/class/net/wlan0, the other signal hasWifi() tests --"
    ls -la /sys/class/net
    ls -la /sys/class/net/wlan0
    echo
    echo "=== ifconfig wlan0 raw (host.c:60 notes both 'ip a.b.c.d mask' and 'inet addr:' forms) ==="
    ifconfig wlan0
    echo
    echo "=== all interfaces ==="
    ifconfig
    echo
    echo "=== wifi properties ==="
    getprop | grep -i wifi
    echo "-- wlan --"
    getprop | grep -i wlan
    echo "-- dhcp --"
    getprop | grep -i dhcp
} > "$D/02-wireless.txt" 2>&1

# 03 - is NEMESIS there, and is it whole.
{
    echo "=== the pieces ==="
    ls -la "$N" /system/app/NEMESIS.apk
    ls -la /system/app | grep -i nemesis
    ls -la /system/app | grep -i projection
    echo
    echo "=== boot hooks ==="
    ls -la /system/etc/install-recovery.sh
    QB=$(grep NEMESIS_QB_HOOK /system/etc/qb_runtime.sh 2>>"$D/09-run.err")
    if [ -n "$QB" ]; then
        echo "qb_runtime.sh: marker present"
        echo "$QB"
    else
        echo "qb_runtime.sh: marker NEMESIS_QB_HOOK MISSING (nemesis.h:43)"
    fi
    echo "-- the rest of it, in case the marker was renamed --"
    grep -i nemesis /system/etc/qb_runtime.sh
    echo
    echo "=== which parts answer ==="
    [ -x "$N" ] || echo "CLI MISSING at $N"
    [ -x "$N" ] && "$N" version
    echo
    echo "=== the stick the Handler sees ==="
    [ -x "$N" ] && "$N" usb-info --list
    echo
    echo "=== SELinux, and shell-side state ==="
    [ -x "$N" ] && "$N" selinux status
    echo
    echo "=== on-disk data ==="
    ls -la /data/nemesis
    ls -la /data/nemesis/apps
    ls -la /data/nemesis/logs
    ls -la /data/local/tmp/nemesis
    echo
    echo "=== is anything running ==="
    # Brackets so each grep cannot match its own command line in ps output.
    ps | grep -i '[n]emesis'
    ps | grep -i '[z]ygote'
    ps | grep -i '[s]ystem_server'
    echo
    echo "=== space ==="
    df
    echo
    echo "=== package registration: does Android still know about NEMESIS ==="
    grep -i nemesis /data/system/packages.list
    ls -la /data/dalvik-cache | grep -i nemesis
    ls -la /data/dalvik-cache | grep -i projection
    echo
    echo "=== mounted ==="
    mount
} > "$D/03-state.txt" 2>&1

# 04 - what is installed and what is running. This answers "does this unit have enhanced
# phone projection" without asking anyone. -q / -i only.
{
    echo "=== packages ==="
    if [ -x "$N" ]; then "$N" pkg-list; else echo "CLI MISSING, nothing to list"; fi
    echo
    echo "=== services ==="
    if [ -x "$N" ]; then "$N" service list; else echo "CLI MISSING, nothing to list"; fi
    echo
    echo "=== livepatch (what is patched right now) ==="
    if [ -x "$N" ]; then "$N" livepatch status; else echo "CLI MISSING"; fi
    echo
    echo "=== versions this NEMESIS refuses ==="
    if [ -x "$N" ]; then "$N" blacklist; else echo "CLI MISSING"; fi
} > "$D/04-packages.txt" 2>&1

# 30 - passive LivePatch evidence. Capture retained work before the long log copies.
# BEGIN livepatch report
lp_md5() {
    case "$1" in *[!0123456789abcdef]*) return 1 ;; esac
    [ "${#1}" -eq 32 ]
}

lp_target() {
    case "$1" in
        /system/lib/libCarPlayCore.so|/system/lib/libCarPlayUtils.so|\
        /system/app/Launcher_WP3.odex|/system/app/HKMC_DiPO.odex) return 0 ;;
        *) return 1 ;;
    esac
}

# Bound the input even if a record has no newline. Only parse complete records.
lp_read() {
    [ ! -L "$1" ] && [ -f "$1" ] && [ -r "$1" ] || return 0
    dd if="$1" bs="$2" count=1 2>/dev/null
}

lp_failure() {
    while IFS= read -r line; do
        case "$line" in
            'libCarPlayCore.so: patching failed, see livepatch-homeroute.log'*) reason=core-no-reason ;;
            'libCarPlayUtils.so: patching failed, see livepatch-homeroute.log'*) reason=utils-no-reason ;;
            'libCarPlayCore.so: patching failed: HomeRoute: unsupported CarPlay receiver (core); install refused.'*|\
            'libCarPlayUtils.so: patching failed: HomeRoute: unsupported CarPlay receiver (utils); install refused.'*) reason=receiver-refused ;;
            'libCarPlayCore.so: patching failed: HomeRoute: output validation failed'*|\
            'libCarPlayUtils.so: patching failed: HomeRoute: output validation failed'*) reason=output-validation ;;
            'Launcher_WP3: porting failed, see livepatch-homeroute.log'*) reason=launcher-port ;;
            'HKMC_DiPO: porting failed, see livepatch-homeroute.log'*) reason=dipo-port ;;
            *) continue ;;
        esac
        echo "homeroute failure=$reason"
        break
    done
}

lp_job() {
    id= action= state= rc=
    while IFS= read -r line; do
        case "$line" in
            id=homeroute) id=homeroute ;;
            action=install|action=uninstall|action=repair|action=restore) action=${line#action=} ;;
            state=queued|state=running|state=failed|state=interrupted) state=${line#state=} ;;
            rc=*) rc=${line#rc=} ;;
            id=*|action=*|state=*) return 1 ;;
        esac
    done
    [ "$id" = homeroute ] && [ -n "$action" ] && [ -n "$state" ] || return 1
    case "$rc" in
        0|[1-9]|[1-9][0-9]|1[0-9][0-9]|2[0-4][0-9]|25[0-5]) ;;
        *) return 1 ;;
    esac
    number=${1##*/}
    echo "homeroute job=${number%.job} action=$action state=$state rc=$rc"
    if [ "$state" = failed ]; then
        lp_read "${1%.job}.out" 65536 | lp_failure
    fi
    return 0
}

lp_version() {
    IFS= read -r line && [ "$line" = '[livepatch]' ] || return 0
    id= version=
    while IFS= read -r line; do
        case "$line" in
            '['*) break ;;
            id=*) id=${line#id=} ;;
            version=*) version=${line#version=} ;;
        esac
    done
    [ "$id" = homeroute ] && [ "${#version}" -le 32 ] || return 0
    case "$version" in
        .*|*.|*..*|*[!0123456789.]*) ;;
        *.*) echo "homeroute version=$version" ;;
    esac
}

livepatch_report() {
    # Only the synthetic probe uses unescaped pipes in shell trim patterns.
    row='core|old|new'
    if [ "${row%%|*}" = core ] && [ "${row#*|}" = 'old|new' ]; then
        echo "pipe-trim=literal"
    else
        echo "pipe-trim=pattern"
    fi

    # A visible library may itself be a LivePatch farm link.
    for lib in libCarPlayCore.so libCarPlayUtils.so; do
        file="$1/system/lib/$lib"
        visible=unavailable
        if [ -f "$file" ] && result=$(md5 "$file" 2>/dev/null); then
            digest=${result%% *}
            if lp_md5 "$digest" && [ "$result" = "$digest  $file" ]; then visible=$digest; fi
        fi
        echo "$lib visible=$visible"
    done

    queue="$1/data/nemesis/queue"
    found=0
    count=0
    if [ ! -L "$queue" ]; then
        for job in "$queue"/[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].job; do
            [ "$count" -lt 512 ] || break
            count=$((count + 1))
            if lp_read "$job" 4096 | lp_job "$job"; then found=1; fi
        done
    fi
    if [ "$found" = 0 ]; then echo "homeroute job=unavailable"; fi

    lp="$1/data/nemesis/livepatch"
    [ ! -L "$lp" ] || return 0
    # NEMESIS 1.18.0: 128 table/plan rows, 1200/2400 bytes per row.
    lp_read "$lp/table" 153600 | while IFS=' ' read -r target path stock output key; do
        lp_target "$target" && lp_md5 "$stock" && lp_md5 "$output" || continue
        echo "${target##*/} stock=$stock output=$output"
    done

    work="$lp/work/homeroute"
    [ ! -L "$lp/work" ] && [ ! -L "$work" ] || return 0
    if [ ! -L "$work/pkg" ]; then lp_read "$work/pkg/entries" 4096 | lp_version; fi
    # IFS would collapse adjacent tabs and move the plan state out of column four.
    tab='	'
    lp_read "$work/plan" 307200 | while IFS= read -r line; do
        target=${line%%"$tab"*}
        lp_target "$target" || continue
        rest=$line
        for field in 1 2 3; do
            case "$rest" in *"$tab"*) rest=${rest#*"$tab"} ;; *) continue 2 ;; esac
        done
        state=${rest%%"$tab"*}
        case "$state" in
            todo|done|failed) echo "${target##*/} plan=$state" ;;
        esac
    done
}
# END livepatch report

( livepatch_report "" > "$D/30-livepatch.txt" )

# 05 - each service's own log tail, via the CLI. qname is `<package-id>/<name>` for a
# package service and a bare name for a system one; `log service` resolves both
# (util.c:788). stdin is /dev/null because the loop's own stdin is the pipe.
if [ -x "$N" ]; then
    : > "$D/05-service-logs.txt"
    "$N" service list 2>>"$D/09-run.err" | while IFS= read -r line; do
        q=${line%%|*}
        if [ -n "$q" ]; then
            echo "=== $q ===" >> "$D/05-service-logs.txt"
            "$N" log service "$q" >> "$D/05-service-logs.txt" 2>>"$D/09-run.err" < /dev/null
            echo >> "$D/05-service-logs.txt"
        fi
    done
    if [ ! -s "$D/05-service-logs.txt" ]; then
        echo "service list produced nothing, or the CLI is missing - see 04-packages.txt" \
            >> "$D/05-service-logs.txt"
    fi
fi

# 20 - logs. The tail of the main log is what the Manager's Logs screen shows, and the unit
# has no tail, so it comes from the CLI. The oldest history is neither useful nor copied.
if [ -x "$N" ]; then "$N" log dump > "$D/20-nemesis-log-tail.txt" 2>&1; fi
logcat -d -v time > "$D/21-logcat.txt" 2>&1
dmesg > "$D/22-dmesg.txt" 2>&1

# A small one, filtered. The ring buffer above may have rotated past the failure.
# Two separate greps: the repeated -e form is not proven on this unit.
{
    logcat -d -v time 2>>"$D/09-run.err" | grep -i nemesis
    logcat -d -v time 2>>"$D/09-run.err" | grep -i AndroidRuntime
    logcat -d -v time 2>>"$D/09-run.err" | grep -i FATAL
} > "$D/23-logcat-filtered.txt" 2>&1

# 25 - the index. Sizes only, so a specific large log can be asked for by name rather than
# everything being copied onto a synchronous FAT stick.
{
    echo "=== /data/nemesis/logs ==="
    ls -la /data/nemesis/logs
    echo
    echo "=== /data/nemesis/logs/manager ==="
    ls -la /data/nemesis/logs/manager
    echo
    echo "=== /data/nemesis ==="
    ls -la /data/nemesis
    echo
    echo "=== /data/local/tmp/nemesis ==="
    ls -la /data/local/tmp/nemesis
    echo
    echo "=== /data/local/tmp/nemesis/logs ==="
    ls -la /data/local/tmp/nemesis/logs
    echo
    echo "=== the main log, both copies ==="
    ls -la /data/nemesis/nemesis.log
    ls -la /data/local/tmp/nemesis/nemesis.log
    echo
    echo "=== usb-session.log and the livepatch logs ==="
    ls -la /data/nemesis/usb-session.log
    ls -la /data/nemesis/logs/livepatch-*.log
} > "$D/25-log-index.txt" 2>&1

# 26 - Android's view of the packages, and the USB installer's own residue. 04-packages.txt
# is NEMESIS's own registry and cannot answer "is com.nemesis.installer still installed",
# because the installer is an ordinary APK. That question is the whole of issue 251: the
# installer's manifest registers BootReceiver for BOOT_COMPLETED and QUICKBOOT_POWERON
# (installer/AndroidManifest.xml:26-33) and starts InstallerActivity unconditionally
# (BootReceiver.java:9-16), so while the package is installed the Proceed/Decline screen
# comes back on every boot with no stick in. It is removed by the root-side control script
# that the first install then deletes (make_nemesis_installer.py:157), which is why
# pressing Decline can leave it in place for good.
# pm, ls, cat and dumpsys only, plus the proven grep forms. No awk/sed/head/tail/wc/find.
{
    echo "=== pm list packages, nemesis only ==="
    pm list packages 2>>"$D/09-run.err" | grep nemesis 2>>"$D/09-run.err"
    echo "  (nothing above means neither the installer nor the manager is installed)"
    echo
    echo "=== the two that matter, asked directly ==="
    if pm list packages 2>>"$D/09-run.err" | grep -q com.nemesis.installer; then
        echo "com.nemesis.installer : INSTALLED - this is why the prompt comes back"
    else
        echo "com.nemesis.installer : not installed"
    fi
    if pm list packages 2>>"$D/09-run.err" | grep -q com.nemesis.manager; then
        echo "com.nemesis.manager   : installed"
    else
        echo "com.nemesis.manager   : not installed"
    fi
    echo
    echo "=== the whole package list ==="
    pm list packages 2>>"$D/09-run.err"
    echo
    echo "=== the installer's apk, which the cleanup deletes ==="
    echo "/data/app:"
    ls -la /data/app 2>>"$D/09-run.err"
    echo
    echo "=== the agreement file the two buttons write ==="
    echo "/storage/upgrade:"
    ls -la /storage/upgrade 2>>"$D/09-run.err"
    if [ -f /storage/upgrade/NEMESISAGREEMENT ]; then
        echo "NEMESISAGREEMENT, raw (1 = Proceed, 0 = Decline, absent = never answered):"
        cat /storage/upgrade/NEMESISAGREEMENT 2>>"$D/09-run.err"
        echo
    else
        echo "NEMESISAGREEMENT : MISSING"
    fi
    echo
    echo "=== the installer package as pm sees it, receiver included ==="
    if pm list packages 2>>"$D/09-run.err" | grep -q com.nemesis.installer; then
        dumpsys package com.nemesis.installer 2>>"$D/09-run.err" | grep -i receiver
        echo
        dumpsys package com.nemesis.installer 2>>"$D/09-run.err" | grep -i boot_completed
    else
        echo "not installed, nothing to dump"
    fi
    echo
    echo "=== anything in the logcat ring naming the installer ==="
    logcat -d -v time 2>>"$D/09-run.err" | grep -i com.nemesis.installer 2>>"$D/09-run.err"
    echo
    echo "=== which receivers were given BOOT_COMPLETED ==="
    logcat -d -v time 2>>"$D/09-run.err" | grep -i BOOT_COMPLETED 2>>"$D/09-run.err"
} > "$D/26-android-packages.txt" 2>&1

# 27 - USB Wi-Fi adapters. Reports where the hotspot comes up and the phone joins, but
# projection never finds a wireless interface. Raw readings only. A normal Wi-Fi interface
# reports type 1 (ARPHRD_ETHER), the same number as Ethernet, and /proc/net/wireless only
# lists drivers that answer the old wireless-extensions ioctl. Neither one means the
# adapter was registered as wired. The bound driver is the `driver ->` line in each USB
# device's own directory listing: ls of the driver symlink itself follows it and drops the name.
{
    echo "=== /proc/net/wireless - drivers that answer the old wireless-extensions ioctl ==="
    cat /proc/net/wireless
    echo
    echo "=== /proc/net/dev - every interface the stack has ==="
    cat /proc/net/dev
    echo
    echo "=== each interface: hardware type and address, and the device it hangs off ==="
    for i in /sys/class/net/*; do
        echo "-- ${i##*/}"
        if [ -f "$i/type" ]; then echo "   type    = $(cat "$i/type")"; fi
        if [ -f "$i/address" ]; then echo "   address = $(cat "$i/address")"; fi
        if [ -e "$i/device" ]; then ls -la "$i/device"; else echo "   no device link (virtual interface)"; fi
    done
    echo
    echo "=== the framework's view of wifi ==="
    dumpsys wifi 2>>"$D/09-run.err"
    echo
    echo "=== the framework's view of the networks ==="
    dumpsys connectivity 2>>"$D/09-run.err"
    echo
    echo "=== USB, and the adapter's own descriptors ==="
    dumpsys usb 2>>"$D/09-run.err"
    ls -la /sys/bus/usb/devices
    for d in /sys/bus/usb/devices/*; do
        echo "-- $d"
        if [ -f "$d/idVendor" ]; then echo "   idVendor  = $(cat "$d/idVendor")"; fi
        if [ -f "$d/idProduct" ]; then echo "   idProduct = $(cat "$d/idProduct")"; fi
        if [ -f "$d/product" ]; then echo "   product   = $(cat "$d/product")"; fi
        # The directory, not the driver symlink: ls follows a symlink to a directory and
        # the driver name is the link target (`driver -> ...`).
        ls -la "$d"
        if [ ! -e "$d/driver" ]; then echo "   no driver bound"; fi
    done
    echo
    echo "=== the hotspot and the supplicant ==="
    # Brackets so each grep cannot match its own command line in ps output.
    ps | grep -i '[w]pa_supplicant'
    ps | grep -i '[h]ostapd'
    ps | grep -i '[d]nsmasq'
    ps | grep -i '[d]hcp'
    echo
    echo "=== the HKG USB Wi-Fi packages, if any ==="
    pm list packages 2>>"$D/09-run.err" | grep -i hotspot
    pm list packages 2>>"$D/09-run.err" | grep -i usbwifi
    pm list packages 2>>"$D/09-run.err" | grep -i hkg
    echo
    echo "=== properties (the full list is also in 01-identity.txt) ==="
    echo "-- wpa --"
    getprop | grep -i wpa
    echo "-- hostapd --"
    getprop | grep -i hostapd
    echo "-- dhcp --"
    getprop | grep -i dhcp
    echo "-- usb --"
    getprop | grep -i usb
    echo "-- wifi --"
    getprop | grep -i wifi
    echo "-- wlan --"
    getprop | grep -i wlan
    echo "-- net --"
    getprop | grep -i net
    echo
    echo "=== projection choice: settings, switch definitions, last state ==="
    echo "-- /data/nemesis/epp/settings --"
    if [ -f /data/nemesis/epp/settings ]; then cat /data/nemesis/epp/settings; else echo "MISSING"; fi
    echo "-- /data/nemesis/epp/switches --"
    for f in /data/nemesis/epp/switches/*; do
        [ -f "$f" ] || continue
        echo "-- ${f##*/}"
        cat "$f"
    done
    echo "-- /data/nemesis/epp/state --"
    for f in /data/nemesis/epp/state/*; do
        [ -f "$f" ] || continue
        echo "-- ${f##*/}"
        cat "$f"
    done
    echo
    echo "=== hotspot and supplicant config (ssid and passphrase) ==="
    for f in /data/misc/wifi/softap.conf /data/misc/wifi/wpa_supplicant.conf \
             /data/misc/wifi/hostapd.conf /system/etc/wifi/wpa_supplicant.conf \
             /data/nemesis/apps/usbwifi.hotspot/config/hotspot.conf \
             /data/nemesis/packages/usbwifi.hotspot/config/hotspot.conf; do
        echo "-- $f"
        if [ -f "$f" ]; then cat "$f"; else echo "MISSING"; fi
    done
    echo "-- /data/misc/wifi --"
    ls -la /data/misc/wifi
    echo
    echo "=== logcat lines for the hotspot path (from 21-logcat.txt) ==="
    grep -i hostapd "$D/21-logcat.txt"
    grep -i wpa_supplicant "$D/21-logcat.txt"
    grep -i softap "$D/21-logcat.txt"
    grep -i rtwlan "$D/21-logcat.txt"
    echo "=== kernel lines for usb and the adapter (from 22-dmesg.txt) ==="
    grep -i usb "$D/22-dmesg.txt"
    grep -i wlan "$D/22-dmesg.txt"
    grep -i rndis "$D/22-dmesg.txt"
    echo
    echo "=== projection logger segments (copied whole after the summary) ==="
    ls -la /data/nemesis/epp/logs
} > "$D/27-usb-wifi.txt" 2>&1

# 28 - conservative built-in Wi-Fi and retained wireless-AA pairing evidence. This is
# deliberately after 21/22: 02 alone cannot prove physical absence. Only fixed labels are
# printed here; raw log lines can contain SSIDs, passwords, MACs, serials and phone names.
wifi_hardware_report() {
    WF_DIR=$1
    WF_WLAN0=$2
    WF_LOG=$WF_DIR/21-logcat.txt
    WF_KERN=$WF_DIR/22-dmesg.txt
    WF_USB=$WF_DIR/27-usb-wifi.txt
    WF_FW=0
    WF_REG=0
    WF_DHD=0
    WF_FAIL=0
    WF_EXT=0
    WF_IF=0
    if has "$WF_KERN" 'Firmware up:'; then WF_FW=1; fi
    if has "$WF_KERN" 'Register interface \[wlan0\]'; then WF_REG=1; fi
    if has "$WF_KERN" 'F1 signature OK'; then WF_DHD=1; fi
    if has "$WF_KERN" 'dhd_bus_init: enable'; then WF_DHD=1; fi
    if has "$WF_KERN" 'dhdsdio_write_vars: Download, Upload and compare of NVRAM succeeded.'; then WF_DHD=1; fi
    if has "$WF_KERN" 'failed to power up DHD generic adapter, max retry reached'; then WF_FAIL=1; fi
    if has "$WF_KERN" 'rtwlan' || has "$WF_LOG" 'rtwlan' || has "$WF_USB" 'rtwlan'; then WF_EXT=1; fi
    if [ "$WF_WLAN0" = present ]; then WF_IF=1; fi

    # Earlier boots survive only in the retained 32-crash copies; the current dmesg ring
    # may be quiet because Wi-Fi was never toggled in this boot.
    WF_RET_POS=0
    WF_RET_FAIL=0
    for WF_RETF in "$WF_DIR"/32-crash/log_*.txt "$WF_DIR"/32-crash/kernel_*.txt; do
        [ -f "$WF_RETF" ] || continue
        if has "$WF_RETF" 'Firmware up:' || has "$WF_RETF" 'Register interface \[wlan0\]' || \
           has "$WF_RETF" 'F1 signature OK' || has "$WF_RETF" 'dhd_bus_init: enable' || \
           has "$WF_RETF" 'dhdsdio_write_vars: Download, Upload and compare of NVRAM succeeded.'; then
            WF_RET_POS=1
        fi
        if has "$WF_RETF" 'failed to power up DHD generic adapter, max retry reached'; then
            WF_RET_FAIL=1
        fi
    done

    echo "Wi-Fi hardware / wireless-AA pairing (read-only classification)"
    echo "No SSIDs, passwords, MACs, serials or phone names are copied into this report."
    echo
    echo "1. Module evidence (built-in radio; external USB is separate)"
    if [ "$WF_FW" = 1 ] || [ "$WF_REG" = 1 ] || [ "$WF_DHD" = 1 ] || [ "$WF_IF" = 1 ]; then
        WF_MODULE='present/working'
    elif [ "$WF_FAIL" = 1 ]; then
        WF_MODULE='not detected'
    elif [ "$WF_RET_POS" = 1 ] && [ "$WF_RET_FAIL" = 0 ]; then
        WF_MODULE='present/working'
    elif [ "$WF_RET_FAIL" = 1 ] && [ "$WF_RET_POS" = 0 ]; then
        WF_MODULE='not detected'
    else
        WF_MODULE=unknown
    fi
    echo "module status: $WF_MODULE"
    case "$WF_MODULE" in
        present/working) echo "meaning: positive built-in interface or DHD/firmware initialization evidence." ;;
        not\ detected) echo "meaning: no responding built-in module detected; not proof of physical absence." ;;
        *) echo "meaning: insufficient evidence; unknown is not physical absence." ;;
    esac
    echo "built-in wlan0 at collection: $WF_WLAN0"
    if [ "$WF_EXT" = 1 ]; then
        echo "external rtwlan* evidence: captured (not used as built-in wlan0 proof)"
    else
        echo "external rtwlan* evidence: not captured"
    fi
    echo "evidence (fixed labels; values omitted):"
    [ "$WF_IF" = 1 ] && echo "  - built-in wlan0 interface present"
    [ "$WF_FW" = 1 ] && echo "  - 22-dmesg.txt: Firmware up"
    [ "$WF_REG" = 1 ] && echo "  - 22-dmesg.txt: Register interface [wlan0]"
    [ "$WF_DHD" = 1 ] && echo "  - 22-dmesg.txt: successful DHD/SDIO initialization"
    [ "$WF_FAIL" = 1 ] && echo "  - 22-dmesg.txt: failed to power up DHD generic adapter, max retry reached"
    [ "$WF_RET_POS" = 1 ] && echo "  - 32-crash retained logs: positive DHD/SDIO initialization evidence"
    [ "$WF_RET_FAIL" = 1 ] && echo "  - 32-crash retained logs: failed to power up DHD generic adapter, max retry reached"
    if [ "$WF_FW" = 0 ] && [ "$WF_REG" = 0 ] && [ "$WF_DHD" = 0 ] && [ "$WF_IF" = 0 ] && \
       [ "$WF_FAIL" = 0 ] && [ "$WF_RET_POS" = 0 ] && [ "$WF_RET_FAIL" = 0 ]; then
        echo "  - no positive built-in initialization or explicit no-response failure retained"
    fi
    echo "feature XML, driver files, empty scans and Hardware(not supported) are not physical-presence proof."
    echo

    WF_WIFI=unknown
    if has "$WF_USB" 'Wi-Fi is disabled'; then WF_WIFI=disabled; fi
    if has "$WF_USB" 'Wi-Fi is enabled'; then
        if [ "$WF_WIFI" = unknown ]; then WF_WIFI=enabled; else WF_WIFI=unknown; fi
    fi
    WF_AP=unknown
    if has "$WF_USB" 'Wi-Fi AP is disabled'; then WF_AP=disabled; fi
    if has "$WF_USB" 'Wi-Fi AP is enabled'; then
        if [ "$WF_AP" = unknown ]; then WF_AP=enabled; else WF_AP=unknown; fi
    fi
    echo "2. Current radio/AP state (snapshot, independent of module history)"
    echo "current built-in interface: $WF_WLAN0"
    echo "current Wi-Fi: $WF_WIFI"
    echo "current AP: $WF_AP"
    echo "current-state evidence: 27-usb-wifi.txt; unknown means no unambiguous state line"
    if has "$WF_USB" 'Hardware(not supported)'; then
        echo "framework Hardware(not supported): captured (not physical-absence proof)"
    else
        echo "framework Hardware(not supported): not captured"
    fi
    echo

    WF_START=0
    WF_RESP=0
    WF_VER=0
    echo "3. Wireless-AA pairing request and AP result (retained 21-logcat.txt)"
    echo "marker evidence (fixed labels; raw lines remain in 21-logcat.txt):"
    for WF_MARKER in WirelessExplorer WifiStartRequest WifiStartResponse WifiVersionRequest isWifiApEnable APMode onWiFiConnectivityAP WifiHW hostapd "Sent start request"; do
        if has "$WF_LOG" "$WF_MARKER"; then
            echo "  $WF_MARKER: captured"
            case "$WF_MARKER" in
                WifiStartRequest|"Sent start request") WF_START=1 ;;
                WifiStartResponse) WF_RESP=1 ;;
                WifiVersionRequest) WF_VER=1 ;;
            esac
        else
            echo "  $WF_MARKER: not captured"
        fi
    done
    WF_REQUEST='not captured'
    if [ "$WF_START" = 1 ] || [ "$WF_VER" = 1 ]; then WF_REQUEST=captured; fi
    WF_SUCCESS=0
    WF_FAILURE=0
    if has "$WF_LOG" 'WifiStartResponse status = STATUS_SUCCESS'; then WF_SUCCESS=1; fi
    if has "$WF_LOG" 'WifiStartResponse status = STATUS_FAILURE'; then WF_FAILURE=1; fi
    if has "$WF_LOG" 'WifiStartResponse status = STATUS_FAILED'; then WF_FAILURE=1; fi
    if has "$WF_LOG" 'WifiStartResponse status = STATUS_ERROR'; then WF_FAILURE=1; fi
    WF_RESPONSE='not captured'
    if [ "$WF_RESP" = 1 ]; then
        WF_RESPONSE=unknown
        if [ "$WF_SUCCESS" = 1 ] && [ "$WF_FAILURE" = 0 ]; then WF_RESPONSE=success; fi
        if [ "$WF_FAILURE" = 1 ] && [ "$WF_SUCCESS" = 0 ]; then WF_RESPONSE=failed; fi
    fi
    WF_AP_TRUE=0
    WF_AP_FALSE=0
    if has "$WF_LOG" 'isWifiApEnable = true'; then WF_AP_TRUE=1; fi
    if has "$WF_LOG" 'isWifiApEnable = false'; then WF_AP_FALSE=1; fi
    WF_AP_RESULT=unknown
    if [ "$WF_AP_TRUE" = 1 ] && [ "$WF_AP_FALSE" = 0 ]; then WF_AP_RESULT='enabled reported'; fi
    if [ "$WF_AP_FALSE" = 1 ] && [ "$WF_AP_TRUE" = 0 ]; then WF_AP_RESULT='disabled reported'; fi
    echo "pairing request: $WF_REQUEST"
    echo "pairing start response: $WF_RESPONSE"
    echo "pairing AP result: $WF_AP_RESULT"
    [ "$WF_SUCCESS" = 1 ] && echo "evidence: 21-logcat.txt: WifiStartResponse STATUS_SUCCESS"
    [ "$WF_FAILURE" = 1 ] && echo "evidence: 21-logcat.txt: WifiStartResponse failure status"
    [ "$WF_AP_TRUE" = 1 ] && echo "evidence: 21-logcat.txt: isWifiApEnable = true"
    [ "$WF_AP_FALSE" = 1 ] && echo "evidence: 21-logcat.txt: isWifiApEnable = false"
    return 0
}

# 29 - best-effort passive hardware inventory. The optional root prefix is empty on the
# unit and lets fixture tests use a fake /proc, /sys and /dev. Only bounded top-level
# listings and direct, whitelisted static attributes are read; there is no recursive walk.
hi_list_dir() {
    HI_LIST_DIR=$1
    HI_LIST_CAP=${2:-256}
    if [ ! -d "$HI_LIST_DIR" ] || [ ! -r "$HI_LIST_DIR" ] || [ ! -x "$HI_LIST_DIR" ]; then
        echo "--- $HI_LIST_DIR (top-level names only) ---"
        echo "not exposed"
        return 0
    fi
    HI_LIST_COUNT=0
    HI_LIST_TRUNCATED=0
    for HI_LIST_ENTRY in "$HI_LIST_DIR"/* "$HI_LIST_DIR"/.[!.]* "$HI_LIST_DIR"/..?*; do
        [ -e "$HI_LIST_ENTRY" ] || [ -L "$HI_LIST_ENTRY" ] || continue
        HI_LIST_COUNT=$((HI_LIST_COUNT + 1))
        if [ "$HI_LIST_COUNT" -gt "$HI_LIST_CAP" ]; then
            HI_LIST_TRUNCATED=1
            break
        fi
        if [ "$HI_LIST_COUNT" = 1 ]; then
            echo "--- $HI_LIST_DIR (top-level names only) ---"
        fi
        echo "${HI_LIST_ENTRY##*/}"
    done
    if [ "$HI_LIST_TRUNCATED" = 1 ]; then
        echo "truncated at $HI_LIST_CAP entries; remaining names not exposed"
    elif [ "$HI_LIST_COUNT" = 0 ]; then
        echo "--- $HI_LIST_DIR (top-level names only) ---"
        echo "empty; no names reported"
    fi
}

# Read only whitelisted regular text files. The line and byte limits include the crossing
# line in the count but never print it. Optional missing, unsafe, empty and unreadable
# files produce no output; required failures retain an explicit label.
hi_file() {
    HI_FILE=$1
    HI_FILE_MODE=${2:-required}
    HI_FILE_MAX_LINES=${3:-64}
    HI_FILE_MAX_BYTES=${4:-4096}
    if [ ! -e "$HI_FILE" ] && [ ! -L "$HI_FILE" ]; then
        if [ "$HI_FILE_MODE" != optional ]; then
            echo "--- $HI_FILE ---"
            echo "not exposed"
        fi
        return 0
    fi
    if [ ! -f "$HI_FILE" ] || [ -L "$HI_FILE" ] || [ ! -r "$HI_FILE" ]; then
        if [ "$HI_FILE_MODE" != optional ]; then
            echo "--- $HI_FILE ---"
            echo "unreadable or non-regular; no data returned"
        fi
        return 0
    fi
    HI_FILE_LINES=0
    HI_FILE_BYTES=0
    HI_FILE_TRUNCATED=0
    HI_FILE_STARTED=0
    HI_FILE_STATUS=0
    while :; do
        HI_FILE_LINE=
        IFS= read -r HI_FILE_LINE
        HI_FILE_STATUS=$?
        if [ "$HI_FILE_STATUS" -ne 0 ] && [ -z "$HI_FILE_LINE" ]; then
            break
        fi
        HI_FILE_NEWLINE=0
        if [ "$HI_FILE_STATUS" = 0 ]; then HI_FILE_NEWLINE=1; fi
        HI_FILE_LINES=$((HI_FILE_LINES + 1))
        HI_FILE_BYTES=$((HI_FILE_BYTES + ${#HI_FILE_LINE} + HI_FILE_NEWLINE))
        if [ "$HI_FILE_LINES" -gt "$HI_FILE_MAX_LINES" ] || [ "$HI_FILE_BYTES" -gt "$HI_FILE_MAX_BYTES" ]; then
            HI_FILE_TRUNCATED=1
            if [ "$HI_FILE_STARTED" = 0 ]; then echo "--- $HI_FILE ---"; fi
            echo "truncated at $HI_FILE_MAX_LINES lines/$HI_FILE_MAX_BYTES bytes; crossing line and remaining content not exposed"
            break
        fi
        if [ "$HI_FILE_STARTED" = 0 ]; then
            echo "--- $HI_FILE ---"
            HI_FILE_STARTED=1
        fi
        echo "$HI_FILE_LINE"
        if [ "$HI_FILE_STATUS" -ne 0 ]; then break; fi
    done < "$HI_FILE" 2>/dev/null
    if [ "$HI_FILE_TRUNCATED" = 1 ]; then
        return 0
    fi
    if [ "$HI_FILE_STATUS" -gt 1 ]; then
        if [ "$HI_FILE_MODE" != optional ]; then
            if [ "$HI_FILE_STARTED" = 0 ]; then echo "--- $HI_FILE ---"; fi
            echo "read error; no data returned as a complete result"
        fi
    elif [ "$HI_FILE_LINES" = 0 ] && [ "$HI_FILE_MODE" != optional ]; then
        echo "--- $HI_FILE ---"
        echo "empty or unreadable; no data returned"
    fi
}

hi_optional_file() {
    hi_file "$1" optional
}

# Filter cpuinfo by exact safe keys. In particular, Serial and unknown future keys are
# never printed. The input and output are both bounded on machines with many CPUs.
hi_cpuinfo() {
    HI_CPU=$HI_ROOT/proc/cpuinfo
    echo "--- $HI_CPU (whitelisted fields only) ---"
    if [ ! -e "$HI_CPU" ] && [ ! -L "$HI_CPU" ]; then
        echo "not exposed"
        return 0
    fi
    if [ ! -f "$HI_CPU" ] || [ -L "$HI_CPU" ] || [ ! -r "$HI_CPU" ]; then
        echo "unreadable or non-regular; no data returned"
        return 0
    fi
    HI_CPU_LINES=0
    HI_CPU_BYTES=0
    HI_CPU_FOUND=0
    HI_CPU_TRUNCATED=0
    HI_CPU_LINE=
    while IFS= read -r HI_CPU_LINE || [ -n "$HI_CPU_LINE" ]; do
        HI_CPU_LINES=$((HI_CPU_LINES + 1))
        HI_CPU_BYTES=$((HI_CPU_BYTES + ${#HI_CPU_LINE} + 1))
        if [ "$HI_CPU_LINES" -gt 1024 ] || [ "$HI_CPU_BYTES" -gt 65536 ]; then
            HI_CPU_TRUNCATED=1
            break
        fi
        case "$HI_CPU_LINE" in
            *:*) ;;
            *) continue ;;
        esac
        HI_CPU_KEY=${HI_CPU_LINE%%:*}
        HI_CPU_VALUE=${HI_CPU_LINE#*:}
        HI_CPU_KEY=${HI_CPU_KEY#"${HI_CPU_KEY%%[![:space:]]*}"}
        HI_CPU_KEY=${HI_CPU_KEY%"${HI_CPU_KEY##*[![:space:]]}"}
        HI_CPU_VALUE=${HI_CPU_VALUE#"${HI_CPU_VALUE%%[![:space:]]*}"}
        case "$HI_CPU_KEY" in
            Processor|processor|'model name'|'Model Name'|Hardware|Revision|machine|\
            'CPU architecture'|'CPU variant'|'CPU part'|'CPU revision'|'CPU implementer'|\
            BogoMIPS|Features)
                echo "$HI_CPU_KEY: $HI_CPU_VALUE"
                HI_CPU_FOUND=1
                ;;
        esac
    done < "$HI_CPU" 2>/dev/null
    if [ "$HI_CPU_TRUNCATED" = 1 ]; then
        echo "truncated at 1024 lines/65536 bytes; remaining content not exposed"
    elif [ "$HI_CPU_LINES" = 0 ]; then
        echo "empty or unreadable; no data returned"
    elif [ "$HI_CPU_FOUND" = 0 ]; then
        echo "no whitelisted CPU fields reported; raw content withheld"
    fi
}

# /proc/modules also carries addresses and state. Retain only the loaded module name.
hi_modules() {
    HI_MODULES=$HI_ROOT/proc/modules
    echo "--- $HI_MODULES (module names only) ---"
    if [ ! -e "$HI_MODULES" ] && [ ! -L "$HI_MODULES" ]; then
        echo "not exposed"
        return 0
    fi
    if [ ! -f "$HI_MODULES" ] || [ -L "$HI_MODULES" ] || [ ! -r "$HI_MODULES" ]; then
        echo "unreadable or non-regular; no data returned"
        return 0
    fi
    HI_MOD_LINES=0
    HI_MOD_TRUNCATED=0
    HI_MOD_NAME=
    HI_MOD_REST=
    while read -r HI_MOD_NAME HI_MOD_REST || [ -n "$HI_MOD_NAME" ]; do
        [ -n "$HI_MOD_NAME" ] || continue
        HI_MOD_LINES=$((HI_MOD_LINES + 1))
        if [ "$HI_MOD_LINES" -gt 256 ]; then
            HI_MOD_TRUNCATED=1
            break
        fi
        echo "$HI_MOD_NAME"
    done < "$HI_MODULES" 2>/dev/null
    if [ "$HI_MOD_TRUNCATED" = 1 ]; then
        echo "truncated at 256 modules; remaining content not exposed"
    elif [ "$HI_MOD_LINES" = 0 ]; then
        echo "empty or unreadable; no data returned"
    fi
}

# List one class, then read only direct attributes of each immediate entry. An entry may
# be one class symlink; an attribute symlink itself is not followed. No recursive walk.
hi_class() {
    HI_CLASS_DIR=$1
    shift
    if [ ! -d "$HI_CLASS_DIR" ]; then
        hi_list_dir "$HI_CLASS_DIR"
        return 0
    fi
    hi_list_dir "$HI_CLASS_DIR"
    HI_CLASS_COUNT=0
    for HI_ENTITY in "$HI_CLASS_DIR"/*; do
        [ -e "$HI_ENTITY" ] || continue
        HI_CLASS_COUNT=$((HI_CLASS_COUNT + 1))
        if [ "$HI_CLASS_COUNT" -gt 256 ]; then
            echo "truncated at 256 class entries; remaining attributes not exposed"
            break
        fi
        for HI_ATTR in "$@"; do
            hi_optional_file "$HI_ENTITY/$HI_ATTR"
        done
    done
}

hardware_inventory_report() {
    HI_ROOT=$1
    LC_ALL=C
    export LC_ALL
    echo "Passive hardware inventory (best effort; not active or physically exhaustive)"
    echo "Required missing paths say not exposed; optional attributes are omitted; empty/truncated reads are labeled."
    echo "Only bounded top-level names, direct whitelisted static attributes and small text files are read."
    echo "Identity/build properties remain in 01-identity.txt. Mounted storage/free space: see 03-state.txt."
    echo "Network/USB raw dumps are not duplicated: see 02-wireless.txt and 27-usb-wifi.txt."
    echo "Built-in Wi-Fi evidence remains separate in 28-wifi-hardware.txt."
    echo

    echo "=== SoC, CPU and kernel identity ==="
    hi_file "$HI_ROOT/proc/sys/kernel/osrelease"
    for HI_SOC_ATTR in machine family soc_id revision; do
        hi_optional_file "$HI_ROOT/sys/devices/soc0/$HI_SOC_ATTR"
    done
    hi_cpuinfo
    hi_list_dir "$HI_ROOT/sys/devices/system/cpu"
    for HI_CPU_ATTR in cpuinfo_min_freq cpuinfo_max_freq scaling_driver; do
        hi_optional_file "$HI_ROOT/sys/devices/system/cpu/cpu0/cpufreq/$HI_CPU_ATTR"
    done
    echo

    echo "=== Top-level device, bus, class, block, module and /dev names ==="
    for HI_TOP in devices bus class block module; do
        hi_list_dir "$HI_ROOT/sys/$HI_TOP"
    done
    hi_list_dir "$HI_ROOT/dev" 1024
    echo

    echo "=== Partitions, block devices and loaded module names ==="
    hi_file "$HI_ROOT/proc/partitions" required 256 16384
    hi_file "$HI_ROOT/proc/devices" required 256 16384
    hi_modules
    HI_BLOCK_COUNT=0
    for HI_BLOCK in "$HI_ROOT"/sys/block/*; do
        [ -e "$HI_BLOCK" ] || continue
        HI_BLOCK_COUNT=$((HI_BLOCK_COUNT + 1))
        if [ "$HI_BLOCK_COUNT" -gt 256 ]; then
            echo "truncated at 256 block devices; remaining attributes not exposed"
            break
        fi
        for HI_BLOCK_ATTR in size ro removable dev; do
            hi_optional_file "$HI_BLOCK/$HI_BLOCK_ATTR"
        done
    done
    echo

    echo "=== Selected classes and direct static identity/capability attributes ==="
    hi_class "$HI_ROOT/sys/class/input" dev modalias \
        id/bustype id/vendor id/product id/version \
        capabilities/ev capabilities/key capabilities/abs capabilities/rel \
        capabilities/ff capabilities/sw capabilities/led capabilities/snd capabilities/misc
    hi_class "$HI_ROOT/sys/class/drm" dev modalias
    hi_class "$HI_ROOT/sys/class/graphics" name dev modalias
    hi_class "$HI_ROOT/sys/class/sound" dev id number modalias
    hi_class "$HI_ROOT/sys/class/video4linux" name dev modalias
    hi_class "$HI_ROOT/sys/class/media" dev modalias model
    hi_class "$HI_ROOT/sys/class/misc" dev modalias
    hi_class "$HI_ROOT/sys/class/power_supply" type technology \
        voltage_max_design current_max_design charge_full_design energy_full_design
    hi_class "$HI_ROOT/sys/class/thermal" type max_state
    hi_class "$HI_ROOT/sys/class/hwmon" name
    hi_class "$HI_ROOT/sys/class/leds" max_brightness
    hi_class "$HI_ROOT/sys/class/backlight" type max_brightness scale
    echo

    echo "=== Projection capability guidance (fixed guidance, not probe results) ==="
    echo "Built-in and external capability are independent; missing wlan0 is not a hard install block."
    echo "External selection requires a supported dongle plus driver, interface and hotspot config; an arbitrary USB network device is not sufficient."
    echo "working built-in: built-in may be used; assess any external dongle independently."
    echo "off/unknown built-in with supported dongle: external may work when driver, interface and hotspot config are present."
    echo "explicit built-in failure with supported dongle: external may still work; failure is not physical-absence proof."
    echo "no positive built-in evidence and no supported dongle: projection capability is unproven; do not claim support."
    echo "both present: selection is package-specific; check the installed projection package documentation."
    echo "When built-in and external are both present, use the installed package's manual External override if appropriate."
    echo "This inventory makes no automatic radio or selection changes."
    return 0
}

# 31/32 - crashes. Indexed in full, then the plausible ones copied.
# Selection is by filename, not by content: a .gz record cannot be matched by grep at all,
# and the big entries (ANRs, watchdog dumps) are exactly the gzipped ones. The record that
# explains a Manager that will not open need not mention NEMESIS either, so system_server,
# system_app and data_app records are taken, plus every tombstone and every ANR, plus the
# retained boot/kernel logs the Wi-Fi module report reads (see 28 below).
# A .gz is copied whole on purpose: cp is binary-safe, and truncating it would make it
# unreadable.
{
    echo "=== tombstones ==="
    ls -la /data/tombstones
    echo
    echo "=== dropbox ==="
    ls -la /data/system/dropbox
    echo
    echo "=== anr ==="
    ls -la /data/anr
} > "$D/31-crash-index.txt" 2>&1

mkdir "$D/32-crash"
for f in /data/system/dropbox/*system_server* /data/system/dropbox/*system_app* \
         /data/system/dropbox/*data_app* /data/system/dropbox/*anr* \
         /data/system/dropbox/log_*.txt /data/system/dropbox/kernel_*.txt \
         /data/tombstones/tombstone_* /data/anr/*; do
    [ -f "$f" ] || continue
    cp "$f" "$D/32-crash/${f##*/}" 2>>"$D/09-run.err"
done
# Plus anything at all that names NEMESIS, whatever it is called.
for f in /data/system/dropbox/*; do
    [ -f "$f" ] || continue
    if has "$f" nemesis; then
        cp "$f" "$D/32-crash/${f##*/}" 2>>"$D/09-run.err"
    fi
done

# 28 runs after the crash copies so retained boot logs can answer module evidence.
WLAN0=absent
[ -e /sys/class/net/wlan0 ] && WLAN0=present
wifi_hardware_report "$D" "$WLAN0" > "$D/28-wifi-hardware.txt" 2>&1

# 10 - the summary, written last. Everything above is evidence; this is what a person reads
# first. Anything unreadable says MISSING rather than printing nothing, because a blank
# line reads like "no problem found".
{
    echo "NEMESIS diagnostics summary"
    echo "==========================="
    echo "collected : $(date)"
    echo "run as    : $(id)"
    echo "output    : $D"
    echo
    echo "-- which unit --"
    echo "ro.build.product         : $(getprop ro.build.product)"
    echo "ro.mobis.targetdir       : $(getprop ro.mobis.targetdir)"
    echo "ro.build.version.release : $(getprop ro.build.version.release)"
    echo "ro.build.display.id      : $(getprop ro.build.display.id)"
    echo
    echo "-- wireless on board --"
    echo "feature files naming android.hardware.wifi (hasWifi on every version):"
    W=0
    for f in /system/etc/permissions/*.xml; do
        [ -f "$f" ] || continue
        if has "$f" 'name="android.hardware.wifi"'; then echo "  $f"; W=1; fi
    done
    [ "$W" = 0 ] && echo "  none found - check 09-run.err before concluding there is no wifi"
    echo "feature files naming com.hkmc.software.wifi.module (1.17.x hasWifi only):"
    H=0
    for f in /system/etc/permissions/*.xml; do
        [ -f "$f" ] || continue
        if has "$f" 'com.hkmc.software.wifi.module'; then echo "  $f"; H=1; fi
    done
    [ "$H" = 0 ] && echo "  none found - expected on main, present on 1.17.x"
    echo "wlan0 device node : $([ -e /sys/class/net/wlan0 ] && echo present || echo absent)"
    echo "wlan0 address line, raw:"
    ifconfig wlan0 2>>"$D/09-run.err" | grep -i "inet" 2>>"$D/09-run.err"
    echo "  (if that is blank, read 02-wireless.txt: toolbox ifconfig may print"
    echo "   'ip <addr> mask' rather than 'inet addr', per host.c:60)"
    echo
    echo "interfaces in /proc/net/wireless (old wireless-extensions ioctl only):"
    if [ -f /proc/net/wireless ]; then
        cat /proc/net/wireless
        # Interface rows contain a colon. The two header rows do not. Absence is one clue:
        # a Wi-Fi driver that does not answer that ioctl is missing here too.
        if ! grep -q : /proc/net/wireless 2>>"$D/09-run.err"; then
            echo "  none listed. One clue, not the decision. Read 27-usb-wifi.txt."
        fi
    else
        echo "  MISSING"
    fi
    echo
    echo "-- wi-fi hardware and wireless-AA pairing --"
    if [ -s "$D/28-wifi-hardware.txt" ]; then
        grep '^module status:' "$D/28-wifi-hardware.txt"
        grep '^current Wi-Fi:' "$D/28-wifi-hardware.txt"
        grep '^current AP:' "$D/28-wifi-hardware.txt"
        grep '^pairing request:' "$D/28-wifi-hardware.txt"
        grep '^pairing start response:' "$D/28-wifi-hardware.txt"
        grep '^pairing AP result:' "$D/28-wifi-hardware.txt"
        echo "details: 28-wifi-hardware.txt"
    else
        echo "28-wifi-hardware.txt MISSING or empty"
    fi
    echo
    echo "-- is NEMESIS there --"
    echo "cli        : $([ -x "$N" ] && echo present || echo MISSING)"
    echo "manager apk: $([ -f /system/app/NEMESIS.apk ] && echo present || echo MISSING)"
    echo "boot hook  : $([ -f /system/etc/install-recovery.sh ] && echo present || echo MISSING)"
    if [ -f /system/etc/qb_runtime.sh ]; then
        if has /system/etc/qb_runtime.sh NEMESIS_QB_HOOK; then
            echo "qb hook    : marker present"
        else
            echo "qb hook    : file exists, marker MISSING"
        fi
    else
        echo "qb hook    : file MISSING"
    fi
    if [ -f /data/system/packages.list ]; then
        if has /data/system/packages.list nemesis; then
            echo "registered : yes, in packages.list"
        else
            echo "registered : NO entry in packages.list"
        fi
    else
        echo "registered : packages.list unreadable"
    fi
    echo
    echo "-- what is installed --"
    if [ -x "$N" ]; then "$N" pkg-list; else echo "CLI MISSING, nothing to list"; fi
    echo
    echo "-- livepatch --"
    if [ -x "$N" ]; then "$N" livepatch status; else echo "CLI MISSING"; fi
    if [ -s "$D/30-livepatch.txt" ]; then
        echo "CarPlay libraries and retained HomeRoute work: 30-livepatch.txt"
    else
        echo "30-livepatch.txt MISSING or empty"
    fi
    echo
    echo "-- usb wi-fi --"
    echo "packages naming a hotspot or usbwifi:"
    P=0
    pm list packages 2>>"$D/09-run.err" | grep -i hotspot && P=1
    pm list packages 2>>"$D/09-run.err" | grep -i usbwifi && P=1
    [ "$P" = 0 ] && echo "  none"
    echo "wpa_supplicant:"
    # The bracket keeps this grep's own command line from matching itself.
    ps | grep -i '[w]pa_supplicant' || echo "  none"
    echo "hostapd:"
    ps | grep -i '[h]ostapd' || echo "  none"
    echo "projection_net (0 auto, 1 built-in, 2 external):"
    if [ -f /data/nemesis/epp/settings ]; then
        grep projection_net /data/nemesis/epp/settings || echo "  none"
    else
        echo "  settings MISSING"
    fi
    if [ -f /data/nemesis/epp/state/projection_net ]; then
        echo "last state: $(cat /data/nemesis/epp/state/projection_net)"
    else
        echo "last state: MISSING"
    fi
    echo
    echo "-- the installer (the Proceed/Decline screen that reappears) --"
    if pm list packages 2>>"$D/09-run.err" | grep -q com.nemesis.installer; then
        echo "com.nemesis.installer : INSTALLED - this is why the prompt returns every boot"
    else
        echo "com.nemesis.installer : not installed"
    fi
    echo "NEMESIS-Installer.apk : $([ -f /data/app/NEMESIS-Installer.apk ] && echo present || echo MISSING)"
    echo "NEMESISAGREEMENT      : $([ -f /storage/upgrade/NEMESISAGREEMENT ] && echo present || echo MISSING)"
    echo
    echo "-- space --"
    df
    echo
    echo "-- what this directory holds so far --"
    ls -la "$D"
    echo "24-nemesis-logs, including the projection logger segments, is copied after this file."
    echo
    echo "-- failures while collecting (most stderr went inline instead) --"
    if [ -s "$D/09-run.err" ]; then cat "$D/09-run.err"; else echo "none"; fi
} > "$D/10-SUMMARY.txt" 2>&1

# Flush the summary before the log copy. nemesis.log is appended forever (util.c log_msg)
# and this stick is synchronous FAT, so that copy can outlast the minute the instructions
# say to wait. An unplug during the copy still leaves 27-usb-wifi.txt and this summary.
# Only the emergency self-mount is synchronous (usb.c:661).
sync

if [ ! -s "$D/10-SUMMARY.txt" ]; then
    echo "diagnostics: the summary could not be written; see $D/09-run.err" >&2
    echo "incomplete: $D"
    exit 1
fi

# 24 - the log tree, after the summary on purpose. Same set the Manager's Logs screen
# copies (LogActivity.java:179 copyAll): the main log, the LivePatch logs, the Manager's
# own and every service's. The tmp tree goes under tmp/ so a leftover
# /data/local/tmp/nemesis/logs cannot replace the live files. *.log only below the top
# level: logs/overrides holds LivePatch templates, not logs. File-to-file cp is the proven form.
mkdir "$D/24-nemesis-logs"
mkdir "$D/24-nemesis-logs/files"
mkdir "$D/24-nemesis-logs/tmp"
copy_logs() {
    for f in "$1"/*; do
        [ -f "$f" ] || continue
        cp "$f" "$D/$2/${f##*/}" 2>>"$D/09-run.err"
    done
    for e in "$1"/*; do
        [ -d "$e" ] || continue
        for f in "$e"/*.log; do
            [ -f "$f" ] || continue
            [ -d "$D/$2/${e##*/}" ] || mkdir "$D/$2/${e##*/}"
            cp "$f" "$D/$2/${e##*/}/${f##*/}" 2>>"$D/09-run.err"
        done
    done
}
copy_logs /data/nemesis/logs 24-nemesis-logs
copy_logs /data/local/tmp/nemesis/logs 24-nemesis-logs/tmp
copy_one /data/nemesis/nemesis.log 24-nemesis-logs/nemesis.log
copy_one /data/local/tmp/nemesis/nemesis.log 24-nemesis-logs/nemesis.log.tmp
for f in /data/data/com.nemesis.manager/files/*; do
    [ -f "$f" ] || continue
    cp "$f" "$D/24-nemesis-logs/files/${f##*/}" 2>>"$D/09-run.err"
done
# The kernel log rotates. The projection logger keeps the copy (seg-NNNNNN.log, older
# ones gzipped, up to about 250MB). Whole files, after the summary, same reason as above.
mkdir "$D/24-nemesis-logs/epp"
for f in /data/nemesis/epp/logs/*; do
    [ -f "$f" ] || continue
    cp "$f" "$D/24-nemesis-logs/epp/${f##*/}" 2>>"$D/09-run.err"
done

sync

# 29 - optional inventory is deliberately after the summary, sync and primary log copy.
# A slow optional read cannot prevent collection of the primary logs and summary.
hardware_inventory_report "" > "$D/29-hardware-inventory.txt" 2>&1
{
    echo
    echo "-- passive hardware inventory --"
    if [ -s "$D/29-hardware-inventory.txt" ]; then
        echo "details: 29-hardware-inventory.txt (best effort; not active or physically exhaustive)"
    else
        echo "29-hardware-inventory.txt MISSING or empty"
    fi
} >> "$D/10-SUMMARY.txt" 2>&1
sync

echo "done: $D"
exit 0

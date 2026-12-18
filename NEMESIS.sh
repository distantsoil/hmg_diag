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
# exceptions are the two date probes at the top, above this line, whose failure is expected
# and handled - and whose stderr cannot come here anyway, because $D does not exist yet.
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

# 30/32 - crashes. Indexed in full, then the plausible ones copied.
# Selection is by filename, not by content: a .gz record cannot be matched by grep at all,
# and the big entries (ANRs, watchdog dumps) are exactly the gzipped ones. The record that
# explains a Manager that will not open need not mention NEMESIS either, so system_server,
# system_app and data_app records are taken, plus every tombstone and every ANR.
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

echo "done: $D"
exit 0

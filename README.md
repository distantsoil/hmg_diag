# hmg_diag

![HMG Diag social preview](social-preview.png)

[![Support me on Ko-fi](https://ko-fi.com/img/githubbutton_sm.svg)](https://ko-fi.com/distantsoil)

HMG_Diag is made for the [NEMESIS](https://github.com/xwtk/hmg_nemesis/) project and is designed to collect logs to diagnose issues. 

> [!CAUTION]
> This is offered without warranty. The NEMESIS project is not part of HMG or officially endorsed. Use at your own risk. 

## What it is for

The log collector stick is designed to gather a large amount of log data to help troubleshoot potential issues you may be facing

This gives you a folder of information to send to whoever is helping you fix it.

It still works when the car's screen won't turn on at all as well. 

> [!NOTE]
> You need to use a USB 2.0 stick for anything NEMESIS related. 

## Before you start

You need:

- A USB stick with free space for the logs. Most files are small, but the projection
  logger's saved segments can be large (up to about 250MB) and are copied whole. If you
  have an older USB 2.0 stick, use that one. Some of these head units are fussy with USB
  3.0 sticks, and one person's install only worked once they switched to an older one. It
  may not matter for this tool, but it costs nothing.
- NEMESIS already installed on the car. If it isn't, install it first. This stick cannot
  run on a car that has nothing on it.

## Make the stick

Download `NEMESIS.sh` and `NEMESIS.data` from the latest release:

<https://github.com/distantsoil/hmg_diag/releases/latest>

Then copy these three files onto the stick. Put them in the main folder - the first thing
you see when you open the stick. Not inside another folder.

```
NEMESIS.data
NEMESIS.sh
NEMESIS.emergency
```

**Check you can see NEMESIS.emergency.** It is an empty file, and some ways of copying
lose it. If it isn't there, make one:

- **Windows** - open Notepad and type nothing. Choose File, then Save as. In the file name
  box type `"NEMESIS.emergency"` with the quotes, and save it onto the stick.
- **Mac** - open Terminal. Type `cd /Volumes/` and press Tab until the stick's name
  appears, then press Enter. Now type `touch NEMESIS.emergency` and press Enter.

## Use it

1. Start the car.
2. Plug the stick in.
3. The car asks whether to run it. Say yes - **you have one minute**. Take longer and it
   gives up and nothing happens; unplug the stick and try again.
   (If the car's screen is dead it won't ask. It just runs.)
4. Wait. A minute is usual. Leave it longer if this car has projection logging turned on:
   those saved logs are copied too, and unplugging early leaves them behind.
5. Unplug the stick.

Now take the stick to a computer. There is a new folder called `NEMESIS-diag-...` in the
main folder of the stick. That folder is what you send.

## What to send

**If HomeRoute says “Needs attention”, run the stick before pressing Retry or Remove.**
Send `30-livepatch.txt` privately with the software version from the head unit and
the exact message on screen. Retry can replace the error and Remove clears the job.
If you already removed it, the file can still tell us about the receiver. You don't
need to reinstall just to collect it.

For other issues, start with `10-SUMMARY.txt`. If more detail is needed, review the
[privacy warning](#please-read-this-part) before sharing the folder privately.

## What it collects

By topic, with the file each thing lands in, in brackets.

**The car**

- Model, region, and firmware and build numbers. (`01-identity.txt`)
- Every system setting the head unit reports. A long list, but it is the quickest way to
  identify exactly which car this is. (`01-identity.txt`)

**Passive hardware inventory**

`29-hardware-inventory.txt` is a best-effort inventory of static hardware identity and
capabilities exposed through `/proc`, `/sys`, `/dev` and existing identity data. It is
**not an active probe and not a physically exhaustive inventory**. It is generated only
after the primary logs and `10-SUMMARY.txt` have been collected, so a slow optional read
cannot prevent those primary results. Its summary link is appended afterwards.

It collects only:

- The kernel release, bounded partition and device lists, and loaded module names without
  module addresses. Raw `/proc/version` and live memory values are not copied.
  (`29-hardware-inventory.txt`)
- Exact safe CPU fields such as processor/model, hardware, board revision, architecture,
  variant, part/revision, BogoMIPS and features. CPU `Serial` and unknown fields are not
  copied. Optional SoC `machine`/`family`/`soc_id`/`revision` and static CPU minimum/
  maximum frequency and driver identity are included; current frequency, governor and
  online state are not. (`29-hardware-inventory.txt`)
- Top-level names only from `/sys/devices`, `/sys/bus`, `/sys/class`, `/sys/block`,
  `/sys/module` and `/dev`, plus block `size`/`ro`/`removable`/`dev`.
  (`29-hardware-inventory.txt`)
- Immediate class entries and direct whitelisted static attributes for input, DRM,
  graphics, sound, video4linux, media, misc, power supply, thermal, hwmon, LEDs and
  backlight. These include real input `id/*` and `capabilities/{ev,key,abs,rel,ff,sw,led,snd,misc}`
  files, static IDs, `dev`, `modalias`, hardware limits and selected hardware names.
  Live status/state/enabled, temperature, capacity, brightness, DRM modes/DPMS and
  similar dynamic values are not read. (`29-hardware-inventory.txt`)

Input `name` and `phys` are both excluded: they can expose paired-device names, Bluetooth
addresses, MACs or other identifiers. The old `/proc/bus/input/devices` `evbit`/`keybit`
fields are not confused with the input device's real `capabilities/` files.

Directory listings default to 256 entries, `/dev` to 1024, and class/block attribute
traversal remains capped at 256. Whitelisted file reads default to 64 lines/4096 bytes;
`/proc/devices` and `/proc/partitions` use 256 lines/16384 bytes, and CPU input remains
bounded at 1024 lines/65536 bytes. Module output remains capped at 256 names. Truncation
labels state the actual cap and do not print the crossing line or entry.

Required missing paths say `not exposed`; required empty/read-error results say no data
was returned. Optional missing, unreadable, non-regular and empty attributes are silent.
An immediate class/block entry may traverse one symlink to its device directory, and only
direct regular-file attributes below it are read; an attribute symlink itself is not
followed. There is no recursive device-tree walk. The inventory does not open device
nodes, issue ioctls, rescan buses, call services, load drivers or change radio/state.

Identity/build data is cross-referenced to `01-identity.txt`, network/USB details to
`02-wireless.txt` and `27-usb-wifi.txt`, and built-in Wi-Fi evidence to
`28-wifi-hardware.txt`; those raw reports are not duplicated here. It also omits
`/sys/kernel/debug`, `/proc/kallsyms`, `/proc/iomem`, `/proc/ioports`, `uevent`, keys,
passwords, serial-number attributes, MAC addresses and unknown files.

**Retained hardware names can still identify the car or its owner, and the existing raw
bundle remains sensitive.** This report does not make the folder safe to post publicly.

**Whether NEMESIS is really installed**

- Whether the NEMESIS command line and the Manager app are actually there. (`03-state.txt`)
- Whether the bits that make NEMESIS survive a reboot are still in place. (`03-state.txt`)
- Whether Android still lists it as an installed app. (`03-state.txt`)
- Whether its command line answers, and what version it reports. (`03-state.txt`)

**What is installed and running**

- Every package NEMESIS knows about. (`04-packages.txt`)
- Every service, and whether it is running. (`04-packages.txt`)
- What is currently patched by LivePatch. (`04-packages.txt`)
- Which updates this NEMESIS refuses. (`04-packages.txt`)
- Each service's own recent log. (`05-service-logs.txt`)

**HomeRoute installation failures**

`30-livepatch.txt` answers three questions:

- What did NEMESIS last install? For Launcher, DiPO and the two CarPlay receiver
  libraries, `stock` and `output` are the MD5 fingerprints recorded in the LivePatch
  table. `visible` is a fresh fingerprint of each receiver library the stick can see.
  These are file identifiers, not a compatibility verdict. A failed install can use
  different files from the ones still installed.
- Is there a HomeRoute job left? The report looks for its queue state, return code,
  a known error in the first 64 KiB of the failed job's output, the staged version
  and each target's progress. Missing data does not mean a step passed. The main
  LivePatch log can describe an older try.
- Does the shell treat `|` as a separator between patterns? `pipe-trim` checks
  how the shell splits a sample line like the ones HomeRoute 1.0.5 reads.
  `pattern` means that parser may reject a valid line. `literal` means the sample
  split as intended.

This report doesn't copy the libraries, package ZIPs, raw queue messages or the
LivePatch table. It doesn't retry, repair or remove anything. The rest of the
diagnostic folder still contains private information.

**Wi-Fi**

- Whether the car reports Wi-Fi hardware, and how it reports it. (`02-wireless.txt`)
- Whether the Wi-Fi device is there, and what address it has. (`02-wireless.txt`)
- The Wi-Fi and network settings. (`02-wireless.txt`)
- The full list of network connections. (`02-wireless.txt`)
- A conservative built-in module, current radio/AP and wireless-AA pairing report. It uses
  fixed evidence labels rather than copying SSIDs, passwords, MACs, serials or phone names.
  (`28-wifi-hardware.txt`)

### Reading the Wi-Fi hardware/pairing report

`28-wifi-hardware.txt` keeps three questions separate:

- **Module evidence:** the current boot's `22-dmesg.txt` is checked first, then the retained
  boot/kernel logs copied into `32-crash/` from `/data/system/dropbox`. `present/working`
  requires a built-in interface or positive DHD/SDIO/firmware initialization evidence.
  `not detected` means an explicit driver no-response failure was retained (for example, DHD
  power-up retries exhausted) and no positive evidence was found; it means no responding
  module was detected, **not** that the physical module is absent. `unknown` means the
  evidence is insufficient (including positive and failure markers in different retained
  boots). A missing `wlan0`, disabled Wi-Fi, feature/driver files, an empty MAC or scan list,
  and `Hardware(not supported)` alone never prove physical absence. External `rtwlan*`
  evidence is reported separately and is not built-in `wlan0` proof.
- **Current radio/AP state:** the snapshot in `27-usb-wifi.txt`, reported independently of
  whether the module worked earlier. `unknown` means no unambiguous state was captured.
- **Wireless-AA pairing:** the retained request, start response and AP result are independent
  of module presence. `not captured` means the request or response was not retained in the
  short logcat buffer, not that it did not happen. An AP result of `enabled reported` or
  `disabled reported` comes from `isWifiApEnable`; otherwise it is `unknown`. A successful
  start response is not, by itself, proof of an end-to-end projection session.

For the best capture, **run the stick immediately after a wireless-AA pairing attempt without
changing the radio state**. Wireless AA is expected to move the single radio to the projection
hotspot; leaving the state untouched preserves a failure to start the AP. This needs no ADB or
network connection. An optional second capture with client Wi-Fi enabled can help distinguish
client-mode/hardware behavior, but it does not replace the first capture. The retained logcat
markers include `WirelessExplorer`, `WifiStartRequest`, `WifiStartResponse`, `WifiVersionRequest`,
`isWifiApEnable`, `APMode`, `onWiFiConnectivityAP`, `WifiHW` and `hostapd`; their raw lines
remain in `21-logcat.txt`, while the new report prints only fixed labels and safe statuses.

### Built-in and external capability are independent

These packages install universally across head units. **Do not use a missing `wlan0` alone as
a hard install block**: some units have no built-in Wi-Fi and others use a supported dongle.
Built-in and external capability must be assessed separately:

| Case | Guidance |
| --- | --- |
| Working built-in | The built-in interface may be used; assess any external dongle independently. |
| Off/unknown built-in with a supported dongle | External projection may work when the dongle also has its driver, interface and hotspot configuration. Off or unknown is not physical-absence proof. |
| Explicit built-in failure with a supported dongle | External projection may still work. The retained failure does not prove that the built-in hardware is absent. |
| No positive built-in evidence and no supported dongle | Projection capability is unproven with the currently exposed hardware; do not claim support or silently treat an arbitrary USB device as a dongle. |
| Both built-in and external are present | Selection is package-specific. Check the installed projection package's documentation and use its manual **External** override when appropriate. |

External selection requires **a supported dongle plus driver, interface and hotspot config**;
an arbitrary USB network device is not sufficient. When built-in and external are both
present, selection is package-specific: check the installed projection package's
documentation and use its manual **External** override when appropriate. The collector
does not automatically change radios or selection state.

**USB Wi-Fi adapters**

Some USB Wi-Fi adapters show up as a wired network device, so the car's projection does not
accept them. This file records the readings for that question. It does not decide the
question: a normal Wi-Fi adapter and a wired one report the same hardware type, and the
kernel's wireless list skips some Wi-Fi drivers. The bound driver name is the line to read.
(`27-usb-wifi.txt`)

- Which interfaces answer the kernel's old wireless list.
- Every network interface, its hardware type and its address, and the USB device it is
  plugged into, including the driver bound to that device.
- The car's own view of Wi-Fi, of the networks, and of USB.
- Every USB device that is plugged in, by its maker and product ids.
- Whether the hotspot and the Wi-Fi supplicant are running.
- Whether the HKG USB Wi-Fi Hotspot package is installed.
- The projection choice and what it last did: the settings file, each switch, and the
  state files. (`27-usb-wifi.txt`)
- The Wi-Fi config files, in full. These contain the hotspot's name and password, and the
  saved password of every network the car has joined. (`27-usb-wifi.txt`)
- The Wi-Fi, USB and hotspot lines out of the Android log and the kernel log.
  (`27-usb-wifi.txt`)
- The saved projection logs, in full. These are the lines that are still there after the
  kernel log has moved on, and they can be large. (`24-nemesis-logs/epp/`)

**Logs**

- NEMESIS's own log - the end of it, the same thing the Manager's Logs screen shows.
  (`20-nemesis-log-tail.txt`)
- The whole Android log. (`21-logcat.txt`)
- The kernel log. (`22-dmesg.txt`)
- The Android log filtered down to NEMESIS and crashes. (`23-logcat-filtered.txt`)
- Every NEMESIS log file on the unit, whole, in the same folders the Manager's own Logs
  screen puts on a stick: the whole NEMESIS log (not just the end of it), the LivePatch
  logs, the Manager's own logs - usually the answer to "the Manager will not open" - and
  each service's log under its package's folder. (`24-nemesis-logs/`)
- Everything in the known log locations is copied whole, not trimmed: the whole Android
  and kernel logs, all NEMESIS/Manager/LivePatch/service logs, the projection logger's
  saved segments including older gzipped ones, and crash records. A large log is not
  skipped.
- A list of the log files found on the unit and their sizes, so you can see what was
  available. (`25-log-index.txt`)

**The USB installer**

- Whether `com.nemesis.installer` is still installed - which is what decides whether its
  Proceed / Decline screen comes back on the next boot. (`26-android-packages.txt`)
- Android's full package list, and the installer's receiver as `pm` describes it.
  (`26-android-packages.txt`)
- The installer's apk in `/data/app`, and `/storage/upgrade/NEMESISAGREEMENT`, the file the two
  buttons write. (`26-android-packages.txt`)
- Which receivers were handed `BOOT_COMPLETED`, out of the log. (`26-android-packages.txt`)

**Crashes**

- A list of crash records, tombstones and "app not responding" files. (`31-crash-index.txt`)
- The actual crash records, for the system and for apps, plus anything that mentions
  NEMESIS, and the retained boot/kernel logs (`log_*.txt`, `kernel_*.txt`) from the
  dropbox. (`32-crash/`)

**In short**

- Free space, what is mounted, what is running, and the unit's security mode. (`03-state.txt`)
- A note of anything that failed while collecting. (`09-run.err`)
- A one-page summary of all of the above, written to be read first. (`10-SUMMARY.txt`)
- Proof that the tool ran, and as which user. (`00-started.txt`)

**What it does not collect**

- It does not crawl the whole head unit for unrelated files outside the known log
  locations. Within those locations, every log is copied whole, however large; unrelated
  files stay on the car.
- It does not touch the battery, the motor, or anything outside the head unit. Nothing from
  the car's own control modules.
- It does not connect to your phone. Phone names, and possibly numbers, can still appear
  inside the Bluetooth log.

One thing worth knowing when reading the folder: many files are deliberately small or
empty. **An empty file usually means "not found", not "no problem".** `09-run.err` is where
a failed search says so.

## Please read this part

The tool collects a lot, and it collects it raw. That is on purpose - raw information is
what solves problems.

So the folder also contains things that identify the car and you:

- the car's serial numbers
- WiFi and Bluetooth addresses, including the names of phones that have paired
- WiFi networks the car can see nearby
- the password of every WiFi network the car has joined, and the name and password of the
  hotspot the car runs
- places the car has been, if a navigation route was running

That is fine to send privately to the team. It is **not** fine to post publicly. Take a
look before you share it anywhere public.

## If the car's screen is dead

The file `NEMESIS.emergency` is what makes this work when the car is badly broken. The car
finds the stick by itself, mounts it, and runs the tool with no questions asked. That is
the only reason that file is there.

One side effect. **While `NEMESIS.emergency` is on the stick, the stick runs again every
time the car starts**, and each run makes another folder. So when you are finished, either
delete that file or keep the stick out of the car.

## Does it damage anything?

No. It installs nothing and deletes nothing. It reads the car, and it writes what it finds
onto the stick.

One detail for the technically curious: to ask the car for information, the tool has to
call NEMESIS, and NEMESIS tidies up its own files while answering. That is ordinary NEMESIS
behaviour, not something this tool adds.

# hmg_diag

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

- A USB stick. Any size - it gets filled with small text files, nothing large. If you have
  an older USB 2.0 stick, use that one. Some of these head units are fussy with USB 3.0
  sticks, and one person's install only worked once they switched to an older one. It may
  not matter for this tool, but it costs nothing.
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

Send the whole folder.

If you can only send one file, send `10-SUMMARY.txt`. It is short and answers most
questions. Everything else is the detail behind it.

## What it collects

By topic, with the file each thing lands in, in brackets.

**The car**

- Model, region, and firmware and build numbers. (`01-identity.txt`)
- Every system setting the head unit reports. A long list, but it is the quickest way to
  identify exactly which car this is. (`01-identity.txt`)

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

- **Module evidence:** `present/working` requires a built-in interface or positive DHD/SDIO/
  firmware initialization evidence. `not detected` means an explicit driver no-response
  failure was retained (for example, DHD power-up retries exhausted); it means no responding
  module was detected, **not** that the physical module is absent. `unknown` means the
  evidence is insufficient. A missing `wlan0`, disabled Wi-Fi, feature/driver files, an empty
  MAC or scan list, and `Hardware(not supported)` alone never prove physical absence.
  External `rtwlan*` evidence is reported separately and is not built-in `wlan0` proof.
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
| Both built-in and external are present | Choose deliberately. Current projection **Auto prefers `wlan0` merely by existence** and can choose a dead built-in over a working dongle. |

External selection requires **a supported dongle plus driver, interface and hotspot config**;
an arbitrary USB network device is not sufficient. For diagnosis, use capability-aware
selection or choose a manual **External** override yourself. The collector does not
automatically change radios or selection state.

**Passive hardware inventory**

`29-hardware-inventory.txt` is a best-effort inventory of hardware exposed through passive
`/proc`, `/sys`, `/dev` and existing identity data. It is **not an active probe and not a
physically exhaustive inventory**. Required missing paths are marked `not exposed`, while
missing optional attributes are omitted. Neither case is a healthy, empty or physically
absent result.

It collects only:

- `/proc/version`, the kernel release, bounded `/proc/meminfo`, partition and device lists,
  and loaded module names without module addresses. (`29-hardware-inventory.txt`)
- Exact safe CPU fields such as processor/model, hardware, board revision, architecture,
  variant, part/revision, BogoMIPS and features. CPU `Serial` and unknown fields are not
  copied. Selected SoC `machine`/`family`/`soc_id`/`revision` and CPU frequency/governor
  files are included. (`29-hardware-inventory.txt`)
- Top-level names only from `/sys/devices`, `/sys/bus`, `/sys/class`, `/sys/block`,
  `/sys/module` and `/dev`, plus block `size`/`ro`/`removable`/`dev`. (`29-hardware-inventory.txt`)
- Immediate entries and direct whitelisted attributes for input, DRM/display/graphics,
  sound/audio, camera/media/video4linux, misc, power_supply, thermal, hwmon, LEDs and
  backlight. Attributes include name/type/status/state, capacity/temp, brightness limits,
  modes, modalias, input capabilities/ids and related safe values listed in the script.
  Input `phys` is excluded because it can contain Bluetooth/MAC or other identifiers.
  (`29-hardware-inventory.txt`)

Directory listings and class/block traversal are capped at 256 entries per location, small
whitelisted text reads at 64 lines/4096 bytes, CPU input at 1024 lines/65536 bytes, and
module output at 256 names; truncation is labeled and the crossing line or entry is not
printed. Missing, unreadable, non-regular or symlink class/block/CPU-frequency attributes
are silently omitted; required top-level proc/sys paths retain explicit `not exposed`
labels. It does not recursively walk `/sys` or follow device symlinks into device trees. It
does not open device nodes, issue ioctls, rescan buses, start services or change any setting.
It omits `/sys/kernel/debug`, `/proc/kallsyms`, `/proc/iomem`, `/proc/ioports`, `uevent`,
input `phys`, keys, passwords, serial-number attributes, MAC addresses and unknown files.
Network/USB details are cross-references to `02-wireless.txt`, `27-usb-wifi.txt` and
`28-wifi-hardware.txt`, not copied raw dumps.

This inventory itself is non-destructive because it performs only directory listings and
bounded reads of whitelisted regular text files, then writes its report to the stick. It
writes nothing to sysfs, procfs, device nodes or other car state. **The existing raw logs
remain sensitive**: this new report does not make the whole bundle safe to post publicly.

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
- Every log file on the unit, whole, in the same folders the Manager's own Logs screen puts
  on a stick: the whole NEMESIS log (not just the end of it), the LivePatch logs, the
  Manager's own logs - usually the answer to "the Manager will not open" - and each
  service's log under its package's folder. (`24-nemesis-logs/`)
- A list of every log file on the unit and its size, so a big one can be asked for by name.
  (`25-log-index.txt`)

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
  NEMESIS. (`32-crash/`)

**In short**

- Free space, what is mounted, what is running, and the unit's security mode. (`03-state.txt`)
- A note of anything that failed while collecting. (`09-run.err`)
- A one-page summary of all of the above, written to be read first. (`10-SUMMARY.txt`)
- Proof that the tool ran, and as which user. (`00-started.txt`)

**What it does not collect**

- It does not copy every large log on the unit. NEMESIS's own logs and the projection
  logger's saved segments are copied whole. Anything else is listed by name and size, so
  one file can be asked for by name, and it stays on the car.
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

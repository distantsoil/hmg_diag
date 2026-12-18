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

# hmg_diag

A USB stick that collects information from a Hyundai or Kia head unit, so someone can
work out what is wrong with it.

## What it is for

Something is wrong with a car's head unit. CarPlay keeps dropping. The NEMESIS app won't
open. An update seemed to install but nothing changed.

This gives you a folder of information to send to whoever is helping you fix it.

No laptop, no internet, no special cable. It still works when the car's screen won't turn
on at all.

## Before you start

You need:

- A USB stick. Any size - it gets filled with small text files, nothing large. If you have
  an older USB 2.0 stick, use that one. Some of these head units are fussy with USB 3.0
  sticks, and one person's install only worked once they switched to an older one. It may
  not matter for this tool, but it costs nothing.
- NEMESIS already installed on the car. If it isn't, install it first. This stick cannot
  run on a car that has nothing on it.

## Make the stick

Copy these three files onto the stick. Put them in the main folder - the first thing you
see when you open the stick. Not inside another folder.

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
4. Wait about a minute.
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

**Logs**

- NEMESIS's own log - the end of it, the same thing the Manager's Logs screen shows.
  (`20-nemesis-log-tail.txt`)
- The whole Android log. (`21-logcat.txt`)
- The kernel log. (`22-dmesg.txt`)
- The Android log filtered down to NEMESIS and crashes. (`23-logcat-filtered.txt`)
- The Manager app's own logs, in full - usually the answer to "the Manager will not open".
  (`24-manager-logs/`)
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

- It does not copy the big logs, only their names and their sizes, so a single one can be
  asked for by name. It stays on the car.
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

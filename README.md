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

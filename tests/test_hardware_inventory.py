import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = (ROOT / "NEMESIS.sh").read_text()
INVENTORY = re.search(
    r"(?ms)^hi_list_dir\(\) \{\n.*?^hardware_inventory_report\(\) \{\n.*?^\}",
    SCRIPT,
)
assert INVENTORY, "hardware inventory helpers must remain extractable for fixture tests"
HARNESS = INVENTORY.group(0) + """
hardware_inventory_report "$1" 2>&1
"""

BUILTIN_MAC = "02:00:00:00:00:01"
EXTERNAL_MAC = "02:00:00:00:00:02"
SECRETS = (
    "CPU-SERIAL-SECRET",
    "CPU-UNKNOWN-SECRET",
    "CPU-ONLINE-SECRET",
    "CPU-CURRENT-SECRET",
    "CPU-GOVERNOR-SECRET",
    "PROC-VERSION-SECRET",
    "builder@example",
    "INPUT-NAME-SECRET",
    "INPUT-PHYS-SECRET",
    "INPUT-PROPERTIES-SECRET",
    "LEGACY-EVBIT-SECRET",
    "LEGACY-KEYBIT-SECRET",
    "LEGACY-ABSBIT-SECRET",
    "LEGACY-RELBIT-SECRET",
    "KALLSYMS-SECRET",
    "IOMEM-SECRET",
    "IOPORTS-SECRET",
    "UEVENT-SECRET",
    "BLOCK-SERIAL-SECRET",
    "BATTERY-SERIAL-SECRET",
    "BATTERY-STATUS-SECRET",
    "BATTERY-CAPACITY-SECRET",
    "DRM-STATUS-SECRET",
    "DRM-ENABLED-SECRET",
    "DRM-MODES-SECRET",
    "DRM-DPMS-SECRET",
    "THERMAL-TEMP-SECRET",
    "HWMON-TEMP-SECRET",
    "LED-BRIGHTNESS-SECRET",
    "LED-ACTUAL-SECRET",
    "BACKLIGHT-BRIGHTNESS-SECRET",
    "BACKLIGHT-ACTUAL-SECRET",
    "REMOVED-AUDIO-SECRET",
    "REMOVED-CAMERA-SECRET",
    "REMOVED-DISPLAY-SECRET",
    "MODULE-ADDRESS-SECRET",
    "PLATFORM-CONTENT-SECRET",
    "USB-PRODUCT-SECRET",
    "DEV-CONTENT-SECRET",
    "DEBUG-SECRET",
    BUILTIN_MAC,
    EXTERNAL_MAC,
)
FORBIDDEN_COMMANDS = (
    "dumpsys", "service", "am", "settings", "setprop", "getprop", "svc", "cmd",
    "input", "ifconfig", "ip", "insmod", "rmmod", "modprobe", "mount", "umount",
    "reboot", "dd", "flash", "fastboot", "hdparm", "smartctl", "i2cdetect",
    "i2cget", "i2cset", "spidev", "cansend", "micom", "micom_cli", "wl",
    "hostapd_cli", "wpa_cli", "bluetoothctl", "hcitool",
    "awk", "sed", "head", "tail", "find", "wc", "stat", "busybox", "md5sum",
)


class HardwareInventoryTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.base = Path(self.temporary.name)
        self.root = self.base / "root"
        self.root.mkdir()
        self.stubs = self.base / "stubs"
        self.stubs.mkdir()
        self.forbidden_log = self.base / "forbidden.log"
        self.harness = self.base / "inventory_harness.sh"
        self.harness.write_bytes(HARNESS.encode())
        for command in FORBIDDEN_COMMANDS:
            stub = self.stubs / command
            stub.write_bytes(
                b"#!/bin/sh\n"
                b"printf '%s\\n' \"${0##*/} $*\" >> \"$HMI_FORBIDDEN_LOG\"\n"
                b"exit 97\n"
            )
            stub.chmod(0o755)
        self.populate_fixture(self.root)

    def tearDown(self):
        self.temporary.cleanup()

    def put(self, root, relative, content):
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, str):
            content = content.encode()
        path.write_bytes(content)

    def populate_fixture(self, root):
        files = {
            "proc/cpuinfo": (
                "processor\t: 0\n"
                "model name\t: ARMv7 Processor rev 4 (v7l)\n"
                "Hardware\t: TestSoC 9000\n"
                "Revision\t: 1234\n"
                "Serial\t\t: CPU-SERIAL-SECRET\n"
                "FutureSecret\t: CPU-UNKNOWN-SECRET\n"
            ),
            "proc/version": "Linux version 6.1-test (builder@example) PROC-VERSION-SECRET\n",
            "proc/sys/kernel/osrelease": "6.1-test\n",
            "proc/partitions": "major minor #blocks name\n179 0 1024000 mmcblk0\n",
            "proc/devices": "1 mem\n180 usb\n",
            "proc/modules": "testgpu 16384 0 - Live 0xMODULE-ADDRESS-SECRET\n",
            "proc/kallsyms": "KALLSYMS-SECRET\n",
            "proc/iomem": "IOMEM-SECRET\n",
            "proc/ioports": "IOPORTS-SECRET\n",
            "sys/devices/soc0/machine": "Test Board\n",
            "sys/devices/soc0/family": "Test Family\n",
            "sys/devices/soc0/soc_id": "9000\n",
            "sys/devices/soc0/revision": "A0\n",
            "sys/devices/platform/board.txt": "PLATFORM-CONTENT-SECRET\n",
            "sys/devices/system/cpu/cpu0/online": "CPU-ONLINE-SECRET\n",
            "sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_min_freq": "300000\n",
            "sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq": "1200000\n",
            "sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_cur_freq": "CPU-CURRENT-SECRET\n",
            "sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq": "CPU-CURRENT-SECRET\n",
            "sys/devices/system/cpu/cpu0/cpufreq/scaling_driver": "test-cpufreq\n",
            "sys/devices/system/cpu/cpu0/cpufreq/scaling_governor": "CPU-GOVERNOR-SECRET\n",
            "sys/bus/usb/devices/1-1/product": "USB-PRODUCT-SECRET\n",
            "sys/class/net/wlan0/address": BUILTIN_MAC + "\n",
            "sys/class/net/eth0/address": EXTERNAL_MAC + "\n",
            "sys/class/input/event0/dev": "13:64\n",
            "sys/class/input/event0/uevent": "UEVENT-SECRET\n",
            "sys/class/input/input0/name": "INPUT-NAME-SECRET\n",
            "sys/class/input/input0/phys": "input0/input0 INPUT-PHYS-SECRET " + BUILTIN_MAC + "\n",
            "sys/class/input/input0/properties": "INPUT-PROPERTIES-SECRET\n",
            "sys/class/input/input0/evbit": "LEGACY-EVBIT-SECRET\n",
            "sys/class/input/input0/keybit": "LEGACY-KEYBIT-SECRET\n",
            "sys/class/input/input0/absbit": "LEGACY-ABSBIT-SECRET\n",
            "sys/class/input/input0/relbit": "LEGACY-RELBIT-SECRET\n",
            "sys/class/input/input0/modalias": "input-modalias\n",
            "sys/class/input/input0/id/bustype": "0003\n",
            "sys/class/input/input0/id/vendor": "0001\n",
            "sys/class/input/input0/id/product": "0002\n",
            "sys/class/input/input0/id/version": "0100\n",
            "sys/class/input/input0/capabilities/ev": "CAP-EV-VALUE\n",
            "sys/class/input/input0/capabilities/key": "CAP-KEY-VALUE\n",
            "sys/class/input/input0/capabilities/abs": "CAP-ABS-VALUE\n",
            "sys/class/input/input0/capabilities/rel": "CAP-REL-VALUE\n",
            "sys/class/input/input0/capabilities/ff": "CAP-FF-VALUE\n",
            "sys/class/input/input0/capabilities/sw": "CAP-SW-VALUE\n",
            "sys/class/input/input0/capabilities/led": "CAP-LED-VALUE\n",
            "sys/class/input/input0/capabilities/snd": "CAP-SND-VALUE\n",
            "sys/class/input/input0/capabilities/misc": "CAP-MISC-VALUE\n",
            "sys/class/drm/card0/dev": "226:0\n",
            "sys/class/drm/card0-DP-1/status": "DRM-STATUS-SECRET\n",
            "sys/class/drm/card0-DP-1/enabled": "DRM-ENABLED-SECRET\n",
            "sys/class/drm/card0-DP-1/modes": "DRM-MODES-SECRET\n",
            "sys/class/drm/card0-DP-1/dpms": "DRM-DPMS-SECRET\n",
            "sys/class/graphics/fb0/name": "Test Graphics\n",
            "sys/class/graphics/fb0/dev": "29:0\n",
            "sys/class/display/display0/name": "REMOVED-DISPLAY-SECRET\n",
            "sys/class/sound/card0/id": "Test-Sound-ID\n",
            "sys/class/sound/card0/number": "0\n",
            "sys/class/sound/pcmC0D0p/dev": "116:0\n",
            "sys/class/audio/audio0/name": "REMOVED-AUDIO-SECRET\n",
            "sys/class/video4linux/video0/name": "Test Camera Video\n",
            "sys/class/video4linux/video0/dev": "81:0\n",
            "sys/class/camera/camera0/name": "REMOVED-CAMERA-SECRET\n",
            "sys/class/media/media0/model": "Test-Media-Model\n",
            "sys/class/media/media0/dev": "237:0\n",
            "sys/class/misc/misc0/dev": "10:100\n",
            "sys/class/power_supply/battery/type": "Battery\n",
            "sys/class/power_supply/battery/voltage_max_design": "4200000\n",
            "sys/class/power_supply/battery/status": "BATTERY-STATUS-SECRET\n",
            "sys/class/power_supply/battery/capacity": "BATTERY-CAPACITY-SECRET\n",
            "sys/class/power_supply/battery/temp": "BATTERY-CAPACITY-SECRET\n",
            "sys/class/power_supply/battery/serial_number": "BATTERY-SERIAL-SECRET\n",
            "sys/class/thermal/thermal_zone0/type": "cpu-thermal\n",
            "sys/class/thermal/thermal_zone0/temp": "THERMAL-TEMP-SECRET\n",
            "sys/class/thermal/cooling_device0/max_state": "10\n",
            "sys/class/hwmon/hwmon0/name": "test-hwmon\n",
            "sys/class/hwmon/hwmon0/temp": "HWMON-TEMP-SECRET\n",
            "sys/class/leds/status/max_brightness": "255\n",
            "sys/class/leds/status/brightness": "LED-BRIGHTNESS-SECRET\n",
            "sys/class/leds/status/actual_brightness": "LED-ACTUAL-SECRET\n",
            "sys/class/backlight/panel/type": "raw\n",
            "sys/class/backlight/panel/max_brightness": "255\n",
            "sys/class/backlight/panel/scale": "1\n",
            "sys/class/backlight/panel/brightness": "BACKLIGHT-BRIGHTNESS-SECRET\n",
            "sys/class/backlight/panel/actual_brightness": "BACKLIGHT-ACTUAL-SECRET\n",
            "sys/block/mmcblk0/size": "1024000\n",
            "sys/block/mmcblk0/ro": "0\n",
            "sys/block/mmcblk0/removable": "1\n",
            "sys/block/mmcblk0/dev": "179:0\n",
            "sys/block/mmcblk0/uevent": "UEVENT-SECRET\n",
            "sys/block/mmcblk0/serial": "BLOCK-SERIAL-SECRET\n",
            "sys/module/testgpu/uevent": "UEVENT-SECRET\n",
            "dev/null": "DEV-CONTENT-SECRET\n",
            "sys/kernel/debug/secret": "DEBUG-SECRET\n",
        }
        for relative, content in files.items():
            self.put(root, relative, content)

    def snapshot(self, root):
        return {
            path.relative_to(root).as_posix(): path.read_bytes()
            for path in root.rglob("*")
            if path.is_file()
        }

    def run_report(self, root=None):
        root = root or self.root
        before = self.snapshot(root)
        env = os.environ.copy()
        env["PATH"] = self.stubs.as_posix() + os.pathsep + env.get("PATH", os.defpath)
        env["HMI_FORBIDDEN_LOG"] = self.forbidden_log.as_posix()
        result = subprocess.run(
            ["sh", self.harness.as_posix(), root.as_posix()],
            check=False,
            capture_output=True,
            text=True,
            timeout=15,
            env=env,
        )
        self.assertEqual(before, self.snapshot(root), "fixture files changed during report")
        forbidden = self.forbidden_log.read_text() if self.forbidden_log.exists() else ""
        self.assertEqual(forbidden, "", "active/forbidden command was invoked")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def test_representative_static_inventory_and_fixture_immutability(self):
        output = self.run_report()
        for expected in (
            "TestSoC 9000", "ARMv7 Processor", "6.1-test", "mmcblk0", "1024000",
            "testgpu", "300000", "1200000", "test-cpufreq", "13:64",
            "input-modalias", "0001", "0002", "CAP-EV-VALUE", "CAP-KEY-VALUE",
            "CAP-ABS-VALUE", "CAP-REL-VALUE", "CAP-FF-VALUE", "CAP-SW-VALUE",
            "CAP-LED-VALUE", "CAP-SND-VALUE", "CAP-MISC-VALUE", "226:0",
            "Test Graphics", "Test-Sound-ID", "Test Camera Video", "Test-Media-Model",
            "10:100", "Battery", "4200000", "cpu-thermal", "test-hwmon", "raw",
            "02-wireless.txt", "27-usb-wifi.txt", "28-wifi-hardware.txt",
        ):
            self.assertIn(expected, output)
        self.assertIn("not active or physically exhaustive", output)

    def test_missing_paths_are_not_exposed_not_empty_or_healthy(self):
        empty = self.base / "empty"
        empty.mkdir()
        output = self.run_report(empty)
        self.assertIn("/proc/sys/kernel/osrelease ---\nnot exposed", output)
        self.assertIn("/proc/cpuinfo (whitelisted fields only) ---\nnot exposed", output)
        self.assertIn("/sys/class/input (top-level names only) ---\nnot exposed", output)
        self.assertIn("/sys/block (top-level names only) ---\nnot exposed", output)
        self.assertIn("/dev (top-level names only) ---\nnot exposed", output)
        self.assertNotIn("empty or unreadable; no data returned", output)

    def test_secret_dynamic_and_identifier_contents_are_absent(self):
        output = self.run_report()
        for secret in SECRETS:
            self.assertNotIn(secret, output)
        self.assertIn("testgpu\n", output)
        self.assertNotIn("0xMODULE-ADDRESS-SECRET", output)
        self.assertNotIn("/proc/version ---", output)
        self.assertNotIn("/sys/class/input/input0/name ---", output)
        self.assertNotIn("/sys/class/input/input0/phys ---", output)

    def test_optional_missing_and_empty_files_are_silent(self):
        root = self.base / "optional-empty"
        self.put(root, "sys/class/input/event0/dev", b"")
        self.put(root, "sys/devices/soc0/machine", b"")
        output = self.run_report(root)
        self.assertNotIn("/sys/class/input/event0/dev ---", output)
        self.assertNotIn("/sys/class/input/event0/modalias ---", output)
        self.assertNotIn("/sys/devices/soc0/machine ---", output)
        self.assertNotIn("empty or unreadable; no data returned", output)

    def test_required_empty_and_read_error_say_no_data_returned(self):
        empty = self.base / "required-empty"
        self.put(empty, "proc/sys/kernel/osrelease", b"")
        self.put(empty, "proc/cpuinfo", b"")
        self.put(empty, "proc/modules", b"")
        output = self.run_report(empty)
        self.assertIn(
            "/proc/sys/kernel/osrelease ---\nempty or unreadable; no data returned",
            output,
        )
        self.assertIn(
            "/proc/cpuinfo (whitelisted fields only) ---\nempty or unreadable; no data returned",
            output,
        )
        self.assertIn(
            "/proc/modules (module names only) ---\nempty or unreadable; no data returned",
            output,
        )

        unreadable = self.base / "required-read-error"
        (unreadable / "proc/sys/kernel/osrelease").mkdir(parents=True)
        (unreadable / "proc/cpuinfo").mkdir(parents=True)
        (unreadable / "proc/modules").mkdir(parents=True)
        output = self.run_report(unreadable)
        self.assertIn(
            "/proc/sys/kernel/osrelease ---\nunreadable or non-regular; no data returned",
            output,
        )
        self.assertIn(
            "/proc/cpuinfo (whitelisted fields only) ---\nunreadable or non-regular; no data returned",
            output,
        )
        self.assertIn(
            "/proc/modules (module names only) ---\nunreadable or non-regular; no data returned",
            output,
        )

    def test_default_file_cap_and_crossing_line(self):
        root = self.base / "large-file"
        self.put(
            root,
            "proc/sys/kernel/osrelease",
            "".join("line-%03d-abcdefghijklmnopqrstuvwxyz\n" % n for n in range(70))
            + "FILE-AFTER-CAP-SECRET\n",
        )
        output = self.run_report(root)
        self.assertIn(
            "truncated at 64 lines/4096 bytes; crossing line and remaining content not exposed",
            output,
        )
        self.assertIn("line-063", output)
        self.assertNotIn("line-064", output)
        self.assertNotIn("FILE-AFTER-CAP-SECRET", output)

    def test_exact_line_and_byte_boundary_including_final_unterminated_line(self):
        root = self.base / "exact-boundary"
        content = ("x" * 63 + "\n") * 63 + "y" * 64
        self.assertEqual(len(content.encode()), 4096)
        self.put(root, "proc/sys/kernel/osrelease", content)
        output = self.run_report(root)
        self.assertIn("y" * 64, output)
        self.assertNotIn("truncated at 64 lines/4096 bytes", output)

    def test_proc_devices_and_partitions_use_larger_caps(self):
        for relative in ("proc/devices", "proc/partitions"):
            with self.subTest(relative=relative):
                root = self.base / relative.replace("/", "-")
                self.put(
                    root,
                    relative,
                    "".join("row-%03d-abcdefghijklmnopqrstuvwxyz\n" % n for n in range(300)),
                )
                output = self.run_report(root)
                self.assertIn(
                    "truncated at 256 lines/16384 bytes; crossing line and remaining content not exposed",
                    output,
                )
                self.assertIn("row-255", output)
                self.assertNotIn("row-256", output)
                self.assertNotIn("row-299", output)

    def test_dev_directory_uses_1024_cap(self):
        root = self.base / "large-dev"
        for n in range(1030):
            (root / ("dev/device%04d" % n)).mkdir(parents=True)
        output = self.run_report(root)
        self.assertIn("truncated at 1024 entries; remaining names not exposed", output)
        self.assertIn("\ndevice1023\n", output)
        self.assertNotIn("\ndevice1024\n", output)
        self.assertNotIn("\ndevice1029\n", output)

    def test_default_directory_cap_is_256_without_reading_entry_contents(self):
        root = self.base / "large-directory"
        for n in range(300):
            (root / ("sys/devices/device%03d" % n)).mkdir(parents=True)
        self.put(root, "sys/devices/device000/secret", "DIRECTORY-FIRST-SECRET\n")
        self.put(root, "sys/devices/device299/secret", "DIRECTORY-LAST-SECRET\n")
        output = self.run_report(root)
        self.assertIn("truncated at 256 entries; remaining names not exposed", output)
        self.assertIn("\ndevice000\n", output)
        self.assertNotIn("\ndevice256\n", output)
        self.assertNotIn("\ndevice299\n", output)
        self.assertNotIn("DIRECTORY-FIRST-SECRET", output)
        self.assertNotIn("DIRECTORY-LAST-SECRET", output)

    def test_class_and_block_traversal_keep_256_caps(self):
        root = self.base / "bounded-traversal"
        for n in range(300):
            self.put(root, "sys/class/input/event%03d/dev" % n, "CLASS-%03d-SECRET\n" % n)
            self.put(root, "sys/block/block%03d/size" % n, "%d\n" % n)
            self.put(root, "sys/block/block%03d/dev" % n, "BLOCK-%03d-SECRET\n" % n)
        output = self.run_report(root)
        self.assertIn("truncated at 256 class entries; remaining attributes not exposed", output)
        self.assertIn("truncated at 256 block devices; remaining attributes not exposed", output)
        for secret in ("CLASS-256-SECRET", "CLASS-299-SECRET", "BLOCK-256-SECRET", "BLOCK-299-SECRET"):
            self.assertNotIn(secret, output)

    def test_long_cpu_line_is_byte_bounded_before_it_is_printed(self):
        root = self.base / "long-cpu-line"
        self.put(
            root,
            "proc/cpuinfo",
            "Hardware: TestSoC\n"
            + "Features: "
            + "A" * 120000
            + " CPU-LONG-LINE-SECRET\n"
            + "Revision: AFTER-LONG-LINE\n",
        )
        output = self.run_report(root)
        self.assertLess(len(output), 80000)
        self.assertIn("truncated at 1024 lines/65536 bytes; remaining content not exposed", output)
        self.assertIn("Hardware: TestSoC", output)
        self.assertNotIn("Features:", output)
        self.assertNotIn("CPU-LONG-LINE-SECRET", output)
        self.assertNotIn("AFTER-LONG-LINE", output)

    def test_optional_fifo_is_skipped_without_opening_it(self):
        root = self.base / "fifo"
        (root / "sys/class/input/event0").mkdir(parents=True)
        try:
            os.mkfifo(root / "sys/class/input/event0/dev")
        except (AttributeError, NotImplementedError, OSError) as error:
            self.skipTest("FIFO fixtures unsupported: %s" % error)
        output = self.run_report(root)
        self.assertNotIn("/sys/class/input/event0/dev ---", output)

    def test_one_class_symlink_is_read_but_attribute_symlink_is_not(self):
        root = self.base / "symlinks"
        self.put(root, "sys/devices/input0/dev", "CLASS-SYMLINK-VALUE\n")
        self.put(root, "private/secret", "ATTRIBUTE-SYMLINK-SECRET\n")
        (root / "sys/class/input").mkdir(parents=True)
        (root / "sys/class/input/event0").mkdir()
        try:
            (root / "sys/class/input/input0").symlink_to(
                root / "sys/devices/input0", target_is_directory=True
            )
            (root / "sys/class/input/event0/dev").symlink_to(root / "private/secret")
        except (AttributeError, NotImplementedError, OSError) as error:
            self.skipTest("symlink fixtures unsupported: %s" % error)
        output = self.run_report(root)
        self.assertIn("CLASS-SYMLINK-VALUE", output)
        self.assertNotIn("ATTRIBUTE-SYMLINK-SECRET", output)
        self.assertNotIn("/sys/class/input/event0/dev ---", output)

    def test_projection_guidance_is_package_specific_and_passive(self):
        simultaneous = self.run_report()
        external_root = self.base / "external-only"
        shutil.copytree(self.root, external_root)
        shutil.rmtree(external_root / "sys/class/net/wlan0")
        external_only = self.run_report(external_root)
        for output in (simultaneous, external_only):
            self.assertIn("missing wlan0 is not a hard install block", output)
            self.assertIn("supported dongle plus driver, interface and hotspot config", output)
            self.assertIn("arbitrary USB network device is not sufficient", output)
            self.assertIn("selection is package-specific", output)
            self.assertIn("installed projection package documentation", output)
            self.assertIn("manual External override", output)
            self.assertIn("no automatic radio or selection changes", output)
            self.assertNotIn("Auto currently prefers", output)

    def test_inventory_has_no_unproven_commands_or_printf(self):
        code = "\n".join(
            line.split("#", 1)[0] for line in INVENTORY.group(0).splitlines()
        )
        for command in ("awk", "sed", "head", "tail", "find", "wc", "stat", "busybox", "md5sum", "printf"):
            self.assertIsNone(
                re.search(r"(^|[\s|;&(])" + re.escape(command) + r"(?=$|[\s|;&)])", code, re.M),
                command + " must not be used by the inventory",
            )

    def test_inventory_runs_after_primary_logs_then_appends_summary(self):
        summary = SCRIPT.index('} > "$D/10-SUMMARY.txt"')
        main_log_copy = SCRIPT.index('copy_one /data/nemesis/nemesis.log')
        inventory = SCRIPT.index('hardware_inventory_report "" > "$D/29-hardware-inventory.txt"')
        append = SCRIPT.index('} >> "$D/10-SUMMARY.txt"')
        self.assertLess(summary, main_log_copy)
        self.assertLess(main_log_copy, inventory)
        self.assertLess(inventory, append)
        self.assertGreater(SCRIPT.rindex("sync", 0, inventory), main_log_copy)


if __name__ == "__main__":
    unittest.main()

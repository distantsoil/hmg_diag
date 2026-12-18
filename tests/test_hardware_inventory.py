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
    "INPUT-PHYS-SECRET",
    "KALLSYMS-SECRET",
    "IOMEM-SECRET",
    "IOPORTS-SECRET",
    "UEVENT-SECRET",
    "BLOCK-SERIAL-SECRET",
    "BATTERY-SERIAL-SECRET",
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
        self.harness.write_text(HARNESS)
        for command in FORBIDDEN_COMMANDS:
            stub = self.stubs / command
            stub.write_text(
                "#!/bin/sh\n"
                "printf '%s\\n' \"${0##*/} $*\" >> \"$HMI_FORBIDDEN_LOG\"\n"
                "exit 97\n"
            )
            stub.chmod(0o755)
        self.populate_fixture(self.root)

    def tearDown(self):
        self.temporary.cleanup()

    def put(self, root, relative, content):
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)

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
            "proc/version": "Linux version 6.1-test (builder@example) #1\n",
            "proc/sys/kernel/osrelease": "6.1-test\n",
            "proc/meminfo": "MemTotal: 2048000 kB\nMemFree: 1024000 kB\n",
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
            "sys/devices/system/cpu/cpu0/online": "1\n",
            "sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq": "600000\n",
            "sys/devices/system/cpu/cpu0/cpufreq/scaling_driver": "test-cpufreq\n",
            "sys/devices/system/cpu/cpu0/cpufreq/scaling_governor": "performance\n",
            "sys/bus/usb/devices/1-1/product": "USB-PRODUCT-SECRET\n",
            "sys/class/net/wlan0/address": BUILTIN_MAC + "\n",
            "sys/class/net/eth0/address": EXTERNAL_MAC + "\n",
            "sys/class/input/event0/name": "Test Input\n",
            "sys/class/input/event0/phys": "input0/event0 INPUT-PHYS-SECRET " + BUILTIN_MAC + "\n",
            "sys/class/input/event0/properties": "INPUT-PROPERTIES-VALUE\n",
            "sys/class/input/event0/evbit": "INPUT-EVBIT-VALUE\n",
            "sys/class/input/event0/keybit": "INPUT-KEYBIT-VALUE\n",
            "sys/class/input/event0/absbit": "INPUT-ABSBIT-VALUE\n",
            "sys/class/input/event0/relbit": "INPUT-RELBIT-VALUE\n",
            "sys/class/input/event0/id/vendor": "0001\n",
            "sys/class/input/event0/id/product": "0002\n",
            "sys/class/input/event0/id/version": "0003\n",
            "sys/class/input/event0/uevent": "UEVENT-SECRET\n",
            "sys/class/drm/card0-DP-1/status": "connected\n",
            "sys/class/drm/card0-DP-1/enabled": "enabled\n",
            "sys/class/drm/card0-DP-1/modes": "1920x1080\n",
            "sys/class/drm/card0-DP-1/dlms": "display-dlm-value\n",
            "sys/class/graphics/gfx0/name": "Test Graphics\n",
            "sys/class/display/display0/name": "Test Display\n",
            "sys/class/sound/card0/name": "Test Sound\n",
            "sys/class/audio/audio0/name": "Test Audio\n",
            "sys/class/video4linux/video0/name": "Test Camera Video\n",
            "sys/class/camera/camera0/name": "Test Camera\n",
            "sys/class/misc/misc0/name": "Test Misc\n",
            "sys/class/power_supply/battery/name": "battery\n",
            "sys/class/power_supply/battery/type": "Battery\n",
            "sys/class/power_supply/battery/status": "Discharging\n",
            "sys/class/power_supply/battery/capacity": "87\n",
            "sys/class/power_supply/battery/serial_number": "BATTERY-SERIAL-SECRET\n",
            "sys/class/thermal/thermal_zone0/type": "cpu-thermal\n",
            "sys/class/thermal/thermal_zone0/temp": "42000\n",
            "sys/class/hwmon/hwmon0/name": "test-hwmon\n",
            "sys/class/hwmon/hwmon0/temp": "43000\n",
            "sys/class/leds/status/brightness": "128\n",
            "sys/class/leds/status/max_brightness": "255\n",
            "sys/class/leds/status/actual_brightness": "128\n",
            "sys/class/backlight/panel/brightness": "100\n",
            "sys/class/backlight/panel/max_brightness": "255\n",
            "sys/class/backlight/panel/actual_brightness": "100\n",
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
            env=env,
        )
        self.assertEqual(before, self.snapshot(root), "fixture files changed during report")
        forbidden = self.forbidden_log.read_text() if self.forbidden_log.exists() else ""
        self.assertEqual(forbidden, "", "active/forbidden command was invoked")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        return result.stdout + result.stderr

    def test_representative_inventory_and_fixture_immutability(self):
        output = self.run_report()
        for expected in (
            "TestSoC 9000", "ARMv7 Processor", "Linux version 6.1-test",
            "MemTotal: 2048000 kB", "mmcblk0", "1024000", "testgpu",
            "Test Input", "INPUT-EVBIT-VALUE", "INPUT-KEYBIT-VALUE",
            "INPUT-ABSBIT-VALUE", "INPUT-RELBIT-VALUE", "Discharging",
            "1920x1080", "Test Graphics", "Test Display", "Test Sound",
            "Test Audio", "Test Camera Video", "Test Camera", "Test Misc",
            "42000", "43000", "600000", "test-cpufreq", "performance",
            "02-wireless.txt", "27-usb-wifi.txt", "28-wifi-hardware.txt",
        ):
            self.assertIn(expected, output)
        self.assertIn("not active or physically exhaustive", output)

    def test_missing_paths_are_not_exposed_not_empty_or_healthy(self):
        empty = self.base / "empty"
        empty.mkdir()
        output = self.run_report(empty)
        self.assertIn("/proc/cpuinfo (whitelisted fields only) ---\nnot exposed", output)
        self.assertIn("/proc/meminfo ---\nnot exposed", output)
        self.assertIn("/sys/class/input (top-level names only) ---\nnot exposed", output)
        self.assertIn("/sys/block (top-level names only) ---\nnot exposed", output)
        self.assertIn("/dev (top-level names only) ---\nnot exposed", output)
        self.assertNotIn("empty; no data reported", output)

    def test_secret_and_forbidden_file_contents_are_absent(self):
        output = self.run_report()
        for secret in SECRETS:
            self.assertNotIn(secret, output)
        self.assertIn("testgpu\n", output)
        self.assertNotIn("0xMODULE-ADDRESS-SECRET", output)

    def test_large_whitelisted_file_is_bounded_and_unchanged(self):
        self.put(
            self.root,
            "proc/meminfo",
            "MemTotal: 1 kB\n"
            + "".join("filler-%02d-abcdefghijklmnopqrstuvwxyz\n" % n for n in range(70))
            + "MEMINFO-SECRET\n",
        )
        output = self.run_report()
        self.assertIn("truncated at 64 lines/4096 bytes; remaining content not exposed", output)
        self.assertNotIn("MEMINFO-SECRET", output)
        self.assertNotIn("filler-69", output)

    def test_many_missing_optional_attributes_are_silent_and_bounded(self):
        root = self.base / "optional"
        for n in range(40):
            (root / ("sys/class/input/event%d" % n)).mkdir(parents=True)
            (root / ("sys/block/block%d" % n)).mkdir(parents=True)
        (root / "sys/devices/system/cpu/cpu0/cpufreq").mkdir(parents=True)
        self.put(root, "sys/class/input/event0/uevent", "OPTIONAL-UEVENT-SECRET\n")
        self.put(root, "sys/block/block0/serial", "OPTIONAL-SERIAL-SECRET\n")
        output = self.run_report(root)
        self.assertLess(len(output), 20000)
        for path in (
            "/sys/class/input/event0/name",
            "/sys/block/block0/size",
            "/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq",
        ):
            self.assertNotIn(path, output)
        self.assertIn("/proc/cpuinfo (whitelisted fields only) ---\nnot exposed", output)
        self.assertNotIn("OPTIONAL-UEVENT-SECRET", output)
        self.assertNotIn("OPTIONAL-SERIAL-SECRET", output)

    def test_large_directory_is_bounded_without_reading_entry_contents(self):
        root = self.base / "large-directory"
        for n in range(300):
            (root / ("sys/devices/device%03d" % n)).mkdir(parents=True)
        self.put(root, "sys/devices/device000/secret", "DIRECTORY-FIRST-SECRET\n")
        self.put(root, "sys/devices/device299/secret", "DIRECTORY-LAST-SECRET\n")
        output = self.run_report(root)
        self.assertLess(len(output), 30000)
        self.assertIn("truncated at 256 entries; remaining names not exposed", output)
        self.assertIn("\ndevice000\n", output)
        self.assertNotIn("\ndevice256\n", output)
        self.assertNotIn("\ndevice299\n", output)
        self.assertNotIn("DIRECTORY-FIRST-SECRET", output)
        self.assertNotIn("DIRECTORY-LAST-SECRET", output)

    def test_class_and_block_traversal_are_bounded(self):
        root = self.base / "bounded-traversal"
        for n in range(300):
            self.put(root, "sys/class/input/event%03d/name" % n, "CLASS-%03d-SECRET\n" % n)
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

    def test_external_only_and_simultaneous_fixtures_keep_capabilities_independent(self):
        simultaneous = self.run_report()
        external_root = self.base / "external-only"
        shutil.copytree(self.root, external_root)
        shutil.rmtree(external_root / "sys/class/net/wlan0")
        external_only = self.run_report(external_root)
        for output in (simultaneous, external_only):
            self.assertIn("missing wlan0 is not a hard install block", output)
            self.assertIn("working built-in:", output)
            self.assertIn("off/unknown built-in with supported dongle:", output)
            self.assertIn("explicit built-in failure with supported dongle:", output)
            self.assertIn("no positive built-in evidence and no supported dongle:", output)
            self.assertIn("both present:", output)
            self.assertIn("supported dongle plus driver, interface and hotspot config", output)
            self.assertIn("arbitrary USB network device is not sufficient", output)
            self.assertIn("Auto currently prefers wlan0 merely by existence", output)
            self.assertIn("manual External override", output)
            self.assertIn("no automatic radio changes", output)
            for secret in (BUILTIN_MAC, EXTERNAL_MAC, "USB-PRODUCT-SECRET"):
                self.assertNotIn(secret, output)


if __name__ == "__main__":
    unittest.main()

import re
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = (ROOT / "NEMESIS.sh").read_text()
FUNCTION = re.search(r"(?ms)^wifi_hardware_report\(\) \{\n.*?^\}", SCRIPT)
assert FUNCTION, "wifi_hardware_report() must remain extractable for its fixture test"
HARNESS = """has() {
    grep -q \"$2\" \"$1\" 2>/dev/null
}
""" + FUNCTION.group(0) + """
wifi_hardware_report \"$1\" \"$2\"
"""


class WifiHardwareReportTest(unittest.TestCase):
    def report(self, logcat="", dmesg="", usb="", wlan0="absent"):
        with tempfile.TemporaryDirectory() as directory:
            capture = Path(directory)
            (capture / "21-logcat.txt").write_bytes(logcat.encode())
            (capture / "22-dmesg.txt").write_bytes(dmesg.encode())
            (capture / "27-usb-wifi.txt").write_bytes(usb.encode())
            result = subprocess.run(
                ["sh", "-c", HARNESS, "sh", str(capture), wlan0],
                check=True,
                capture_output=True,
                text=True,
            )
            return result.stdout

    def test_ambiguous_capture_stays_unknown(self):
        output = self.report(
            dmesg="vqmmc_sdio: 1800 mV\n",
            usb=(
                "Wi-Fi is disabled\nWi-Fi AP is disabled\n"
                "[Feature] Hardware(not supported), HW Variant(3)\n"
                "Latest scan results:\n\n"
            ),
        )
        self.assertIn("module status: unknown", output)
        self.assertNotIn("module status: not detected", output)
        self.assertNotIn("module status: present/working", output)
        self.assertIn("current Wi-Fi: disabled", output)
        self.assertIn("current AP: disabled", output)
        self.assertIn("pairing request: not captured", output)

    def test_working_dhd_signature_is_positive_without_copying_mac(self):
        output = self.report(
            dmesg=(
                "mmc1: new ultra high speed DDR50 SDIO card at address 0001\n"
                "F1 signature OK, socitype:0x1 chip:0x4359\n"
                "Firmware up: op_mode=0x0005, MAC=cc:88:26:b8:d4:bf\n"
                "Register interface [wlan0]  MAC=cc:88:26:b8:d4:bf\n"
            )
        )
        self.assertIn("module status: present/working", output)
        self.assertIn("22-dmesg.txt: Firmware up", output)
        self.assertNotIn("cc:88:26:b8:d4:bf", output)

    def test_explicit_dhd_failure_is_not_detected_not_physical_absence(self):
        output = self.report(
            dmesg="failed to power up DHD generic adapter, max retry reached\n"
        )
        self.assertIn("module status: not detected", output)
        self.assertIn("no responding built-in module detected", output)
        self.assertIn("not proof of physical absence", output)

    def test_no_evidence_is_unknown(self):
        output = self.report()
        self.assertIn("module status: unknown", output)
        self.assertIn("current Wi-Fi: unknown", output)
        self.assertIn("current AP: unknown", output)
        self.assertIn("pairing request: not captured", output)
        self.assertIn("pairing AP result: unknown", output)

    def test_pairing_is_independent_and_redacted(self):
        output = self.report(
            logcat=(
                "D/AAProjection: WirelessExplorer : connectWireless name=SecretPhone\n"
                "D/AAProjection: WirelessExplorer : Sent WifiVersionRequest\n"
                "D/AAProjection: WirelessExplorer : [HU >> MD] Sent start request\n"
                "W/AAProjection: WirelessExplorer : WifiStartResponse status = STATUS_SUCCESS\n"
                "D/AAProjection: WirelessExplorer : isWifiApEnable = true, mode = 2\n"
                "I/PhoneProjection: APMode.UNKNOWN onWiFiConnectivityAP WifiHW hostapd\n"
                "ssid=SecretNetwork password=SecretPass MAC=001122334455 serial=SecretSerial\n"
            )
        )
        self.assertIn("module status: unknown", output)
        self.assertIn("pairing request: captured", output)
        self.assertIn("pairing start response: success", output)
        self.assertIn("pairing AP result: enabled reported", output)
        for marker in (
            "WirelessExplorer", "WifiStartResponse", "WifiVersionRequest",
            "isWifiApEnable", "APMode", "onWiFiConnectivityAP", "WifiHW", "hostapd",
        ):
            self.assertIn(marker + ": captured", output)
        for secret in ("SecretPhone", "SecretNetwork", "SecretPass", "001122334455", "SecretSerial"):
            self.assertNotIn(secret, output)

    def test_builtin_interface_is_positive_even_with_external_rtwlan(self):
        output = self.report(dmesg="rtwlan0: firmware loaded\n", wlan0="present")
        self.assertIn("module status: present/working", output)
        self.assertIn("  - built-in wlan0 interface present\n", output)
        self.assertIn("external rtwlan* evidence: captured", output)
        external_only = self.report(dmesg="rtwlan0: firmware loaded\n", wlan0="absent")
        self.assertIn("module status: unknown", external_only)
        self.assertIn("external rtwlan* evidence: captured", external_only)


if __name__ == "__main__":
    unittest.main()

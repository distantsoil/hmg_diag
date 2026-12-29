import os
import re
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = (ROOT / "NEMESIS.sh").read_text(encoding="utf-8")
REPORT = re.search(r"(?ms)^# BEGIN livepatch report$.*?^# END livepatch report$", SCRIPT)
HARNESS = r'''
PATH=/usr/bin:/bin
fixture=$1
md5() {
    case "$1" in
        "$fixture"/system/lib/libCarPlayCore.so|"$fixture"/system/lib/libCarPlayUtils.so) ;;
        *) echo "$1" >> unexpected; return 1 ;;
    esac
    IFS= read -r digest < "$1"
    status=$?
    echo "$digest  $1"
    return "$status"
}
if [ "$2" = missing ]; then
    unset -f md5
    dd_path=$(command -v dd)
    dd() { "$dd_path" "$@"; }
    PATH=.
fi
probe='left|middle|right'
echo "${probe%%|*}/${probe#*|}"
''' + REPORT.group(0) + '''
livepatch_report "$1" 2>&1
'''

if os.name == "nt":
    git = Path(shutil.which("git") or r"C:\Program Files\Git\cmd\git.exe")
    git_root = git.parents[1]
    if git_root.name.lower() in ("mingw64", "mingw32"):
        git_root = git_root.parent
    SHELLS = [git_root / "bin/bash.exe"]
else:
    SHELLS = ["sh"]
    if shutil.which("mksh"):
        SHELLS.append("mksh")

CORE = "/system/lib/libCarPlayCore.so"
UTILS = "/system/lib/libCarPlayUtils.so"
LAUNCHER = "/system/app/Launcher_WP3.odex"
DIPO = "/system/app/HKMC_DiPO.odex"
TABLE = "/data/nemesis/livepatch/table"
WORK = "/data/nemesis/livepatch/work/homeroute"
QUEUE = "/data/nemesis/queue"
STOCK, OUTPUT = "a" * 32, "0123456789abcdef" * 2
JOB = "action=install\nid=homeroute\nname=PRIVATE\nzip=PRIVATE\nstate=failed\nrc=26\n"
FAILED = "homeroute job=00000007 action=install state=failed rc=26"
NO_REASON = "libCarPlayCore.so: patching failed, see livepatch-homeroute.log\n"
REFUSED = (
    "libCarPlayCore.so: patching failed: HomeRoute: unsupported CarPlay receiver (core); "
    "install refused. Report the full head-unit Software Version and CarPlay/AA package version.\n"
)


class LivePatchReportTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name) / "fixture root"
        self.root.mkdir()

    def put(self, path, content, link=False):
        target = self.root / path.lstrip("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        source = self.root / target.name if link else target
        source.write_bytes(content.encode())
        if link:
            try:
                target.symlink_to(source)
            except (NotImplementedError, OSError) as error:
                self.skipTest("symlink fixtures unsupported: %s" % error)

    def assertReport(self, *records, core="unavailable", utils="unavailable",
                     job="homeroute job=unavailable", tool="present"):
        for shell in SHELLS:
            with self.subTest(shell=shell):
                result = subprocess.run(
                    [shell, "-c", HARNESS, "report", self.root.name, tool],
                    cwd=self.root.parent, capture_output=True, text=True, timeout=10,
                )
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertFalse((self.root.parent / "unexpected").exists(), "unexpected md5 input")
                probe, *lines = result.stdout.splitlines()
                mode = "literal" if probe == "left/middle|right" else "pattern"
                if shell == "mksh":
                    # In mksh the unquoted pipe separates alternatives, including an empty one.
                    self.assertEqual(probe, "/left|middle|right")
                self.assertCountEqual(lines, [
                    f"pipe-trim={mode}", f"libCarPlayCore.so visible={core}",
                    f"libCarPlayUtils.so visible={utils}", job, *records,
                ])

    def test_failed_install_exposes_only_fixed_targets_and_safe_fields(self):
        self.put(CORE, OUTPUT + "\n")
        self.put(UTILS, STOCK + "\n")
        self.put(TABLE, f"{CORE} /PRIVATE {STOCK} {OUTPUT} PRIVATE\n"
                        f"{UTILS} /PRIVATE {OUTPUT} {STOCK}\n"
                        f"/other/libCarPlayCore.so /PRIVATE {STOCK} {OUTPUT}\n")
        self.put(f"{WORK}/pkg/entries", "[livepatch]\nid=homeroute\nseq=7\nversion=1.0.5\nname=PRIVATE\n")
        self.put(f"{WORK}/plan", f"{LAUNCHER}\tPRIVATE\t-\tfailed\t1\t0\t\t\tPRIVATE\n"
                                 f"{DIPO}\t-\told\tdone\t1\t0\t\t\tPRIVATE\n"
                                 f"/other/HKMC_DiPO.odex\t-\t-\tfailed\t1\t0\t\t\tPRIVATE\n")
        self.put(f"{QUEUE}/00000007.job", JOB)
        self.put(f"{QUEUE}/00000007.out", "PRIVATE\n" + NO_REASON + "PRIVATE\n")
        self.put(f"{QUEUE}/00000008.job", JOB.replace("homeroute", "homeroute.other"))
        self.put(f"{QUEUE}/00000008.out", REFUSED)
        self.assertReport(
            f"libCarPlayCore.so stock={STOCK} output={OUTPUT}",
            f"libCarPlayUtils.so stock={OUTPUT} output={STOCK}",
            "Launcher_WP3.odex plan=failed", "HKMC_DiPO.odex plan=done",
            "homeroute version=1.0.5", "homeroute failure=core-no-reason",
            core=OUTPUT, utils=STOCK, job=FAILED,
        )

    def test_explicit_refusal_is_not_a_generic_core_failure(self):
        self.put(f"{QUEUE}/00000007.job", JOB)
        self.put(f"{QUEUE}/00000007.out", "PRIVATE\n" + REFUSED + "PRIVATE\n")
        self.assertReport("homeroute failure=receiver-refused", job=FAILED)

    def test_other_errors_are_classified_without_copying_output(self):
        self.put(f"{QUEUE}/00000007.job", JOB)
        for message, reason in (
            ("libCarPlayUtils.so: patching failed, see livepatch-homeroute.log", "utils-no-reason"),
            ("libCarPlayCore.so: patching failed: HomeRoute: output validation failed", "output-validation"),
            ("Launcher_WP3: porting failed, see livepatch-homeroute.log", "launcher-port"),
            ("HKMC_DiPO: porting failed, see livepatch-homeroute.log", "dipo-port"),
        ):
            with self.subTest(reason=reason):
                self.put(f"{QUEUE}/00000007.out", f"PRIVATE\n{message}\n")
                self.assertReport(f"homeroute failure={reason}", job=FAILED)
        self.put(f"{QUEUE}/00000007.out", "libCarPlayCore.so: patching failed: PRIVATE\n")
        self.assertReport(job=FAILED)

    def test_queued_job_does_not_report_stale_failure(self):
        self.put(f"{QUEUE}/00000007.job", JOB.replace("failed", "queued").replace("rc=26", "rc=0"))
        self.put(f"{QUEUE}/00000007.out", REFUSED)
        self.assertReport(job="homeroute job=00000007 action=install state=queued rc=0")

    def test_after_discard_table_does_not_imply_attempted_version_or_failure(self):
        self.put(TABLE, f"{DIPO} /PRIVATE {STOCK} {OUTPUT}\n")
        self.assertReport(f"HKMC_DiPO.odex stock={STOCK} output={OUTPUT}")

    def test_malformed_values_and_unmatched_output_are_ignored(self):
        self.put(CORE, STOCK.upper() + "\n")
        self.put(UTILS, OUTPUT)  # Fake md5 emits a plausible digest but exits nonzero without LF.
        self.put(TABLE, f"{CORE} /PRIVATE {STOCK}0 {OUTPUT}\n{DIPO} /PRIVATE {STOCK} PRIVATE\n")
        self.put(f"{WORK}/pkg/entries", "[livepatch]\nid=homeroute\nseq=7\nversion=1..5\nname=PRIVATE\n")
        self.put(f"{WORK}/plan", f"{CORE}\t-\t-\tfailed-PRIVATE\t1\t0\t\t\tPRIVATE\n"
                                 f"{CORE}\tfailed\n")
        self.put(f"{QUEUE}/00000007.job", JOB.replace("rc=26", "rc=26PRIVATE"))
        self.put(f"{QUEUE}/0000000x.job", JOB)
        self.put(f"{QUEUE}/00000008.out", REFUSED)
        self.assertReport()

    def test_incomplete_failure_at_read_limit_does_not_become_a_diagnosis(self):
        self.put(f"{QUEUE}/00000007.job", JOB)
        self.put(f"{QUEUE}/00000007.out", "x" * (65536 - len(NO_REASON)) + "\n" + NO_REASON)
        self.assertReport(job=FAILED)

    def test_missing_md5_does_not_hide_job(self):
        self.put(CORE, OUTPUT + "\n")
        self.put(f"{QUEUE}/00000007.job", JOB)
        self.assertReport(job=FAILED, tool="missing")

    def test_visible_library_links_are_followed_but_metadata_links_are_not(self):
        self.put(CORE, STOCK + "\n", link=True)
        self.put(TABLE, f"{CORE} /PRIVATE {STOCK} {OUTPUT}\n", link=True)
        self.put(f"{WORK}/pkg/entries", "[livepatch]\nid=homeroute\nseq=7\nversion=1.0.5\n", link=True)
        self.put(f"{WORK}/plan", f"{CORE}\t-\t-\tfailed\t1\t0\t\t\tPRIVATE\n", link=True)
        self.put(f"{QUEUE}/00000007.job", JOB)
        self.put(f"{QUEUE}/00000007.out", REFUSED, link=True)
        self.put(f"{QUEUE}/00000008.job", JOB, link=True)
        self.assertReport(core=STOCK, job=FAILED)


if __name__ == "__main__":
    unittest.main()

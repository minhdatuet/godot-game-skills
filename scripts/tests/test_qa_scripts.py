"""Offline tests for the Godot QA scripts, using a fake `godot` executable."""

import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import textwrap
import unittest

ROOT = Path(__file__).resolve().parents[2]
QA = ROOT / "skills/godot-qa-release/scripts"
CHECK = ROOT / "skills/godot-game-director/scripts/check_evidence.py"

FAKE_GODOT = textwrap.dedent(
    '''\
    #!/usr/bin/env python3
    """Fake godot: understands just enough of the CLI for the QA scripts."""
    import json, sys
    from pathlib import Path

    argv = sys.argv[1:]
    if "--version" in argv:
        print("4.4.1.stable.fake")
        sys.exit(0)
    user = argv[argv.index("--") + 1:] if "--" in argv else []
    opts = {a[2:].split("=", 1)[0]: (a.split("=", 1)[1] if "=" in a else "true") for a in user if a.startswith("--")}
    mode = opts.get("FAKE_MODE", "")
    import os
    fake = os.environ.get("FAKE_GODOT_MODE", "ok")
    if "--write-movie" in argv:
        Path(argv[argv.index("--write-movie") + 1]).write_bytes(b"AVI fixture" * 400)
        sys.exit(0)
    if "-s" in argv:
        out = Path(opts["out"])
        out.parent.mkdir(parents=True, exist_ok=True)
        passed = fake != "bot-fail"
        out.write_text(json.dumps({"framesAdvanced": 600, "distanceTravelled": 50.0, "scoreBefore": 0,
                                   "scoreAfter": 3 if passed else 0, "stepOfFirstScore": 120,
                                   "softlockWindows": 0, "passed": passed,
                                   "failures": [] if passed else ["the sweep never scored"]}))
        sys.exit(0 if passed else 1)
    if "--check-only" in argv:
        if fake == "parse-error":
            print("SCRIPT ERROR: Parse Error: Unexpected identifier")
        sys.exit(0)
    if "--import" in argv or "--quit-after" in argv:
        if fake == "engine-error":
            print("ERROR: Cannot open file 'res://missing.tscn'.")
        sys.exit(0)
    if "evidence-out" in opts:
        out = Path(opts["evidence-out"])
        out.parent.mkdir(parents=True, exist_ok=True)
        if fake == "no-report":
            sys.exit(3)
        out.with_suffix(".png").write_bytes(b"png fixture" * 200)
        state = opts.get("evidence-state")
        report = {"runId": opts.get("evidence-run-id"), "mode": opts.get("evidence-mode"), "state": state,
                  "requestedState": state, "appliedState": state if fake != "wrong-state" else "other",
                  "screenshotPath": str(out.with_suffix(".png")),
                  "result": {"ok": fake != "blank", "metrics": {"colorEntropyBits": 5.1, "dominantColorShare": 0.3,
                             "edgeDensity": 0.08, "luminance": {"mean": 90.0, "contrast": 140.0}},
                             "renderBudget": [{"metric": "draw_calls", "value": 10.0, "budget": 300.0, "over": False}]},
                  "gpu": {"adapter": "Fake GPU", "softwareRendered": False},
                  "consoleErrors": [], "pageErrors": []}
        out.write_text(json.dumps(report))
        if fake == "script-error":
            print("SCRIPT ERROR: Invalid access to property 'x' on a base object of type 'null instance'.")
        sys.exit(0)
    sys.exit(0)
    '''
)


class QaScriptTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="godot-qa-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.project = self.root / "game"
        self.project.mkdir()
        (self.project / "project.godot").write_text('config_version=5\n[application]\nconfig/features=PackedStringArray("4.4")\n')
        (self.project / "src").mkdir()
        (self.project / "src/a.gd").write_text("extends Node\n")
        self.fake = self.root / "fake-godot"
        self.fake.write_text(FAKE_GODOT)
        self.fake.chmod(self.fake.stat().st_mode | stat.S_IEXEC)

    def run_script(self, script, *args, mode="ok", env_extra=None):
        env = {**os.environ, "FAKE_GODOT_MODE": mode, "DISPLAY": ":99", **(env_extra or {})}
        return subprocess.run([sys.executable, "-B", str(QA / script), *args], cwd=self.root,
                              text=True, capture_output=True, env=env)

    def write_manifest(self, captures, run_id="pass-1"):
        manifest = self.project / "artifacts/evidence.json"
        manifest.parent.mkdir(exist_ok=True)
        manifest.write_text(json.dumps({"version": 1, "runId": run_id, "captures": captures}))
        return manifest

    def captures(self):
        return [
            {"mode": "desktop", "state": "active-play", "report": "artifacts/pass-1/desktop-active-play.json"},
            {"mode": "mobile", "state": "active-play", "report": "artifacts/pass-1/mobile-active-play.json"},
        ]

    def test_manifest_capture_then_checker_passes(self):
        self.write_manifest(self.captures())
        process = self.run_script("run_godot_evidence.py", str(self.project), "--manifest",
                                  "artifacts/evidence.json", "--seed", "42", "--godot", str(self.fake))
        self.assertEqual(0, process.returncode, process.stdout + process.stderr)
        self.assertEqual(2, process.stdout.count("PASS"))
        checked = subprocess.run([sys.executable, "-B", str(CHECK), str(self.project), "--manifest",
                                  "artifacts/evidence.json"], text=True, capture_output=True)
        self.assertEqual(0, checked.returncode, checked.stdout + checked.stderr)
        report = json.loads((self.project / "artifacts/pass-1/mobile-active-play.json").read_text())
        self.assertEqual("pass-1", report["runId"])
        self.assertEqual("artifacts/pass-1/mobile-active-play.png", report["screenshotPath"])

    def test_script_error_fails_capture_and_checker(self):
        self.write_manifest(self.captures()[:1])
        process = self.run_script("run_godot_evidence.py", str(self.project), "--manifest",
                                  "artifacts/evidence.json", "--godot", str(self.fake), mode="script-error")
        self.assertEqual(1, process.returncode)
        self.assertIn("FAIL desktop/active-play", process.stdout)
        checked = subprocess.run([sys.executable, "-B", str(CHECK), str(self.project), "--manifest",
                                  "artifacts/evidence.json"], text=True, capture_output=True)
        self.assertNotEqual(0, checked.returncode)

    def test_blank_and_missing_report_fail(self):
        self.write_manifest(self.captures()[:1])
        for mode in ("blank", "no-report"):
            with self.subTest(mode=mode):
                process = self.run_script("run_godot_evidence.py", str(self.project), "--manifest",
                                          "artifacts/evidence.json", "--godot", str(self.fake), mode=mode)
                self.assertEqual(1, process.returncode, process.stdout)

    def test_stale_report_is_not_reused(self):
        manifest = self.write_manifest(self.captures()[:1])
        stale = self.project / "artifacts/pass-1/desktop-active-play.json"
        stale.parent.mkdir(parents=True)
        stale.write_text(json.dumps({"runId": "old", "result": {"ok": True}}))
        process = self.run_script("run_godot_evidence.py", str(self.project), "--manifest", str(manifest),
                                  "--godot", str(self.fake), mode="no-report")
        self.assertEqual(1, process.returncode)
        self.assertNotEqual("old", json.loads(stale.read_text())["runId"])

    def test_invalid_manifest_and_missing_binary_are_usage_errors(self):
        bad = self.project / "artifacts/evidence.json"
        bad.parent.mkdir()
        bad.write_text(json.dumps({"version": 1, "runId": "x", "captures": [{}]}))
        process = self.run_script("run_godot_evidence.py", str(self.project), "--manifest", str(bad),
                                  "--godot", str(self.fake))
        self.assertNotEqual(0, process.returncode)
        missing = self.run_script("run_godot_evidence.py", str(self.project), "--state", "active-play",
                                  "--godot", str(self.root / "nope"))
        self.assertEqual(2, missing.returncode)
        self.assertIn("not found", missing.stderr.lower())

    def test_motion_capture_writes_clip(self):
        out = self.project / "artifacts/pass-1/motion.avi"
        process = self.run_script("run_godot_evidence.py", str(self.project), "--motion", "--state",
                                  "active-play", "--out", str(out), "--godot", str(self.fake))
        self.assertEqual(0, process.returncode, process.stdout + process.stderr)
        self.assertTrue(out.is_file())

    def test_bot_playtest_pass_and_fail(self):
        ok = self.run_script("run_bot_playtest.py", str(self.project), "--godot", str(self.fake))
        self.assertEqual(0, ok.returncode, ok.stdout + ok.stderr)
        self.assertIn("PASS bot playtest", ok.stdout)
        bad = self.run_script("run_bot_playtest.py", str(self.project), "--godot", str(self.fake), mode="bot-fail")
        self.assertEqual(1, bad.returncode)
        self.assertIn("never scored", bad.stdout)

    def test_check_project_reports_parse_and_engine_errors(self):
        ok = self.run_script("check_project.py", str(self.project), "--godot", str(self.fake))
        self.assertEqual(0, ok.returncode, ok.stdout + ok.stderr)
        parse = self.run_script("check_project.py", str(self.project), "--godot", str(self.fake), mode="parse-error")
        self.assertEqual(1, parse.returncode)
        self.assertIn("FAIL parse", parse.stdout)
        engine = self.run_script("check_project.py", str(self.project), "--godot", str(self.fake), mode="engine-error")
        self.assertEqual(1, engine.returncode)
        ignored = self.run_script("check_project.py", str(self.project), "--godot", str(self.fake),
                                  "--ignore-error", "missing.tscn", mode="engine-error")
        self.assertEqual(0, ignored.returncode, ignored.stdout)

    def test_not_a_project_is_a_usage_error(self):
        process = self.run_script("check_project.py", str(self.root), "--godot", str(self.fake))
        self.assertEqual(2, process.returncode)


if __name__ == "__main__":
    unittest.main()

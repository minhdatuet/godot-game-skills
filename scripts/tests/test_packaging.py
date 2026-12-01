"""Installed resources work without repository-root helpers or configuration."""

from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SKILLS = ROOT / "skills"
NAMES = {
    "godot-game-director",
    "godot-gameplay-systems",
    "godot-aaa-graphics-builder",
    "godot-aaa-vfx-builder",
    "godot-game-ui-designer",
    "godot-debug-profiler",
    "godot-qa-release",
    "godot-3d-generator",
    "godot-image-generator",
    "godot-audio-generator",
}
NOISE = {".DS_Store", "__pycache__", ".godot", "node_modules", "artifacts"}


class PackagingTests(unittest.TestCase):
    def test_ten_skill_package_and_required_resources(self):
        self.assertEqual(NAMES, {entry.parent.name for entry in SKILLS.glob("*/SKILL.md")})
        for name in sorted(NAMES):
            with self.subTest(openai_yaml=name):
                self.assertTrue((SKILLS / name / "agents/openai.yaml").is_file())
        for relative in (
            "godot-gameplay-systems/assets/godot-3d-game/project.godot",
            "godot-gameplay-systems/assets/godot-3d-game/scenes/main.tscn",
            "godot-gameplay-systems/assets/godot-3d-game/src/core/test_hooks.gd",
            "godot-gameplay-systems/assets/godot-3d-game/src/core/evidence_runner.gd",
            "godot-gameplay-systems/assets/godot-3d-game/tests/bot_playtest.gd",
            "godot-gameplay-systems/scripts/create_godot_game.py",
            "godot-3d-generator/references/blender-mcp.md",
            "godot-aaa-vfx-builder/references/vfx-architecture.md",
            "godot-aaa-vfx-builder/references/vfx-shaders-and-textures.md",
            "godot-aaa-vfx-builder/references/vfx-geometry-and-motion.md",
            "godot-aaa-vfx-builder/assets/vfx-kit/vfx_timeline.gd",
            "godot-aaa-vfx-builder/assets/vfx-kit/shaders/vfx_energy.gdshader",
            "godot-aaa-vfx-builder/assets/vfx-kit/shaders/impact_post.gdshader",
            "godot-aaa-graphics-builder/assets/scorecard-anchors/scene-1.jpg",
            "godot-qa-release/scripts/run_godot_evidence.py",
            "godot-qa-release/scripts/run_bot_playtest.py",
            "godot-qa-release/scripts/check_project.py",
            "godot-game-director/references/asset-recovery.md",
            "godot-game-director/references/evidence-manifest.md",
            "godot-game-director/references/workflow-evaluations.md",
        ):
            with self.subTest(path=relative):
                self.assertTrue((SKILLS / relative).is_file())

    def test_no_generated_noise_in_package(self):
        self.assertEqual([], [str(path.relative_to(SKILLS)) for path in SKILLS.rglob("*") if path.name in NOISE])

    def test_no_threejs_leftovers_in_skill_text(self):
        pattern = re.compile(r"three\.js|threejs|\bvite\b|webgl|npm run|requestanimationframe", re.IGNORECASE)
        offenders = []
        for path in SKILLS.rglob("*"):
            if not path.is_file() or path.suffix not in {".md", ".py", ".sh", ".yaml", ".gd", ".gdshader"}:
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                if pattern.search(line) and "retire" not in line.lower():
                    offenders.append(f"{path.relative_to(SKILLS)}:{number}: {line.strip()[:100]}")
        self.assertEqual([], offenders)

    def test_repo_skill_validator_passes(self):
        process = subprocess.run(
            [sys.executable, "-B", str(ROOT / "scripts/validate_skills.py"), str(SKILLS)],
            cwd=ROOT, text=True, capture_output=True,
        )
        self.assertEqual(0, process.returncode, process.stdout + process.stderr)
        for name in sorted(NAMES):
            self.assertIn(f"OK   {name}", process.stdout)

    def test_installed_scaffold_creator_is_self_contained(self):
        with tempfile.TemporaryDirectory(prefix="godot-package-") as directory:
            temp = Path(directory)
            installed = temp / "installed/godot-gameplay-systems"
            shutil.copytree(SKILLS / installed.name, installed)
            game = temp / "my cool-game"
            process = subprocess.run(
                [sys.executable, "-B", str(installed / "scripts/create_godot_game.py"), str(game)],
                cwd=temp, text=True, capture_output=True,
            )
            self.assertEqual(0, process.returncode, process.stdout + process.stderr)
            project = (game / "project.godot").read_text()
            self.assertIn('config/name="My Cool Game"', project)
            for relative in ("scenes/main.tscn", "src/game/game.gd", "src/core/test_hooks.gd", "tests/bot_playtest.gd"):
                self.assertTrue((game / relative).is_file(), relative)
            again = subprocess.run(
                [sys.executable, "-B", str(installed / "scripts/create_godot_game.py"), str(game)],
                cwd=temp, text=True, capture_output=True,
            )
            self.assertNotEqual(0, again.returncode)  # refuses a non-empty target without --force

    def test_installed_helper_clis_do_not_need_repo_root(self):
        with tempfile.TemporaryDirectory(prefix="godot-cli-") as directory:
            temp = Path(directory)
            for name, relative in (
                ("godot-game-director", "scripts/check_evidence.py"),
                ("godot-3d-generator", "scripts/godot_3d_asset.py"),
                ("godot-audio-generator", "scripts/godot_audio_asset.py"),
                ("godot-image-generator", "scripts/generate_image.py"),
                ("godot-qa-release", "scripts/run_godot_evidence.py"),
                ("godot-qa-release", "scripts/run_bot_playtest.py"),
                ("godot-qa-release", "scripts/check_project.py"),
            ):
                with self.subTest(skill=name, script=relative):
                    installed = temp / f"{name}-{Path(relative).stem}"
                    shutil.copytree(SKILLS / name, installed)
                    process = subprocess.run(
                        [sys.executable, str(installed / relative), "--help"],
                        cwd=temp, text=True, capture_output=True,
                    )
                    self.assertEqual(0, process.returncode, process.stdout + process.stderr)
                    self.assertIn("usage", process.stdout.lower())


class GdscriptStaticChecks(unittest.TestCase):
    """Cheap structural checks; they do NOT replace running Godot (see README)."""

    def gd_files(self):
        return sorted(SKILLS.rglob("*.gd"))

    def test_tabs_only_indentation_and_balanced_brackets(self):
        for path in self.gd_files():
            with self.subTest(path=path.relative_to(SKILLS)):
                depth = {"(": 0, "[": 0, "{": 0}
                pairs = {")": "(", "]": "[", "}": "{"}
                for number, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    indent = raw[: len(raw) - len(raw.lstrip())]
                    self.assertNotIn(" ", indent, f"{path.name}:{number} indents with spaces")
                    line = re.sub(r'"(?:[^"\\]|\\.)*"', '""', raw).split("#")[0]
                    for char in line:
                        if char in depth:
                            depth[char] += 1
                        elif char in pairs:
                            depth[pairs[char]] -= 1
                self.assertEqual({"(": 0, "[": 0, "{": 0}, depth)

    def test_autoload_scripts_exist_and_scaffold_scripts_are_typed(self):
        project = SKILLS / "godot-gameplay-systems/assets/godot-3d-game"
        text = (project / "project.godot").read_text()
        for res in re.findall(r'="\*res://([^"]+)"', text):
            self.assertTrue((project / res).is_file(), res)
        for path in (project / "src").rglob("*.gd"):
            source = path.read_text()
            code = "\n".join(line.split("#")[0] for line in source.splitlines())
            self.assertNotIn("randf()", code.replace("rng.randf()", "").replace("_rng.randf()", ""),
                             f"{path.name} uses the global RNG")
            for match in re.finditer(r"^func \w+\([^)]*\)\s*:\s*$", source, re.MULTILINE):
                self.fail(f"{path.name}: function without return type: {match.group(0)}")


if __name__ == "__main__":
    unittest.main()

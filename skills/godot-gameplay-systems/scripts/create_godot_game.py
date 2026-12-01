#!/usr/bin/env python3
"""Create a Godot 4 game project from the packaged skill scaffold."""

from __future__ import annotations

import argparse
import re
import shutil
import sys
from pathlib import Path


EXCLUDE_DIRS = {".godot", ".import", "artifacts", "build", "export", "exports", "__pycache__"}
EXCLUDE_FILES = {".DS_Store"}


def skill_dir() -> Path:
    return Path(__file__).resolve().parents[1]


def scaffold_dir() -> Path:
    return skill_dir() / "assets" / "godot-3d-game"


def display_name(target: Path) -> str:
    words = re.sub(r"[^A-Za-z0-9]+", " ", target.resolve().name).strip()
    return words.title() if words else "Godot Game"


def ignore(_directory: str, names: list[str]) -> set[str]:
    return {name for name in names if name in EXCLUDE_DIRS or name in EXCLUDE_FILES}


def rewrite_project_name(project_file: Path, name: str) -> None:
    if not project_file.exists():
        return
    text = project_file.read_text(encoding="utf-8")
    escaped = name.replace("\\", "\\\\").replace('"', '\\"')
    text, count = re.subn(r'^config/name=".*"$', f'config/name="{escaped}"', text, count=1, flags=re.MULTILINE)
    if count:
        project_file.write_text(text, encoding="utf-8")


def create_game(target: Path, force: bool) -> None:
    source = scaffold_dir()
    if not source.is_dir():
        raise SystemExit(f"Scaffold not found: {source}")

    if target.exists() and any(target.iterdir()) and not force:
        raise SystemExit(f"Target is not empty: {target}\nUse --force to copy into it anyway.")

    target.mkdir(parents=True, exist_ok=True)
    shutil.copytree(source, target, dirs_exist_ok=True, ignore=ignore)
    rewrite_project_name(target / "project.godot", display_name(target))

    print(f"Created Godot game scaffold at {target.resolve()}")
    print(f"Next: godot --path {target} --import && godot --path {target}")


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description="Create a Godot 4 (GDScript) game scaffold.")
    parser.add_argument("target", help="Target directory to create or populate.")
    parser.add_argument("--force", action="store_true", help="Copy into a non-empty target directory.")
    args = parser.parse_args(argv)

    create_game(Path(args.target), args.force)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

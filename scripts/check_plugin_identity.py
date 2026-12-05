#!/usr/bin/env python3
"""Check that every Decky plugin declares the canonical monorepo identity.

DeckyHub matches an installed plugin to its listing by the `repository` field
in the `package.json` packed inside the release ZIP. A stale or missing field
means it cannot verify the installed copy or offer updates.

Run without arguments to check the source tree, or pass release ZIP paths to
check what a release would actually publish:

    python3 scripts/check_plugin_identity.py
    python3 scripts/check_plugin_identity.py out/Plugin.zip
"""

from __future__ import annotations

import json
import re
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CANONICAL_REPO = "dragonk/rog-xbox-ally-x-steamos"
SKIP_PARTS = {".git", "node_modules", "dist", "build", "out", "__pycache__"}

REPO_RE = re.compile(
    r"(?:(?:git\+)?https://github\.com/|git@github\.com:|github:)"
    r"([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?$",
    re.IGNORECASE,
)


def normalize_repo(value: object) -> str | None:
    if isinstance(value, dict):
        value = value.get("url")
    if not isinstance(value, str):
        return None
    match = REPO_RE.fullmatch(value)
    repo = match.group(1) if match else value.removesuffix(".git")
    return repo.casefold() if re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", repo) else None


def check_manifest(package: dict, expected_directory: str | None = None) -> list[str]:
    errors: list[str] = []
    repository = package.get("repository")
    repo = normalize_repo(repository)
    if repo is None:
        errors.append(
            'missing or invalid "repository" (expected '
            '"git+https://github.com/Dragonk/rog-xbox-ally-x-steamos.git")'
        )
    elif repo != CANONICAL_REPO:
        errors.append(f'"repository" points at {repo!r}, not {CANONICAL_REPO!r}')
    elif expected_directory is not None:
        directory = repository.get("directory") if isinstance(repository, dict) else None
        if directory != expected_directory:
            errors.append(
                f'"repository.directory" is {directory!r}, expected {expected_directory!r}'
            )
    return errors


def source_plugins() -> list[Path]:
    found = []
    for path in sorted(ROOT.glob("**/plugin.json")):
        relative = path.relative_to(ROOT)
        if SKIP_PARTS.intersection(relative.parts):
            continue
        found.append(path)
    return found


def check_source() -> list[str]:
    errors: list[str] = []
    plugins = source_plugins()
    if not plugins:
        errors.append("no plugin.json found")
    for plugin_json in plugins:
        plugin_dir = plugin_json.parent
        relative = plugin_dir.relative_to(ROOT).as_posix()
        package_path = plugin_dir / "package.json"
        if not package_path.is_file():
            errors.append(f"{relative}: package.json is missing")
            continue
        try:
            package = json.loads(package_path.read_text(encoding="utf-8"))
        except json.JSONDecodeError as error:
            errors.append(f"{relative}: package.json is not valid JSON ({error})")
            continue
        for problem in check_manifest(package, relative):
            errors.append(f"{relative}: {problem}")
    return errors


def plugin_files(archive: zipfile.ZipFile) -> tuple[dict | None, dict | None]:
    names = set(archive.namelist())
    for package_name in ("package.json", *(name for name in names if name.count("/") == 1 and name.endswith("/package.json"))):
        if package_name in names:
            package = json.loads(archive.read(package_name))
            folder = package_name.rsplit("/", 1)[0] + "/" if "/" in package_name else ""
            manifest_name = folder + "plugin.json"
            manifest = json.loads(archive.read(manifest_name)) if manifest_name in names else None
            return package, manifest
    return None, None


def check_zip(path: Path) -> list[str]:
    errors: list[str] = []
    try:
        with zipfile.ZipFile(path) as archive:
            package, manifest = plugin_files(archive)
    except (OSError, zipfile.BadZipFile, json.JSONDecodeError) as error:
        return [f"{path}: cannot read plugin ZIP ({error})"]
    if manifest is None:
        errors.append(f"{path}: no plugin.json at the top of the ZIP or inside one folder")
    if package is None:
        errors.append(f"{path}: no package.json in the ZIP")
        return errors
    for problem in check_manifest(package):
        errors.append(f"{path}: {problem}")
    return errors


def main(argv: list[str]) -> int:
    paths = [Path(arg) for arg in argv]
    errors = check_source() if not paths else [error for path in paths for error in check_zip(path)]
    for error in errors:
        print(f"ERROR {error}")
    if errors:
        return 1
    checked = "source tree" if not paths else ", ".join(str(path) for path in paths)
    print(f"Decky plugin identity OK: {checked} -> {CANONICAL_REPO}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

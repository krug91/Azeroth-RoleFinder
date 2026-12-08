"""Check release metadata and the ZIP produced by the WoW packager."""

import argparse
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import tempfile
from zipfile import ZipFile


def require(condition, message):
    if not condition:
        raise SystemExit(message)


parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--archive", type=Path)
args = parser.parse_args()
root = Path("AzerothRoleFinder")
toc = root / "AzerothRoleFinder.toc"
text = toc.read_text()
metadata = dict(re.findall(r"^##\s*([^:]+):\s*(.*?)\s*$", text, re.MULTILINE))
version = metadata.get("Version", "")
require(re.fullmatch(r"\d+\.\d+\.\d+(?:-(?:alpha|beta)(?:\.\d+)?)?", version),
        "TOC Version must be a release version such as 1.0.1 or 1.0.1-beta.1")
require(metadata.get("Interface") == "16001", "Expected WoW Forever Interface 16001")
require(metadata.get("AllowLoadGameType") == "camelot", "Expected Forever game type")
ref = os.environ.get("GITHUB_REF", "")
if ref.startswith("refs/tags/"):
    require(ref == f"refs/tags/v{version}", f"Release tag must be v{version}; got {ref}")
display_versions = re.findall(r"Azeroth RoleFinder (\d+\.\d+\.\d+(?:-[\w.]+)?)", (root / "Main.lua").read_text())
require(display_versions and all(v == version for v in display_versions),
        "Main.lua chat version must match TOC Version")

required = {toc, root / "Assets/Icon-AddOns.tga", root / "Assets/Icon-Header.tga",
            root / "Assets/Icon-Players.tga", root / "Assets/Icon-Groups.tga"}
for line in text.splitlines():
    line = line.strip()
    if line and not line.startswith("#"):
        path = PurePosixPath(line.replace("\\", "/"))
        require(not path.is_absolute() and ".." not in path.parts, "Unsafe TOC file path")
        required.add(root / path)
require(all(p.is_file() for p in required), "A TOC file or required icon is missing")
print(f"Metadata OK: {version}, {len(required)} runtime files", flush=True)

if args.archive:
    with ZipFile(args.archive) as archive:
        require(archive.testzip() is None, "ZIP integrity check failed")
        members = archive.namelist()
        for name in members:
            path = PurePosixPath(name)
            require(not path.is_absolute() and ".." not in path.parts, "Unsafe ZIP path")
            require(path.parts and path.parts[0] == root.name, "ZIP must contain only AzerothRoleFinder/ at its root")
            require(not any(p.startswith(".") or p == "tests" for p in path.parts), "Development files leaked into ZIP")
        files = {name for name in members if not name.endswith("/")}
        require(len(files) == len([n for n in members if not n.endswith("/")]), "Duplicate ZIP entries")
        for path in required:
            require(path.as_posix() in files, f"Missing packaged file: {path}")
            require(archive.read(path.as_posix()) == path.read_bytes(), f"Packaged file differs from source: {path}")
        for name in files - {p.as_posix() for p in required}:
            require(re.fullmatch(r"AzerothRoleFinder/(?:CHANGELOG[^/]*|LICENSE[^/]*)", name, re.IGNORECASE),
                    f"Unexpected packaged file: {name}")
        with tempfile.TemporaryDirectory() as temp:
            archive.extractall(temp)
            subprocess.run(["lua5.1", "tests/test.lua", str(Path(temp) / root)], check=True)
    print(f"Package OK: {args.archive}", flush=True)

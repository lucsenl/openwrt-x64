#!/usr/bin/env python3
"""Resolve a path inside an extracted Linux root, including absolute symlinks."""
from collections import deque
from pathlib import Path
import sys

root = Path(sys.argv[1]).resolve(strict=True)
requested = sys.argv[2]
if not requested.startswith("/"):
    raise SystemExit("Expected absolute guest path")
pending = deque(requested.split("/"))
parts = []
links = 0
while pending:
    part = pending.popleft()
    if part in ("", "."):
        continue
    if part == "..":
        if parts:
            parts.pop()
        continue
    path = root.joinpath(*parts, part)
    if path.is_symlink():
        links += 1
        if links > 40:
            raise SystemExit("Too many symbolic links")
        dest = str(path.readlink())
        if dest.startswith("/"):
            parts.clear()
        pending.extendleft(reversed(dest.split("/")))
    else:
        parts.append(part)
if not root.joinpath(*parts).is_file():
    raise SystemExit("Resolved guest executable not found")
print("/" + "/".join(parts))

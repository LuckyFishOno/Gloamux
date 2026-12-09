#!/usr/bin/env python3
"""Fingerprint releasable source independently of commit history and ignored build files."""
import hashlib
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[2]
paths = subprocess.check_output(
    ["git", "ls-files", "--cached", "--others", "--exclude-standard", "-z"], cwd=root
).split(b"\0")
digest = hashlib.sha256()
for name in sorted(set(filter(None, paths))):
    path = root / os.fsdecode(name)
    if not path.exists() and not path.is_symlink():
        continue
    mode = b"symlink" if path.is_symlink() else (b"executable" if path.stat().st_mode & 0o111 else b"file")
    data = os.fsencode(os.readlink(path)) if path.is_symlink() else path.read_bytes()
    for value in (name, mode, hashlib.sha256(data).digest()):
        digest.update(len(value).to_bytes(8, "big"))
        digest.update(value)
print(digest.hexdigest())

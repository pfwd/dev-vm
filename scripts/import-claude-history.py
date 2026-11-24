#!/usr/bin/env python3
# Runs inside the VM. Reads a tar of a Claude Code project folder from stdin and
# files it under the VM's path. Existing files are never overwritten.
import os
import re
import sys
import tarfile

old_path, new_path = sys.argv[1:3]
encode = lambda path: re.sub(r"[^a-zA-Z0-9]", "-", path)
source, target = encode(old_path), encode(new_path)
root = os.path.expanduser("~/.claude/projects")
imported = kept = 0

with tarfile.open(fileobj=sys.stdin.buffer, mode="r|") as archive:
    for member in archive:
        parts = os.path.normpath(member.name).split(os.sep)
        if not member.isfile() or parts[0] != source or ".." in parts:
            continue
        destination = os.path.join(root, target, *parts[1:])
        if os.path.exists(destination):
            kept += 1
            continue
        data = archive.extractfile(member).read()
        if destination.endswith((".jsonl", ".md")):
            data = data.replace(old_path.encode(), new_path.encode())
        os.makedirs(os.path.dirname(destination), mode=0o700, exist_ok=True)
        fd = os.open(destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as output:
            output.write(data)
        imported += 1

print(f"Imported {imported} files, left {kept} existing files untouched.")

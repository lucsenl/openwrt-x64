#!/usr/bin/env python3
"""Compare GPT geometry with the prior verified image; never touch physical disks."""
import json
import re
import struct
import sys

def geometry(path):
    with open(path) as f:
        t = json.load(f)["partitiontable"]
    if t["label"] != "gpt":
        raise SystemExit("Expected GPT")
    parts = []
    for p in t["partitions"]:
        match = re.search(r"([0-9]+)$", p["node"])
        if not match:
            raise SystemExit("Missing partition number")
        parts.append({
            "number": int(match.group(1)),
            "start": p["start"],
            "size": p["size"],
            "type": p["type"].lower(),
        })
    return {"sector_size": t["sectorsize"], "partitions": sorted(parts, key=lambda p: p["number"])}

candidate, reference = map(geometry, sys.argv[1:3])
print("Reference:", json.dumps(reference, sort_keys=True))
print("Candidate:", json.dumps(candidate, sort_keys=True))
# Physical disk geometry independently verified by the terminal agent.
expected = {1: (512, 32768), 2: (33280, 212992), 128: (34, 478)}
actual = {p["number"]: (p["start"], p["size"]) for p in candidate["partitions"]}
if candidate["sector_size"] != 512 or actual != expected:
    raise SystemExit("Candidate does not match verified disk geometry")
if any(p["start"] + p["size"] > 246272 for p in candidate["partitions"]):
    raise SystemExit("Candidate partition overlaps the existing extroot")
if candidate != reference:
    raise SystemExit("GPT partition geometry changed; publishing blocked")
p = next(p for p in candidate["partitions"] if p["number"] == 2)
offset = p["start"] * candidate["sector_size"]
with open(sys.argv[3], "rb") as f:
    f.seek(offset)
    sb = f.read(96)
if sb[:4] != b"hsqs":
    raise SystemExit("Partition 2 is not SquashFS")
used = struct.unpack_from("<Q", sb, 40)[0]
if not 0 < used <= min(40 * 1024 * 1024, p["size"] * candidate["sector_size"]):
    raise SystemExit(f"SquashFS size {used} exceeds 40 MiB limit or partition bounds")
print(f"SquashFS bytes_used={used}; limit=41943040")
with open(sys.argv[4], "w") as f:
    json.dump({"layout": candidate, "squashfs_bytes_used": used}, f, indent=2)
    f.write("\n")

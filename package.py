"""Assemble only reviewed ODM entries from a local camera payload ZIP."""
import argparse
import os
import hashlib
from pathlib import Path
import tempfile
from zipfile import ZipFile, ZIP_DEFLATED

base = Path(__file__).resolve().parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("payload_zip", type=Path)
parser.add_argument("output", type=Path)
args = parser.parse_args()
entries = ["module.prop", "customize.sh", "post-fs-data.sh", "payload.sh",
           "META-INF/com/google/android/update-binary", "META-INF/com/google/android/updater-script"]
payload = {}
for group, count in (("core", 50), ("face", 5), ("owl", 2)):
    manifest = group + ".sha256"
    entries.append(manifest)
    rows = (base / manifest).read_text().splitlines()
    if len(rows) != count:
        raise ValueError(manifest)
    for row in rows:
        digest, size, name = row.split()
        if name in payload or not name.startswith("odm/") or ".." in Path(name).parts:
            raise ValueError(name)
        payload[name] = (digest, int(size))
with tempfile.TemporaryDirectory(dir=args.output.parent) as tmp:
    candidate = Path(tmp) / "candidate.zip"
    with ZipFile(args.payload_zip) as src, ZipFile(candidate, "w", ZIP_DEFLATED) as out:
        for entry in entries:
            out.write(base / entry, entry)
        for name, (digest, size) in payload.items():
            data = src.read(name)
            if len(data) != size or hashlib.sha256(data).hexdigest() != digest:
                raise ValueError(name)
            out.writestr(name, data)
    with ZipFile(candidate) as result:
        if result.testzip() or len(result.namelist()) != len(entries) + len(payload):
            raise ValueError("Archive integrity check failed")
    os.link(candidate, args.output)
    print(hashlib.sha256(candidate.read_bytes()).hexdigest(), args.output)

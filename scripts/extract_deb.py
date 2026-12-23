#!/usr/bin/env python3
"""Extract a Debian .deb package without dpkg/ar installed."""
import gzip
import io
import bz2
import lzma
import sys
import tarfile
import pathlib


def read_ar(data: bytes):
    if not data.startswith(b"!<arch>\n"):
        raise SystemExit("not an ar archive")
    i = 8
    while i + 60 <= len(data):
        hdr = data[i:i + 60]
        name = hdr[:16].decode("utf-8", "replace").strip().rstrip("/")
        size_field = hdr[48:58].decode("ascii", "replace").strip()
        if not size_field:
            break
        size = int(size_field)
        body_start = i + 60
        body = data[body_start:body_start + size]
        yield name, body
        i = body_start + size + (size % 2)


def decompress(name: str, blob: bytes) -> bytes:
    if name.endswith(".gz"):
        return gzip.decompress(blob)
    if name.endswith(".xz") or name.endswith(".lzma"):
        return lzma.decompress(blob)
    if name.endswith(".bz2"):
        return bz2.decompress(blob)
    if name.endswith(".tar"):
        return blob
    raise SystemExit(f"unsupported data member compression: {name}")


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: extract_deb.py <deb> <outdir>")
    src = pathlib.Path(sys.argv[1]).read_bytes()
    outdir = pathlib.Path(sys.argv[2])
    outdir.mkdir(parents=True, exist_ok=True)
    data_member = None
    for name, body in read_ar(src):
        if name.startswith("data.tar"):
            data_member = (name, body)
            break
    if not data_member:
        raise SystemExit("data.tar member not found")
    tar_bytes = decompress(*data_member)
    with tarfile.open(fileobj=io.BytesIO(tar_bytes), mode="r:") as tf:
        try:
            tf.extractall(outdir, filter="fully_trusted")
        except TypeError:
            tf.extractall(outdir)
    print(f"[extract_deb] {sys.argv[1]} -> {outdir}")


if __name__ == "__main__":
    main()

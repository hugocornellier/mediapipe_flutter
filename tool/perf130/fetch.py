#!/usr/bin/env python3
"""Fetches the pinned 1.2.3 and 1.3.0 family libraries and the test models.

Libraries are read straight out of Google's archive with HTTP range requests
(zipfile over a seekable HTTP reader), then checked against the sha256 and
size pinned in family_runtimes.dart (copied into pins.json).
Usage: fetch.py <platform: linux-x64|linux-arm64|windows-x64|windows-arm64> <outdir>
"""
import hashlib
import io
import json
import os
import sys
import time
import urllib.request
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
UA = {"User-Agent": "perf130-bench"}


def get(url, headers=None, tries=6):
    for i in range(tries):
        try:
            req = urllib.request.Request(url, headers={**UA, **(headers or {})})
            with urllib.request.urlopen(req, timeout=120) as r:
                return r.read()
        except Exception as e:  # noqa: BLE001
            if i == tries - 1:
                raise
            print(f"retry {i + 1} {url}: {e}", flush=True)
            time.sleep(2 * (i + 1))


class HttpFile(io.RawIOBase):
    BLOCK = 4 << 20

    def __init__(self, url):
        self.url = url
        req = urllib.request.Request(url, method="HEAD", headers=UA)
        with urllib.request.urlopen(req, timeout=60) as r:
            self.size = int(r.headers["Content-Length"])
        self.pos = 0
        self.cache = {}

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        self.pos = off if whence == 0 else (self.pos + off if whence == 1 else self.size + off)
        return self.pos

    def _block(self, b):
        if b not in self.cache:
            lo = b * self.BLOCK
            hi = min(self.size, lo + self.BLOCK) - 1
            data = get(self.url, {"Range": f"bytes={lo}-{hi}"})
            if len(data) != hi - lo + 1:
                raise IOError("short range read")
            if len(self.cache) > 64:
                self.cache.clear()
            self.cache[b] = data
        return self.cache[b]

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.size - self.pos
        n = max(0, min(n, self.size - self.pos))
        out = bytearray()
        while n > 0:
            b, o = divmod(self.pos, self.BLOCK)
            chunk = self._block(b)[o:o + n]
            out += chunk
            self.pos += len(chunk)
            n -= len(chunk)
        return bytes(out)

    def readinto(self, buf):
        d = self.read(len(buf))
        buf[:len(d)] = d
        return len(d)




def main():
    plat, out = sys.argv[1], os.path.abspath(sys.argv[2])
    pins = json.load(open(os.path.join(HERE, "pins.json")))
    for ver, spec in pins.items():
        d = os.path.join(out, f"lib{ver}")
        os.makedirs(d, exist_ok=True)
        t = time.time()
        z = zipfile.ZipFile(io.BufferedReader(HttpFile(spec["url"]), buffer_size=1 << 20))
        for fam, p in sorted(spec["libs"][plat].items()):
            if fam == "retrieval":
                continue
            data = z.read(p["path"])
            h = hashlib.sha256(data).hexdigest()
            if h != p["sha256"] or len(data) != p["bytes"]:
                sys.exit(f"pin mismatch {ver} {p['path']}: {h} {len(data)}")
            with open(os.path.join(d, os.path.basename(p["path"])), "wb") as f:
                f.write(data)
            print(f"{ver} {p['path']} ok {h[:8]} {len(data)}", flush=True)
        print(f"{ver} libs in {time.time() - t:.0f}s", flush=True)

    md = os.path.join(out, "models")
    os.makedirs(md, exist_ok=True)
    models = json.load(open(os.path.join(HERE, "models.json")))
    for name, (url, sha) in sorted(models.items()):
        dst = os.path.join(md, name)
        if os.path.exists(dst) and hashlib.sha256(open(dst, "rb").read()).hexdigest() == sha:
            continue
        data = get(url)
        h = hashlib.sha256(data).hexdigest()
        if h != sha:
            print(f"model sha mismatch {name}: {h}, skipped", flush=True)
            continue
        with open(dst, "wb") as f:
            f.write(data)
        print(f"model {name} ok {len(data)}", flush=True)


if __name__ == "__main__":
    main()

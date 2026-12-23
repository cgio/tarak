#!/usr/bin/env python3
"""Generate minimal binary AndroidManifest.xml (AXML) for com.tarak.bt (TarakBtHelper.apk)."""
import struct, sys

ANDROID_NS = "http://schemas.android.com/apk/res/android"
RES_ATTRS = [
    ("label", 0x01010001),
    ("name", 0x01010003),
    ("targetPackage", 0x01010021),
    ("minSdkVersion", 0x0101020c),
    ("versionCode", 0x0101021b),
    ("versionName", 0x0101021c),
    ("targetSdkVersion", 0x01010270),
]

strings = [k for k, _ in RES_ATTRS]
res_ids = [v for _, v in RES_ATTRS]

def si(s):
    if s not in strings:
        strings.append(s)
    return strings.index(s)

NS_PREFIX = si("android")
NS_URI = si(ANDROID_NS)

def build_nodes():
    out = bytearray()
    out += struct.pack('<HHIIIII', 0x0100, 16, 24, 1, 0xffffffff, NS_PREFIX, NS_URI)

    def start_el(line, tag, attrs):
        nonlocal out
        t_idx = si(tag)
        buf = bytearray()
        for ns, aname, atype, aval in attrs:
            ns_i = NS_URI if ns else 0xffffffff
            an_i = si(aname)
            if atype == 0x03:
                v_i = si(aval)
                buf += struct.pack('<IIIHBBI', ns_i, an_i, v_i, 8, 0, 0x03, v_i)
            else:
                buf += struct.pack('<IIIHBBI', ns_i, an_i, 0xffffffff, 8, 0, atype, aval)
        out += struct.pack('<HHIIIIIHHHHHH', 0x0102, 16, 36 + len(buf), line, 0xffffffff,
                           0xffffffff, t_idx, 20, 20, len(attrs), 0, 0, 0) + buf

    def end_el(line, tag):
        nonlocal out
        out += struct.pack('<HHIIIII', 0x0103, 16, 24, line, 0xffffffff, 0xffffffff, si(tag))

    start_el(2, "manifest", [
        (True, "versionCode", 0x10, 2),
        (True, "versionName", 0x03, "2.3"),
        (False, "package", 0x03, "com.tarak.bt"),
    ])
    start_el(3, "uses-sdk", [
        (True, "minSdkVersion", 0x10, 26),
        (True, "targetSdkVersion", 0x10, 28),
    ])
    end_el(3, "uses-sdk")

    for ln, perm in enumerate([
        "android.permission.BLUETOOTH",
        "android.permission.BLUETOOTH_ADMIN",
        "android.permission.ACCESS_FINE_LOCATION",
        "android.permission.ACCESS_COARSE_LOCATION",
    ], start=4):
        start_el(ln, "uses-permission", [(True, "name", 0x03, perm)])
        end_el(ln, "uses-permission")

    start_el(9, "application", [(True, "label", 0x03, "TarakBtHelper")])
    end_el(9, "application")

    start_el(10, "instrumentation", [
        (True, "name", 0x03, "com.tarak.bt.BtScanRunner"),
        (True, "targetPackage", 0x03, "com.tarak.bt"),
    ])
    end_el(10, "instrumentation")
    end_el(11, "manifest")

    out += struct.pack('<HHIIIII', 0x0101, 16, 24, 12, 0xffffffff, NS_PREFIX, NS_URI)
    return bytes(out)

def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else "AndroidManifest.xml"
    nodes = build_nodes()
    pool_data = bytearray()
    offsets = []
    for s in strings:
        offsets.append(len(pool_data))
        enc = s.encode('utf-16le')
        pool_data += struct.pack('<H', len(s)) + enc + b'\x00\x00'
    while len(pool_data) % 4 != 0:
        pool_data += b'\x00'

    strings_start = 28 + 4 * len(strings)
    sp_chunk = (struct.pack('<HHIIIIII', 0x0001, 28, strings_start + len(pool_data),
                            len(strings), 0, 0, strings_start, 0)
                + b''.join(struct.pack('<I', o) for o in offsets)
                + pool_data)
    rm_chunk = struct.pack('<HHI', 0x0180, 8, 8 + 4 * len(res_ids)) + b''.join(struct.pack('<I', r) for r in res_ids)
    body = sp_chunk + rm_chunk + nodes
    axml = struct.pack('<HHI', 0x0003, 8, 8 + len(body)) + body
    with open(out_path, 'wb') as f:
        f.write(axml)
    print(f"[+] Wrote {out_path} ({len(axml)} bytes)")

if __name__ == "__main__":
    main()

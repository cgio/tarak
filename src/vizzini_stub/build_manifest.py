#!/usr/bin/env python3
import struct, sys, zipfile

ANDROID_NS = "http://schemas.android.com/apk/res/android"
# Sorted strictly ascending by Android framework resource ID
RES_ATTRS = [
    ("theme",              0x01010000),
    ("label",              0x01010001),
    ("name",               0x01010003),
    ("exported",           0x01010010),
    ("excludeFromRecents", 0x01010017),
    ("authorities",        0x01010018),
    ("scheme",             0x01010027),
    ("minSdkVersion",      0x0101020c),
    ("versionCode",        0x0101021b),
    ("versionName",        0x0101021c),
    ("noHistory",          0x0101022d),
    ("targetSdkVersion",   0x01010270),
]

TREE = [
    ("ns_start", 1),
    ("start", "manifest", [
        (ANDROID_NS, "versionCode", 0x10, 5),
        (ANDROID_NS, "versionName", 0x03, "4.0"),
        (None,       "package",     0x03, "com.tarak.vizzinistub"),
    ], 2),
    ("start", "uses-sdk", [
        (ANDROID_NS, "minSdkVersion",    0x10, 24),
        (ANDROID_NS, "targetSdkVersion", 0x10, 30),
    ], 3),
    ("end", "uses-sdk", 3),
    ("start", "uses-permission", [
        (ANDROID_NS, "name", 0x03, "com.amazon.tv.settings.permission.VIEW_SETTINGS_SEARCH"),
    ], 4),
    ("end", "uses-permission", 4),
    ("start", "uses-permission", [
        (ANDROID_NS, "name", 0x03, "com.amazon.tv.permission.LAUNCHER_SETTINGS"),
    ], 5),
    ("end", "uses-permission", 5),
    ("start", "uses-permission", [
        (ANDROID_NS, "name", 0x03, "android.permission.MANAGE_EXTERNAL_STORAGE"),
    ], 6),
    ("end", "uses-permission", 6),
    ("start", "application", [
        (ANDROID_NS, "label", 0x03, "Tarak Vizzini Stub"),
    ], 7),
    ("start", "provider", [
        (ANDROID_NS, "name",        0x03, "com.tarak.vizzinistub.StubProvider"),
        (ANDROID_NS, "exported",    0x12, True),
        (ANDROID_NS, "authorities", 0x03, "com.amazon.vizzini.locale;com.amazon.vizzini"),
    ], 8),
    ("end", "provider", 8),
    ("start", "activity", [
        (ANDROID_NS, "theme",              0x01, 0x01030010),
        (ANDROID_NS, "name",               0x03, "com.tarak.vizzinistub.RecentsTrampolineActivity"),
        (ANDROID_NS, "exported",           0x12, True),
        (ANDROID_NS, "excludeFromRecents", 0x12, True),
        (ANDROID_NS, "noHistory",          0x12, True),
    ], 9),
    # Filter 1: Overlapping-squares (Recents) remote button
    ("start", "intent-filter", [], 10),
    ("start", "action",   [(ANDROID_NS, "name", 0x03, "com.amazon.tv.action.NAVIGATE_TO_RECENTS")], 11),
    ("end",   "action",   11),
    ("start", "category", [(ANDROID_NS, "name", 0x03, "android.intent.category.DEFAULT")], 12),
    ("end",   "category", 12),
    ("end",   "intent-filter", 13),
    # Filter 2: Standard Android SETTINGS intent (fixes third-party launcher Settings tiles)
    ("start", "intent-filter", [], 14),
    ("start", "action",   [(ANDROID_NS, "name", 0x03, "android.settings.SETTINGS")], 15),
    ("end",   "action",   15),
    ("start", "category", [(ANDROID_NS, "name", 0x03, "android.intent.category.DEFAULT")], 16),
    ("end",   "category", 16),
    ("end",   "intent-filter", 17),
    # Filter 3: Live TV (livetv://) & Bottom 4 Branded Buttons (amzns://)
    ("start", "intent-filter", [], 18),
    ("start", "action",   [(ANDROID_NS, "name", 0x03, "android.intent.action.VIEW")], 19),
    ("end",   "action",   19),
    ("start", "category", [(ANDROID_NS, "name", 0x03, "android.intent.category.DEFAULT")], 20),
    ("end",   "category", 20),
    ("start", "category", [(ANDROID_NS, "name", 0x03, "android.intent.category.BROWSABLE")], 21),
    ("end",   "category", 21),
    ("start", "data",     [(ANDROID_NS, "scheme", 0x03, "livetv")], 22),
    ("end",   "data",     22),
    ("start", "data",     [(ANDROID_NS, "scheme", 0x03, "amzns")], 23),
    ("end",   "data",     23),
    ("end",   "intent-filter", 24),
    ("end",   "activity", 25),
    ("end",   "application", 26),
    ("end",   "manifest", 27),
    ("ns_end", 27),
]

def build_apk(dex_path, out_apk):
    strings = [k for k, _ in RES_ATTRS]
    res_ids = [v for _, v in RES_ATTRS]
    def sid(s):
        if s not in strings: strings.append(s)
        return strings.index(s)

    sid("android"); sid(ANDROID_NS)
    for node in TREE:
        if node[0] == "start":
            sid(node[1])
            for ns, name, vtype, val in node[2]:
                if ns: sid(ns)
                sid(name)
                if vtype == 0x03: sid(val)
        elif node[0] == "end":
            sid(node[1])

    offsets, pool = [], bytearray()
    for s in strings:
        offsets.append(len(pool))
        u16 = s.encode("utf-16le")
        pool += struct.pack("<H", len(u16) // 2) + u16 + b"\x00\x00"
    while len(pool) % 4: pool += b"\x00"

    str_start = 28 + 4 * len(strings)
    str_chunk = struct.pack("<HHIIIIII", 0x0001, 28, str_start + len(pool),
                            len(strings), 0, 0, str_start, 0)
    str_chunk += struct.pack(f"<{len(offsets)}I", *offsets) + pool
    res_chunk = struct.pack("<HHI", 0x0180, 8, 8 + 4 * len(res_ids)) + struct.pack(f"<{len(res_ids)}I", *res_ids)

    chunks = []
    for node in TREE:
        kind = node[0]
        if kind in ("ns_start", "ns_end"):
            ctype = 0x0100 if kind == "ns_start" else 0x0101
            chunks.append(struct.pack("<HHIIIII", ctype, 16, 24, node[1], 0xFFFFFFFF, sid("android"), sid(ANDROID_NS)))
        elif kind == "start":
            _, tag, attrs, line = node
            body = struct.pack("<IIHHHHHH", 0xFFFFFFFF, sid(tag), 20, 20, len(attrs), 0, 0, 0)
            for ns, name, vtype, val in attrs:
                ns_i = sid(ns) if ns else 0xFFFFFFFF
                name_i = sid(name)
                if vtype == 0x03: raw_i = data_i = sid(val)
                elif vtype in (0x01, 0x10): raw_i, data_i = 0xFFFFFFFF, int(val)
                elif vtype == 0x12: raw_i, data_i = 0xFFFFFFFF, (0xFFFFFFFF if val else 0)
                body += struct.pack("<IIIHBBI", ns_i, name_i, raw_i, 8, 0, vtype, data_i)
            chunks.append(struct.pack("<HHIII", 0x0102, 16, 16 + len(body), line, 0xFFFFFFFF) + body)
        elif kind == "end":
            _, tag, line = node
            chunks.append(struct.pack("<HHIIIII", 0x0103, 16, 24, line, 0xFFFFFFFF, 0xFFFFFFFF, sid(tag)))

    xml_nodes = b"".join(chunks)
    axml = struct.pack("<HHI", 0x0003, 8, 8 + len(str_chunk) + len(res_chunk) + len(xml_nodes)) \
           + str_chunk + res_chunk + xml_nodes

    with zipfile.ZipFile(out_apk, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("AndroidManifest.xml", axml)
        z.write(dex_path, "classes.dex")
    print(f"[+] Packed {out_apk} (manifest {len(axml)}B)")

if __name__ == "__main__":
    build_apk(sys.argv[1], sys.argv[2])

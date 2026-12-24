import json, pathlib, struct, zlib
def png(path, size=180, rgb=(120,180,240)):
    raw = b"".join(b"\x00" + bytes(rgb)*size for _ in range(size))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t+d) & 0xffffffff)
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
    data += chunk(b"IDAT", zlib.compress(raw))
    data += chunk(b"IEND", b"")
    pathlib.Path(path).write_bytes(data)
for cj in pathlib.Path("Assets.xcassets").glob("*.imageset/Contents.json"):
    for img in json.loads(cj.read_text()).get("images", []):
        fn = img.get("filename")
        if fn and not (cj.parent/fn).exists():
            png(cj.parent/fn); print("placeholder", cj.parent/fn)

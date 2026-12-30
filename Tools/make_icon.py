import os, struct, zlib
N = 1024
D = os.path.join("Resources", "Assets.xcassets", "AppIcon.appiconset")
C0, C1 = (10, 132, 255), (94, 92, 230)
BODY, TAB = (222.0, 392.0, 802.0, 782.0, 56.0), (222.0, 296.0, 520.0, 520.0, 40.0)

def sd(x, y, r):
    x0, y0, x1, y1, rad = r
    cx = min(max(x, x0 + rad), x1 - rad)
    cy = min(max(y, y0 + rad), y1 - rad)
    return ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 - rad

def rows():
    out = []
    for j in range(N):
        row = bytearray()
        for i in range(N):
            x, y = i + 0.5, j + 0.5
            t = (x + y) / (2.0 * (N - 1))
            a = 0.5 - min(sd(x, y, BODY), sd(x, y, TAB))
            a = 0.0 if a < 0 else (1.0 if a > 1 else a)
            row += bytes(int(b + (255 - b) * a + 0.5) for b in
                         (C0[k] + (C1[k] - C0[k]) * t for k in range(3)))
        out.append(row)
    return out

def png(path, w, h, rs):
    def ch(tag, data):
        b = tag + data
        return struct.pack(">I", len(data)) + b + struct.pack(">I", zlib.crc32(b) & 0xffffffff)
    raw = b"".join(b"\x00" + bytes(r) for r in rs)
    hdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", hdr)
                           + ch(b"IDAT", zlib.compress(raw, 9)) + ch(b"IEND", b""))

os.makedirs(D, exist_ok=True)
png(os.path.join(D, "icon-1024.png"), N, N, rows())
cj = '{"images":[{"filename":"icon-1024.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}'
open(os.path.join(D, "Contents.json"), "w").write(cj)
open(os.path.join("Resources", "Assets.xcassets", "Contents.json"), "w").write('{"info":{"author":"xcode","version":1}}')
print("icon ok")

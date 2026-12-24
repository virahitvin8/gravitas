"""Pure-Python anti-aliased PNG renderer for Gravitas logo & Android/iOS app icons.
Zero external dependencies required (uses stdlib math, struct, zlib).
"""
import math
import os
import struct
import zlib


def write_png(path: str, width: int, height: int, rgba_bytes: bytes) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw.extend(rgba_bytes[y * stride : (y + 1) * stride])

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (
            struct.pack("!I", len(data))
            + tag
            + data
            + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack("!IIBBBBB", width, height, 8, 6, 0, 0, 0)
    idat = zlib.compress(bytes(raw), level=6)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", idat))
        f.write(chunk(b"IEND", b""))


def blend(dst, src_r, src_g, src_b, alpha):
    a = max(0.0, min(1.0, alpha))
    inv = 1.0 - a
    return (
        dst[0] * inv + src_r * a,
        dst[1] * inv + src_g * a,
        dst[2] * inv + src_b * a,
    )


def dist_seg(px, py, x1, y1, x2, y2):
    vx, vy = x2 - x1, y2 - y1
    wx, wy = px - x1, py - y1
    c1 = wx * vx + wy * vy
    if c1 <= 0:
        return math.hypot(px - x1, py - y1)
    c2 = vx * vx + vy * vy
    if c2 <= c1:
        return math.hypot(px - x2, py - y2)
    b = c1 / c2
    return math.hypot(px - (x1 + b * vx), py - (y1 + b * vy))


def render_gravitas_icon(size: int, rounded: bool = True) -> bytes:
    buf = bytearray(size * size * 4)
    inv_s = 1024.0 / size
    aa = 1.4 * inv_s

    for py in range(size):
        y = (py + 0.5) * inv_s
        for px in range(size):
            x = (px + 0.5) * inv_s

            # Rounded rect alpha mask (r=224 in 1024 space)
            mask = 1.0
            if rounded:
                rx = max(0.0, abs(x - 512.0) - (512.0 - 224.0))
                ry = max(0.0, abs(y - 512.0) - (512.0 - 224.0))
                corner_d = math.hypot(rx, ry) - 224.0
                mask = max(0.0, min(1.0, 0.5 - corner_d / aa))
                if mask <= 0.0:
                    continue

            # Obsidian-navy diagonal gradient + subtle radial cyan core glow
            t = (x + y) / 2048.0
            r = 7.0 + t * 9.0
            g = 11.0 + t * 18.0
            b = 20.0 + t * 34.0

            d_center = math.hypot(x - 512.0, y - 512.0)
            glow = math.exp(-(d_center * d_center) / (2.0 * 260.0 * 260.0)) * 0.22
            r, g, b = blend((r, g, b), 0.0, 229.0, 255.0, glow)

            # Outer dashed precision ring (r=370)
            ring_d = abs(d_center - 370.0)
            if ring_d < 4.0:
                ang = math.atan2(y - 512.0, x - 512.0)
                if math.sin(ang * 24.0) > 0:
                    a = max(0.0, min(1.0, (2.2 - ring_d) / aa))
                    r, g, b = blend((r, g, b), 30.0, 49.0, 82.0, a)

            # Caliper reticle arcs (r=290, stroke 14)
            arc_d = abs(d_center - 290.0) - 7.0
            if arc_d < aa:
                in_q2 = x <= 512.0 and y <= 512.0
                in_q4 = x >= 512.0 and y >= 512.0
                if in_q2 or in_q4:
                    a = max(0.0, min(1.0, 0.5 - arc_d / aa))
                    r, g, b = blend((r, g, b), 0.0, 229.0, 255.0, a)

            # Cardinal crosshair ticks
            for (x1, y1, x2, y2) in [
                (512, 120, 512, 188),
                (512, 836, 512, 904),
                (120, 512, 188, 512),
                (836, 512, 904, 512),
            ]:
                d = dist_seg(x, y, x1, y1, x2, y2) - 4.0
                if d < aa:
                    a = max(0.0, min(1.0, 0.5 - d / aa))
                    r, g, b = blend((r, g, b), 0.0, 229.0, 255.0, a)

            # Vertical plumb line (512, 248 -> 512, 628)
            d_plumb = dist_seg(x, y, 512, 248, 512, 628) - 5.0
            if d_plumb < aa:
                a = max(0.0, min(1.0, 0.5 - d_plumb / aa))
                r, g, b = blend((r, g, b), 226.0, 241.0, 255.0, a)

            # Stylized Geometric 'G' ring (r=196, stroke 28)
            ang = math.degrees(math.atan2(y - 512.0, x - 512.0))
            if not (-38.0 < ang < 18.0):
                dg = abs(d_center - 196.0) - 14.0
                if dg < aa:
                    a = max(0.0, min(1.0, 0.5 - dg / aa))
                    r, g, b = blend((r, g, b), 18.0, 224.0, 255.0, a)
            # Horizontal bar of 'G'
            d_bar = dist_seg(x, y, 560, 576, 688, 576) - 14.0
            if d_bar < aa:
                a = max(0.0, min(1.0, 0.5 - d_bar / aa))
                r, g, b = blend((r, g, b), 18.0, 224.0, 255.0, a)

            # Amber Plumb-Bob diamond (512,608 -> 564,696 -> 512,772 -> 460,696)
            dx = abs(x - 512.0) / 52.0
            dy = (y - 696.0) / (88.0 if y < 696.0 else 76.0)
            diamond_d = (dx + abs(dy) - 1.0) * 45.0
            if diamond_d < aa:
                a = max(0.0, min(1.0, 0.5 - diamond_d / aa))
                r, g, b = blend((r, g, b), 255.0, 179.0, 0.0, a)

            idx = (py * size + px) * 4
            buf[idx] = int(max(0, min(255, r)))
            buf[idx + 1] = int(max(0, min(255, g)))
            buf[idx + 2] = int(max(0, min(255, b)))
            buf[idx + 3] = int(max(0, min(255, 255.0 * mask)))

    return bytes(buf)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    # Master branding PNG
    master = render_gravitas_icon(512, rounded=True)
    write_png(os.path.join(root, "assets", "branding", "gravitas_logo.png"), 512, 512, master)

    # Android mipmap icons
    android_sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for folder, sz in android_sizes.items():
        data = render_gravitas_icon(sz, rounded=True)
        write_png(
            os.path.join(root, "android", "app", "src", "main", "res", folder, "ic_launcher.png"),
            sz,
            sz,
            data,
        )

    # iOS AppIcon.appiconset (square, iOS applies superellipse mask)
    ios_icons = {
        "Icon-App-20x20@2x.png": 40,
        "Icon-App-20x20@3x.png": 60,
        "Icon-App-29x29@2x.png": 58,
        "Icon-App-29x29@3x.png": 87,
        "Icon-App-40x40@2x.png": 80,
        "Icon-App-40x40@3x.png": 120,
        "Icon-App-60x60@2x.png": 120,
        "Icon-App-60x60@3x.png": 180,
        "Icon-App-1024x1024@1x.png": 1024,
    }
    ios_dir = os.path.join(root, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    for name, sz in ios_icons.items():
        data = render_gravitas_icon(sz, rounded=False)
        write_png(os.path.join(ios_dir, name), sz, sz, data)
    print("Generated Gravitas logo and Android/iOS app icons.")


if __name__ == "__main__":
    main()

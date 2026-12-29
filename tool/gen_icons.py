"""生成 kk音乐盒 应用图标（需 Pillow）。

运行：python tool/gen_icons.py
输出：assets/branding/{icon.png, icon_foreground.png, icon_background.png, icon_monochrome.png}

设计：深蓝渐变底 + 雾蓝光晕 + 细环 + 白色八分音符；4 倍超采样后缩小以获得抗锯齿。
"""
from __future__ import annotations

import math
import os
from PIL import Image, ImageDraw, ImageFilter

S = 4                 # 超采样倍数
SIZE = 1024           # 输出尺寸
W = SIZE * S          # 绘制尺寸
OUT = os.path.join("assets", "branding")

NAVY_TOP = (0x1E, 0x43, 0x6E)
NAVY_BOTTOM = (0x09, 0x12, 0x1F)
GLOW = (0x8F, 0xC6, 0xF2)
WHITE = (0xF5, 0xFA, 0xFF)


def scaled(points):
    return [(x * S, y * S) for x, y in points]


def bezier(p0, p1, p2, p3, steps=48):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def linear_gradient(size, top, bottom):
    small = Image.new("RGB", (64, 64))
    px = small.load()
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126.0
            px[x, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return small.resize(size, Image.BILINEAR)


def radial_alpha(size, color, radius_ratio, max_alpha):
    """以中心为圆心、向外衰减的圆形光晕。"""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    mask = Image.new("L", (256, 256), 0)
    d = ImageDraw.Draw(mask)
    cx, cy = 128, 128
    for r in range(128, 0, -1):
        a = int(max_alpha * (1 - (r / 128) ** 2))
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=a)
    mask = mask.filter(ImageFilter.GaussianBlur(6)).resize(size, Image.BILINEAR)
    layer.paste(color + (255,), (0, 0), mask)
    return layer


NOTE_SCALE = 1.2      # 音符整体放大倍数（围绕画布中心）


def note_point(x, y):
    """音符坐标先围绕画布中心放大，再做超采样缩放。"""
    return ((512 + (x - 512) * NOTE_SCALE) * S, (512 + (y - 512) * NOTE_SCALE) * S)


def note_layer():
    """白色八分音符（含柔和投影），透明背景。"""
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    # 符头：倾斜的椭圆（多边形逼近）
    cx, cy, rx, ry = 430, 700, 100, 78
    rot = math.radians(22)
    pts = []
    for i in range(96):
        t = 2 * math.pi * i / 96
        x, y = rx * math.cos(t), ry * math.sin(t)
        pts.append(note_point(cx + x * math.cos(rot) - y * math.sin(rot),
                              cy + x * math.sin(rot) + y * math.cos(rot)))
    d.polygon(pts, fill=WHITE + (255,))

    # 符干
    x0, y0 = note_point(512, 332)
    x1, y1 = note_point(566, 712)
    d.rounded_rectangle((x0, y0, x1, y1), radius=22 * S * NOTE_SCALE, fill=WHITE + (255,))

    # 符尾：两条贝塞尔曲线围成的飘带
    top = bezier((552, 336), (712, 352), (782, 476), (722, 612))
    back = bezier((722, 612), (742, 526), (690, 446), (552, 476))
    d.polygon([note_point(x, y) for x, y in top + back], fill=WHITE + (255,))

    # 柔和投影
    alpha = layer.split()[3]
    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 150), (0, 0), alpha)
    shadow = shadow.filter(ImageFilter.GaussianBlur(14 * S))
    shifted = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    shifted.paste(shadow, (0, 14 * S))
    return Image.alpha_composite(shifted, layer)


def ring_layer():
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c, r = 512 * S, 336 * S
    for width, alpha in ((10 * S, 70), (4 * S, 40)):
        d.ellipse((c - r, c - r, c + r, c + r), outline=(255, 255, 255, alpha), width=width)
        r -= 28 * S
    return layer


def main():
    os.makedirs(OUT, exist_ok=True)
    bg = linear_gradient((W, W), NAVY_TOP, NAVY_BOTTOM).convert("RGBA")
    glow = radial_alpha((W, W), GLOW, 1.0, 110)
    bg = Image.alpha_composite(bg, glow)
    bg = Image.alpha_composite(bg, ring_layer())

    note = note_layer()
    full = Image.alpha_composite(bg, note)
    full.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "icon.png"))

    background = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    g = linear_gradient((W, W), NAVY_TOP, NAVY_BOTTOM).convert("RGBA")
    g = Image.alpha_composite(g, glow)
    g.resize((SIZE, SIZE), Image.LANCZOS).convert("RGB").save(os.path.join(OUT, "icon_background.png"))

    foreground = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    foreground = Image.alpha_composite(foreground, ring_layer())
    foreground = Image.alpha_composite(foreground, note)
    foreground.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "icon_foreground.png"))

    # 单色层（Android 13+ 主题图标）：仅音符，纯白、无投影
    mono = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    mono = Image.alpha_composite(mono, note)
    mono = mono.split()[3]
    white = Image.new("RGBA", (W, W), (255, 255, 255, 0))
    white.paste((255, 255, 255, 255), (0, 0), mono)
    white.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "icon_monochrome.png"))
    print("icons written to", OUT)


if __name__ == "__main__":
    main()

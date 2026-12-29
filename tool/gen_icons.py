"""生成 kk音乐盒 应用图标（需 Pillow）。

运行：python tool/gen_icons.py
输出：assets/branding/{icon.png, icon_foreground.png, icon_background.png, icon_monochrome.png}

设计：深蓝渐变底 + 雾蓝光晕 + 黑胶唱片（雾蓝标签、白色音符）。
自适应图标：前景层中的唱片缩小到安全区内；单色层为白色唱片剪影。
"""
from __future__ import annotations

import math
import os
from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024           # 输出尺寸
S = 4                 # 超采样倍数
W = SIZE * S          # 绘制尺寸
OUT = os.path.join("assets", "branding")

NAVY_TOP = (0x1E, 0x43, 0x6E)
NAVY_BOTTOM = (0x09, 0x12, 0x1F)
GLOW = (0x8F, 0xC6, 0xF2)
MIST_DEEP = (0x4E, 0x7E, 0xAE)
WHITE = (0xF5, 0xFA, 0xFF)
VINYL = (0x17, 0x17, 0x1A)


def linear_gradient(size, top, bottom):
    small = Image.new("RGB", (64, 64))
    px = small.load()
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126.0
            px[x, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return small.resize(size, Image.BILINEAR)


def radial_alpha(size, color, max_alpha):
    """以中心为圆心、向外衰减的圆形光晕。"""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    mask = Image.new("L", (256, 256), 0)
    d = ImageDraw.Draw(mask)
    for r in range(128, 0, -1):
        a = int(max_alpha * (1 - (r / 128) ** 2))
        d.ellipse((128 - r, 128 - r, 128 + r, 128 + r), fill=a)
    mask = mask.filter(ImageFilter.GaussianBlur(6)).resize(size, Image.BILINEAR)
    layer.paste(color + (255,), (0, 0), mask)
    return layer


def bezier(p0, p1, p2, p3, steps=48):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        mt = 1 - t
        x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
        y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
        pts.append((x, y))
    return pts


def note_layer(center, height, color=WHITE, shadow=True):
    """八分音符：在 1024 坐标系绘制，裁切后缩放到指定高度并居中到 center。"""
    k = 2
    layer = Image.new("RGBA", (SIZE * k, SIZE * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    def P(x, y):
        return (x * k, y * k)

    rot = math.radians(22)
    cx, cy, rx, ry = 430, 700, 100, 78
    pts = []
    for i in range(96):
        t = 2 * math.pi * i / 96
        x, y = rx * math.cos(t), ry * math.sin(t)
        pts.append(P(cx + x * math.cos(rot) - y * math.sin(rot),
                     cy + x * math.sin(rot) + y * math.cos(rot)))
    d.polygon(pts, fill=color + (255,))
    d.rounded_rectangle((*P(512, 332), *P(566, 712)), radius=22 * k, fill=color + (255,))
    top = bezier((552, 336), (712, 352), (782, 476), (722, 612))
    back = bezier((722, 612), (742, 526), (690, 446), (552, 476))
    d.polygon([P(x, y) for x, y in top + back], fill=color + (255,))
    if shadow:
        alpha = layer.split()[3]
        sh = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        sh.paste((0, 0, 0, 140), (0, 0), alpha)
        sh = sh.filter(ImageFilter.GaussianBlur(14 * k))
        shifted = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        shifted.paste(sh, (0, 14 * k))
        layer = Image.alpha_composite(shifted, layer)
    layer = layer.crop(layer.getbbox())
    scale = height * S / layer.height
    layer = layer.resize((int(layer.width * scale), int(height * S)), Image.LANCZOS)
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    canvas.paste(layer, (int(center[0] * S - layer.width / 2), int(center[1] * S - layer.height / 2)), layer)
    return canvas


def vinyl_layer(radius, with_note=True):
    """黑胶唱片（含投影、纹路、高光、雾蓝标签、中心孔）。"""
    c = 512 * S
    R = radius * S
    canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))

    shadow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse((c - R, c - R + 24 * S, c + R, c + R + 24 * S), fill=(0, 0, 0, 120))
    shadow = shadow.filter(ImageFilter.GaussianBlur(18 * S))
    canvas = Image.alpha_composite(canvas, shadow)

    disc = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(disc)
    d.ellipse((c - R, c - R, c + R, c + R), fill=VINYL + (255,))
    for i in range(24):
        r = R * (0.42 + i * 0.024)
        d.ellipse((c - r, c - r, c + r, c + r), outline=(255, 255, 255, 10 if i % 2 else 22), width=1 * S)
    canvas = Image.alpha_composite(canvas, disc)

    sheen = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sheen)
    sd.pieslice((c - R, c - R, c + R, c + R), start=-70, end=-20, fill=(255, 255, 255, 40))
    sd.pieslice((c - R, c - R, c + R, c + R), start=110, end=140, fill=(255, 255, 255, 26))
    sheen = sheen.filter(ImageFilter.GaussianBlur(20 * S))
    mask = Image.new("L", (W, W), 0)
    ImageDraw.Draw(mask).ellipse((c - R, c - R, c + R, c + R), fill=255)
    canvas.paste(sheen, (0, 0), Image.composite(sheen.split()[3], Image.new("L", (W, W), 0), mask))

    lr = R * 0.46
    label = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(label).ellipse((c - lr, c - lr, c + lr, c + lr), fill=MIST_DEEP + (255,))
    glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    gm = Image.new("L", (256, 256), 0)
    gd = ImageDraw.Draw(gm)
    for rr in range(128, 0, -1):
        gd.ellipse((128 - rr, 128 - rr, 128 + rr, 128 + rr), fill=int(120 * (1 - (rr / 128) ** 2)))
    gm = gm.resize((int(lr * 2), int(lr * 2)), Image.BILINEAR)
    glow.paste(GLOW + (255,), (int(c - lr), int(c - lr)), gm)
    canvas = Image.alpha_composite(canvas, label)
    canvas = Image.alpha_composite(canvas, glow)

    # 中心孔先画，标签上的音符可以盖住它
    d = ImageDraw.Draw(canvas)
    d.ellipse((c - 13 * S, c - 13 * S, c + 13 * S, c + 13 * S), fill=(0x0B, 0x0B, 0x0C, 255), outline=(255, 255, 255, 90), width=2 * S)

    if with_note:
        # 音符高度约为标签直径的 0.76，保持在标签内
        canvas = Image.alpha_composite(canvas, note_layer((512, 512), radius * 0.70))
    return canvas


def mono_vinyl(radius):
    """单色层：白色唱片剪影（实心圆挖出中心孔 + 标签圆环）。"""
    c = 512 * S
    R = radius * S
    mask = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(mask)
    d.ellipse((c - R, c - R, c + R, c + R), fill=255)
    d.ellipse((c - R * 0.42, c - R * 0.42, c + R * 0.42, c + R * 0.42), fill=0)
    d.ellipse((c - R * 0.36, c - R * 0.36, c + R * 0.36, c + R * 0.36), fill=255)
    d.ellipse((c - 18 * S, c - 18 * S, c + 18 * S, c + 18 * S), fill=0)
    layer = Image.new("RGBA", (W, W), (255, 255, 255, 0))
    layer.putalpha(mask)
    return layer


def main():
    os.makedirs(OUT, exist_ok=True)

    # 背景层（自适应图标背景 / 完整图标底图）
    background = linear_gradient((W, W), NAVY_TOP, NAVY_BOTTOM).convert("RGBA")
    background = Image.alpha_composite(background, radial_alpha((W, W), GLOW, 110))
    background.resize((SIZE, SIZE), Image.LANCZOS).convert("RGB").save(os.path.join(OUT, "icon_background.png"))

    # 完整图标：唱片占画面约 80%
    full = Image.alpha_composite(background, vinyl_layer(410))
    full.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "icon.png"))

    # 自适应前景：唱片直径 60%，落在安全区内
    foreground = vinyl_layer(307)
    foreground.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "icon_foreground.png"))

    # 单色层（Android 13+ 主题图标）
    mono_vinyl(307).resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(OUT, "icon_monochrome.png"))
    print("icons written to", OUT)


if __name__ == "__main__":
    main()

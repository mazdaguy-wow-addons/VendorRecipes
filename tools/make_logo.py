"""Vendor Recipes logo (400x400 PNG, framed) and in-game icon (64x64 TGA, frameless). Original artwork:
a parchment recipe scroll with a red map pin (where to buy it), on Beast Trainer's forest green.
    python make_vr.py <pylibs> <out dir>"""
import math, os, sys
sys.path.insert(0, sys.argv[1])
from PIL import Image, ImageDraw, ImageFilter, ImageChops

OUT = sys.argv[2]


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def radial(size, inner, outer, cx=0.5, cy=0.45, power=1.4):
    small = 160
    img = Image.new("RGB", (small, small))
    px = img.load()
    for y in range(small):
        for x in range(small):
            d = math.hypot(x / small - cx, y / small - cy) / 0.75
            px[x, y] = lerp(inner, outer, min(1, d) ** power)
    return img.resize((size, size), Image.BICUBIC)


def gradient(W, top, bottom, horizontal=False):
    g = Image.new("RGB", (1, 256))
    for y in range(256):
        g.putpixel((0, y), lerp(top, bottom, y / 255))
    g = g.resize((W, W))
    return g.rotate(90) if horizontal else g


def shaded(W, S, mask, top, bottom, outline, width, shadow=True, highlight=0.45):
    layer = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    if shadow:
        sh = ImageChops.offset(mask.filter(ImageFilter.GaussianBlur(8 * S)), 0, max(1, int(6 * S))).point(lambda v: v * 0.7)
        layer.paste((0, 0, 0, 255), (0, 0), sh)
    if width:
        layer.paste(outline + (255,), (0, 0), mask.filter(ImageFilter.MaxFilter(int(width) * 2 + 1)))
    layer.paste(gradient(W, top, bottom), (0, 0), mask)
    if highlight:
        hi = ImageChops.subtract(mask, ImageChops.offset(mask, 0, max(1, int(5 * S)))).filter(ImageFilter.GaussianBlur(1.5 * S))
        layer.paste((255, 250, 225, 255), (0, 0), hi.point(lambda v: v * highlight))
    return layer


def emblem(size, framed):
    """Draws in a 400-unit space scaled to size*4, then downsamples."""
    S = size * 4 / 400
    W = int(400 * S)
    u = lambda v: int(v * S)
    canvas = radial(W, (44, 92, 60), (7, 20, 13)).convert("RGBA")

    if framed:
        tex = Image.new("L", (W, W), 0)
        td = ImageDraw.Draw(tex)
        for i in range(-W, W, u(22)):
            td.line([(i, 0), (i + W, W)], fill=14, width=max(1, u(3)))
        canvas = Image.composite(Image.new("RGBA", (W, W), (255, 255, 255, 255)), canvas, tex.filter(ImageFilter.GaussianBlur(S)))
        frame = Image.new("L", (W, W), 0)
        fd = ImageDraw.Draw(frame)
        fd.rounded_rectangle([u(10), u(10), W - u(10), W - u(10)], radius=u(56), fill=255)
        fd.rounded_rectangle([u(25), u(25), W - u(25), W - u(25)], radius=u(44), fill=0)
        canvas.alpha_composite(shaded(W, S, frame, (250, 214, 120), (150, 96, 30), (58, 34, 8), u(3), shadow=False))
        inner = Image.new("L", (W, W), 0)
        ImageDraw.Draw(inner).rounded_rectangle([u(34), u(34), W - u(34), W - u(34)], radius=u(38), outline=255, width=max(1, u(2)))
        canvas.paste((214, 170, 80, 255), (0, 0), inner.point(lambda v: v * 0.6))
        k = 1.0       # scroll scale inside the frame
        ox, oy = 0, 0
    else:
        k = 1.16      # fill the icon
        ox, oy = -10, -14
    P = lambda x, y: (u(200 + (x - 200) * k + ox), u(200 + (y - 200) * k + oy))

    # --- scroll body (parchment) -------------------------------------------------------------
    body = Image.new("L", (W, W), 0)
    bd = ImageDraw.Draw(body)
    x0, y0 = P(122, 108); x1, y1 = P(262, 300)
    bd.rectangle([x0, y0, x1, y1], fill=255)
    canvas.alpha_composite(shaded(W, S, body, (246, 230, 188), (214, 184, 124), (92, 60, 24), u(3 * k), highlight=0))
    # writing: a title and recipe lines
    lines = Image.new("L", (W, W), 0)
    ld = ImageDraw.Draw(lines)
    ld.line([P(142, 136), P(242, 136)], fill=255, width=max(1, u(7 * k)))
    for i, (a, b) in enumerate([(142, 232), (142, 218), (142, 236), (142, 206), (142, 224)]):
        y = 162 + i * 24
        ld.line([P(a, y), P(b, y)], fill=200, width=max(1, u(4 * k)))
    canvas.paste((120, 84, 40, 255), (0, 0), lines.filter(ImageFilter.GaussianBlur(0.4 * S)))

    # --- rolls at top and bottom ----------------------------------------------------------------
    for top in (True, False):
        roll = Image.new("L", (W, W), 0)
        rd = ImageDraw.Draw(roll)
        cy = 104 if top else 304
        a0, b0 = P(108, cy - 15); a1, b1 = P(276, cy + 15)
        rd.rounded_rectangle([a0, b0, a1, b1], radius=u(15 * k), fill=255)
        canvas.alpha_composite(shaded(W, S, roll, (238, 214, 160), (176, 136, 76), (92, 60, 24), u(3 * k), highlight=0.5))
        # rolled ends
        ends = Image.new("L", (W, W), 0)
        ed = ImageDraw.Draw(ends)
        for ex in (108, 276):
            c0, d0 = P(ex - 9, cy - 15); c1, d1 = P(ex + 9, cy + 15)
            ed.ellipse([c0, d0, c1, d1], fill=255)
        canvas.alpha_composite(shaded(W, S, ends, (206, 170, 110), (140, 100, 50), (92, 60, 24), u(2.5 * k), shadow=False, highlight=0))

    # --- red ribbon / wax seal at the bottom roll -----------------------------------------------
    seal = Image.new("L", (W, W), 0)
    sd = ImageDraw.Draw(seal)
    sd.polygon([P(146, 304), P(170, 304), P(166, 350), P(158, 340), P(150, 350)], fill=255)
    canvas.alpha_composite(shaded(W, S, seal, (214, 58, 48), (140, 24, 20), (70, 12, 10), u(2.5 * k), shadow=True, highlight=0.3))

    # --- map pin, bottom right ---------------------------------------------------------------------
    pin = Image.new("L", (W, W), 0)
    pd = ImageDraw.Draw(pin)
    pcx, pcy, r = 290, 262, 40
    c0, d0 = P(pcx - r, pcy - r); c1, d1 = P(pcx + r, pcy + r)
    pd.ellipse([c0, d0, c1, d1], fill=255)
    pd.polygon([P(pcx - r * 0.82, pcy + r * 0.45), P(pcx + r * 0.82, pcy + r * 0.45), P(pcx, pcy + r * 1.85)], fill=255)
    canvas.alpha_composite(shaded(W, S, pin, (236, 82, 64), (158, 28, 24), (60, 10, 8), u(4 * k), highlight=0.4))
    hole = Image.new("L", (W, W), 0)
    h0, i0 = P(pcx - 15, pcy - 15); h1, i1 = P(pcx + 15, pcy + 15)
    ImageDraw.Draw(hole).ellipse([h0, i0, h1, i1], fill=255)
    canvas.alpha_composite(shaded(W, S, hole, (255, 244, 214), (230, 206, 160), (90, 20, 16), u(2 * k), shadow=False, highlight=0))

    if framed:
        corner = Image.new("L", (W, W), 0)
        ImageDraw.Draw(corner).rounded_rectangle([0, 0, W, W], radius=u(64), fill=255)
        final = Image.new("RGBA", (W, W), (12, 26, 17, 255))
        final.paste(canvas, (0, 0), corner)
        canvas = final
    return canvas.resize((size, size), Image.LANCZOS)


logo = emblem(400, True).convert("RGB")
logo.save(os.path.join(OUT, "vr-logo.png"), "PNG", optimize=True)
logo.resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, "vr-logo-64.png"))
icon = emblem(64, False)
icon.save(os.path.join(OUT, "vr-icon.tga"), "TGA", compression=None)
icon.save(os.path.join(OUT, "vr-icon-preview.png"))
icon.resize((18, 18), Image.LANCZOS).resize((72, 72), Image.NEAREST).save(os.path.join(OUT, "vr-icon-18px.png"))
print("saved")

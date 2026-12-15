#!/usr/bin/env python3
"""Generate Pizza Technologies OS artwork: boot-animation frames, logo,
wordmark and wallpapers. All art is drawn in code, so it can be restyled
by changing the colours below and re-running:  python3 tools/make_art.py
"""
import math
import os
import random
import cairocffi as cairo

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLY = os.path.join(ROOT, "package/pizzatech-desktop/usr/share/plymouth/themes/pizzatech")
BG = os.path.join(ROOT, "package/pizzatech-desktop/usr/share/backgrounds/pizzatech")
PIX = os.path.join(ROOT, "package/pizzatech-desktop/usr/share/pixmaps")

# Brand palette
CHARCOAL = (0.086, 0.063, 0.055)   # #16100E background
CRUST = (0.851, 0.569, 0.247)      # #D9913F
CRUST_DARK = (0.659, 0.400, 0.153)
SAUCE = (0.902, 0.231, 0.180)      # #E63B2E
CHEESE = (1.000, 0.761, 0.239)     # #FFC23D
PEPPERONI = (0.690, 0.133, 0.110)
BASIL = (0.243, 0.580, 0.282)
CREAM = (1.0, 0.957, 0.902)

random.seed(7)
# Fixed topping layout (polar coords, fraction of radius) so frames stay consistent
PEPS = [(0.55, a) for a in (0.3, 1.9, 3.4, 5.0)] + [(0.22, 1.0), (0.25, 4.1), (0.7, 2.7), (0.68, 5.8)]
LEAVES = [(0.42, 0.9), (0.45, 3.9), (0.6, 2.2), (0.35, 5.4)]
BUBBLES = [(random.uniform(0.1, 0.78), random.uniform(0, 2 * math.pi), random.uniform(0.03, 0.06)) for _ in range(14)]


def draw_pizza(ctx, cx, cy, r, angle, slices_missing=0):
    """Draw a pizza at (cx, cy) radius r rotated by angle. slices_missing
    removes that many of the 8 slices (used for the progress-style frames)."""
    ctx.save()
    ctx.translate(cx, cy)
    ctx.rotate(angle)
    # clip to the slices that remain
    if slices_missing:
        ctx.move_to(0, 0)
        start = slices_missing * (2 * math.pi / 8)
        ctx.arc(0, 0, r * 1.05, start, 2 * math.pi)
        ctx.close_path()
        ctx.clip()
    # crust
    ctx.arc(0, 0, r, 0, 2 * math.pi)
    ctx.set_source_rgb(*CRUST_DARK)
    ctx.fill()
    ctx.arc(0, 0, r * 0.96, 0, 2 * math.pi)
    ctx.set_source_rgb(*CRUST)
    ctx.fill()
    # sauce + cheese
    ctx.arc(0, 0, r * 0.84, 0, 2 * math.pi)
    ctx.set_source_rgb(*SAUCE)
    ctx.fill()
    ctx.arc(0, 0, r * 0.80, 0, 2 * math.pi)
    ctx.set_source_rgb(*CHEESE)
    ctx.fill()
    for fr, a, br in BUBBLES:
        ctx.arc(fr * r * math.cos(a), fr * r * math.sin(a), br * r, 0, 2 * math.pi)
        ctx.set_source_rgba(1, 0.88, 0.55, 0.9)
        ctx.fill()
    # pepperoni
    for fr, a in PEPS:
        x, y = fr * r * math.cos(a), fr * r * math.sin(a)
        ctx.arc(x, y, r * 0.12, 0, 2 * math.pi)
        ctx.set_source_rgb(*PEPPERONI)
        ctx.fill()
        ctx.arc(x - r * 0.03, y - r * 0.03, r * 0.035, 0, 2 * math.pi)
        ctx.set_source_rgba(1, 1, 1, 0.18)
        ctx.fill()
    # basil leaves
    for fr, a in LEAVES:
        x, y = fr * r * math.cos(a), fr * r * math.sin(a)
        ctx.save()
        ctx.translate(x, y)
        ctx.rotate(a * 2)
        ctx.scale(1, 0.5)
        ctx.arc(0, 0, r * 0.08, 0, 2 * math.pi)
        ctx.restore()
        ctx.set_source_rgb(*BASIL)
        ctx.fill()
    # slice cuts
    ctx.set_line_width(max(1.5, r * 0.025))
    ctx.set_source_rgba(*CRUST_DARK, 0.85)
    for i in range(8):
        a = i * 2 * math.pi / 8
        ctx.move_to(0, 0)
        ctx.line_to(r * 0.98 * math.cos(a), r * 0.98 * math.sin(a))
        ctx.stroke()
    ctx.restore()


def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def text(ctx, s, x, y, size, rgb, weight=cairo.FONT_WEIGHT_BOLD, center=True, spacing=0):
    ctx.select_font_face("Inter", cairo.FONT_SLANT_NORMAL, weight)
    ctx.set_font_size(size)
    ctx.set_source_rgb(*rgb)
    if spacing:
        widths = [ctx.text_extents(ch)[4] + spacing for ch in s]
        total = sum(widths) - spacing
        cx = x - total / 2 if center else x
        for ch, w in zip(s, widths):
            ctx.move_to(cx, y)
            ctx.show_text(ch)
            cx += w
    else:
        ext = ctx.text_extents(s)
        ctx.move_to(x - ext[4] / 2 if center else x, y)
        ctx.show_text(s)


def make_frames(n=48, size=256):
    os.makedirs(PLY, exist_ok=True)
    for i in range(n):
        s, c = surface(size, size)
        draw_pizza(c, size / 2, size / 2, size * 0.46, i * 2 * math.pi / n)
        s.write_to_png(os.path.join(PLY, f"pizza-{i:02d}.png"))


def make_wordmark():
    s, c = surface(900, 150)
    text(c, "PIZZA TECHNOLOGIES", 450, 70, 58, CREAM, spacing=6)
    text(c, "SECURE WORKSPACE", 450, 125, 24, CHEESE, weight=cairo.FONT_WEIGHT_NORMAL, spacing=8)
    s.write_to_png(os.path.join(PLY, "wordmark.png"))


def make_ui_bits():
    # password entry box and bullet for the disk-encryption prompt
    s, c = surface(420, 56)
    c.rectangle(0, 0, 420, 56)
    c.set_source_rgba(1, 1, 1, 0.08)
    c.fill()
    c.rectangle(1, 1, 418, 54)
    c.set_line_width(2)
    c.set_source_rgb(*CHEESE)
    c.stroke()
    s.write_to_png(os.path.join(PLY, "entry.png"))
    s, c = surface(16, 16)
    c.arc(8, 8, 6, 0, 2 * math.pi)
    c.set_source_rgb(*CHEESE)
    c.fill()
    s.write_to_png(os.path.join(PLY, "bullet.png"))
    # progress bar track + fill
    for name, rgb, a in (("progress-track.png", CREAM, 0.15), ("progress-fill.png", SAUCE, 1.0)):
        s, c = surface(420, 6)
        c.rectangle(0, 0, 420, 6)
        c.set_source_rgba(*rgb, a)
        c.fill()
        s.write_to_png(os.path.join(PLY, name))


def make_logo():
    os.makedirs(PIX, exist_ok=True)
    for sz, name in ((512, "pizzatech-logo.png"), (128, "pizzatech-logo-128.png")):
        s, c = surface(sz, sz)
        draw_pizza(c, sz / 2, sz / 2, sz * 0.47, -math.pi / 8)
        s.write_to_png(os.path.join(PIX, name))


def make_wallpaper(w=3840, h=2160, variant="dark"):
    os.makedirs(BG, exist_ok=True)
    s, c = surface(w, h)
    if variant == "dark":
        g = cairo.RadialGradient(w * 0.7, h * 0.45, 0, w * 0.7, h * 0.45, w * 0.8)
        g.add_color_stop_rgb(0, 0.20, 0.10, 0.07)
        g.add_color_stop_rgb(1, *CHARCOAL)
        fg = CREAM
    else:
        g = cairo.RadialGradient(w * 0.7, h * 0.45, 0, w * 0.7, h * 0.45, w * 0.8)
        g.add_color_stop_rgb(0, 1.0, 0.93, 0.80)
        g.add_color_stop_rgb(1, 0.97, 0.84, 0.66)
        fg = (0.25, 0.12, 0.08)
    c.rectangle(0, 0, w, h)
    c.set_source(g)
    c.fill()
    # soft ring pattern behind the pizza
    for k in range(6):
        c.arc(w * 0.7, h * 0.45, h * (0.36 + k * 0.09), 0, 2 * math.pi)
        c.set_line_width(3)
        c.set_source_rgba(*CHEESE, 0.10 - k * 0.014)
        c.stroke()
    draw_pizza(c, w * 0.7, h * 0.45, h * 0.30, 0.2, slices_missing=1)
    # the missing slice, pulled out
    c.save()
    mid = 0.2 + math.pi / 8
    c.translate(w * 0.7 + h * 0.06 * math.cos(mid), h * 0.45 + h * 0.06 * math.sin(mid))
    c.move_to(0, 0)
    c.arc(0, 0, h * 0.30 * 1.05, 0.2, 0.2 + 2 * math.pi / 8)
    c.close_path()
    c.clip()
    draw_pizza(c, 0, 0, h * 0.30, 0.2)
    c.restore()
    text(c, "PIZZA TECHNOLOGIES", w * 0.08, h * 0.82, h * 0.045, fg, center=False, spacing=h * 0.004)
    s.write_to_png(os.path.join(BG, f"pizzatech-{variant}.png"))


if __name__ == "__main__":
    make_frames()
    make_wordmark()
    make_ui_bits()
    make_logo()
    make_wallpaper(variant="dark")
    make_wallpaper(variant="light")
    print("artwork written")

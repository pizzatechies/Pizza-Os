#!/usr/bin/env python3
"""Generate the Pizza Technologies OS artwork from the company logo.

The logo is artwork/pizzatech-logo.svg, taken from the company website
(pizzatechnologies.dpdns.org). Its shapes are redrawn here with cairo, so the
boot animation, login screen, splash, icons and wallpaper all match it and can
be regenerated at any size. The boot animation replays the website's own
loading animation (arcs draw in, dots pop in, the slice drops in, the text
fades in), then a gold shimmer loops until the boot finishes.

Needs:  pip install cairocffi fonttools pillow
        tools/get-fonts.sh   (the website's fonts, into tools/fonts/)
Run:    python3 tools/make_art.py
"""
import math
import os
import sys

import cairocffi as cairo
from fontTools.pens.basePen import BasePen
from fontTools.ttLib import TTFont
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PKG = os.path.join(ROOT, "package/pizzatech-desktop")
PLY = os.path.join(PKG, "usr/share/plymouth/themes/pizzatech")
BG = os.path.join(PKG, "usr/share/backgrounds/pizzatech")
PIX = os.path.join(PKG, "usr/share/pixmaps")
ICONS = os.path.join(PKG, "usr/share/icons/hicolor")
FONTS = os.path.join(ROOT, "tools/fonts")


def hexrgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


# Brand palette, from the website's stylesheet
NIGHT = hexrgb("#07060a")      # page background
NIGHT_2 = hexrgb("#0d0a12")
NIGHT_3 = hexrgb("#141019")
ICON_BG = hexrgb("#0b090e")    # behind the emblem in the favicon
CREAM = hexrgb("#f7efe5")      # text
MUTED = hexrgb("#a99d92")
GOLD = hexrgb("#e0b25a")
GOLD_STOPS = [(0, "#f8e3a3"), (0.35, "#e0b25a"), (0.6, "#f3d07e"), (1, "#b58232")]
WORDMARK_STOPS = [(0, "#f8e3a3"), (0.4, "#e0b25a"), (0.65, "#f3d07e"), (1, "#b58232")]

# ---- The logo, in the SVG's 400 x 400 coordinates ----
DOTS = [(63.5, 234.3, 3.2), (63.1, 207.4, 5.6), (51.4, 186.3, 5.6), (63.8, 163.7, 4.6),
        (69.1, 143.9, 4.6), (68.8, 120.8, 3.2), (86.5, 94.0, 2.6), (111.3, 75.4, 3.2),
        (124.3, 55.7, 3.8), (153.2, 49.8, 5.6), (177.9, 38.3, 3.2), (201.1, 41.6, 3.2),
        (228.3, 44.8, 2.6), (258.3, 52.5, 4.6), (285.0, 71.9, 3.8), (313.7, 84.0, 3.8),
        (328.4, 107.0, 6.8), (330.7, 143.9, 3.8), (353.1, 169.1, 6.8), (348.9, 198.8, 2.6),
        (342.1, 220.7, 3.8), (336.8, 243.2, 2.6)]
# (x1, y1, x2, y2, radius, large-arc, sweep, stroke width)
ARCS = [(259.0, 87.8, 97.8, 249.0, 118, 0, 0, 4.5),
        (317.7, 198.2, 187.7, 307.4, 118, 0, 1, 10)]
ARC_DASH = 420  # the website draws each arc in with stroke-dasharray 420
TEXT = "TECHNOLOGIES"
TEXT_ARC = (51.5, 244.0, 348.5, 244.0, 158, 0, 0)
TEXT_SIZE, TEXT_SPACING = 31, 4


def gold(ctx, x0=70, y0=40, x1=330, y1=360, stops=GOLD_STOPS):
    g = cairo.LinearGradient(x0, y0, x1, y1)
    for off, colour in stops:
        g.add_color_stop_rgb(off, *hexrgb(colour))
    ctx.set_source(g)


def svg_arc(x1, y1, x2, y2, r, large, sweep):
    """Centre, start angle and signed sweep of an SVG arc (SVG spec F.6.5)."""
    xp, yp = (x1 - x2) / 2, (y1 - y2) / 2
    num = max(0.0, r * r * r * r - r * r * yp * yp - r * r * xp * xp)
    coef = math.sqrt(num / (r * r * yp * yp + r * r * xp * xp))
    if large == sweep:
        coef = -coef
    cxp, cyp = coef * yp, -coef * xp
    cx, cy = cxp + (x1 + x2) / 2, cyp + (y1 + y2) / 2
    t1 = math.atan2((yp - cyp) / r, (xp - cxp) / r)
    t2 = math.atan2((-yp - cyp) / r, (-xp - cxp) / r)
    dt = t2 - t1
    if sweep == 0 and dt > 0:
        dt -= 2 * math.pi
    elif sweep == 1 and dt < 0:
        dt += 2 * math.pi
    return cx, cy, t1, dt


def quad(ctx, qx, qy, x, y):
    """SVG Q command as a cairo cubic."""
    x0, y0 = ctx.get_current_point()
    ctx.curve_to(x0 + 2 / 3 * (qx - x0), y0 + 2 / 3 * (qy - y0),
                 x + 2 / 3 * (qx - x), y + 2 / 3 * (qy - y), x, y)


def slice_path(ctx):
    ctx.move_to(146, 124)
    quad(ctx, 200, 100, 254, 124)
    ctx.line_to(249, 140)
    quad(ctx, 200, 120, 151, 140)
    ctx.close_path()
    ctx.move_to(153, 146)
    quad(ctx, 200, 128, 247, 146)
    ctx.line_to(204.5, 283)
    quad(ctx, 200, 294, 195.5, 283)
    ctx.close_path()


def slice_mask(mc):
    """The SVG mask on the slice: white shows, black cuts out (eyes, grill, rings)."""
    def show(on):
        mc.set_source_rgba(0, 0, 0, 1 if on else 0)

    def circle(x, y, r, on):
        show(on)
        mc.arc(x, y, r, 0, 2 * math.pi)
        mc.fill()

    mc.set_operator(cairo.OPERATOR_SOURCE)
    show(True)
    mc.paint()
    circle(180, 163, 10, False)
    circle(220, 163, 10, False)
    show(False)
    mc.set_line_width(3.2)
    for y, half in ((184, 31.2), (192, 28.7), (200, 26.2), (208, 23.7), (216, 21.2), (224, 18.7)):
        mc.move_to(200 - half, y)
        quad(mc, 200, y + 3, 200 + half, y)
        mc.stroke()
    for x, y, rings in ((200, 204, (15, 11, 5.5)), (200, 256, (9.5, 7, 3.8))):
        for r, on in zip(rings, (False, True, False)):
            circle(x, y, r, on)


class CairoPen(BasePen):
    def __init__(self, glyphset, ctx):
        super().__init__(glyphset)
        self.ctx = ctx

    def _moveTo(self, p):
        self.ctx.move_to(*p)

    def _lineTo(self, p):
        self.ctx.line_to(*p)

    def _curveToOne(self, p1, p2, p3):
        self.ctx.curve_to(*p1, *p2, *p3)

    def _closePath(self):
        self.ctx.close_path()


class Font:
    def __init__(self, filename):
        path = os.path.join(FONTS, filename)
        if not os.path.exists(path):
            sys.exit(f"Missing {path}. Run tools/get-fonts.sh first.")
        self.tt = TTFont(path)
        self.upm = self.tt["head"].unitsPerEm
        self.cmap = self.tt.getBestCmap()
        self.glyphs = self.tt.getGlyphSet()

    def glyph(self, ch):
        return self.glyphs[self.cmap[ord(ch)]]

    def width(self, s, size, spacing=0):
        return sum(self.glyph(ch).width * size / self.upm + spacing for ch in s)

    def draw(self, ctx, s, x, y, size, spacing=0):
        """Add the outline of s, baseline at (x, y), to the current path."""
        k = size / self.upm
        for ch in s:
            g = self.glyph(ch)
            ctx.save()
            ctx.translate(x, y)
            ctx.scale(k, -k)
            g.draw(CairoPen(self.glyphs, ctx))
            ctx.restore()
            x += g.width * k + spacing
        return x


FONT_LOGO = FONT_PIZZA = FONT_TECH = None


def load_fonts():
    global FONT_LOGO, FONT_PIZZA, FONT_TECH
    FONT_LOGO = Font("SpaceGrotesk-SemiBold.ttf")
    FONT_PIZZA = Font("Syne-Bold.ttf")
    FONT_TECH = Font("Syne-ExtraBold.ttf")


def text_on_arc(ctx):
    """TECHNOLOGIES along the bottom arc, centred, as the SVG's textPath does."""
    cx, cy, t1, dt = svg_arc(*TEXT_ARC)
    r = TEXT_ARC[4]
    length = r * abs(dt)
    k = TEXT_SIZE / FONT_LOGO.upm
    advances = [FONT_LOGO.glyph(ch).width * k + TEXT_SPACING for ch in TEXT]
    s = length / 2 - sum(advances) / 2
    direction = 1 if dt > 0 else -1
    for ch, adv in zip(TEXT, advances):
        glyph_adv = adv - TEXT_SPACING
        mid = s + glyph_adv / 2
        theta = t1 + direction * mid / r
        px, py = cx + r * math.cos(theta), cy + r * math.sin(theta)
        tx, ty = -math.sin(theta) * direction, math.cos(theta) * direction
        ctx.save()
        ctx.translate(px - tx * glyph_adv / 2, py - ty * glyph_adv / 2)
        ctx.rotate(math.atan2(ty, tx))
        ctx.scale(k, -k)
        FONT_LOGO.glyph(ch).draw(CairoPen(FONT_LOGO.glyphs, ctx))
        ctx.restore()
        s += adv


# ---- Animation timing, copied from the website's preloader CSS ----
def cubic_bezier(x1, y1, x2, y2):
    def curve(a1, a2, t):
        return 3 * a1 * t * (1 - t) ** 2 + 3 * a2 * t * t * (1 - t) + t ** 3

    def ease(x):
        if x <= 0:
            return 0.0
        if x >= 1:
            return 1.0
        lo, hi = 0.0, 1.0
        for _ in range(40):
            mid = (lo + hi) / 2
            if curve(x1, x2, mid) < x:
                lo = mid
            else:
                hi = mid
        return curve(y1, y2, (lo + hi) / 2)
    return ease


EASE = cubic_bezier(0.2, 0.7, 0.2, 1)         # --ease
EASE_BACK = cubic_bezier(0.34, 1.56, 0.64, 1)  # --ease-back (overshoots)


def progress(t, start, duration, ease):
    return ease((t - start) / duration)


def intro_state(t):
    """Logo state t seconds into the website's preloader animation."""
    return {
        "arcs": [progress(t, 0.15, 1.2, EASE), progress(t, 0.45, 1.2, EASE)],
        "dots": [progress(t, 0.25 + i * 0.05, 0.5, EASE_BACK) for i in range(len(DOTS))],
        "slice": progress(t, 0.55, 0.9, EASE_BACK),
        "text": progress(t, 1.1, 0.8, EASE),
    }


FULL = {"arcs": [1, 1], "dots": [1] * len(DOTS), "slice": 1, "text": 1}


def draw_logo(ctx, w, h, state=FULL, text=True):
    """Draw the logo (400-unit space, already mapped by ctx's matrix) onto ctx.
    w and h are the device size of ctx's surface."""
    m = ctx.get_matrix()
    # arcs, drawn in as the website does with stroke-dashoffset
    gold(ctx)
    ctx.set_line_cap(cairo.LINE_CAP_ROUND)
    for (x1, y1, x2, y2, r, large, sweep, width), p in zip(ARCS, state["arcs"]):
        cx, cy, t1, dt = svg_arc(x1, y1, x2, y2, r, large, sweep)
        frac = min(1.0, ARC_DASH * p / (r * abs(dt)))
        if frac <= 0:
            continue
        ctx.new_path()
        (ctx.arc if dt > 0 else ctx.arc_negative)(cx, cy, r, t1, t1 + frac * dt)
        ctx.set_line_width(width)
        ctx.stroke()
    # dots pop in, each from its own centre
    for (x, y, r), scale in zip(DOTS, state["dots"]):
        if scale > 0:
            ctx.arc(x, y, r * scale, 0, 2 * math.pi)
            ctx.fill()
    # slice drops in from 26 units above, fading in, with its mask
    q = state["slice"]
    if q > 0:
        dy = -26 * (1 - q)
        piece = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
        pc = cairo.Context(piece)
        pc.set_matrix(m)
        pc.translate(0, dy)
        gold(pc)
        slice_path(pc)
        pc.fill()
        mask = cairo.ImageSurface(cairo.FORMAT_A8, w, h)
        mc = cairo.Context(mask)
        mc.set_matrix(m)
        mc.translate(0, dy)
        slice_mask(mc)
        pc.identity_matrix()
        pc.set_operator(cairo.OPERATOR_DEST_IN)
        pc.set_source_surface(mask, 0, 0)
        pc.paint()
        ctx.save()
        ctx.identity_matrix()
        ctx.set_source_surface(piece, 0, 0)
        ctx.paint_with_alpha(min(1.0, q))
        ctx.restore()
    if text and state["text"] > 0:
        ctx.push_group()
        gold(ctx)
        text_on_arc(ctx)
        ctx.fill()
        ctx.pop_group_to_source()
        ctx.paint_with_alpha(state["text"])


def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    c = cairo.Context(s)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def to_pil(s):
    """cairo ARGB32 (premultiplied BGRA) to a PIL RGBA image."""
    s.flush()
    img = Image.frombuffer("RGBA", (s.get_width(), s.get_height()), bytes(s.get_data()), "raw", "BGRa", s.get_stride(), 1)
    return img.copy()


def glow(img, sigma, colour=GOLD, alpha=0.35):
    """CSS drop-shadow(0 0 <blur> rgba(gold, .35)) under img."""
    a = img.getchannel("A").filter(ImageFilter.GaussianBlur(sigma)).point(lambda v: int(v * alpha))
    shadow = Image.new("RGBA", img.size, tuple(int(c * 255) for c in colour) + (0,))
    shadow.putalpha(a)
    return Image.alpha_composite(shadow, img)


def shimmer(s, c, pos):
    """A light band across the gold, pos 0..1 from top-left to bottom-right."""
    w, h = s.get_width(), s.get_height()
    band = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    bc = cairo.Context(band)
    centre = -0.25 + 1.5 * pos
    g = cairo.LinearGradient(0, 0, w, h)
    for off, a in ((centre - 0.12, 0), (centre, 0.6), (centre + 0.12, 0)):
        if 0 <= off <= 1:
            g.add_color_stop_rgba(off, 1, 0.98, 0.9, a)
    bc.set_source(g)
    bc.paint()
    bc.set_operator(cairo.OPERATOR_DEST_IN)
    bc.set_source_surface(s, 0, 0)
    bc.paint()
    c.save()
    c.identity_matrix()
    c.set_source_surface(band, 0, 0)
    c.paint()
    c.restore()


def logo_image(size, state=FULL, canvas=None, text=True, glow_sigma=None, shine=None,
               box=(0, 0, 400, 400)):
    """The logo (the SVG's box mapped to size x size), centred on a canvas."""
    canvas = canvas or size
    s, c = surface(canvas, canvas)
    off = (canvas - size) / 2
    k = size / max(box[2], box[3])
    c.translate(off, off)
    c.scale(k, k)
    c.translate(-box[0], -box[1])
    draw_logo(c, canvas, canvas, state, text=text)
    if shine is not None:
        shimmer(s, c, shine)
    img = to_pil(s)
    if glow_sigma:
        img = glow(img, glow_sigma)
    return img


# ---- Outputs ----
FRAME_CANVAS, FRAME_LOGO = 360, 280   # boot frames: logo plus room for its glow
INTRO_FRAMES, LOOP_FRAMES, FPS = 48, 36, 25


def make_frames():
    os.makedirs(PLY, exist_ok=True)
    for old in os.listdir(PLY):
        if old.startswith(("pizza-", "logo-intro-", "logo-loop-")) and old.endswith(".png"):
            os.remove(os.path.join(PLY, old))
    sigma = FRAME_LOGO * 14 / 190  # the website's 28px glow on its 190px logo
    for i in range(INTRO_FRAMES):
        t = i / FPS if i < INTRO_FRAMES - 1 else 2.0  # last frame: fully built
        img = logo_image(FRAME_LOGO, intro_state(t), FRAME_CANVAS, glow_sigma=sigma)
        img.save(os.path.join(PLY, f"logo-intro-{i:02d}.png"), optimize=True)
    sweep = 24  # the shimmer crosses in 24 frames, then rests for the rest of the loop
    for i in range(LOOP_FRAMES):
        shine = i / (sweep - 1) if i < sweep else None
        img = logo_image(FRAME_LOGO, FULL, FRAME_CANVAS, glow_sigma=sigma, shine=shine)
        img.save(os.path.join(PLY, f"logo-loop-{i:02d}.png"), optimize=True)


def wordmark(height):
    """'PizzaTechnologies' as on the website: Syne, 'Technologies' in gold."""
    size = height / 1.25
    gap = size * 4 / 19
    track = -0.02 * size
    w_pizza = FONT_PIZZA.width("Pizza", size, track)
    w_tech = FONT_TECH.width("Technologies", size, track)
    pad = int(size * 0.2)
    width = int(w_pizza + gap + w_tech + 2 * pad)
    s, c = surface(width, int(height))
    base = height * 0.78
    FONT_PIZZA.draw(c, "Pizza", pad, base, size, track)
    c.set_source_rgb(*CREAM)
    c.fill()
    x = pad + w_pizza + gap
    FONT_TECH.draw(c, "Technologies", x, base, size, track)
    gold(c, x, 0, x + w_tech, w_tech * math.tan(math.radians(30)), WORDMARK_STOPS)
    c.fill()
    return s


def make_wordmark():
    wordmark(150).write_to_png(os.path.join(PLY, "wordmark.png"))


def make_ui_bits():
    # password entry box and bullet for the disk-encryption prompt
    s, c = surface(420, 52)
    c.new_sub_path()
    c.arc(26, 26, 25, math.pi / 2, 3 * math.pi / 2)
    c.arc(394, 26, 25, -math.pi / 2, math.pi / 2)
    c.close_path()
    c.set_source_rgba(1, 1, 1, 0.05)
    c.fill_preserve()
    c.set_line_width(2)
    c.set_source_rgb(*GOLD)
    c.stroke()
    s.write_to_png(os.path.join(PLY, "entry.png"))
    s, c = surface(16, 16)
    c.arc(8, 8, 6, 0, 2 * math.pi)
    c.set_source_rgb(*GOLD)
    c.fill()
    s.write_to_png(os.path.join(PLY, "bullet.png"))
    # progress bar track + fill
    s, c = surface(420, 4)
    c.set_source_rgba(*CREAM, 0.12)
    c.paint()
    s.write_to_png(os.path.join(PLY, "progress-track.png"))
    s, c = surface(420, 4)
    gold(c, 0, 0, 420, 0, WORDMARK_STOPS)
    c.paint()
    s.write_to_png(os.path.join(PLY, "progress-fill.png"))


ICON_BOX = (40, 18, 320, 316)  # the favicon's view of the logo: emblem only


def icon(size, background):
    s, c = surface(size, size)
    k = size / 320
    c.scale(k, k)
    if background:  # the favicon's dark rounded square
        x, y, w, h, r = 0, 0, 320, 316, 70
        c.new_sub_path()
        c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
        c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
        c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
        c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
        c.close_path()
        c.set_source_rgb(*ICON_BG)
        c.fill()
    c.translate(-40, -18)
    draw_logo(c, size, size, text=False)
    return s


def make_icons():
    # pizzatech: app icon (dark tile, like the website favicon)
    # pizzatech-emblem: the emblem alone, for the menu button on the dark panel
    for name, background in (("pizzatech", True), ("pizzatech-emblem", False)):
        for size in (16, 22, 24, 32, 48, 64, 128, 256, 512):
            d = os.path.join(ICONS, f"{size}x{size}/apps")
            os.makedirs(d, exist_ok=True)
            icon(size, background).write_to_png(os.path.join(d, f"{name}.png"))
    # full logo with its text, for the About page and anything that wants a picture
    os.makedirs(PIX, exist_ok=True)
    for size, name in ((512, "pizzatech-logo.png"), (128, "pizzatech-logo-128.png")):
        logo_image(size, FULL).save(os.path.join(PIX, name), optimize=True)


def make_wallpaper(w=3840, h=2160):
    os.makedirs(BG, exist_ok=True)
    s, c = surface(w, h)
    cx, cy = w * 0.68, h * 0.47
    g = cairo.RadialGradient(cx, cy, 0, cx, cy, w * 0.75)
    g.add_color_stop_rgb(0, *NIGHT_3)
    g.add_color_stop_rgb(0.55, *NIGHT_2)
    g.add_color_stop_rgb(1, *NIGHT)
    c.set_source(g)
    c.paint()
    # faint orbits echoing the logo's ring of dots
    for k in range(5):
        c.arc(cx, cy, h * (0.42 + k * 0.11), 0, 2 * math.pi)
        c.set_line_width(2)
        c.set_source_rgba(*GOLD, 0.06 - k * 0.01)
        c.stroke()
    img = to_pil(s).convert("RGBA")
    size = int(h * 0.66)
    logo = logo_image(size, FULL, int(size * 1.4), glow_sigma=size * 14 / 190)
    img.alpha_composite(logo, (int(cx - logo.width / 2), int(cy - logo.height / 2 + h * 0.03)))
    mark = to_pil(wordmark(int(h * 0.075)))
    img.alpha_composite(mark, (int(w * 0.08 - h * 0.012), int(h * 0.80)))
    img.convert("RGB").save(os.path.join(BG, "pizzatech-dark.png"), optimize=True)


if __name__ == "__main__":
    load_fonts()
    make_frames()
    make_wordmark()
    make_ui_bits()
    make_icons()
    make_wallpaper()
    print("artwork written")

#!/usr/bin/env python3
"""
Genera los recursos pesados de Play Music (todo original, hecho con código):
  - assets/wallpapers : fondos HD (JPG)
  - assets/videos     : fondos animados en bucle (MP4)
  - assets/sounds     : sonidos para dormir en bucle perfecto (WAV)
  - assets/fonts      : tipografías abiertas (se descargan de Google Fonts)
Uso:  python3 make_assets.py            (todo)
      python3 make_assets.py --quick    (prueba rápida, pocos y pequeños)
      python3 make_assets.py --only sounds
"""
import json, math, os, subprocess, sys, time, urllib.request, wave
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.environ.get("ASSETS_DIR", "assets")
QUICK = "--quick" in sys.argv
ONLY = sys.argv[sys.argv.index("--only") + 1] if "--only" in sys.argv else None
VSLICE = sys.argv[sys.argv.index("--vids") + 1] if "--vids" in sys.argv else None  # ej. 0:3 (solo pruebas)


def mk(p):
    os.makedirs(p, exist_ok=True)
    return p


def want(name):
    return ONLY is None or ONLY == name


# ---------------------------------------------------------------------------
# utilidades de imagen
# ---------------------------------------------------------------------------
def fbm(w, h, seed, octaves=5, base=3, persistence=0.5):
    """Ruido suave de varias capas, valores 0..1."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        gw = base * 2 ** o + 1
        gh = max(2, int(gw * h / w) + 1)
        g = rng.random((gh, gw)).astype(np.float32)
        im = Image.fromarray(g, mode="F").resize((w, h), Image.BICUBIC)
        out += amp * np.asarray(im, np.float32)
        tot += amp
        amp *= persistence
    out /= tot
    lo, hi = out.min(), out.max()
    return (out - lo) / (hi - lo + 1e-6)


def grad(t, cols):
    """Mapa de color: t (0..1) -> RGB 0..1 recorriendo la lista de colores."""
    c = np.array(cols, np.float32) / 255.0
    n = len(c) - 1
    t = np.clip(t, 0, 1) * n
    i = np.minimum(t.astype(np.int32), n - 1)
    f = (t - i)[..., None]
    return c[i] * (1 - f) + c[i + 1] * f


def rgb(c):
    return np.array(c, np.float32) / 255.0


def finish(img, seed, grain=1.6, vignette=0.28):
    h, w = img.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx / w - 0.5) * 1.1) ** 2 + ((yy / h - 0.5) * 0.9) ** 2)
    img = img * (1 - vignette * np.clip(d * 1.5, 0, 1) ** 2)[..., None]
    rng = np.random.default_rng(seed + 99)
    img = img + rng.normal(0, grain / 255.0, img.shape).astype(np.float32)
    return Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))


def coords(w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    return xx / w, yy / h


def stars(img, seed, density=0.0009, strength=1.0):
    h, w = img.shape[:2]
    rng = np.random.default_rng(seed + 5)
    n = int(w * h * density)
    xs, ys = rng.integers(0, w, n), rng.integers(0, h, n)
    br = rng.random(n) ** 3 * strength
    img[ys, xs] = np.maximum(img[ys, xs], br[:, None])
    return img


# ---------------------------------------------------------------------------
# FONDOS HD (12 estilos x 4 paletas = 48)
# ---------------------------------------------------------------------------
PALETTES = {
    "violeta": [(14, 8, 40), (88, 28, 170), (236, 72, 153), (251, 191, 36)],
    "oceano": [(3, 10, 30), (6, 78, 140), (34, 211, 238), (224, 242, 254)],
    "bosque": [(3, 18, 14), (6, 95, 70), (52, 211, 153), (253, 230, 138)],
    "fuego": [(20, 4, 10), (153, 27, 27), (249, 115, 22), (254, 240, 138)],
    "rosa": [(30, 8, 30), (157, 23, 77), (244, 114, 182), (254, 226, 226)],
    "dorado": [(20, 12, 4), (120, 53, 15), (245, 158, 11), (254, 243, 199)],
    "medianoche": [(4, 6, 20), (30, 27, 75), (99, 102, 241), (199, 210, 254)],
    "hielo": [(8, 20, 35), (14, 116, 144), (125, 211, 252), (240, 249, 255)],
}
PNAMES = {"violeta": ("Violeta", "Violet"), "oceano": ("Océano", "Ocean"),
          "bosque": ("Bosque", "Forest"), "fuego": ("Fuego", "Fire"),
          "rosa": ("Rosa", "Pink"), "dorado": ("Dorado", "Gold"),
          "medianoche": ("Medianoche", "Midnight"), "hielo": ("Hielo", "Ice")}


def wp_mesh(w, h, seed, c):
    rng = np.random.default_rng(seed)
    x, y = coords(w, h)
    x = x * (w / h)
    img = np.zeros((h, w, 3), np.float32)
    ws = np.zeros((h, w, 1), np.float32)
    for i in range(7):
        cx, cy, r = rng.random() * w / h, rng.random(), 0.22 + rng.random() * 0.3
        wg = np.exp(-(((x - cx) ** 2 + (y - cy) ** 2) / (r * r)) * 2.4)[..., None]
        img += wg * rgb(c[(i + 1) % 4])
        ws += wg
    return img / (ws + 1e-4) * 0.9 + 0.04


def wp_aurora(w, h, seed, c):
    x, y = coords(w, h)
    img = grad(y, [c[0], tuple(int(v * 0.5) for v in c[1]), c[0]]) * 0.9
    n = fbm(w, h, seed, 4, 2)
    for k in range(3):
        ph = k * 2.1 + seed
        curve = 0.28 + 0.13 * k + 0.07 * np.sin(x * 5 + ph) + 0.05 * np.sin(x * 11 + ph * 2) + 0.10 * (n - 0.5)
        d = y - curve
        rays = 0.55 + 0.45 * np.sin(x * 70 + n * 9 + ph)
        g = np.exp(-(d ** 2) / 0.006) * np.where(d > 0, np.exp(-d * 7), 1.0) * rays
        img += g[..., None] * rgb(c[1 + (k % 3)]) * 1.1
    return stars(np.clip(img, 0, 1), seed)


def wp_nebula(w, h, seed, c):
    a = fbm(w, h, seed, 6, 2)
    b = fbm(w, h, seed + 1, 5, 3)
    t = np.clip(a * 1.2 + b * 0.5 - 0.3, 0, 1)
    img = grad(t, c) * (0.45 + 0.8 * b[..., None])
    return stars(np.clip(img, 0, 1), seed, 0.0016)


def wp_waves(w, h, seed, c):
    x, y = coords(w, h)
    img = grad(y, [c[0], c[1]])
    for k in range(8):
        base = 0.25 + k * 0.095
        yy = base + 0.03 * np.sin(x * (4 + k) + seed + k) + 0.015 * np.sin(x * 11 + k * 3)
        m = (y > yy)[..., None]
        col = grad(np.full_like(y, k / 8), c[1:])
        img = np.where(m, img * 0.55 + col * 0.45 + 0.02 * k, img)
    return img


def wp_synth(w, h, seed, c):
    x, y = coords(w, h)
    img = grad(y * 1.3, [c[0], c[1], c[2]])
    sx, sy, r = 0.5, 0.45, 0.2
    d = np.sqrt(((x - sx) * w / h) ** 2 + (y - sy) ** 2)
    sun = np.clip((r - d) / 0.01, 0, 1)
    bands = (np.sin(y * 150) > -0.2 + (y - 0.35) * 2.5).astype(np.float32)
    sunc = grad((y - (sy - r)) / (2 * r), [c[3], c[2]])
    img = np.where((sun > 0)[..., None] & (bands > 0)[..., None] | (sun > 0)[..., None] & (y < sy - 0.02)[..., None],
                   sunc, img)
    hor = 0.62
    grid = np.zeros_like(y)
    below = y > hor
    p = (y - hor) / (1 - hor + 1e-4)
    zdepth = 1 / (p + 0.03)
    gy = np.abs(np.sin(zdepth * 4.0)) < 0.06
    gx = np.abs(np.sin((x - 0.5) * zdepth * 22.0)) < 0.05 * np.minimum(zdepth, 4)
    grid = (gy | gx) & below
    img = np.where(below[..., None], img * 0.18 + 0.02, img)
    img += (grid * np.clip(p * 1.4, 0, 1))[..., None] * rgb(c[2]) * 1.2
    return np.clip(img, 0, 1)


def wp_bokeh(w, h, seed, c):
    rng = np.random.default_rng(seed)
    x, y = coords(w, h)
    img = grad(y, [c[0], c[1]]) * 0.8
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer, "RGBA")
    for _ in range(70):
        cx, cy, r = rng.random() * w, rng.random() * h, rng.uniform(0.02, 0.09) * w
        col = tuple(int(v) for v in c[1 + rng.integers(0, 3)])
        dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col + (int(rng.uniform(25, 95)),))
    layer = layer.filter(ImageFilter.GaussianBlur(w * 0.006))
    a = np.asarray(layer, np.float32) / 255.0
    return img * (1 - a[..., 3:4]) + a[..., :3] * a[..., 3:4] * 1.2 + a[..., :3] * 0.15


def wp_mountains(w, h, seed, c):
    x, y = coords(w, h)
    img = grad(y * 1.2, [c[3], c[2], c[1]])
    rng = np.random.default_rng(seed)
    sun_d = np.sqrt(((x - 0.7) * w / h) ** 2 + (y - 0.32) ** 2)
    img += np.exp(-sun_d * 14)[..., None] * rgb(c[3]) * 0.8
    for k in range(5):
        base = 0.45 + k * 0.1
        n1 = fbm(w, 8, seed + k, 5, 2)[0]
        ridge = base - 0.12 * np.interp(x[0], np.linspace(0, 1, len(n1)), n1) * (1 - k * 0.1)
        m = (y > ridge[None, :])[..., None]
        shade = grad(np.full_like(y, k / 5.0), [c[2], c[1], c[0]])
        img = np.where(m, shade * (0.5 + 0.08 * k), img)
    return np.clip(img, 0, 1)


def wp_topo(w, h, seed, c):
    f = fbm(w, h, seed, 5, 2)
    lines = (np.abs(np.sin(f * 38)) < 0.07).astype(np.float32)
    base = grad(f, [c[0], c[1]]) * 0.9
    return np.clip(base + lines[..., None] * rgb(c[3]) * 0.55, 0, 1)


def wp_ripples(w, h, seed, c):
    rng = np.random.default_rng(seed)
    x, y = coords(w, h)
    img = grad(y, [c[0], c[1]]) * 0.8
    for _ in range(4):
        cx, cy = rng.random() * w / h, rng.random()
        d = np.sqrt((x * w / h - cx) ** 2 + (y - cy) ** 2)
        img += (np.sin(d * 70) * 0.5 + 0.5)[..., None] * np.exp(-d * 4)[..., None] * rgb(c[2]) * 0.35
    return np.clip(img, 0, 1)


def wp_galaxy(w, h, seed, c):
    x, y = coords(w, h)
    dx, dy = (x - 0.5) * w / h, y - 0.5
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)
    arm = np.sin(2 * (th - r * 11) ) * 0.5 + 0.5
    n = fbm(w, h, seed, 5, 3)
    dens = np.exp(-r * 3.4) * (0.35 + 0.9 * arm ** 2) * (0.6 + 0.8 * n)
    img = grad(np.clip(dens * 1.5, 0, 1), [c[0], c[1], c[2], c[3]])
    img += np.exp(-r * 18)[..., None] * rgb(c[3]) * 0.9
    return stars(np.clip(img, 0, 1), seed, 0.0014)


def wp_liquid(w, h, seed, c):
    a = fbm(w, h, seed, 4, 2)
    b = fbm(w, h, seed + 7, 4, 2)
    x, y = coords(w, h)
    wx = a * 0.5
    t = np.sin((x + wx) * 5 + b * 6 + y * 3) * 0.5 + 0.5
    return grad(t, c) * 0.95


def wp_prism(w, h, seed, c):
    x, y = coords(w, h)
    u = (x * 0.55 + y * 0.35 + seed * 0.1) % 1.0
    stripes = np.floor(u * 9) / 9
    t = np.clip(stripes + 0.07 * np.sin(y * 18), 0, 1)
    img = grad(t, c)
    edge = np.abs((u * 9) % 1 - 0.5) > 0.47
    return np.clip(img * (0.85 + 0.25 * (y[..., None])) + edge[..., None] * 0.1, 0, 1)


WP_STYLES = [
    ("mesh", wp_mesh, "Degradado Suave", "Soft Gradient"),
    ("aurora", wp_aurora, "Aurora", "Aurora"),
    ("nebula", wp_nebula, "Nebulosa", "Nebula"),
    ("waves", wp_waves, "Olas", "Waves"),
    ("synth", wp_synth, "Atardecer Retro", "Retro Sunset"),
    ("bokeh", wp_bokeh, "Luces Bokeh", "Bokeh Lights"),
    ("mountains", wp_mountains, "Montañas", "Mountains"),
    ("topo", wp_topo, "Topografía", "Topography"),
    ("ripples", wp_ripples, "Ondas", "Ripples"),
    ("galaxy", wp_galaxy, "Galaxia", "Galaxy"),
    ("liquid", wp_liquid, "Líquido", "Liquid"),
    ("prism", wp_prism, "Prisma", "Prism"),
]


def make_wallpapers():
    d = mk(os.path.join(OUT, "wallpapers"))
    w, h = (270, 600) if QUICK else (1242, 2760)
    index, n = [], 0
    styles = WP_STYLES[:3] if QUICK else WP_STYLES
    pals = list(PALETTES.items())[:1] if QUICK else list(PALETTES.items())
    # se mezclan los estilos y las paletas para que cada fondo sea distinto
    for si, (sid, fn, es, en) in enumerate(styles):
        for pi, (pid, cols) in enumerate(pals):
            seed = 100 + si * 17 + pi * 5
            t0 = time.time()
            img = finish(fn(w, h, seed, cols), seed)
            name = f"wp_{n:02d}.jpg"
            img.save(os.path.join(d, name), quality=90, optimize=True, progressive=True)
            img.resize((216, 480), Image.LANCZOS).save(
                os.path.join(d, name.replace("wp_", "th_")), quality=80, optimize=True)
            index.append({"file": name, "es": f"{es} {PNAMES[pid][0]}", "en": f"{en} {PNAMES[pid][1]}"})
            n += 1
            print(f"  fondo {name} {es}/{pid} ({time.time() - t0:.1f}s)", flush=True)
    json.dump(index, open(os.path.join(d, "index.json"), "w"), ensure_ascii=False)


# ---------------------------------------------------------------------------
# FONDOS ANIMADOS (bucles perfectos de 12 s)
# ---------------------------------------------------------------------------
VW, VH, FPS, SECS = (288, 512, 12, 3) if QUICK else (720, 1280, 24, 12)
NF = FPS * SECS
TAU = 2 * math.pi


def frame_plasma(t, st):
    x, y = st["x"], st["y"]
    a = TAU * t
    v = (np.sin(x * 6 + a) + np.sin(y * 5 - a) + np.sin((x + y) * 4 + 2 * a) +
         np.sin(np.sqrt((x - .5) ** 2 + (y - .5) ** 2) * 14 - a)) / 4 * 0.5 + 0.5
    return grad(v, st["cols"])


def init_plasma(seed, cols):
    x, y = coords(VW, VH)
    return {"x": x, "y": y, "cols": cols}


def periodic_x(n):
    """Hace que un ruido se repita sin costura hacia los lados."""
    w = n.shape[1]
    a = np.sin(np.pi * np.arange(w) / w) ** 2
    return n * a[None, :] + np.roll(n, w // 2, axis=1) * (1 - a[None, :])


def init_aurora(seed, cols):
    x, y = coords(VW, VH)
    return {"x": x, "y": y, "cols": cols, "n": periodic_x(fbm(VW, VH, seed, 4, 2))}


def frame_aurora(t, st):
    x, y, c = st["x"], st["y"], st["cols"]
    a = TAU * t
    n = st["n"]
    off = int(t * VW)
    nn = np.roll(n, -off, axis=1)  # el ruido se desplaza una vuelta completa y vuelve a empezar
    img = grad(y, [c[0], tuple(int(v * .5) for v in c[1]), c[0]]) * 0.9
    for k in range(3):
        curve = 0.3 + .12 * k + .07 * np.sin(x * TAU + a + k) + .05 * np.sin(x * 2 * TAU - a * 2 + k) + .08 * (nn - .5)
        d = y - curve
        rays = .55 + .45 * np.sin(x * 60 + nn * 8 + a * (k + 1))
        g = np.exp(-(d ** 2) / .006) * np.where(d > 0, np.exp(-d * 7), 1.) * rays
        img += g[..., None] * rgb(c[1 + k % 3]) * 1.1
    return np.clip(img, 0, 1)


def init_galaxy(seed, cols):
    x, y = coords(VW, VH)
    dx, dy = (x - .5) * VW / VH, y - .5
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)
    rng = np.random.default_rng(seed)
    n = VW * VH // 900
    return {"r": r, "th": th, "cols": cols, "n": fbm(VW, VH, seed, 5, 3),
            "sx": rng.integers(0, VW, n), "sy": rng.integers(0, VH, n),
            "sb": rng.random(n), "sp": rng.random(n) * TAU}


def frame_galaxy(t, st):
    r, th, c = st["r"], st["th"], st["cols"]
    a = TAU * t
    arm = np.sin(2 * (th - r * 11 - a)) * .5 + .5   # gira una vuelta completa
    dens = np.exp(-r * 3.4) * (.35 + .9 * arm ** 2) * (.6 + .8 * st["n"])
    img = grad(np.clip(dens * 1.5, 0, 1), [c[0], c[1], c[2], c[3]])
    img += np.exp(-r * 18)[..., None] * rgb(c[3]) * .9
    tw = .55 + .45 * np.sin(a * 2 + st["sp"])  # parpadeo en bucle
    img[st["sy"], st["sx"]] = np.maximum(img[st["sy"], st["sx"]], (st["sb"] ** 2 * tw)[:, None])
    return np.clip(img, 0, 1)


def init_rain(seed, cols):
    rng = np.random.default_rng(seed)
    n = 70
    return {"cols": cols, "x": rng.random(n) * VW, "y0": rng.random(n) * VH,
            "ln": rng.uniform(.05, .16, n) * VH, "sp": rng.integers(1, 4, n),
            "c": rng.integers(1, 4, n), "wd": rng.uniform(1.2, 3.2, n)}


def frame_rain(t, st):
    c = st["cols"]
    base = (np.array(grad(np.linspace(0, 1, VH)[:, None] * np.ones((1, VW)), [c[0], tuple(int(v * .6) for v in c[1])])) * 255).astype(np.uint8)
    glow = Image.new("RGB", (VW, VH), (0, 0, 0))
    dr = ImageDraw.Draw(glow)
    for i in range(len(st["x"])):
        L = VH + st["ln"][i]
        y = (st["y0"][i] + t * st["sp"][i] * L) % L - st["ln"][i]
        col = tuple(int(v) for v in c[int(st["c"][i])])
        dr.line([(st["x"][i], y), (st["x"][i], y + st["ln"][i])], fill=col, width=int(st["wd"][i]))
    soft = glow.filter(ImageFilter.GaussianBlur(5))
    out = np.asarray(base, np.float32) / 255 + np.asarray(glow, np.float32) / 255 * .9 + np.asarray(soft, np.float32) / 255 * 1.4
    return np.clip(out, 0, 1)


def init_blobs(seed, cols):
    rng = np.random.default_rng(seed)
    x, y = coords(VW, VH)
    return {"x": x * VW / VH, "y": y, "cols": cols,
            "p": [(rng.random() * VW / VH, rng.random(), rng.uniform(.05, .13), rng.random() * TAU, int(rng.integers(1, 3))) for _ in range(7)]}


def frame_blobs(t, st):
    f = np.zeros_like(st["x"])
    a = TAU * t
    for (cx, cy, r, ph, k) in st["p"]:
        bx = cx + .08 * math.cos(a * k + ph)
        by = cy + .10 * math.sin(a * k + ph)
        f += r * r / ((st["x"] - bx) ** 2 + (st["y"] - by) ** 2 + 1e-4)
    v = np.clip(f / 4.0, 0, 1)
    return grad(v ** .8, st["cols"])


def init_ocean(seed, cols):
    x, y = coords(VW, VH)
    return {"x": x, "y": y, "cols": cols}


def frame_ocean(t, st):
    x, y, c = st["x"], st["y"], st["cols"]
    a = TAU * t
    img = grad(y * .9, [c[3], c[2], c[1]])
    sun = np.exp(-(((x - .5) * VW / VH) ** 2 + (y - .3) ** 2) * 40)
    img += sun[..., None] * rgb(c[3]) * .7
    for k in range(7):
        base = .42 + k * .075
        yy = base + .018 * np.sin(x[0] * (7 + k) + a * (1 + k % 2) + k) + .01 * np.sin(x[0] * 19 - a * 2 + k)
        m = (y > yy[None, :])[..., None]
        shade = grad(np.array([k / 7.0], np.float32), [c[2], c[1], c[0]])[0]
        ripple = .04 * np.sin(x[0] * 40 + a * 3 + k)[None, :, None]
        img = np.where(m, shade * (.7 + .05 * k) + ripple, img)
    return np.clip(img, 0, 1)


def init_bokeh(seed, cols):
    rng = np.random.default_rng(seed)
    n = 40
    return {"cols": cols, "x": rng.random(n) * VW, "y0": rng.random(n), "r": rng.uniform(.03, .1, n) * VW,
            "a": rng.integers(25, 90, n), "c": rng.integers(1, 4, n), "sp": rng.integers(1, 3, n)}


def frame_bokeh(t, st):
    c = st["cols"]
    base = grad(np.linspace(0, 1, VH)[:, None] * np.ones((1, VW)), [c[0], c[1]]) * .8
    layer = Image.new("RGBA", (VW, VH), (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer, "RGBA")
    for i in range(len(st["x"])):
        y = ((st["y0"][i] - t * st["sp"][i] * 1.2) % 1.2 - .1) * VH
        r = st["r"][i]
        col = tuple(int(v) for v in c[int(st["c"][i])])
        dr.ellipse([st["x"][i] - r, y - r, st["x"][i] + r, y + r], fill=col + (int(st["a"][i]),))
    layer = layer.filter(ImageFilter.GaussianBlur(3))
    a = np.asarray(layer, np.float32) / 255
    return np.clip(base * (1 - a[..., 3:4]) + a[..., :3] * a[..., 3:4] * 1.2 + a[..., :3] * .15, 0, 1)


def init_synth(seed, cols):
    x, y = coords(VW, VH)
    return {"x": x, "y": y, "cols": cols}


def frame_synth(t, st):
    x, y, c = st["x"], st["y"], st["cols"]
    img = grad(y * 1.3, [c[0], c[1], c[2]])
    sx, sy, r = .5, .42, .2
    d = np.sqrt(((x - sx) * VW / VH) ** 2 + (y - sy) ** 2)
    sun = (r - d) > 0
    sunc = grad((y - (sy - r)) / (2 * r), [c[3], c[2]])
    img = np.where(sun[..., None], sunc, img)
    hor = .6
    below = y > hor
    p = (y - hor) / (1 - hor + 1e-4)
    z = 1 / (p + .03)
    gy = np.abs(np.sin(z * 4.0 - TAU * t * 4)) < .08   # las líneas avanzan y se repiten
    gx = np.abs(np.sin((x - .5) * z * 22)) < .05 * np.minimum(z, 4)
    img = np.where(below[..., None], img * .15 + .02, img)
    img += (((gy | gx) & below) * np.clip(p * 1.4, 0, 1))[..., None] * rgb(c[2]) * 1.2
    return np.clip(img, 0, 1)


def init_rings(seed, cols):
    x, y = coords(VW, VH)
    return {"d": np.sqrt(((x - .5) * VW / VH) ** 2 + (y - .5) ** 2), "y": y, "cols": cols}


def frame_rings(t, st):
    c = st["cols"]
    d = st["d"]
    v = np.sin(d * 40 - TAU * t * 3) * .5 + .5
    base = grad(st["y"], [c[0], c[1]]) * .8
    return np.clip(base + (v * np.exp(-d * 2.2))[..., None] * rgb(c[2]) * .9, 0, 1)


def init_marble(seed, cols):
    x, y = coords(VW, VH)
    return {"a": fbm(VW * 2, VH * 2, seed, 4, 2), "b": fbm(VW * 2, VH * 2, seed + 7, 4, 2), "x": x, "y": y, "cols": cols}


def frame_marble(t, st):
    a = TAU * t
    ox, oy = int(math.cos(a) * VW * .45 + VW * .5), int(math.sin(a) * VH * .45 + VH * .5)
    A = st["a"][oy:oy + VH, ox:ox + VW]
    B = st["b"][oy:oy + VH, ox:ox + VW]
    v = np.sin((st["x"] + A * .5) * 5 + B * 6 + st["y"] * 3) * .5 + .5
    return grad(v, st["cols"]) * .95



# ---------------------------------------------------------------------------
# 8 ANIMACIONES NUEVAS
# ---------------------------------------------------------------------------
def _bg(cols, k=1.0):
    y = np.linspace(0, 1, VH, dtype=np.float32)[:, None] * np.ones((1, VW), np.float32)
    return grad(y, [tuple(int(v * 0.35 * k) for v in cols[0]), tuple(int(v * 0.6 * k) for v in cols[1])])


def init_warp(seed, cols):
    rng = np.random.default_rng(seed)
    n = 260
    return {"cols": cols, "th": rng.random(n) * TAU, "z0": rng.random(n), "sp": rng.integers(1, 3, n),
            "c": rng.integers(2, 4, n), "bg": _bg(cols, .8)}


def frame_warp(t, st):
    c = st["cols"]
    img = Image.fromarray((st["bg"] * 255).astype(np.uint8))
    dr = ImageDraw.Draw(img)
    cx, cy, R = VW / 2, VH / 2, VH * .62
    for i in range(len(st["th"])):
        z = (st["z0"][i] + t * st["sp"][i]) % 1.0
        r1 = R * z ** 2.4
        r0 = R * max(0.0, z - 0.06 * (0.3 + z * 2.2)) ** 2.4
        ct, sn = math.cos(st["th"][i]), math.sin(st["th"][i])
        col = tuple(int(min(255, v * (0.4 + z))) for v in c[int(st["c"][i])])
        dr.line([(cx + ct * r0, cy + sn * r0), (cx + ct * r1, cy + sn * r1)], fill=col, width=1 + int(z * 4))
    glow = img.filter(ImageFilter.GaussianBlur(3))
    return np.clip(np.asarray(img, np.float32) / 255 + np.asarray(glow, np.float32) / 255 * .8, 0, 1)


def init_kaleido(seed, cols):
    x, y = coords(VW, VH)
    dx, dy = (x - .5) * VW / VH, y - .5
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)
    tp = np.abs(((th % (math.pi / 3)) - math.pi / 6))
    return {"r": r, "tp": tp, "cols": cols}


def frame_kaleido(t, st):
    a = TAU * t
    r, tp = st["r"], st["tp"]
    v = .5 + .5 * np.sin(r * 22 - a + 2.2 * np.sin(tp * 9 + a))
    w = .5 + .5 * np.sin(tp * 14 + r * 9 + a)
    return grad(np.clip(v * .7 + w * .5 - .1, 0, 1), st["cols"]) * np.clip(1.25 - r * .8, .3, 1)[..., None]


def init_matrix(seed, cols):
    rng = np.random.default_rng(seed)
    cell = 16
    rows, ncol = VH // cell, VW // cell
    return {"cols": cols, "cell": cell, "rows": rows, "ncol": ncol,
            "ph": rng.random(ncol), "sp": rng.integers(1, 4, ncol), "ln": rng.integers(10, 30, ncol),
            "hash": rng.random((rows, ncol)).astype(np.float32),
            "mask": np.kron(np.ones((rows, ncol), np.float32), np.pad(np.ones((cell - 4, cell - 4), np.float32), 2))[:VH, :VW]}


def frame_matrix(t, st):
    rows, ncol, ln = st["rows"], st["ncol"], st["ln"]
    r = np.arange(rows, dtype=np.float32)[:, None]
    head = ((st["ph"][None, :] + t * st["sp"][None, :]) % 1.0) * (rows + ln[None, :])
    d = head - r
    inten = np.where((d >= 0) & (d < ln[None, :]), 1 - d / ln[None, :], 0.0)
    flick = .55 + .45 * np.sin(TAU * (t * 2 + st["hash"] * 7))
    lvl = inten * flick
    lvl = np.where(d.astype(np.int32) == 0, 1.2, lvl)  # la cabeza brilla
    big = np.kron(lvl, np.ones((st["cell"], st["cell"], 1), np.float32)[..., 0])[:VH, :VW]
    big = np.clip(big, 0, 1.3) * st["mask"]
    img = grad(np.clip(big, 0, 1), [(0, 8, 4), st["cols"][1], st["cols"][2], (230, 255, 240)])
    return np.clip(img, 0, 1)


def init_eqbars(seed, cols):
    rng = np.random.default_rng(seed)
    n = 26
    x, y = coords(VW, VH)
    return {"cols": cols, "n": n, "k": rng.integers(1, 4, n), "ph": rng.random(n) * TAU,
            "x": x, "y": y, "bg": _bg(cols, .9)}


def frame_eqbars(t, st):
    n, c = st["n"], st["cols"]
    x, y = st["x"], st["y"]
    img = st["bg"].copy()
    base = .62
    slot = (x * n)
    idx = np.clip(slot.astype(np.int32), 0, n - 1)
    inside = (slot - idx) > .18
    inside &= (slot - idx) < .82
    h = .12 + .5 * (.5 + .5 * np.sin(TAU * st["k"] * t + st["ph"])) ** 1.4
    hh = h[idx]
    up = (y < base) & (y > base - hh) & inside
    refl = (y >= base + .01) & (y < base + .01 + hh * .45) & inside
    colr = grad(np.clip((base - y) / .6, 0, 1), [c[1], c[2], c[3]])
    img = np.where(up[..., None], colr, img)
    img = np.where(refl[..., None], colr * .28, img)
    return np.clip(img, 0, 1)


def init_fog(seed, cols):
    layers = [periodic_x(fbm(VW, VH, seed + i, 4, 2 + i)) for i in range(3)]
    return {"cols": cols, "layers": layers, "bg": _bg(cols, 1.0)}


def frame_fog(t, st):
    c = st["cols"]
    acc = np.zeros((VH, VW), np.float32)
    for i, L in enumerate(st["layers"]):
        off = int(t * VW * (i + 1))
        acc += np.roll(L, -off, axis=1) * (.5 + .25 * i)
    acc /= 1.9
    v = np.clip((acc - .3) * 1.8, 0, 1)
    return np.clip(st["bg"] + grad(v, [c[1], c[2], c[3]]) * v[..., None] * .75, 0, 1)


def init_snow(seed, cols):
    rng = np.random.default_rng(seed)
    layers = []
    for cnt, size, sp in ((90, 2.0, 1), (60, 3.5, 2), (34, 6.0, 3)):
        layers.append({"x": rng.random(cnt) * VW, "y0": rng.random(cnt), "r": size * rng.uniform(.7, 1.3, cnt),
                       "sp": sp, "k": rng.integers(1, 3, cnt), "ph": rng.random(cnt) * TAU})
    return {"cols": cols, "layers": layers, "bg": _bg(cols, 1.1)}


def frame_snow(t, st):
    base = Image.fromarray((st["bg"] * 255).astype(np.uint8))
    for L in st["layers"]:
        layer = Image.new("RGBA", (VW, VH), (0, 0, 0, 0))
        dr = ImageDraw.Draw(layer)
        for i in range(len(L["x"])):
            y = ((L["y0"][i] + t * L["sp"]) % 1.0) * (VH + 40) - 20
            x = L["x"][i] + math.sin(TAU * (t * L["k"][i]) + L["ph"][i]) * 18
            r = L["r"][i]
            dr.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, 200))
        if L["sp"] == 3:
            layer = layer.filter(ImageFilter.GaussianBlur(2))
        base.paste(layer, (0, 0), layer)
    return np.asarray(base, np.float32) / 255


def init_lanterns(seed, cols):
    rng = np.random.default_rng(seed)
    n = 16
    return {"cols": cols, "x": rng.random(n) * VW, "y0": rng.random(n), "r": rng.uniform(.05, .11, n) * VW,
            "k": rng.integers(1, 4, n), "ph": rng.random(n) * TAU, "bg": _bg(cols, .7)}


def frame_lanterns(t, st):
    c = st["cols"]
    layer = Image.new("RGBA", (VW, VH), (0, 0, 0, 0))
    dr = ImageDraw.Draw(layer, "RGBA")
    for i in range(len(st["x"])):
        y = ((st["y0"][i] - t * 1.15) % 1.15) * VH - .08 * VH   # una vuelta exacta por bucle
        fl = .75 + .25 * math.sin(TAU * st["k"][i] * t + st["ph"][i])
        r = st["r"][i]
        x = st["x"][i] + math.sin(TAU * t + st["ph"][i]) * 14
        col = c[2 + i % 2]
        dr.ellipse([x - r * 1.9, y - r * 1.9, x + r * 1.9, y + r * 1.9], fill=tuple(col) + (int(40 * fl),))
        dr.ellipse([x - r, y - r * 1.25, x + r, y + r * 1.25], fill=tuple(col) + (int(150 * fl),))
        dr.ellipse([x - r * .45, y - r * .6, x + r * .45, y + r * .6], fill=(255, 250, 225, int(230 * fl)))
    layer = layer.filter(ImageFilter.GaussianBlur(7))
    a = np.asarray(layer, np.float32) / 255
    return np.clip(st["bg"] * (1 - a[..., 3:4]) + a[..., :3] * a[..., 3:4] * 1.3 + a[..., :3] * .25, 0, 1)


def init_hex(seed, cols):
    s = 46.0
    yy, xx = np.mgrid[0:VH, 0:VW].astype(np.float32)
    q = (math.sqrt(3) / 3 * xx - yy / 3) / s
    r = (2.0 / 3 * yy) / s
    xq, zq = q, r
    yq = -xq - zq
    rx, ry, rz = np.round(xq), np.round(yq), np.round(zq)
    dx, dy, dz = np.abs(rx - xq), np.abs(ry - yq), np.abs(rz - zq)
    fix_x = (dx > dy) & (dx > dz)
    fix_y = (~fix_x) & (dy > dz)
    rx = np.where(fix_x, -ry - rz, rx)
    rz = np.where((~fix_x) & (~fix_y), -rx - ry, rz)
    cx = s * math.sqrt(3) * (rx + rz / 2)
    cy = s * 1.5 * rz
    d = np.hypot(xx - cx, yy - cy)
    mask = (d < s * .84).astype(np.float32)
    dist = np.hypot(cx - VW / 2, cy - VH / 2) / 85.0
    return {"cols": cols, "mask": mask, "dist": dist.astype(np.float32)}


def frame_hex(t, st):
    a = TAU * t
    v = .5 + .5 * np.sin(st["dist"] - a * 2)
    v = v ** 1.6
    img = grad(v, [(4, 8, 20)] + [st["cols"][1], st["cols"][2], st["cols"][3]])
    return np.clip(img * st["mask"][..., None] + (1 - st["mask"])[..., None] * .02, 0, 1)


# ---------------------------------------------------------------------------
# 8 ANIMACIONES MÁS (versión 9)
# ---------------------------------------------------------------------------
def _glow(img, k=4, amt=.9):
    g = img.filter(ImageFilter.GaussianBlur(k))
    return np.clip(np.asarray(img, np.float32) / 255 + np.asarray(g, np.float32) / 255 * amt, 0, 1)


def init_wave3d(seed, cols):
    return {"cols": cols, "bg": _bg(cols, .5)}


def frame_wave3d(t, st):
    c = st["cols"]
    img = Image.fromarray((st["bg"] * 255).astype(np.uint8))
    dr = ImageDraw.Draw(img)
    a = TAU * t
    rows = 26
    for r in range(rows):
        z = ((r + t) % rows) / rows              # las ondas avanzan una fila por bucle
        y = VH * (.38 + .62 * z ** 1.7)
        amp = 6 + 90 * z ** 1.5
        pts = []
        for x in range(0, VW + 1, 12):
            u = x / VW
            h = math.sin(u * 7 + a + z * 5) * amp + math.sin(u * 15 - a * 2) * amp * .35
            pts.append((x, y - abs(h) * .6 - h * .4))
        col = tuple(int(min(255, v * (.25 + z))) for v in c[2])
        dr.line(pts, fill=col, width=1 + int(z * 3))
    return _glow(img, 4, .9)


def init_fireworks(seed, cols):
    rng = np.random.default_rng(seed)
    n = 6
    return {"cols": cols, "x": rng.uniform(.15, .85, n) * VW, "y": rng.uniform(.2, .55, n) * VH,
            "d": rng.random(n), "c": rng.integers(1, 4, n), "bg": _bg(cols, .45),
            "ang": rng.random((n, 48)) * 0.0 + np.linspace(0, TAU, 48, endpoint=False)[None, :] + rng.random((n, 1))}


def frame_fireworks(t, st):
    c = st["cols"]
    img = Image.fromarray((st["bg"] * 255).astype(np.uint8))
    dr = ImageDraw.Draw(img)
    for k in range(len(st["x"])):
        p = (t + st["d"][k]) % 1.0
        col = c[int(st["c"][k])]
        if p < .12:      # cohete que sube
            q = p / .12
            x = st["x"][k]
            y = VH - (VH - st["y"][k]) * q
            dr.line([(x, y), (x, y + 40)], fill=tuple(int(v * .8) for v in col), width=3)
        elif p < .75:    # explosión
            q = (p - .12) / .63
            R = VW * .34 * (1 - (1 - q) ** 2)
            fade = (1 - q) ** 1.3
            colf = tuple(int(min(255, v * (.35 + fade))) for v in col)
            for a in st["ang"][k]:
                x = st["x"][k] + math.cos(a) * R
                y = st["y"][k] + math.sin(a) * R + 40 * q * q
                r = 1.5 + 3 * fade
                dr.ellipse([x - r, y - r, x + r, y + r], fill=colf)
                x2 = st["x"][k] + math.cos(a) * R * .86
                y2 = st["y"][k] + math.sin(a) * R * .86 + 34 * q * q
                dr.line([(x2, y2), (x, y)], fill=tuple(int(v * .5) for v in colf), width=1)
    return _glow(img, 3, 1.0)


def init_tunnel(seed, cols):
    x, y = coords(VW, VH)
    dx, dy = (x - .5) * VW / VH, (y - .5)
    return {"r": np.sqrt(dx * dx + dy * dy), "th": np.arctan2(dy, dx), "cols": cols}


def frame_tunnel(t, st):
    r, th = st["r"], st["th"]
    u = .22 / (r + .03)
    v = .5 + .5 * np.sin(TAU * (u - t * 2) + th * 3)
    w = .5 + .5 * np.sin(TAU * (u * 2 - t * 4) - th * 5)
    img = grad(np.clip(v * .7 + w * .4, 0, 1), st["cols"])
    return np.clip(img * np.clip(r * 2.6, 0, 1)[..., None] ** .8, 0, 1)


def init_rays(seed, cols):
    x, y = coords(VW, VH)
    dx, dy = (x - .5) * VW / VH, (y - .15)
    return {"r": np.sqrt(dx * dx + dy * dy), "th": np.arctan2(dy, dx), "cols": cols, "y": y}


def frame_rays(t, st):
    a = TAU * t
    r, th, c = st["r"], st["th"], st["cols"]
    ray = .5 + .5 * np.sin(th * 18 + a)
    ray2 = .5 + .5 * np.sin(th * 31 - a * 2)
    v = np.clip((ray * .6 + ray2 * .4) * np.exp(-r * 1.3) * 1.5, 0, 1)
    img = grad(v, [c[0], c[1], c[2], c[3]]) + (np.exp(-r * 7)[..., None] * rgb(c[3]) * .9)
    return np.clip(img * (1 - .35 * st["y"])[..., None], 0, 1)


def init_circuit(seed, cols):
    rng = np.random.default_rng(seed)
    n = 46
    horiz = rng.random(n) < .5
    return {"cols": cols, "bg": _bg(cols, .4), "h": horiz, "pos": (rng.integers(1, 20, n) * 64).astype(float),
            "a": rng.uniform(0, .5, n), "b": rng.uniform(.5, 1.0, n), "s": rng.integers(1, 3, n), "ph": rng.random(n),
            "c": rng.integers(2, 4, n)}


def frame_circuit(t, st):
    c = st["cols"]
    img = Image.fromarray((st["bg"] * 255).astype(np.uint8))
    dr = ImageDraw.Draw(img)
    for x in range(0, VW, 64):
        dr.line([(x, 0), (x, VH)], fill=tuple(int(v * .18) for v in c[1]), width=1)
    for y in range(0, VH, 64):
        dr.line([(0, y), (VW, y)], fill=tuple(int(v * .18) for v in c[1]), width=1)
    for i in range(len(st["pos"])):
        q = (st["ph"][i] + t * st["s"][i]) % 1.0
        col = c[int(st["c"][i])]
        L = (VW if st["h"][i] else VH)
        a, b = st["a"][i] * L, st["b"][i] * L
        s0 = a + (b - a) * q
        s1 = max(a, s0 - 70)
        if st["h"][i]:
            dr.line([(s1, st["pos"][i]), (s0, st["pos"][i])], fill=col, width=3)
            dr.ellipse([s0 - 5, st["pos"][i] - 5, s0 + 5, st["pos"][i] + 5], fill=(255, 255, 255))
        else:
            dr.line([(st["pos"][i], s1), (st["pos"][i], s0)], fill=col, width=3)
            dr.ellipse([st["pos"][i] - 5, s0 - 5, st["pos"][i] + 5, s0 + 5], fill=(255, 255, 255))
    return _glow(img, 4, 1.1)


def init_confetti(seed, cols):
    rng = np.random.default_rng(seed)
    n = 130
    return {"cols": cols, "bg": _bg(cols, .6), "x": rng.random(n) * VW, "y0": rng.random(n), "sp": rng.integers(1, 3, n),
            "k": rng.integers(1, 4, n), "ph": rng.random(n) * TAU, "w": rng.uniform(8, 18, n), "h": rng.uniform(4, 9, n),
            "hue": rng.random(n), "sw": rng.integers(1, 3, n)}


def frame_confetti(t, st):
    img = Image.fromarray((st["bg"] * 255).astype(np.uint8))
    dr = ImageDraw.Draw(img)
    for i in range(len(st["x"])):
        y = ((st["y0"][i] + t * st["sp"][i]) % 1.0) * (VH + 80) - 40
        x = st["x"][i] + math.sin(TAU * t * st["sw"][i] + st["ph"][i]) * 26
        ang = st["ph"][i] + TAU * t * st["k"][i]
        w, h = st["w"][i], st["h"][i]
        sq = abs(math.cos(ang * 1.0)) * .8 + .2       # el papelito "voltea"
        ca, sa = math.cos(ang), math.sin(ang)
        pts = [(x + (dx * ca - dy * sa), y + (dx * sa + dy * ca))
               for dx, dy in ((-w / 2, -h / 2 * sq), (w / 2, -h / 2 * sq), (w / 2, h / 2 * sq), (-w / 2, h / 2 * sq))]
        hh = st["hue"][i]
        col = tuple(int(255 * v) for v in (.55 + .45 * math.sin(TAU * (hh + o)) for o in (0, .33, .66)))
        dr.polygon(pts, fill=col)
    return np.asarray(img, np.float32) / 255


def init_metal(seed, cols):
    x, y = coords(VW, VH)
    return {"x": x * 6, "y": y * 10, "cols": cols}


def frame_metal(t, st):
    a = TAU * t
    x, y = st["x"], st["y"]
    h = (np.sin(x * 1.3 + y * .7 + a) + np.sin(x * .6 - y * 1.1 - a) + .6 * np.sin((x + y) * 1.9 + 2 * a)
         + .5 * np.sin(np.hypot(x - 3, y - 5) * 1.6 - a))
    gx = np.roll(h, -2, axis=1) - np.roll(h, 2, axis=1)
    gy = np.roll(h, -2, axis=0) - np.roll(h, 2, axis=0)
    nz = 1.0 / np.sqrt(gx * gx + gy * gy + 1.0)
    nx, ny = -gx * nz, -gy * nz
    light = np.clip(nx * .5 + ny * -.6 + nz * .62, 0, 1)
    spec = np.clip(light, 0, 1) ** 24
    return np.clip(grad(light ** 1.2, [(4, 10, 24)] + list(st["cols"][1:])) + spec[..., None] * .55, 0, 1)


def init_starry(seed, cols):
    rng = np.random.default_rng(seed)
    n = 420
    ns = 4
    return {"cols": cols, "bg": _bg(cols, .55), "sx": rng.integers(0, VW, n), "sy": rng.integers(0, int(VH * .85), n),
            "sb": rng.random(n) ** 2, "k": rng.integers(1, 4, n), "ph": rng.random(n) * TAU,
            "m": [(rng.uniform(.1, .9) * VW, rng.uniform(.05, .4) * VH, rng.random()) for _ in range(ns)]}


def frame_starry(t, st):
    img = st["bg"].copy()
    tw = .55 + .45 * np.sin(TAU * st["k"] * t + st["ph"])
    img[st["sy"], st["sx"]] = np.maximum(img[st["sy"], st["sx"]], (st["sb"] * tw)[:, None])
    pil = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    dr = ImageDraw.Draw(pil)
    for (x0, y0, d) in st["m"]:
        p = (t + d) % 1.0
        if p < .22:
            q = p / .22
            x, y = x0 + q * VW * .45, y0 + q * VH * .22
            tail = 150 * (1 - abs(q - .5) * 1.2)
            dr.line([(x - tail * .9, y - tail * .45), (x, y)], fill=(235, 240, 255), width=2)
            dr.ellipse([x - 3, y - 3, x + 3, y + 3], fill=(255, 255, 255))
    return _glow(pil, 2, .5)

VIDEOS = [
    ("plasma", init_plasma, frame_plasma, "Plasma", "Plasma", "violeta"),
    ("aurora", init_aurora, frame_aurora, "Aurora Boreal", "Northern Lights", "oceano"),
    ("galaxy", init_galaxy, frame_galaxy, "Galaxia Giratoria", "Spinning Galaxy", "violeta"),
    ("rain", init_rain, frame_rain, "Lluvia Neón", "Neon Rain", "oceano"),
    ("blobs", init_blobs, frame_blobs, "Lámpara de Lava", "Lava Lamp", "fuego"),
    ("ocean", init_ocean, frame_ocean, "Océano", "Ocean", "oceano"),
    ("bokeh", init_bokeh, frame_bokeh, "Luces Flotantes", "Floating Lights", "fuego"),
    ("synth", init_synth, frame_synth, "Autopista Retro", "Retro Highway", "violeta"),
    ("rings", init_rings, frame_rings, "Ondas Hipnóticas", "Hypnotic Rings", "bosque"),
    ("marble", init_marble, frame_marble, "Mármol Líquido", "Liquid Marble", "bosque"),
    ("warp", init_warp, frame_warp, "Hiperespacio", "Hyperspace", "medianoche"),
    ("kaleido", init_kaleido, frame_kaleido, "Caleidoscopio", "Kaleidoscope", "rosa"),
    ("matrix", init_matrix, frame_matrix, "Lluvia Digital", "Digital Rain", "bosque"),
    ("eqbars", init_eqbars, frame_eqbars, "Ecualizador", "Equalizer", "violeta"),
    ("fog", init_fog, frame_fog, "Neblina", "Fog", "hielo"),
    ("snow", init_snow, frame_snow, "Nevada", "Snowfall", "medianoche"),
    ("lanterns", init_lanterns, frame_lanterns, "Linternas", "Lanterns", "dorado"),
    ("hex", init_hex, frame_hex, "Panal Eléctrico", "Electric Hive", "oceano"),
    ("wave3d", init_wave3d, frame_wave3d, "Ondas Neón", "Neon Waves", "violeta"),
    ("fireworks", init_fireworks, frame_fireworks, "Fuegos Artificiales", "Fireworks", "medianoche"),
    ("tunnel", init_tunnel, frame_tunnel, "Túnel Espiral", "Spiral Tunnel", "hielo"),
    ("rays", init_rays, frame_rays, "Rayos de Sol", "Sun Rays", "dorado"),
    ("circuit", init_circuit, frame_circuit, "Circuito", "Circuit", "bosque"),
    ("confetti", init_confetti, frame_confetti, "Fiesta de Confeti", "Confetti Party", "medianoche"),
    ("metal", init_metal, frame_metal, "Metal Líquido", "Liquid Metal", "oceano"),
    ("starry", init_starry, frame_starry, "Noche Estrellada", "Starry Night", "medianoche"),
]


HUES = [0, 110, 230]   # tres tonos distintos de cada animación


CRF = {"warp": 27, "matrix": 25, "snow": 24, "hex": 28, "confetti": 25, "fireworks": 25, "circuit": 25, "starry": 24, "wave3d": 25}   # animaciones con mucho detalle fino: más compresión


def encode(paths, frames_fn, crf=21):
    """Calcula la animación una vez y guarda varias versiones de color."""
    n = len(paths)
    graph = f"[0:v]split={n}" + "".join(f"[s{i}]" for i in range(n)) + ";"
    graph += ";".join(
        (f"[s{i}]hue=h={HUES[i]}[o{i}]" if HUES[i] else f"[s{i}]null[o{i}]") for i in range(n))
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
           "-s", f"{VW}x{VH}", "-r", str(FPS), "-i", "-", "-filter_complex", graph]
    for i, path in enumerate(paths):
        cmd += ["-map", f"[o{i}]", "-c:v", "libx264", "-preset", "medium", "-crf", str(crf),
                "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-an", path]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    for i in range(NF):
        fr = frames_fn(i / NF)
        rng = np.random.default_rng(i)
        fr = fr + rng.normal(0, 1.2 / 255, fr.shape).astype(np.float32)  # grano suave (evita bandas)
        p.stdin.write((np.clip(fr, 0, 1) * 255).astype(np.uint8).tobytes())
    p.stdin.close()
    p.wait()
    if p.returncode != 0:
        raise RuntimeError("ffmpeg falló")


def make_videos():
    d = mk(os.path.join(OUT, "videos"))
    index = []
    vids = VIDEOS[:2] if QUICK else VIDEOS
    roman = ["", " II", " III"]
    nv = 0
    if VSLICE:
        a, b = (int(x) for x in VSLICE.split(":"))
        vids = VIDEOS[a:b]
        nv = a * 3
    for i, (vid, init, fr, es, en, pal) in enumerate(vids):
        t0 = time.time()
        st = init(200 + i, PALETTES[pal])
        k = 1 if QUICK else len(HUES)
        names = [f"vid_{nv + j:02d}.mp4" for j in range(k)]
        encode([os.path.join(d, nm) for nm in names], lambda t, st=st, fr=fr: fr(t, st), CRF.get(vid, 21))
        for j, nm in enumerate(names):
            index.append({"file": nm, "es": es + roman[j], "en": en + roman[j]})
            poster = os.path.join(d, nm.replace("vid_", "vp_").replace(".mp4", ".jpg"))
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", "2", "-i", os.path.join(d, nm),
                            "-frames:v", "1", "-vf", "scale=216:384", "-q:v", "4", poster], check=True)
        nv += k
        mb = sum(os.path.getsize(os.path.join(d, nm)) for nm in names) / 1048576
        print(f"  video {es}: {k} tonos, {mb:.1f} MB ({time.time() - t0:.0f}s)", flush=True)
    json.dump(index, open(os.path.join(d, "index.json"), "w"), ensure_ascii=False)


# ---------------------------------------------------------------------------
# SONIDOS PARA DORMIR (síntesis por espectro: el bucle es perfecto)
# ---------------------------------------------------------------------------
SR = 22050
LEN_S = 12 if QUICK else 100
N = SR * LEN_S


def shaped_noise(seed, shape_fn):
    """Ruido con el espectro que quieras. Es periódico: empieza donde termina."""
    rng = np.random.default_rng(seed)
    f = np.fft.rfftfreq(N, 1 / SR)
    spec = (rng.normal(size=f.size) + 1j * rng.normal(size=f.size)) * shape_fn(np.maximum(f, 1.0))
    spec[0] = 0
    x = np.fft.irfft(spec, N)
    return (x / (np.std(x) + 1e-9)).astype(np.float32)


def bp(lo, hi, slope=0.0):
    return lambda f: np.where((f > lo) & (f < hi), 1.0, 0.0) * f ** (-slope / 2) * 1.0


def smooth_env(seed, periods, depth=1.0):
    """Envolvente lenta con periodos que dividen el largo (bucle perfecto)."""
    rng = np.random.default_rng(seed)
    t = np.arange(N) / SR
    e = np.zeros(N)
    for k in periods:
        e += math.sin(0) + np.sin(TAU * k * t / LEN_S + rng.random() * TAU) / len(periods)
    return (0.5 + 0.5 * e) ** 1.0 * depth + (1 - depth)


def add_events(sig, seed, rate, dur_ms, amp_fn, tone=None, freq=(800, 6000)):
    """Pequeños sonidos sueltos (gotas, chispazos) repartidos al azar, con vuelta al inicio."""
    rng = np.random.default_rng(seed)
    n_ev = int(rate * LEN_S)
    for _ in range(n_ev):
        pos = rng.integers(0, N)
        L = int(SR * rng.uniform(dur_ms[0], dur_ms[1]) / 1000)
        tt = np.arange(L) / SR
        env = np.exp(-tt * (4000 / (dur_ms[1] * 1.0)) * 1.5)
        if tone:
            f0 = rng.uniform(*freq)
            burst = np.sin(TAU * f0 * tt) * env
        else:
            burst = rng.normal(size=L) * env
        idx = (pos + np.arange(L)) % N
        sig[idx] += (burst * amp_fn(rng)).astype(np.float32)
    return sig


def soften(x, fc):
    """Quita agudos (filtro suave por espectro; mantiene el bucle perfecto)."""
    sp = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(sp / (1 + (f / fc) ** 2), len(x)).astype(np.float32)


def normalize(x, peak=0.89, rms_db=-20.0):
    x = x - np.mean(x)
    x = x / (np.sqrt(np.mean(x ** 2)) + 1e-9) * (10 ** (rms_db / 20))
    m = np.max(np.abs(x))
    if m > peak:
        x = np.tanh(x / m * 1.2) / np.tanh(1.2) * peak
    return x.astype(np.float32)


def snd_white(seed):
    return normalize(shaped_noise(seed, lambda f: np.where(f < 9000, 1.0, 0.05)), rms_db=-23)


def snd_rain(seed):
    base = shaped_noise(seed, lambda f: np.where((f > 400) & (f < 9500), (f / 3000.) ** -.3, .02))
    sig = base * 0.8
    sig = add_events(sig, seed + 1, 140, (4, 14), lambda r: r.uniform(.2, 1.1))
    sig += shaped_noise(seed + 2, lambda f: np.where(f < 300, 1, .02)) * .35
    return normalize(sig)


def snd_ocean(seed):
    sp = shaped_noise(seed, lambda f: np.where(f < 1800, 1 / (1 + (f / 250.) ** 1.5), .01))
    foam = shaped_noise(seed + 1, lambda f: np.where((f > 1500) & (f < 8000), 1, .01))
    e = smooth_env(seed, [8, 11, 17], 1.0) ** 1.6
    return normalize(sp * (.25 + e) * 1.4 + foam * e ** 2.2 * .5)


def snd_fire(seed):
    rumble = shaped_noise(seed, lambda f: np.where(f < 700, (f / 60.) ** -1.2, .005)) * .6
    sig = rumble
    sig = add_events(sig, seed + 1, 22, (6, 38), lambda r: r.uniform(.25, 2.2))
    sig = add_events(sig, seed + 2, 3, (40, 120), lambda r: r.uniform(1.5, 3.5))
    sig += shaped_noise(seed + 3, lambda f: np.where((f > 1500) & (f < 6000), 1, .01)) * .08 * smooth_env(seed, [13, 29], .6)
    return normalize(soften(sig, 3200))


def snd_forest(seed):
    wind = shaped_noise(seed, bp(150, 1400, 1.0)) * (.35 + smooth_env(seed, [7, 12, 19], 1.0) * .8)
    sig = wind * .8
    sig = add_events(sig, seed + 1, 0.55, (90, 260), lambda r: r.uniform(.5, 1.6), tone=True, freq=(2300, 5200))
    sig += shaped_noise(seed + 2, lambda f: np.where((f > 3500) & (f < 6000), 1, .005)) * .04
    return normalize(sig)


def snd_river(seed):
    base = shaped_noise(seed, bp(250, 4200, .5))
    mod = shaped_noise(seed + 1, lambda f: np.where(f < 14, 1, 0.0))
    mod = .55 + .45 * np.tanh(mod)
    return normalize(base * mod + shaped_noise(seed + 2, bp(60, 250, 0)) * .4)


def snd_storm(seed):
    sig = snd_rain(seed) * .8
    rng = np.random.default_rng(seed + 9)
    for _ in range(max(2, LEN_S // 25)):
        pos = rng.integers(0, N)
        L = int(SR * rng.uniform(2.5, 5))
        tt = np.arange(L) / SR
        th = np.random.default_rng(int(pos)).normal(size=L)
        # rumor grave: ruido filtrado muy abajo con caída lenta
        sp = np.fft.rfft(th)
        ff = np.fft.rfftfreq(L, 1 / SR)
        th = np.fft.irfft(sp * (ff < 140) / (1 + (ff / 40) ** 2), L)
        th = th / (np.std(th) + 1e-9) * np.exp(-tt * 1.1) * (1 - np.exp(-tt * 18)) * 2.0
        sig[(pos + np.arange(L)) % N] += th.astype(np.float32)
    return normalize(sig)


SOUNDS = [
    ("rain", snd_rain, "Lluvia suave", "Soft rain"),
    ("ocean", snd_ocean, "Olas del mar", "Ocean waves"),
    ("fire", snd_fire, "Fogata", "Campfire"),
    ("forest", snd_forest, "Bosque y pájaros", "Forest and birds"),
    ("river", snd_river, "Río", "River"),
    ("storm", snd_storm, "Tormenta lejana", "Distant storm"),
    ("white", snd_white, "Ruido blanco", "White noise"),
]


def make_sounds():
    d = mk(os.path.join(OUT, "sounds"))
    index = []
    for i, (sid, fn, es, en) in enumerate(SOUNDS):
        t0 = time.time()
        x = fn(300 + i)
        name = f"snd_{i:02d}.wav"
        pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
        with wave.open(os.path.join(d, name), "wb") as wf:
            wf.setnchannels(1)
            wf.setsampwidth(2)
            wf.setframerate(SR)
            wf.writeframes(pcm.tobytes())
        mb = os.path.getsize(os.path.join(d, name)) / 1048576
        index.append({"file": name, "es": es, "en": en})
        print(f"  sonido {name} {es} {mb:.1f} MB ({time.time() - t0:.0f}s)", flush=True)
    json.dump(index, open(os.path.join(d, "index.json"), "w"), ensure_ascii=False)


# ---------------------------------------------------------------------------
# TIPOGRAFÍAS (Google Fonts, licencia abierta OFL) - se descargan al compilar
# ---------------------------------------------------------------------------
FONTS = [
    ("pacifico", "Pacifico", "pacifico/Pacifico-Regular.ttf"),
    ("lobster", "Lobster", "lobster/Lobster-Regular.ttf"),
    ("bebas", "Bebas Neue", "bebasneue/BebasNeue-Regular.ttf"),
    ("marker", "Permanent Marker", "permanentmarker/PermanentMarker-Regular.ttf"),
    ("righteous", "Righteous", "righteous/Righteous-Regular.ttf"),
    ("anton", "Anton", "anton/Anton-Regular.ttf"),
    ("pixel", "Press Start 2P", "pressstart2p/PressStart2P-Regular.ttf"),
    ("monoton", "Monoton", "monoton/Monoton-Regular.ttf"),
    ("bangers", "Bangers", "bangers/Bangers-Regular.ttf"),
    ("audiowide", "Audiowide", "audiowide/Audiowide-Regular.ttf"),
    ("satisfy", "Satisfy", "satisfy/Satisfy-Regular.ttf"),
    ("abril", "Abril Fatface", "abrilfatface/AbrilFatface-Regular.ttf"),
    ("russo", "Russo One", "russoone/RussoOne-Regular.ttf"),
    ("shadows", "Shadows Into Light", "shadowsintolight/ShadowsIntoLight.ttf"),
    ("lilita", "Lilita One", "lilitaone/LilitaOne-Regular.ttf"),
]
FONT_HOSTS = [
    "https://raw.githubusercontent.com/google/fonts/main/ofl/",
    "https://cdn.jsdelivr.net/gh/google/fonts@main/ofl/",
]


def make_fonts():
    d = mk(os.path.join(OUT, "fonts"))
    index = []
    for fid, name, path in FONTS:
        dest = os.path.join(d, f"{fid}.ttf")
        ok = os.path.exists(dest) and os.path.getsize(dest) > 5000
        for host in ([] if ok else FONT_HOSTS):
            try:
                req = urllib.request.Request(host + path, headers={"User-Agent": "PlayMusic-Build"})
                data = urllib.request.urlopen(req, timeout=40).read()
                if len(data) > 5000 and data[:4] in (b"\x00\x01\x00\x00", b"true", b"OTTO"):
                    open(dest, "wb").write(data)
                    ok = True
                    break
            except Exception as e:  # sigue con el siguiente sitio
                print(f"    {name}: {host} -> {type(e).__name__}", flush=True)
        print(f"  fuente {name}: {'OK' if ok else 'NO SE PUDO'}", flush=True)
        index.append({"id": fid, "family": name, "file": f"{fid}.ttf" if ok else None})
    json.dump(index, open(os.path.join(d, "index.json"), "w"), ensure_ascii=False)


if __name__ == "__main__":
    mk(OUT)
    t0 = time.time()
    if want("wallpapers"):
        print("== Fondos HD", flush=True)
        make_wallpapers()
    if want("videos"):
        print("== Fondos animados", flush=True)
        make_videos()
    if want("sounds"):
        print("== Sonidos", flush=True)
        make_sounds()
    if want("fonts"):
        print("== Fuentes", flush=True)
        make_fonts()
    total = sum(os.path.getsize(os.path.join(r, f)) for r, _, fs in os.walk(OUT) for f in fs)
    print(f"TOTAL recursos: {total / 1048576:.1f} MB en {time.time() - t0:.0f}s")

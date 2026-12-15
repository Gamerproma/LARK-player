#!/usr/bin/env python3
"""
Pruebas de la LÓGICA de Play Music.
No se pueden ejecutar los archivos .dart aquí, así que cada función clave se
reescribió en Python tal cual (mismos pasos y mismas fórmulas) y se probó con
casos reales. Sirve para detectar errores de lógica: letras que saltan, títulos
mal limpiados, barras del visualizador en la banda equivocada, etc.
"""
import math, random, re, sys

OK, FAIL = 0, 0
def check(nombre, cond, detalle=""):
    global OK, FAIL
    if cond: OK += 1; print(f"  [OK]    {nombre}")
    else:    FAIL += 1; print(f"  [FALLA] {nombre}  {detalle}")

# ---------------------------------------------------------------- 1) LETRAS: movimiento
def active_index(times, t):
    lo, hi, ans = 0, len(times) - 1, -1
    while lo <= hi:
        mid = (lo + hi) >> 1
        if times[mid] <= t: ans = mid; lo = mid + 1
        else: hi = mid - 1
    return ans

def target(t, times, centers, glide_ms=450):
    if not times: return 0
    i = active_index(times, t)
    if i < 0: return centers[0]
    if i >= len(times) - 1: return centers[i]
    gap = times[i + 1] - times[i]
    glide = min(glide_ms, round(gap * 0.6))
    if glide <= 0: return centers[i + 1]
    start = times[i + 1] - glide
    f = min(1.0, max(0.0, (t - start) / glide))
    e = f * f * (3 - 2 * f)
    return centers[i] + (centers[i + 1] - centers[i]) * e

def make_song(seed, n=60):
    rnd = random.Random(seed)
    times, t = [], 4000
    for i in range(n):
        times.append(t)
        r = rnd.random()
        t += rnd.choice([0, 280, 900]) if r < 0.12 else int(rnd.uniform(1500, 9000))   # a veces hay líneas casi pegadas
    heights = [rnd.choice([46, 46, 46, 72, 98]) for _ in range(n)]       # líneas de 1, 2 o 3 renglones
    centers, y = [], 0.0
    for h in heights: centers.append(y + h / 2); y += h
    return times, heights, centers

def simulate(times, centers, view_h=600, fps=60, speed=1.0, seeks=(), pause=None):
    pos, snap = 0.0, True
    t = 0.0; dt = 1.0 / fps
    end = times[-1] + 6000
    log = []
    seeks = dict(seeks)
    while t < end:
        if round(t) in seeks: t = seeks.pop(round(t)); snap = False
        idx = active_index(times, int(t))
        tg = target(int(t), times, centers)
        if snap or abs(tg - pos) > view_h * 1.2: pos = tg; snap = False
        else: pos += (tg - pos) * (1 - math.exp(-min(dt, 0.1) * 14))
        log.append((t, idx, pos, tg))
        t += dt * 1000 * speed
    return log

print("== 1) Letras sincronizadas: movimiento y precisión")
for seed in (1, 2, 3):
    times, heights, centers = make_song(seed)
    log = simulate(times, centers)
    idxs = [l[1] for l in log]; poss = [l[2] for l in log]
    check(f"canción {seed}: la línea activa nunca retrocede", all(b >= a for a, b in zip(idxs, idxs[1:])))
    check(f"canción {seed}: la línea activa es siempre la correcta",
          all(l[1] == max([k for k, tt in enumerate(times) if tt <= int(l[0])], default=-1) for l in log))
    check(f"canción {seed}: el desplazamiento NUNCA sube y baja (0 reversas)",
          all(b >= a - 1e-9 for a, b in zip(poss, poss[1:])))
    steps = [abs(b - a) for a, b in zip(poss, poss[1:])]
    check(f"canción {seed}: mayor salto por cuadro {max(steps):.1f}px (< 25px = suave)", max(steps) < 25, f"{max(steps):.1f}")
    check(f"canción {seed}: el desplazamiento llega a la última línea",
          abs(poss[-1] - centers[-1]) < 1.0, f"{poss[-1]:.1f} vs {centers[-1]:.1f}")
    # la línea actual se queda quieta mientras se canta (no hay movimiento innecesario)
    still = 0; total = 0
    for k in range(len(times) - 1):
        gap = times[k + 1] - times[k]
        if gap < 3000: continue
        seg = [l[2] for l in log if times[k] + 700 <= l[0] <= times[k + 1] - 700]
        total += 1; still += (max(seg) - min(seg) < 0.5) if seg else 1
    check(f"canción {seed}: la línea se queda quieta mientras se canta ({still}/{total} pasajes)", still == total)

print("== 1b) Letras: adelantar/retroceder la canción")
times, heights, centers = make_song(5)
log = simulate(times, centers, seeks={20000: 90000, 100000: 15000})
back = [l for l in log if l[0] >= 15000 and l[0] < 15200]
check("tras adelantar o retroceder, la letra salta a su lugar de inmediato",
      all(abs(l[2] - l[3]) < 60 for l in back[:5]) if back else True)
log2 = simulate(times, centers, speed=1.5)
check("reproduciendo a 1.5x también es continuo", all(b[2] >= a[2] - 1e-9 for a, b in zip(log2, log2[1:])))

print("== 1c) Letras: el diseño no cambia de altura al resaltar")
src = open('lyrics_view.dart').read() if len(sys.argv) < 2 else open(sys.argv[1] + '/lyrics_view.dart').read()
m = re.search(r"style: style\.copyWith\(\s*color:", src)
check("el estilo resaltado solo cambia el COLOR (no el tamaño ni el peso)", m is not None)
check("las líneas se miden una vez y se usan como altura fija", "height: _heights[i]" in src and "_measure(" in src)
check("la posición se lee en cada cuadro (Ticker) y no cada 200 ms", "createTicker" in src and "ctrl.player.position" in src)
check("no se usa ensureVisible (causa del vaivén anterior)", "ensureVisible" not in src)

# ---------------------------------------------------------------- 2) LRC
def parse_lyrics(raw):
    re_t = re.compile(r'\[(\d+):(\d+(?:[.:]\d+)?)\]'); tag = re.compile(r'^\[[a-zA-Z]+:')
    word = re.compile(r'<\d+:\d+(?:[.:]\d+)?>'); off = re.compile(r'\[offset:\s*([+-]?\d+)\s*\]', re.I)
    om = off.search(raw); offset = int(om.group(1)) if om else 0
    timed, plain = [], []
    for l in raw.split('\n'):
        ms = list(re_t.finditer(l))
        if not ms:
            txt = word.sub('', l).strip()
            if txt and not tag.match(txt): plain.append((0, txt))
            continue
        text = word.sub('', re_t.sub('', l)).strip()
        for m in ms:
            t = round((int(m.group(1)) * 60 + float(m.group(2).replace(':', '.', 1))) * 1000) - offset
            timed.append((max(0, t), text))
    if timed: return sorted(timed, key=lambda x: x[0]), True
    if plain: return plain, False
    return None, False

print("== 2) Lector de letras (.lrc)")
lines, sy = parse_lyrics("[ar:Alguien]\n[ti:Algo]\n[00:12.50]Hola mundo\n[00:15.00]Segunda línea\n")
check("lee tiempos y descarta etiquetas [ar:] [ti:]", sy and lines == [(12500, 'Hola mundo'), (15000, 'Segunda línea')], lines)
lines, sy = parse_lyrics("[00:10.00][00:40.00]Coro\n[00:20.00]Verso")
check("varias marcas en una línea (coros repetidos)", lines == [(10000, 'Coro'), (20000, 'Verso'), (40000, 'Coro')], lines)
lines, sy = parse_lyrics("[offset:+500]\n[00:10.00]Hola")
check("etiqueta [offset:+500] adelanta la letra 0.5 s", lines == [(9500, 'Hola')], lines)
lines, sy = parse_lyrics("[00:05:50]Tiempo con dos puntos")
check("formato [mm:ss:xx]", lines == [(5500, 'Tiempo con dos puntos')], lines)
lines, sy = parse_lyrics("[00:10.00]<00:10.00>Ho<00:10.50>la")
check("quita marcas por palabra <mm:ss.xx>", lines == [(10000, 'Hola')], lines)
lines, sy = parse_lyrics("Primera\nSegunda\n\nTercera")
check("letra sin tiempos se reconoce como no sincronizada", (not sy) and [x[1] for x in lines] == ['Primera', 'Segunda', 'Tercera'], lines)
lines, sy = parse_lyrics("[00:30.00]B\n[00:10.00]A")
check("ordena las líneas por tiempo", [x[1] for x in lines] == ['A', 'B'], lines)

# ---------------------------------------------------------------- 3) limpieza de títulos
def clean_title(s):
    x = s
    x = re.sub(r'[\(\[\{][^\)\]\}]*[\)\]\}]', ' ', x)
    x = re.sub(r'\b(official\s+(music\s+)?(video|audio|lyric\s+video|visualizer)|video\s+oficial|audio\s+oficial|lyrics?\s+video|video\s+lyrics?|letra\s+oficial|with\s+lyrics|remaster(ed)?)\b', ' ', x, flags=re.I)
    x = re.sub(r'\b(lyrics?|letra|hd|hq|4k)\s*$', ' ', x, flags=re.I)
    x = re.sub(r'\b(feat\.?|ft\.?|featuring)\b[^\-–—]*', ' ', x, flags=re.I)
    x = re.sub(r'^\s*\d{1,3}\s*[.\-_)]+\s*', ' ', x)
    return re.sub(r'\s+', ' ', x.replace('_', ' ')).strip()

def guess(title, artist):
    t, a = clean_title(title), clean_title(artist)
    if a == '' or a.lower() in ('desconocido', 'unknown', 'descargas', 'downloads', '<unknown>'): a = ''
    m = re.match(r'^(.+?)\s+[-–—]\s+(.+)$', t)
    if m:
        if a == '': a, t = m.group(1).strip(), m.group(2).strip()
        elif t.lower().startswith(a.lower()): t = m.group(2).strip()
    return a, t

print("== 3) Limpieza de títulos para buscar la letra")
casos = [
 (("Bad Bunny - Dákiti (Official Video)", "Desconocido"), ("Bad Bunny", "Dákiti")),
 (("01 - Blinding Lights", "The Weeknd"), ("The Weeknd", "Blinding Lights")),
 (("Shakira ft. Bizarrap - Session 53", "<unknown>"), ("Shakira", "Session 53")),
 (("Despacito [Video Oficial] HD", "Luis Fonsi"), ("Luis Fonsi", "Despacito")),
 (("Video Games", "Lana Del Rey"), ("Lana Del Rey", "Video Games")),
 (("21 Guns", "Green Day"), ("Green Day", "21 Guns")),
 (("1999", "Prince"), ("Prince", "1999")),
 (("Rauw Alejandro - Todo de Ti (Lyric Video)", "Descargas"), ("Rauw Alejandro", "Todo de Ti")),
 (("Coldplay - Yellow", "Coldplay"), ("Coldplay", "Yellow")),
 (("05. Hotel California (Remastered)", "Eagles"), ("Eagles", "Hotel California")),
 (("Imagine Dragons - Believer lyrics", "Unknown"), ("Imagine Dragons", "Believer")),
]
for (t, a), esperado in casos:
    got = guess(t, a)
    check(f"{t!r:48} -> {got}", got == esperado, f"esperado {esperado}")

# ---------------------------------------------------------------- 4) elegir la letra correcta
def pick(items, dur, strict):
    best, bd = None, 1 << 30
    for it in items:
        s = it.get('syncedLyrics')
        if not isinstance(s, str) or not s.strip(): continue
        d = it.get('duration'); dm = round(d * 1000) if isinstance(d, (int, float)) else 0
        known = dur > 0 and dm > 0; diff = abs(dm - dur) if known else 0
        if strict and known and diff > 4000: continue
        if diff < bd: bd, best = diff, (s, diff if known else -1)
    if best: return best
    for it in items:
        p = it.get('plainLyrics')
        if not isinstance(p, str) or not p.strip(): continue
        d = it.get('duration'); dm = round(d * 1000) if isinstance(d, (int, float)) else 0
        known = dur > 0 and dm > 0
        if strict and known and abs(dm - dur) > 6000: continue
        return (p, -1)
    return None

print("== 4) Elegir la versión correcta de la letra (por duración)")
items = [{'syncedLyrics': 'VERSION_EN_VIVO', 'duration': 312}, {'syncedLyrics': 'VERSION_ESTUDIO', 'duration': 201},
         {'plainLyrics': 'solo texto', 'duration': 200}]
r = pick(items, 200000, strict=False)
check("elige la versión de estudio (duración más parecida)", r and r[0] == 'VERSION_ESTUDIO' and r[1] == 1000, r)
r = pick([{'syncedLyrics': 'LARGA', 'duration': 400}], 200000, strict=True)
check("en búsqueda estricta rechaza una letra de otra versión (200 s de diferencia)", r is None, r)
r = pick([{'syncedLyrics': 'X', 'duration': 400}], 200000, strict=False)
check("en búsqueda abierta la acepta pero avisa la diferencia", r and r[1] == 200000, r)
r = pick([{'plainLyrics': 'solo texto', 'duration': 200}], 200000, strict=True)
check("si no hay sincronizada usa la de texto simple", r == ('solo texto', -1), r)
r = pick([{'syncedLyrics': 'SIN_DURACION'}], 0, strict=True)
check("si la canción no tiene duración conocida acepta la primera", r and r[0] == 'SIN_DURACION', r)

# ---------------------------------------------------------------- 5) visualizador real
def band_layout(n, hz, bands=24, fmin=45.0, fmax=14000.0):
    """Casilleros (bins) de cada barra, igual que fftToBands en Dart."""
    half = n // 2; top = min(fmax, hz / 2 * 0.98); kprev = 1; lay = []
    for b in range(bands):
        f1 = fmin * (top / fmin) ** ((b + 1) / bands)
        k0 = max(1, min(half - 1, kprev)); k1 = math.ceil(f1 * n / hz)
        if k1 < k0 + 1: k1 = k0 + 1
        if k1 > half: k1 = half
        if k0 >= k1: lay.append(None); continue
        kprev = k1; lay.append((k0, k1))
    return lay

def fft_to_bands(fft, rate_mhz, bands=24, fmin=45.0, fmax=14000.0):
    n = len(fft); hz = rate_mhz / 1000.0; half = n // 2
    s8 = lambda v: v - 256 if v > 127 else v
    mags = [0.0] * half
    for k in range(1, half): mags[k] = math.hypot(s8(fft[2 * k]), s8(fft[2 * k + 1]))
    out = []
    for b, rng in enumerate(band_layout(n, hz, bands, fmin, fmax)):
        if rng is None: out.append(out[-1] if out else 0.0); continue
        k0, k1 = rng
        seg = mags[k0:k1]; avg = sum(seg) / len(seg); pk = max(seg); m = 0.6 * pk + 0.4 * avg
        lvl = (20 * math.log10(m + 1)) / 40.0; lvl *= 0.85 + 0.55 * b / (bands - 1)
        out.append(min(1.0, max(0.0, (lvl - 0.10) / 0.90)))
    return out

def tone(freq, n=1024, rate=44100.0, amp=100):
    fft = bytearray(n)
    k = round(freq * n / rate); fft[2 * k] = amp if amp >= 0 else 256 + amp
    return bytes(fft)

print("== 5) Visualizador real: de la FFT de Android a 24 barras")
RATE = 44100000
lay = band_layout(1024, 44100.0)
check("las 24 barras tienen casilleros propios y sin repetir", all(x is not None for x in lay) and all(lay[i][1] <= lay[i + 1][0] for i in range(23)), lay)
check("la última barra llega hasta ~14 kHz", lay[-1][1] * 44100 / 1024 >= 13500, lay[-1])
def banda_de(k): return next(b for b, r in enumerate(lay) if r[0] <= k < r[1])
for f in (100, 440, 1000, 3000, 8000, 12000):
    out = fft_to_bands(tone(f), RATE)
    k = round(f * 1024 / 44100)
    lit = [i for i, v in enumerate(out) if v > 0.05]; peak = max(range(24), key=lambda i: out[i])
    esperado = banda_de(k)
    check(f"tono de {f:5d} Hz enciende SOLO la barra {esperado:2d} (se encendió {lit})", peak == esperado and lit == [esperado], f"pico {peak}")
orden = [max(range(24), key=lambda i: fft_to_bands(tone(f), RATE)[i]) for f in (100, 300, 600, 1200, 2500, 5000, 10000)]
check("al subir la frecuencia el pico se mueve hacia barras más altas", orden == sorted(orden) and len(set(orden)) == len(orden), orden)
silencio = fft_to_bands(bytes(1024), RATE)
check("en silencio todas las barras valen 0", max(silencio) == 0.0, silencio)
random.seed(3)
ruido = bytes(random.randrange(256) for _ in range(1024))
r = fft_to_bands(ruido, RATE)
check("con ruido de todas las frecuencias se mueven todas las barras", sum(v > 0.1 for v in r) >= 20, sum(v > 0.1 for v in r))
bajo, alto = fft_to_bands(tone(100, amp=80), RATE), fft_to_bands(tone(9000, amp=80), RATE)
check("agudos y graves con la misma fuerza dan niveles parecidos (compensación)", abs(max(bajo) - max(alto)) < 0.25, (max(bajo), max(alto)))
r2 = fft_to_bands(tone(1000, amp=120), 48000000)
check("funciona también con audio a 48 kHz", max(range(24), key=lambda i: r2[i]) in (11, 12, 13), r2)

# suavizado (subida rápida, bajada lenta)
disp, tgt = 0.0, 1.0; sube = 0
for i in range(5):
    disp = disp + (tgt - disp) * 0.55
sube = disp; tgt = 0.0
for i in range(5): disp = disp + (tgt - disp) * 0.14
check("las barras suben rápido (>90% en 5 cuadros) y bajan despacio (>45% aún después de 5)", sube > 0.9 and disp > 0.45, (sube, disp))


print("== 6) Letras nuevas: luz de color y pantalla de sincronizar (revisión del código)")
v = open((sys.argv[1] if len(sys.argv) > 1 else '.') + '/lyrics_view.dart').read()
k = v[v.index('class _KaraokeText'):]
check("la luz solo cambia color y sombra (no tamaño ni peso, así nada tiembla)", 'fontSize' not in k and 'fontWeight' not in k)
check("la luz solo se dibuja en la línea activa", 'i == active' in v and '_KaraokeText(' in v)
check("la sugerencia de repetir la canción está en la letra sin tiempos", 'Sincronizar ahora' in v and '_openSync' in v)
y = open((sys.argv[1] if len(sys.argv) > 1 else '.') + '/lyrics_sync.dart').read()
_start = y[y.index('Future<void> _start()'):y.index('// ----- toques')]
check("al repetir la canción NO se pausa (se usa play sin esperar y no hay pause)", 'ctrl.player.play(); // sin esperar' in _start and 'pause' not in _start)
check("la hora del toque se lee del reproductor (no depende de la velocidad 0.8x)", 'ctrl.player.position.inMilliseconds' in y)
check("al cerrar la pantalla se devuelve la velocidad normal", 'ctrl.player.setSpeed(ctrl.speed)' in y)
check("hay opción de deshacer una marca sin detener la canción", '_undo' in y and 'Deshacer' in y)
check("el visualizador ya no pide permiso por sorpresa", 'startIfGranted' in open((sys.argv[1] if len(sys.argv) > 1 else '.') + '/main.dart').read())
print()
print(f"RESULTADO: {OK} pruebas correctas, {FAIL} con falla")
sys.exit(1 if FAIL else 0)

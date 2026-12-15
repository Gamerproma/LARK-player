#!/usr/bin/env python3
"""
Algoritmo de sincronización de letras (versión Python, idéntica a song_profile.dart)
y su banco de pruebas con canciones sintéticas donde SE CONOCE la respuesta correcta.
Importante: son canciones simuladas. Con música real los errores serán mayores.
"""
import math, random, re, sys

HZ = 10  # casilleros por segundo del perfil aprendido

def estimate_syllables(s):
    words = [w for w in re.split(r"[^a-záéíóúüñ']+", s.lower()) if w]
    n = 0
    for w in words:
        n += max(1, len(re.findall(r'[aeiouáéíóúüy]+', w)))
    return max(1, n)

def find_vocal_segments(vocal):
    n = len(vocal)
    if n < 20: return []
    sm = []
    for i in range(n):
        a, b = max(0, i - 2), min(n - 1, i + 2)
        sm.append(sum(vocal[a:b + 1]) / (b - a + 1))
    srt = sorted(sm)
    p35, p90 = srt[int(n * 0.35)], srt[min(n - 1, int(n * 0.9))]
    thr = p35 + 0.35 * (p90 - p35)
    segs, start = [], None
    for i, v in enumerate(sm):
        if v > thr and start is None: start = i
        if (v <= thr or i == n - 1) and start is not None:
            end = i if v <= thr else i + 1
            segs.append([start, end]); start = None
    # unir huecos < 0.4 s y quitar tramos < 0.6 s
    merged = []
    for s_, e_ in segs:
        if merged and s_ - merged[-1][1] < 4: merged[-1][1] = e_
        else: merged.append([s_, e_])
    return [(s_ * 1000 // HZ, e_ * 1000 // HZ) for s_, e_ in merged if e_ - s_ >= 6]

def align_by_vocal(lines, segs):
    """Reparte las líneas SOLO dentro de los tramos donde se canta, según sus sílabas."""
    w = [estimate_syllables(l) for l in lines]; tw = sum(w)
    total = sum(e - s_ for s_, e in segs)
    if total <= 0 or tw <= 0: return None
    def to_abs(tau):
        for s_, e in segs:
            d = e - s_
            if tau < d - 150: return s_ + tau      # si cae al final de un tramo, la frase empieza en el siguiente
            tau -= d
        return segs[-1][1]
    starts, cum = [], 0
    for wi in w:
        starts.append(int(to_abs(total * cum / tw))); cum += wi
    # ajustar al inicio de frase más cercano (si está a menos de 1.2 s)
    seg_starts = [s_ for s_, _ in segs]
    out, last = [], -10_000
    for st in starts:
        best = min(seg_starts, key=lambda x: abs(x - st))
        if abs(best - st) <= 1200 and best > last + 400: st = best
        if st < last + 400: st = last + 400
        out.append(st); last = st
    return out

def align_dp(lines, segs, max_block=8, noise_penalty=0.5):
    """Empareja cada frase con un tramo de voz (programación dinámica).
    Cada tramo recibe un bloque de líneas seguidas (o ninguna si es ruido/instrumental);
    dentro del tramo las líneas se reparten por sílabas. El error no se acumula."""
    L, S = len(lines), len(segs)
    if L == 0 or S == 0: return None
    w = [estimate_syllables(l) for l in lines]
    cw = [0]
    for x in w: cw.append(cw[-1] + x)
    total_voice = sum(e - s_ for s_, e in segs)
    r = total_voice / cw[-1]                       # milisegundos por sílaba (promedio de toda la canción)
    INF = float('inf')
    f = [[INF] * (L + 1) for _ in range(S + 1)]
    back = [[None] * (L + 1) for _ in range(S + 1)]
    f[0][0] = 0.0
    for j in range(S):
        d = segs[j][1] - segs[j][0]
        for i in range(L + 1):
            if f[j][i] == INF: continue
            # el tramo no tiene letra (ruido / instrumental)
            c = f[j][i] + noise_penalty * (d / r)
            if c < f[j + 1][i]: f[j + 1][i] = c; back[j + 1][i] = (i, 0)
            for k in range(1, max_block + 1):
                if i + k > L: break
                exp = (cw[i + k] - cw[i]) * r
                c = f[j][i] + abs(d - exp) / r
                if c < f[j + 1][i + k]: f[j + 1][i + k] = c; back[j + 1][i + k] = (i, k)
    if f[S][L] == INF: return None
    assign, i = [], L
    for j in range(S, 0, -1):
        pi, k = back[j][i]; assign.append((j - 1, pi, k)); i = pi
    assign.reverse()
    starts = [None] * L
    for j, i0, k in assign:
        if k == 0: continue
        a, b = segs[j]; wt = cw[i0 + k] - cw[i0]
        for t in range(k):
            starts[i0 + t] = int(a + (b - a) * (cw[i0 + t] - cw[i0]) / wt)
    last = -10_000
    for t in range(L):
        if starts[t] is None or starts[t] < last + 300: starts[t] = last + 300
        last = starts[t]
    return starts

def align_linear(lines, start_ms, end_ms):
    w = [estimate_syllables(l) for l in lines]; tw = sum(w); cum = 0; out = []
    for wi in w:
        out.append(int(start_ms + (end_ms - start_ms) * cum / tw)); cum += wi
    return out

def build_lrc(lines, starts):
    def ts(ms):
        cs = round(ms / 10); m, r = divmod(cs, 6000); return f"[{m:02d}:{r // 100:02d}.{r % 100:02d}]"
    return "\n".join(ts(st) + l for l, st in zip(lines, starts))

# ------------------------------------------------------------------ canción sintética
WORDS = ["amor", "corazón", "noche", "luna", "bailar", "contigo", "mañana", "siempre", "fuego", "camino",
         "recuerdo", "libertad", "ventana", "silencio", "cantar", "estrella", "tormenta", "abrazo"]

def make_song(seed, n_lines=40, drums=True, loud_instr=False):
    rnd = random.Random(seed)
    lines, truth, durs, t = [], [], [], 12000            # 12 s de introducción
    for i in range(n_lines):
        k = rnd.randint(3, 8)
        text = " ".join(rnd.choice(WORDS) for _ in range(k))
        lines.append(text); truth.append(t)
        dur = estimate_syllables(text) * rnd.uniform(0.15, 0.45) * 1000   # notas cortas y largas
        durs.append(dur)
        t += int(dur) + rnd.randint(300, 1300)           # pausa entre frases
        if i == n_lines // 2: t += 10000                 # solo instrumental en medio
    end = t + 15000                                      # final instrumental
    n = end * HZ // 1000
    sung = [False] * n
    for i, st in enumerate(truth):
        nxt = truth[i + 1] if i + 1 < len(truth) else end - 15000
        d = durs[i]
        for k in range(st * HZ // 1000, min(n, int((st + min(d, nxt - st - 200)) * HZ / 1000))): sung[k] = True
    vocal = []
    for k in range(n):
        if sung[k]: v = 150 + 25 * math.sin(k * 1.7) + rnd.gauss(0, 15)
        else: v = (110 if loud_instr else 55) + rnd.gauss(0, 18)
        if drums and rnd.random() < 0.06: v += rnd.uniform(40, 90)   # golpes de batería
        vocal.append(max(0, min(255, v)))
    make_song.durs = durs
    return lines, truth, vocal, end

def errors(est, truth): return [abs(a - b) / 1000 for a, b in zip(est, truth)]

if __name__ == "__main__":
    OK = FAIL = 0
    def check(nombre, cond, detalle=""):
        global OK, FAIL
        if cond: OK += 1; print(f"  [OK]    {nombre}")
        else: FAIL += 1; print(f"  [FALLA] {nombre}  {detalle}")

    print("== Sílabas")
    check("'corazón' = 2 sílabas aprox.", estimate_syllables("corazón") >= 2)
    check("frase de 4 palabras >= 4", estimate_syllables("amor mío vuelve ya") >= 4)
    check("texto vacío cuenta 1", estimate_syllables("...") == 1)

    print("== Archivo .lrc generado y leído de nuevo")
    lrc = build_lrc(["Hola mundo", "Segunda"], [12340, 75600])
    check("formato [mm:ss.xx] correcto", lrc == "[00:12.34]Hola mundo\n[01:15.60]Segunda", repr(lrc))
    back = [(int(m.group(1)) * 60000 + int(m.group(2)) * 1000 + int(m.group(3)) * 10) for m in re.finditer(r"\[(\d+):(\d+)\.(\d+)\]", lrc)]
    check("al leerlo otra vez los tiempos se conservan (±10 ms)", all(abs(a - b) <= 10 for a, b in zip(back, [12340, 75600])), back)

    print("== Reparto de las líneas que faltan al pulsar 'Terminar ahora'")
    est = align_linear(["uno dos", "tres cuatro cinco", "seis"], 10000, 40000)
    check("las líneas quedan en orden, entre el primer y el último tiempo", est[0] == 10000 and est == sorted(est) and est[-1] < 40000, est)

    print("== Modo 'cada línea' (tus toques)")
    for jit in (0.10, 0.18, 0.30):
        tot = []
        for seed in range(1, 9):
            lines, truth, vocal, end = make_song(seed)
            rnd = random.Random(seed * 7)
            marks = sorted(max(0, int(t - 120 + 170 + rnd.gauss(0, jit * 1000))) for t in truth)   # 170 ms de reacción, 120 ms compensados
            tot += errors(marks, truth)
        m = sum(tot) / len(tot)
        check(f"con toques de ±{jit:.2f} s de pulso, el error medio es {m:.2f} s (< 0.45 s)", m < 0.45, m)

    print("== Zonas de energía del sonido (graves / voz / agudos)")
    def tone(freq, n=1024, rate=44100.0, amp=100):
        fft = bytearray(n); k = round(freq * n / rate); fft[2 * k] = amp; return bytes(fft)
    def fft_energies(fft, rate_mhz):
        n = len(fft); hz = rate_mhz / 1000.0; half = n // 2
        s8 = lambda v: v - 256 if v > 127 else v
        def zone(f0, f1):
            k0 = max(1, min(half - 1, int(math.floor(f0 * n / hz)))); k1 = max(k0 + 1, min(half, int(math.ceil(f1 * n / hz))))
            tot = sum(math.hypot(s8(fft[2 * k]), s8(fft[2 * k + 1])) for k in range(k0, k1)); avg = tot / (k1 - k0)
            return min(1.0, max(0.0, 20 * math.log10(avg + 1) / 40.0))
        return [zone(40, 250), zone(300, 3400), zone(3500, min(12000.0, hz / 2 * 0.98))]
    for f, zona, nombre in ((100, 0, "graves"), (1000, 1, "voz"), (8000, 2, "agudos")):
        e = fft_energies(tone(f), 44100000)
        check(f"tono de {f} Hz se nota sobre todo en la zona de {nombre}", max(range(3), key=lambda i: e[i]) == zona and e[zona] > 0.05, e)
    check("en silencio las 3 zonas valen 0", fft_energies(bytes(1024), 44100000) == [0.0, 0.0, 0.0])

    print("== Luz de karaoke: cuánto dura cada línea")
    def line_end(text_len, ts, nxt, vocal=None):
        gap = max(600, nxt - ts)
        end = ts + max(900, min(round(gap * 0.95), text_len * 95))
        if vocal is not None:
            n = len(vocal)
            sm = [sum(vocal[max(0, i - 2):min(n - 1, i + 2) + 1]) / (min(n - 1, i + 2) - max(0, i - 2) + 1) for i in range(n)]
            srt = sorted(sm); p35 = srt[int(n * 0.35)]; p90 = srt[min(n - 1, int(n * 0.9))]
            thr = p35 + 0.35 * (p90 - p35); last = -1
            k0 = ts * HZ // 1000; k1 = min(n - 1, nxt * HZ // 1000)
            for k in range(k0, k1 + 1):
                if sm[k] > thr: last = k
            if last >= 0:
                e = (last + 1) * 1000 // HZ
                if e - ts >= 600: end = min(e, nxt - 100)
        return end
    err_c, err_p, nunca_pasa = [], [], True
    for seed in range(1, 9):
        lines, truth, vocal, endsong = make_song(seed)
        for i in range(len(lines) - 1):
            ts, nxt = truth[i], truth[i + 1]
            real_end = ts + min(make_song.durs[i], nxt - ts - 200)
            e_c = line_end(len(lines[i]), ts, nxt); e_p = line_end(len(lines[i]), ts, nxt, vocal)
            err_c.append(abs(e_c - real_end) / 1000); err_p.append(abs(e_p - real_end) / 1000)
            nunca_pasa &= (e_c <= nxt and e_p <= nxt)
    mc, mp = sum(err_c) / len(err_c), sum(err_p) / len(err_p)
    check("la luz de una línea nunca se pasa al inicio de la siguiente", nunca_pasa)
    check(f"con lo aprendido la luz termina más cerca de donde acaba la voz ({mp:.2f} s de error vs {mc:.2f} s estimando por letras)", mp < mc and mp < 0.6, (mp, mc))
    ts, end = 20000, line_end(30, 20000, 26000); prev = -1; ok = True
    for t in range(18000, 28000, 16):
        f = min(1.0, max(0.0, (t - ts) / max(1, end - ts))); ok &= f >= prev; prev = f
    check("el avance de la luz va de 0 a 1 sin retroceder", ok and prev == 1.0)

    print()
    print("== EXPERIMENTOS DESCARTADOS (solo informativo; NO están en la app)")
    pr, dpm = [], []
    for seed in range(1, 9):
        lines, truth, vocal, end = make_song(seed)
        segs = find_vocal_segments(vocal)
        a = align_by_vocal(lines, segs); b = align_dp(lines, segs)
        pr.append(sum(errors(a, truth)) / len(truth)); dpm.append(sum(errors(b, truth)) / len(truth))
    print(f"   sincronizar solo con el sonido (reparto por sílabas): error medio {sum(pr) / len(pr):.1f} s  -> NO confiable")
    print(f"   sincronizar solo con el sonido (emparejar frases):    error medio {sum(dpm) / len(dpm):.1f} s  -> NO confiable")
    e2 = []
    for seed in range(1, 9):
        lines, truth, vocal, end = make_song(seed)
        e2.append(sum(errors(align_linear(lines, truth[0], truth[-1] + 3000), truth)) / len(truth))
    print(f"   modo de 2 toques (repartir entre la primera y la última línea): error medio {sum(e2) / len(e2):.1f} s  -> NO confiable")
    print("   Por eso la app NO ofrece sincronizado automático ni de 2 toques: tus toques línea por línea son lo que da precisión.")

    print(f"\nRESULTADO: {OK} pruebas correctas, {FAIL} con falla")
    sys.exit(1 if FAIL else 0)

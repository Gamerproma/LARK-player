#!/usr/bin/env python3
"""
Pruebas de la lógica de la IA de letras (versión Python de ai_lyrics.dart y lyrics_view.dart).
No hay internet aquí, así que NO se probó con el servicio real: se probó con respuestas de
ejemplo con el mismo formato que documenta Whisper ("verbose_json") y con lo que la app envía.
"""
import json, math, re, sys
from email.parser import BytesParser
from email.policy import HTTP

OK = FAIL = 0
def check(nombre, cond, detalle=""):
    global OK, FAIL
    if cond: OK += 1; print(f"  [OK]    {nombre}")
    else: FAIL += 1; print(f"  [FALLA] {nombre}  {detalle}")

# ------------------------------------------------------------------ buildAiLines (igual que en Dart)
HALLUC = re.compile(r'(subt[ií]tulos|subtitulad|amara\.org|gracias por ver|thanks for watching|thank you for watching|suscr[ií]b|subscribe|www\.|\.com\b)', re.I)
def num(v): return float(v) if isinstance(v, (int, float)) else 0.0
def build_ai_lines(j):
    segs = j.get('segments') if isinstance(j.get('segments'), list) else []
    wr = j.get('words') if isinstance(j.get('words'), list) else []
    good = []
    for s in segs:
        if not isinstance(s, dict): continue
        text = str(s.get('text') or '').strip()
        nsp = num(s.get('no_speech_prob'))
        lp = num(s.get('avg_logprob')) if isinstance(s.get('avg_logprob'), (int, float)) else 0.0
        cr = num(s.get('compression_ratio')) if isinstance(s.get('compression_ratio'), (int, float)) else 1.0
        if not text or HALLUC.search(text) or nsp > 0.7 or lp < -1.3 or cr > 2.6: continue
        good.append((num(s.get('start')), num(s.get('end'))))
    has_segs = len(segs) > 0
    ws = []
    for w in wr:
        if not isinstance(w, dict): continue
        txt = str(w.get('word') or '').strip()
        if not txt: continue
        a, b = num(w.get('start')), num(w.get('end'))
        if has_segs and not any(a >= g[0] - 0.25 and a <= g[1] + 0.25 for g in good): continue
        am = round(a * 1000)
        ws.append([txt, am, max(round(b * 1000), am + 60)])
    if not ws: return lines_from_segments(segs, good)
    lines, cur = [], []
    punct = re.compile(r'[.,;:!?¿¡]$')
    def flush():
        nonlocal cur
        if not cur: return
        cur[0] = [cur[0][0][:1].upper() + cur[0][0][1:], cur[0][1], cur[0][2]]
        text = ' '.join(x[0] for x in cur)
        if len(text.strip()) >= 2: lines.append({'text': text, 'start': max(0, cur[0][1] - 50), 'words': list(cur)})
        cur = []
    for w in ws:
        if cur:
            gap = w[1] - cur[-1][2]; ln = sum(len(x[0]) + 1 for x in cur); dur = w[2] - cur[0][1]
            if gap > 800 or ln + len(w[0]) + 1 > 58 or dur > 8000 or (ln >= 38 and (gap > 250 or punct.search(cur[-1][0]))): flush()
        cur.append(w)
    flush()
    return lines

def lines_from_segments(segs, good):
    out = []
    for s in segs:
        if not isinstance(s, dict): continue
        text = str(s.get('text') or '').strip(); a, b = num(s.get('start')), num(s.get('end'))
        if not any(g[0] == a and g[1] == b for g in good) or not text: continue
        parts, cur = [], ''
        for w in re.split(r'\s+', text):
            if cur and len(cur) + len(w) + 1 > 44: parts.append(cur); cur = w
            else: cur = w if not cur else cur + ' ' + w
        if cur: parts.append(cur)
        total = sum(len(p) for p in parts); acc = 0
        for p in parts:
            out.append({'text': p[:1].upper() + p[1:], 'start': round((a + (b - a) * acc / max(1, total)) * 1000), 'words': []}); acc += len(p)
    return out

def build_lrc(lines, starts):
    def ts(ms):
        cs = round(ms / 10); m, r = divmod(cs, 6000); return f"[{m:02d}:{r // 100:02d}.{r % 100:02d}]"
    return "\n".join(ts(s) + l for l, s in zip(lines, starts))

# ------------------------------------------------------------------ respuesta de ejemplo (formato verbose_json)
def W(w, a, b): return {"word": " " + w, "start": a, "end": b}
words = []
def add_line(t0, texts, step=0.32):
    t = t0
    for w in texts: words.append(W(w, round(t, 2), round(t + step * .85, 2))); t += step
    return t
add_line(1.0, ["Subtítulos", "realizados", "por", "la", "comunidad", "de", "Amara.org"])            # alucinación en la intro
end1 = add_line(20.0, ["siempre", "te", "busco", "en", "la", "noche"])                              # línea 1
end2 = add_line(end1 + 0.4, ["cuando", "la", "luna", "se", "esconde,"])                              # línea 2 (pausa corta: sigue la frase)
end3 = add_line(end2 + 1.6, ["vuelvo", "a", "empezar"])                                             # línea 3 (pausa larga)
add_line(60.0, ["ruido", "de", "guitarra", "que", "no", "es", "voz"])                              # tramo malo (logprob muy bajo)
long_ws = ["y", "aunque", "el", "tiempo", "pase", "y", "el", "mundo", "cambie", "yo", "seguiré", "aquí", "esperando", "tu", "regreso", "mi", "amor"]
add_line(100.0, long_ws)                                                                           # línea larguísima -> se parte
segments = [
  {"id": 0, "start": 0.5, "end": 4.0, "text": " Subtítulos realizados por la comunidad de Amara.org", "avg_logprob": -0.6, "no_speech_prob": 0.9, "compression_ratio": 1.1},
  {"id": 1, "start": 20.0, "end": end3, "text": " siempre te busco en la noche cuando la luna se esconde, vuelvo a empezar", "avg_logprob": -0.25, "no_speech_prob": 0.03, "compression_ratio": 1.3},
  {"id": 2, "start": 60.0, "end": 63.0, "text": " ruido de guitarra que no es voz", "avg_logprob": -1.9, "no_speech_prob": 0.4, "compression_ratio": 1.2},
  {"id": 3, "start": 100.0, "end": 106.0, "text": " " + " ".join(long_ws), "avg_logprob": -0.3, "no_speech_prob": 0.05, "compression_ratio": 1.4},
]
resp = {"task": "transcribe", "language": "spanish", "duration": 210.5, "text": "…", "words": words, "segments": segments}

print("== De la respuesta de la IA a las líneas de la letra")
lines = build_ai_lines(resp)
texts = [l['text'] for l in lines]
check("descarta lo que la IA inventó en la introducción (Subtítulos… Amara.org)", not any('mara' in t or 'ubt' in t for t in texts), texts)
check("descarta el tramo de mala calidad (ruido de guitarra)", not any('guitarra' in t for t in texts), texts)
check("la 1.ª línea empieza con mayúscula y está completa", texts[0].startswith("Siempre te busco en la noche"), texts[0])
check("la pausa larga (1.6 s) separa las líneas", any(t.startswith("Vuelvo a empezar") for t in texts), texts)
check("la línea larguísima se parte en 2 líneas y ninguna pasa de 60 letras", len([x for x in texts if x.startswith('Y aunque') or 'regreso' in x]) >= 2 and all(len(x) <= 60 for x in texts), [len(x) for x in texts])
starts = [l['start'] for l in lines]
check("las líneas quedan en orden de tiempo", starts == sorted(starts), starts)
check("la 1.ª línea empieza ~20 s (menos 50 ms de anticipación)", abs(starts[0] - 19950) <= 10, starts[0])
check("ninguna línea queda vacía ni de 1 letra", all(len(t.strip()) >= 2 for t in texts))

print("== Formato .lrc que la app guarda")
lrc = build_lrc(texts, starts)
pat = re.compile(r'^\[(\d\d):(\d\d)\.(\d\d)\](.+)$')
back = [pat.match(x) for x in lrc.split("\n")]
check("cada línea del .lrc tiene el formato [mm:ss.xx]texto", all(back), lrc[:120])
ms_back = [int(m.group(1)) * 60000 + int(m.group(2)) * 1000 + int(m.group(3)) * 10 for m in back]
check("los tiempos guardados coinciden con los de la IA (±10 ms)", all(abs(a - b) <= 10 for a, b in zip(ms_back, starts)))

print("== Respuesta sin palabras sueltas (solo frases)")
only_segs = {"segments": [dict(s) for s in segments], "words": []}
l2 = build_ai_lines(only_segs)
check("usa las frases completas y sigue descartando las malas", len(l2) >= 2 and not any('Amara' in x['text'] or 'guitarra' in x['text'] for x in l2), [x['text'] for x in l2])
check("las frases largas se parten en líneas de <= 50 letras", all(len(x['text']) <= 50 for x in l2), [len(x['text']) for x in l2])
check("respuesta vacía no rompe nada", build_ai_lines({}) == [])

# ------------------------------------------------------------------ luz palabra por palabra
print("== Luz de color palabra por palabra")
def fill_at(wl, t):
    total = sum(w[2] + 1 for w in wl); done = 0.0
    for a, b, ln in wl:
        if t >= b: done += ln + 1
        else:
            if t >= a: done += ln * ((t - a) / max(1, b - a))
            break
    return min(1.0, max(0.0, done / max(1, total)))
wl = [(w[1], w[2], len(w[0])) for w in lines[0]['words']]
ts = [wl[0][0] + k * 20 for k in range(-20, int((wl[-1][1] - wl[0][0]) / 20) + 40)]
vals = [fill_at(wl, t) for t in ts]
check("la luz empieza en 0 y termina en 1", vals[0] == 0.0 and vals[-1] == 1.0, (vals[0], vals[-1]))
check("la luz avanza sin retroceder nunca", all(b >= a - 1e-12 for a, b in zip(vals, vals[1:])))
mid = wl[len(wl) // 2]
at_mid_start = fill_at(wl, mid[0]); at_mid_end = fill_at(wl, mid[1])
check("cada palabra se ilumina justo mientras se canta (entre su inicio y su fin)", at_mid_start < at_mid_end and at_mid_end - at_mid_start > 0.03, (at_mid_start, at_mid_end))
check("durante la pausa entre palabras la luz no avanza", fill_at(wl, wl[0][1] + 5) <= fill_at(wl, wl[1][0] - 1) + 1e-9 and abs(fill_at(wl, wl[1][0] - 1) - fill_at(wl, wl[0][1] + 5)) < 1e-9)

# ------------------------------------------------------------------ cuerpo que se envía (multipart)
print("== Lo que la app envía a la IA")
audio = bytes(range(256)) * 40          # 'audio' de prueba con bytes de todo tipo
boundary = '----PlayMusic123456789'
head = ''
def field(n, v):
    global head
    head += f'--{boundary}\r\nContent-Disposition: form-data; name="{n}"\r\n\r\n{v}\r\n'
field('model', 'whisper-large-v3'); field('response_format', 'verbose_json'); field('temperature', '0')
field('timestamp_granularities[]', 'word'); field('timestamp_granularities[]', 'segment')
field('prompt', 'Letra de la canción "Mi canción" - Artista. Transcribe las palabras cantadas.')
head += f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="song.mp3"\r\nContent-Type: audio/mpeg\r\n\r\n'
body = head.encode() + audio + f'\r\n--{boundary}--\r\n'.encode()
msg = BytesParser(policy=HTTP).parsebytes(f'Content-Type: multipart/form-data; boundary={boundary}\r\n\r\n'.encode() + body)
parts = {p.get_param('name', header='content-disposition'): p for p in msg.iter_parts()}
check("un lector estándar de multipart entiende el cuerpo y encuentra todos los campos", {'model', 'response_format', 'temperature', 'timestamp_granularities[]', 'prompt', 'file'} <= set(parts), set(parts))
check("el archivo llega idéntico, byte por byte", parts['file'].get_payload(decode=True) == audio)
check("pide el formato con tiempos palabra por palabra", parts['response_format'].get_content().strip() == 'verbose_json')
check("el Content-Length calculado coincide con el cuerpo real", len(head.encode()) + len(audio) + len(f'\r\n--{boundary}--\r\n'.encode()) == len(body))

# ------------------------------------------------------------------ Wi-Fi
print("== Detección de Wi-Fi")
def is_wifi(ifaces):
    for name, addrs in ifaces:
        n = name.lower()
        if not (n.startswith('wlan') or n.startswith('wifi')): continue
        for kind, a in addrs:
            if kind == 4 and not a.startswith('169.254.'): return True
    return False
check("con Wi-Fi conectado (wlan0 con IPv4) lo detecta", is_wifi([('lo', []), ('wlan0', [(4, '192.168.1.20'), (6, 'fe80::1')])]))
check("solo datos móviles (rmnet) NO cuenta como Wi-Fi", not is_wifi([('rmnet_data0', [(4, '10.20.30.40')])]))
check("Wi-Fi encendido pero sin conexión (solo IPv6 local) NO cuenta", not is_wifi([('wlan0', [(6, 'fe80::abcd')])]))

# ------------------------------------------------------------------ códigos de error
print("== Respuestas del servicio")
def classify(code): return 'key' if code in (401, 403) else 'big' if code == 413 else 'limit' if code == 429 else f'http{code}'
check("401 y 403 -> clave inválida; 413 -> archivo grande; 429 -> límite", [classify(c) for c in (401, 403, 413, 429)] == ['key', 'key', 'big', 'limit'])

print(f"\nRESULTADO: {OK} pruebas correctas, {FAIL} con falla")
sys.exit(1 if FAIL else 0)

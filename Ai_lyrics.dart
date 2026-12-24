// ===========================================================================
// IA DE LETRAS
// La IA (Whisper, en la nube) escucha el archivo de la canción y escribe la letra
// completa CON sus tiempos palabra por palabra. Se usa Wi-Fi una sola vez por
// canción: después la letra queda guardada en el teléfono y funciona sin internet,
// con la luz de color iluminando cada palabra justo cuando se canta.
//
// Importante: la canción NO tiene que sonar. La app envía el archivo, la IA lo
// escucha en segundos y devuelve la letra.
// ===========================================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'main.dart';

// ---------------------------------------------------------------------------
// CONFIGURACIÓN (proveedor, clave y Wi-Fi)
// ---------------------------------------------------------------------------
class AiConfig {
  static String get provider => ctrl.prefs.getString('aiProvider') ?? 'groq';
  static set provider(String v) => ctrl.prefs.setString('aiProvider', v);

  static String get key => ctrl.prefs.getString('aiKey_$provider') ?? '';
  static void setKey(String v) => ctrl.prefs.setString('aiKey_$provider', v.trim());

  static bool get wifiOnly => ctrl.prefs.getBool('aiWifi') ?? true;
  static set wifiOnly(bool v) => ctrl.prefs.setBool('aiWifi', v);

  static bool get ready => key.length > 10;

  static String get host => provider == 'openai' ? 'api.openai.com' : 'api.groq.com';
  static String get basePath => provider == 'openai' ? '/v1' : '/openai/v1';
  static String get model => provider == 'openai' ? 'whisper-1' : 'whisper-large-v3';
  static String get name => provider == 'openai' ? 'OpenAI' : 'Groq';
  static String get keyUrl => provider == 'openai'
      ? 'https://platform.openai.com/api-keys'
      : 'https://console.groq.com/keys';
}

/// ¿Hay una red Wi-Fi conectada? (si no se puede saber, no se bloquea)
Future<bool> isWifiConnected() async {
  try {
    final list = await NetworkInterface.list(includeLoopback: false);
    for (final i in list) {
      final n = i.name.toLowerCase();
      if (!(n.startsWith('wlan') || n.startsWith('wifi'))) continue;
      for (final a in i.addresses) {
        if (a.type == InternetAddressType.IPv4 && !a.isLinkLocal) return true;
      }
    }
    return false;
  } catch (_) {
    return true;
  }
}

// ---------------------------------------------------------------------------
// MODELOS
// ---------------------------------------------------------------------------
class AiWord {
  final String w;
  final int a; // inicio en ms
  final int b; // fin en ms
  final int len;
  AiWord(this.w, this.a, this.b, {int? len}) : len = len ?? w.length;
}

class AiLine {
  final String text;
  final int start; // ms
  final List<AiWord> words;
  AiLine(this.text, this.start, this.words);
}

class AiResult {
  final List<AiLine>? lines;
  final String? error;
  const AiResult.ok(List<AiLine> l)
      : lines = l,
        error = null;
  const AiResult.fail(String e)
      : lines = null,
        error = e;
}

String aiErrorText(String? code) {
  switch (code) {
    case 'nokey':
      return tr('Falta la clave de la IA. Ve a Ajustes → IA de letras.',
          'The AI key is missing. Go to Settings → Lyrics AI.');
    case 'wifi':
      return tr('Conéctate a una red Wi-Fi para usar la IA (o desactiva "Solo con Wi-Fi" en Ajustes → IA de letras).',
          'Connect to a Wi-Fi network to use the AI (or turn off "Wi-Fi only" in Settings → Lyrics AI).');
    case 'nofile':
      return tr('No pude abrir el archivo de la canción.', 'I could not open the song file.');
    case 'big':
      return tr('La canción pesa más de 24 MB y el servicio no la acepta.',
          'The song is over 24 MB and the service does not accept it.');
    case 'ext':
      return tr('Este formato de audio no lo acepta el servicio.',
          'The service does not accept this audio format.');
    case 'key':
      return tr('La clave no es válida. Revisa que la hayas copiado completa.',
          'The key is not valid. Check that you copied it completely.');
    case 'limit':
      return tr('Se alcanzó el límite gratuito del servicio. Prueba más tarde (se reinicia cada hora o cada día).',
          'The free limit of the service was reached. Try again later (it resets every hour or day).');
    case 'net':
      return tr('No hubo conexión con el servicio de IA.', 'Could not reach the AI service.');
    case 'empty':
      return tr('La IA no encontró voz cantada en esta canción (¿es instrumental?).',
          'The AI found no sung voice in this song (is it instrumental?).');
    default:
      return tr('La IA respondió con un error ($code).', 'The AI answered with an error ($code).');
  }
}

// ---------------------------------------------------------------------------
// DE LA RESPUESTA DE LA IA A LÍNEAS DE LETRA (lógica pura, probada aparte)
// ---------------------------------------------------------------------------
final RegExp _halluc = RegExp(
    r'(subt[ií]tulos|subtitulad|amara\.org|gracias por ver|thanks for watching|thank you for watching|suscr[ií]b|subscribe|www\.|\.com\b)',
    caseSensitive: false);

double _num(dynamic v) => v is num ? v.toDouble() : 0.0;

List<AiLine> buildAiLines(Map<String, dynamic> j) {
  final segs = j['segments'] is List ? (j['segments'] as List) : const [];
  final wordsRaw = j['words'] is List ? (j['words'] as List) : const [];
  // 1) tramos buenos (se descartan silencios, ruido y frases inventadas por la IA)
  final good = <List<double>>[];
  for (final s in segs) {
    if (s is! Map) continue;
    final text = (s['text'] ?? '').toString().trim();
    final nsp = _num(s['no_speech_prob']);
    final lp = s['avg_logprob'] is num ? _num(s['avg_logprob']) : 0.0;
    final cr = s['compression_ratio'] is num ? _num(s['compression_ratio']) : 1.0;
    if (text.isEmpty || _halluc.hasMatch(text) || nsp > 0.7 || lp < -1.3 || cr > 2.6) continue;
    good.add([_num(s['start']), _num(s['end'])]);
  }
  final hasSegs = segs.isNotEmpty;
  // 2) palabras que caen dentro de un tramo bueno
  final ws = <AiWord>[];
  for (final w in wordsRaw) {
    if (w is! Map) continue;
    final txt = (w['word'] ?? '').toString().trim();
    if (txt.isEmpty) continue;
    final a = _num(w['start']);
    final b = _num(w['end']);
    if (hasSegs && !good.any((g) => a >= g[0] - 0.25 && a <= g[1] + 0.25)) continue;
    final am = (a * 1000).round();
    ws.add(AiWord(txt, am, max<int>((b * 1000).round(), am + 60)));
  }
  if (ws.isEmpty) return _linesFromSegments(segs, good);
  // 3) se juntan en líneas: pausa larga, línea larga o puntuación
  final lines = <AiLine>[];
  var cur = <AiWord>[];
  final punct = RegExp(r'[.,;:!?¿¡]$');
  void flush() {
    if (cur.isEmpty) return;
    final first = cur.first;
    final cap = first.w.isEmpty ? first.w : first.w[0].toUpperCase() + first.w.substring(1);
    cur[0] = AiWord(cap, first.a, first.b);
    final text = cur.map((x) => x.w).join(' ');
    if (text.trim().length >= 2) {
      lines.add(AiLine(text, max<int>(0, cur.first.a - 50), List.of(cur)));
    }
    cur = <AiWord>[];
  }

  for (final w in ws) {
    if (cur.isNotEmpty) {
      final gap = w.a - cur.last.b;
      var len = 0;
      for (final x in cur) {
        len += x.w.length + 1;
      }
      final dur = w.b - cur.first.a;
      final endsPunct = punct.hasMatch(cur.last.w);
      if (gap > 800 || len + w.w.length + 1 > 58 || dur > 8000 || (len >= 38 && (gap > 250 || endsPunct))) {
        flush();
      }
    }
    cur.add(w);
  }
  flush();
  return lines;
}

/// Si la IA no entregó palabras sueltas, se usan sus frases completas.
List<AiLine> _linesFromSegments(List segs, List<List<double>> good) {
  final out = <AiLine>[];
  for (final s in segs) {
    if (s is! Map) continue;
    final text = (s['text'] ?? '').toString().trim();
    final a = _num(s['start']);
    final b = _num(s['end']);
    if (!good.any((g) => g[0] == a && g[1] == b) || text.isEmpty) continue;
    final parts = <String>[];
    var cur = '';
    for (final w in text.split(RegExp(r'\s+'))) {
      if (cur.isNotEmpty && cur.length + w.length + 1 > 44) {
        parts.add(cur);
        cur = w;
      } else {
        cur = cur.isEmpty ? w : '$cur $w';
      }
    }
    if (cur.isNotEmpty) parts.add(cur);
    var total = 0;
    for (final p in parts) {
      total += p.length;
    }
    var acc = 0;
    for (final p in parts) {
      final st = ((a + (b - a) * acc / max<int>(1, total)) * 1000).round();
      out.add(AiLine(p[0].toUpperCase() + p.substring(1), st, <AiWord>[]));
      acc += p.length;
    }
  }
  return out;
}

String buildLrc(List<String> lines, List<int> starts) {
  String ts(int ms) {
    final cs = (ms / 10).round();
    final m = cs ~/ 6000;
    final r = cs % 6000;
    return '[${m.toString().padLeft(2, '0')}:${(r ~/ 100).toString().padLeft(2, '0')}.${(r % 100).toString().padLeft(2, '0')}]';
  }

  return [for (var i = 0; i < lines.length; i++) ts(starts[i]) + lines[i]].join('\n');
}

// ---------------------------------------------------------------------------
// TIEMPOS PALABRA POR PALABRA (para la luz de color)
// ---------------------------------------------------------------------------
class WordStore {
  static Future<File> _f(int id) async {
    final b = await getApplicationDocumentsDirectory();
    final d = Directory('${b.path}/lyrics_words');
    if (!await d.exists()) await d.create(recursive: true);
    return File('${d.path}/w_$id.json');
  }

  static Future<void> save(int id, List<AiLine> lines) async {
    final data = [
      for (final l in lines)
        {
          't': l.start,
          'x': l.text,
          'w': [
            for (final w in l.words) [w.a, w.b, w.len],
          ],
        },
    ];
    await (await _f(id)).writeAsString(jsonEncode(data));
  }

  static Future<List<AiLine>?> load(int id) async {
    try {
      final f = await _f(id);
      if (!await f.exists()) return null;
      final data = jsonDecode(await f.readAsString()) as List;
      return [
        for (final m in data)
          AiLine(
            m['x'] as String,
            m['t'] as int,
            [
              for (final w in (m['w'] as List))
                AiWord('', w[0] as int, w[1] as int, len: w[2] as int),
            ],
          ),
      ];
    } catch (_) {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// LLAMADA A LA IA
// ---------------------------------------------------------------------------
String? _mimeFor(String ext) {
  switch (ext) {
    case 'mp3':
      return 'audio/mpeg';
    case 'm4a':
    case 'mp4':
      return 'audio/mp4';
    case 'wav':
      return 'audio/wav';
    case 'flac':
      return 'audio/flac';
    case 'ogg':
    case 'oga':
    case 'opus':
      return 'audio/ogg';
    case 'webm':
      return 'audio/webm';
    default:
      return null;
  }
}

Future<AiResult> aiTranscribe(Track t, {void Function(String)? onStatus}) async {
  if (!AiConfig.ready) return const AiResult.fail('nokey');
  if (AiConfig.wifiOnly && !await isWifiConnected()) return const AiResult.fail('wifi');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final file = File(t.path);
    if (!await file.exists()) return const AiResult.fail('nofile');
    final dot = t.path.lastIndexOf('.');
    final ext = dot > 0 ? t.path.substring(dot + 1).toLowerCase() : '';
    final mime = _mimeFor(ext);
    if (mime == null) return const AiResult.fail('ext');
    if (await file.length() > 24 * 1024 * 1024) return const AiResult.fail('big');
    onStatus?.call(tr('Leyendo la canción…', 'Reading the song…'));
    final bytes = await file.readAsBytes();

    String clean(String s) => s.replaceAll(RegExp(r'["\r\n]'), ' ').trim();
    final artist = (t.artist == tr('Desconocido', 'Unknown') || t.artist == tr('Descargas', 'Downloads'))
        ? ''
        : ' - ${clean(t.artist)}';
    final boundary = '----PlayMusic${DateTime.now().microsecondsSinceEpoch}';
    final head = StringBuffer();
    void field(String n, String v) {
      head.write('--$boundary\r\nContent-Disposition: form-data; name="$n"\r\n\r\n$v\r\n');
    }

    field('model', AiConfig.model);
    field('response_format', 'verbose_json');
    field('temperature', '0');
    field('timestamp_granularities[]', 'word');
    field('timestamp_granularities[]', 'segment');
    field('prompt', 'Letra de la canción "${clean(t.title)}"$artist. Transcribe las palabras cantadas.');
    head.write('--$boundary\r\nContent-Disposition: form-data; name="file"; filename="song.$ext"\r\n'
        'Content-Type: $mime\r\n\r\n');
    final hb = utf8.encode(head.toString());
    final tb = utf8.encode('\r\n--$boundary--\r\n');

    onStatus?.call(tr('Enviando la canción a la IA…', 'Sending the song to the AI…'));
    final req = await client.postUrl(Uri.https(AiConfig.host, '${AiConfig.basePath}/audio/transcriptions'));
    req.headers.set('Authorization', 'Bearer ${AiConfig.key}');
    req.headers.set('Content-Type', 'multipart/form-data; boundary=$boundary');
    req.contentLength = hb.length + bytes.length + tb.length;
    req.add(hb);
    req.add(bytes);
    req.add(tb);
    onStatus?.call(tr('La IA está escuchando la canción…', 'The AI is listening to the song…'));
    final res = await req.close().timeout(const Duration(minutes: 6));
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode == 200) {
      final j = jsonDecode(body);
      if (j is! Map<String, dynamic>) return const AiResult.fail('bad');
      final lines = buildAiLines(j);
      return lines.isEmpty ? const AiResult.fail('empty') : AiResult.ok(lines);
    }
    if (res.statusCode == 401 || res.statusCode == 403) return const AiResult.fail('key');
    if (res.statusCode == 413) return const AiResult.fail('big');
    if (res.statusCode == 429) return const AiResult.fail('limit');
    return AiResult.fail('http${res.statusCode}');
  } on SocketException {
    return const AiResult.fail('net');
  } on TimeoutException {
    return const AiResult.fail('net');
  } catch (_) {
    return const AiResult.fail('net');
  } finally {
    client.close();
  }
}

/// Guarda la letra (con tiempos) y los tiempos palabra por palabra.
Future<Lyrics?> aiSaveLines(Track t, List<AiLine> lines) async {
  final lrc = buildLrc([for (final l in lines) l.text], [for (final l in lines) l.start]);
  await ctrl.saveLyrics(t, lrc);
  ctrl.setLyricOffset(t.id, 0);
  await WordStore.save(t.id, lines);
  await ctrl.prefs.remove('lyrnone_${t.id}');
  return parseLyrics(lrc);
}

Future<String> aiTestKey() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(Uri.https(AiConfig.host, '${AiConfig.basePath}/models'));
    req.headers.set('Authorization', 'Bearer ${AiConfig.key}');
    final res = await req.close().timeout(const Duration(seconds: 15));
    await res.drain<void>();
    if (res.statusCode == 200) return 'ok';
    if (res.statusCode == 401 || res.statusCode == 403) return 'key';
    return 'http${res.statusCode}';
  } catch (_) {
    return 'net';
  } finally {
    client.close();
  }
}

// ---------------------------------------------------------------------------
// PANTALLAS
// ---------------------------------------------------------------------------
/// Un solo botón: crea la letra con la IA, con aviso de progreso.
Future<Lyrics?> aiCreateWithUi(BuildContext context, Track t) async {
  if (!AiConfig.ready) {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Falta activar la IA', 'The AI needs to be set up')),
        content: Text(tr(
            'Solo hay que pegar una clave gratuita una vez. Te lo explico en la siguiente pantalla.',
            'You only need to paste a free key once. The next screen explains it.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Ahora no', 'Not now'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Configurar', 'Set up'))),
        ],
      ),
    );
    if (go == true && context.mounted) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => const AiSettingsPage()));
    }
    return null;
  }
  final status = ValueNotifier<String>(tr('Preparando…', 'Preparing…'));
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: ValueListenableBuilder<String>(
          valueListenable: status,
          builder: (c, v, _) => Row(
            children: [
              const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(width: 16),
              Expanded(child: Text(v)),
            ],
          ),
        ),
      ),
    ),
  );
  final r = await aiTranscribe(t, onStatus: (s) => status.value = s);
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  status.dispose();
  if (r.lines == null) {
    snack(context, aiErrorText(r.error));
    return null;
  }
  final l = await aiSaveLines(t, r.lines!);
  snack(context, tr('¡Letra creada y guardada! Ya funciona sin internet.',
      'Lyrics created and saved! They now work offline.'));
  return l;
}

class AiBatch extends ChangeNotifier {
  bool running = false;
  bool _stop = false;
  int total = 0;
  int done = 0;
  int made = 0;
  String? lastError;

  Future<bool> _hasLrc(Track t) async {
    try {
      final dot = t.path.lastIndexOf('.');
      final base = dot > 0 ? t.path.substring(0, dot) : t.path;
      return await File('$base.lrc').exists();
    } catch (_) {
      return false;
    }
  }

  List<Track> missing() => ctrl.tracks
      .where((t) => !t.isAmbient && !ctrl.prefs.containsKey('lyr_${t.id}'))
      .toList();

  Future<void> start() async {
    if (running) return;
    running = true;
    _stop = false;
    lastError = null;
    final todo = missing();
    total = todo.length;
    done = 0;
    made = 0;
    notifyListeners();
    for (final t in todo) {
      if (_stop) break;
      if (await _hasLrc(t)) {
        done++;
        continue;
      }
      final r = await aiTranscribe(t);
      done++;
      if (r.lines != null) {
        await aiSaveLines(t, r.lines!);
        made++;
      } else {
        final e = r.error ?? '';
        if (e == 'nokey' || e == 'wifi' || e == 'key' || e == 'limit' || e == 'net') {
          lastError = e;
          break;
        }
      }
      notifyListeners();
      await Future<void>.delayed(const Duration(seconds: 4));
    }
    running = false;
    notifyListeners();
  }

  void stop() {
    _stop = true;
  }
}

final aiBatch = AiBatch();

class AiLyricsTile extends StatelessWidget {
  const AiLyricsTile({super.key});
  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.auto_awesome),
      title: Text(tr('IA de letras', 'Lyrics AI')),
      subtitle: Text(AiConfig.ready
          ? tr('Lista (${AiConfig.name}). Crea la letra con tiempos de cualquier canción.',
              'Ready (${AiConfig.name}). Creates timed lyrics for any song.')
          : tr('Falta pegar la clave gratuita (una sola vez).', 'The free key still needs to be pasted (one time).')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AiSettingsPage())),
    );
  }
}

class AiSettingsPage extends StatefulWidget {
  const AiSettingsPage({super.key});
  @override
  State<AiSettingsPage> createState() => _AiSettingsPageState();
}

class _AiSettingsPageState extends State<AiSettingsPage> {
  late final TextEditingController _keyC = TextEditingController(text: AiConfig.key);
  String _test = '';

  @override
  void dispose() {
    _keyC.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final d = await Clipboard.getData('text/plain');
    final v = d?.text?.trim() ?? '';
    if (v.isEmpty) return;
    setState(() {
      _keyC.text = v;
      AiConfig.setKey(v);
      _test = '';
    });
  }

  Future<void> _check() async {
    setState(() => _test = tr('Probando…', 'Testing…'));
    final r = await aiTestKey();
    if (!mounted) return;
    setState(() => _test = r == 'ok'
        ? tr('✔ La clave funciona.', '✔ The key works.')
        : (r == 'net' ? aiErrorText('net') : aiErrorText(r)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: aiBatch,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final miss = aiBatch.missing().length;
        return Scaffold(
          appBar: AppBar(title: Text(tr('IA de letras', 'Lyrics AI'))),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: cs.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(tr(
                      'La IA escucha el archivo de tu canción y escribe la letra completa con sus tiempos, palabra por palabra. '
                      'Necesita Wi-Fi solo una vez por canción: después la letra queda guardada en el teléfono y funciona SIN internet, '
                      'con la luz de color iluminando cada palabra cuando se canta. '
                      'La canción no tiene que sonar mientras trabaja.',
                      'The AI listens to your song file and writes the full lyrics with timing, word by word. '
                      'It needs Wi-Fi only once per song: afterwards the lyrics are saved on the phone and work WITHOUT internet, '
                      'with the colored light lighting each word as it is sung. '
                      'The song does not have to play while it works.')),
                ),
              ),
              const SizedBox(height: 16),
              Text(tr('1. Elige el servicio', '1. Choose the service'),
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'groq', label: Text(tr('Groq (gratis)', 'Groq (free)'))),
                  ButtonSegment(value: 'openai', label: Text(tr('OpenAI (de pago)', 'OpenAI (paid)'))),
                ],
                selected: {AiConfig.provider},
                onSelectionChanged: (s) => setState(() {
                  AiConfig.provider = s.first;
                  _keyC.text = AiConfig.key;
                  _test = '';
                }),
              ),
              const SizedBox(height: 16),
              Text(tr('2. Consigue tu clave (una sola vez)', '2. Get your key (one time)'),
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 4),
              Text(tr('Crea una cuenta en ${AiConfig.name}, genera una clave y cópiala.',
                  'Create an account on ${AiConfig.name}, generate a key and copy it.')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(AiConfig.keyUrl), mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.open_in_new),
                label: Text(tr('Abrir la página de claves', 'Open the keys page')),
              ),
              const SizedBox(height: 16),
              Text(tr('3. Pega la clave aquí', '3. Paste the key here'),
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextField(
                controller: _keyC,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: AiConfig.provider == 'openai' ? 'sk-…' : 'gsk_…',
                  suffixIcon: IconButton(icon: const Icon(Icons.paste), onPressed: _paste),
                ),
                onChanged: (v) {
                  AiConfig.setKey(v);
                  setState(() => _test = '');
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.tonal(
                    onPressed: AiConfig.ready ? _check : null,
                    child: Text(tr('Probar la clave', 'Test the key')),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(_test)),
                ],
              ),
              const Divider(height: 32),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('Usar la IA solo con Wi-Fi', 'Use the AI on Wi-Fi only')),
                subtitle: Text(tr('Así no gastas tus datos móviles.', 'So you do not spend mobile data.')),
                value: AiConfig.wifiOnly,
                onChanged: (v) => setState(() => AiConfig.wifiOnly = v),
              ),
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('Letras de toda tu biblioteca', 'Lyrics for your whole library'),
                          style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 6),
                      Text(aiBatch.running
                          ? '${tr('Trabajando', 'Working')}… ${aiBatch.done} / ${aiBatch.total} (${tr('creadas', 'created')}: ${aiBatch.made})'
                          : tr('Canciones sin letra: $miss', 'Songs without lyrics: $miss')),
                      if (aiBatch.lastError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(aiErrorText(aiBatch.lastError), style: TextStyle(color: cs.error)),
                        ),
                      if (aiBatch.running)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: LinearProgressIndicator(
                              value: aiBatch.total == 0 ? null : aiBatch.done / aiBatch.total),
                        ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: !AiConfig.ready
                            ? null
                            : (aiBatch.running ? aiBatch.stop : (miss == 0 ? null : aiBatch.start)),
                        icon: Icon(aiBatch.running ? Icons.stop : Icons.auto_awesome),
                        label: Text(aiBatch.running
                            ? tr('Detener', 'Stop')
                            : tr('Crear con IA las letras que faltan', 'Create the missing lyrics with AI')),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                tr('Privacidad: para crear la letra, el archivo de la canción se envía al servicio de IA que elijas. '
                    'La clave se guarda solo en este teléfono.',
                    'Privacy: to create the lyrics, the song file is sent to the AI service you choose. '
                    'The key is stored only on this phone.'),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }
}

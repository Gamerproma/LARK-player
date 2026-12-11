// ===========================================================================
// LETRAS AUTOMÁTICAS
// Busca la letra de TODAS tus canciones sin que tengas que hacer nada:
//  - limpia los títulos ("Artista - Canción (Official Video)")
//  - elige la versión de la letra cuya duración coincide con tu archivo
//  - lo hace en segundo plano, despacio, y guarda el resultado
// ===========================================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'main.dart';

/// Se pone en true si falló la conexión en la última búsqueda.
bool lyricsNetFail = false;

class Guess {
  final String artist;
  final String title;
  const Guess(this.artist, this.title);
}

String cleanTitle(String s) {
  var x = s;
  // (entre paréntesis), [entre corchetes] y {entre llaves}
  x = x.replaceAll(RegExp(r'[\(\[\{][^\)\]\}]*[\)\]\}]'), ' ');
  // frases de YouTube; no se quitan palabras sueltas para no dañar títulos como "Video Games"
  x = x.replaceAll(
      RegExp(
          r'\b(official\s+(music\s+)?(video|audio|lyric\s+video|visualizer)|video\s+oficial|audio\s+oficial|lyrics?\s+video|video\s+lyrics?|letra\s+oficial|with\s+lyrics|remaster(ed)?)\b',
          caseSensitive: false),
      ' ');
  x = x.replaceAll(RegExp(r'\b(lyrics?|letra|hd|hq|4k)\s*$', caseSensitive: false), ' ');
  x = x.replaceAll(RegExp(r'\b(feat\.?|ft\.?|featuring)\b[^\-–—]*', caseSensitive: false), ' ');
  // numeración de pista: "01 - ", "05. ", "3) " (no toca títulos como "21 Guns" o "1999")
  x = x.replaceAll(RegExp(r'^\s*\d{1,3}\s*[.\-_)]+\s*'), ' ');
  x = x.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  return x;
}

Guess guessArtistTitle(Track t) {
  var title = cleanTitle(t.title);
  var artist = cleanTitle(t.artist);
  final low = artist.toLowerCase();
  if (artist.isEmpty ||
      low == 'desconocido' ||
      low == 'unknown' ||
      low == 'descargas' ||
      low == 'downloads' ||
      low == '<unknown>') {
    artist = '';
  }
  final m = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$').firstMatch(title);
  if (m != null) {
    if (artist.isEmpty) {
      artist = m.group(1)!.trim();
      title = m.group(2)!.trim();
    } else if (title.toLowerCase().startsWith(artist.toLowerCase())) {
      title = m.group(2)!.trim();
    }
  }
  return Guess(artist, title);
}

Future<dynamic> _getJson(HttpClient c, String path, Map<String, String> params) async {
  try {
    final req = await c.getUrl(Uri.https('lrclib.net', path, params));
    req.headers.set('User-Agent', 'PlayMusic/7.0');
    final res = await req.close().timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) {
      await res.drain<void>();
      return null;
    }
    if (res.statusCode != 200) {
      await res.drain<void>();
      return null;
    }
    return jsonDecode(await res.transform(utf8.decoder).join());
  } catch (_) {
    lyricsNetFail = true;
    return null;
  }
}

/// Elige la mejor letra de una lista. Devuelve (texto, diferencia de duración en ms; -1 = no se sabe).
MapEntry<String, int>? pickLyrics(List items, int durMs, {required bool strict}) {
  MapEntry<String, int>? best;
  var bestDiff = 1 << 30;
  for (final it in items) {
    if (it is! Map) continue;
    final s = it['syncedLyrics'];
    if (s is! String || s.trim().isEmpty) continue;
    final d = it['duration'];
    final dm = d is num ? (d * 1000).round() : 0;
    final known = durMs > 0 && dm > 0;
    final diff = known ? (dm - durMs).abs() : 0;
    if (strict && known && diff > 4000) continue;
    if (diff < bestDiff) {
      bestDiff = diff;
      best = MapEntry(s, known ? diff : -1);
    }
  }
  if (best != null) return best;
  for (final it in items) {
    if (it is! Map) continue;
    final p = it['plainLyrics'];
    if (p is! String || p.trim().isEmpty) continue;
    final d = it['duration'];
    final dm = d is num ? (d * 1000).round() : 0;
    final known = durMs > 0 && dm > 0;
    if (strict && known && (dm - durMs).abs() > 6000) continue;
    return MapEntry(p, -1);
  }
  return null;
}

Future<MapEntry<String, int>?> findLyricsOnline(Track t, int durMs) async {
  final g = guessArtistTitle(t);
  if (g.title.isEmpty) return null;
  final client = HttpClient();
  try {
    // 1) coincidencia exacta (artista + título + duración)
    if (g.artist.isNotEmpty) {
      final p = {'track_name': g.title, 'artist_name': g.artist};
      if (durMs > 0) p['duration'] = (durMs / 1000).round().toString();
      final r = await _getJson(client, '/api/get', p);
      final e = pickLyrics(r is Map ? [r] : const [], durMs, strict: true);
      if (e != null) return e;
    }
    // 2) búsqueda por título y artista
    var list = await _getJson(client, '/api/search', {
      'track_name': g.title,
      if (g.artist.isNotEmpty) 'artist_name': g.artist,
    });
    var e = pickLyrics(list is List ? list : const [], durMs, strict: false);
    if (e != null) return e;
    // 3) búsqueda libre
    list = await _getJson(client, '/api/search', {'q': '${g.artist} ${g.title}'.trim()});
    return pickLyrics(list is List ? list : const [], durMs, strict: true);
  } catch (_) {
    return null;
  } finally {
    client.close();
  }
}

/// Busca la letra de una canción, evitando repetir búsquedas que ya fallaron.
Future<Lyrics?> lyricsAutoFetch(Track t, {bool force = false}) async {
  final p = ctrl.prefs;
  final none = p.getInt('lyrnone_${t.id}') ?? 0;
  if (!force &&
      none > 0 &&
      DateTime.now().millisecondsSinceEpoch - none < 21 * 86400000) {
    return null;
  }
  final l = await ctrl.loadLyrics(t, forceOnline: true);
  if (l == null) {
    await p.setInt('lyrnone_${t.id}', DateTime.now().millisecondsSinceEpoch);
  } else {
    await p.remove('lyrnone_${t.id}');
  }
  return l;
}

class LyricsAuto extends ChangeNotifier {
  bool enabled = true;
  bool running = false;
  bool _stop = false;
  int total = 0;
  int done = 0;
  int found = 0;

  Future<void> init() async {
    enabled = ctrl.prefs.getBool('autoLyrics') ?? true;
  }

  void setEnabled(bool v) {
    enabled = v;
    ctrl.prefs.setBool('autoLyrics', v);
    if (v) {
      start();
    } else {
      stop();
    }
    notifyListeners();
  }

  int haveCount() =>
      ctrl.tracks.where((t) => ctrl.prefs.containsKey('lyr_${t.id}')).length;

  bool _recentNone(int id) {
    final n = ctrl.prefs.getInt('lyrnone_$id') ?? 0;
    return n > 0 && DateTime.now().millisecondsSinceEpoch - n < 21 * 86400000;
  }

  Future<bool> _hasLrc(Track t) async {
    try {
      final dot = t.path.lastIndexOf('.');
      final base = dot > 0 ? t.path.substring(0, dot) : t.path;
      return await File('$base.lrc').exists();
    } catch (_) {
      return false;
    }
  }

  Future<void> start({bool force = false}) async {
    if (running) return;
    running = true;
    _stop = false;
    final todo = ctrl.tracks
        .where((t) =>
            !t.isAmbient &&
            !ctrl.prefs.containsKey('lyr_${t.id}') &&
            (force || !_recentNone(t.id)))
        .toList();
    total = todo.length;
    done = 0;
    found = 0;
    var fails = 0;
    notifyListeners();
    for (final t in todo) {
      if (_stop) break;
      if (await _hasLrc(t)) {
        done++;
        continue;
      }
      lyricsNetFail = false;
      final l = await lyricsAutoFetch(t, force: true);
      if (l != null) found++;
      done++;
      if (lyricsNetFail) {
        fails++;
        if (fails >= 5) break; // sin internet: se detiene y reintenta otro día
      } else {
        fails = 0;
      }
      notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
    running = false;
    notifyListeners();
  }

  void stop() {
    _stop = true;
  }
}

final lyricsAuto = LyricsAuto();

/// Fila para Ajustes: interruptor + avance + botón.
class LyricsAutoTile extends StatelessWidget {
  const LyricsAutoTile({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: lyricsAuto,
      builder: (context, _) {
        final have = lyricsAuto.haveCount();
        final all = ctrl.tracks.length;
        return Column(
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.lyrics_outlined),
              title: Text(tr('Buscar letras automáticamente', 'Find lyrics automatically')),
              subtitle: Text(
                lyricsAuto.running
                    ? '${tr('Buscando', 'Searching')}… ${lyricsAuto.done} / ${lyricsAuto.total} '
                        '(${tr('encontradas', 'found')}: ${lyricsAuto.found})'
                    : '${tr('Canciones con letra', 'Songs with lyrics')}: $have / $all',
              ),
              value: lyricsAuto.enabled,
              onChanged: lyricsAuto.setEnabled,
            ),
            if (lyricsAuto.running)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LinearProgressIndicator(
                  value: lyricsAuto.total == 0 ? null : lyricsAuto.done / lyricsAuto.total,
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: Icon(lyricsAuto.running ? Icons.stop : Icons.search),
                  label: Text(lyricsAuto.running
                      ? tr('Detener', 'Stop')
                      : tr('Buscar ahora toda la biblioteca', 'Search the whole library now')),
                  onPressed: lyricsAuto.running
                      ? lyricsAuto.stop
                      : () => lyricsAuto.start(force: true),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

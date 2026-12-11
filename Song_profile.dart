// ===========================================================================
// "LA APP CONOCE LA MÚSICA"
// Mientras suena una canción (y solo si activas "Aprender mis canciones"), la
// app guarda un resumen del sonido: cuánta energía hay en graves, voz y agudos
// cada décima de segundo. NO se guarda audio, solo números.
// Con ese resumen se puede:
//   - sincronizar una letra sin tiempos automáticamente (donde hay voz, hay letra)
//   - hacer que la luz de la letra palpite con la música
// ===========================================================================
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'main.dart';
import 'real_viz.dart';

const int kProfileHz = 10; // casilleros por segundo

/// Energía de 3 zonas del sonido (graves, voz, agudos) desde la FFT de Android. Valores 0..1.
List<double> fftEnergies(Uint8List fft, int sampleRateMilliHz) {
  final n = fft.length;
  final hz = sampleRateMilliHz / 1000.0;
  final half = n ~/ 2;
  double zone(double f0, double f1) {
    final k0 = max(1, min(half - 1, (f0 * n / hz).floor()));
    final k1 = max(k0 + 1, min(half, (f1 * n / hz).ceil()));
    var sum = 0.0;
    for (var k = k0; k < k1; k++) {
      final re = fft[2 * k].toSigned(8);
      final im = fft[2 * k + 1].toSigned(8);
      sum += sqrt((re * re + im * im).toDouble());
    }
    final avg = sum / (k1 - k0);
    return ((20 * log(avg + 1) / ln10) / 40.0).clamp(0.0, 1.0).toDouble();
  }

  return [zone(40, 250), zone(300, 3400), zone(3500, min(12000.0, hz / 2 * 0.98))];
}

// ---------------------------------------------------------------------------
// PERFIL DE UNA CANCIÓN
// ---------------------------------------------------------------------------
class SongProfile {
  final int durationMs;
  final Uint8List low;
  final Uint8List vocal;
  final Uint8List high;
  final Uint8List seen; // 1 si ese instante ya se escuchó
  SongProfile(this.durationMs, this.low, this.vocal, this.high, this.seen);

  factory SongProfile.empty(int durationMs) {
    final n = max(1, (durationMs * kProfileHz / 1000).ceil());
    return SongProfile(durationMs, Uint8List(n), Uint8List(n), Uint8List(n), Uint8List(n));
  }

  int get slots => low.length;

  double get coverage {
    var c = 0;
    for (final s in seen) {
      if (s != 0) c++;
    }
    return slots == 0 ? 0.0 : c / slots;
  }

  bool get usable => coverage >= 0.85;

  int _slot(int ms) => max(0, min(slots - 1, ms * kProfileHz ~/ 1000));

  /// Energía general en ese instante (0..1).
  double energyAt(int ms) {
    final i = _slot(ms);
    return (low[i] * 0.4 + vocal[i] * 0.45 + high[i] * 0.15) / 255.0;
  }

  Uint8List encode() {
    final out = Uint8List(7 + slots * 4);
    out[0] = 0x50;
    out[1] = 0x4D;
    out[2] = 0x31;
    ByteData.sublistView(out, 3, 7).setUint32(0, durationMs);
    for (var i = 0; i < slots; i++) {
      final o = 7 + i * 4;
      out[o] = low[i];
      out[o + 1] = vocal[i];
      out[o + 2] = high[i];
      out[o + 3] = seen[i];
    }
    return out;
  }

  static SongProfile? decode(Uint8List d) {
    if (d.length < 11 || d[0] != 0x50 || d[1] != 0x4D || d[2] != 0x31) return null;
    final dur = ByteData.sublistView(d, 3, 7).getUint32(0);
    final n = (d.length - 7) ~/ 4;
    if (n <= 0) return null;
    final p = SongProfile(dur, Uint8List(n), Uint8List(n), Uint8List(n), Uint8List(n));
    for (var i = 0; i < n; i++) {
      final o = 7 + i * 4;
      p.low[i] = d[o];
      p.vocal[i] = d[o + 1];
      p.high[i] = d[o + 2];
      p.seen[i] = d[o + 3];
    }
    return p;
  }

  static final Map<int, SongProfile> _cache = {};

  static Future<File> _file(int id) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/profiles');
    if (!await dir.exists()) await dir.create(recursive: true);
    return File('${dir.path}/p_$id.bin');
  }

  static Future<SongProfile?> load(int id) async {
    final c = _cache[id];
    if (c != null) return c;
    try {
      final f = await _file(id);
      if (!await f.exists()) return null;
      final p = decode(await f.readAsBytes());
      if (p != null) _cache[id] = p;
      return p;
    } catch (_) {
      return null;
    }
  }

  Future<void> save(int id) async {
    try {
      final f = await _file(id);
      await f.writeAsBytes(encode(), flush: true);
      _cache[id] = this;
    } catch (_) {}
  }

  /// Porcentaje aprendido (0..100) sin leer el archivo.
  static int knownPct(int id) => ctrl.prefs.getInt('prof_$id') ?? 0;
}

// ---------------------------------------------------------------------------
// GRABADOR: junta los números mientras la canción suena
// ---------------------------------------------------------------------------
class ProfileRecorder extends ChangeNotifier {
  int? _id;
  SongProfile? _p;
  bool _binding = false;
  double _savedCov = 0;
  Timer? _timer;
  int _lastNotify = 0;

  int? get trackId => _id;
  double get coverage => _p?.coverage ?? 0;

  SongProfile? profileFor(int id) => _id == id ? _p : null;

  void startTimer() {
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => flush());
  }

  Future<void> stopTimer() async {
    _timer?.cancel();
    _timer = null;
    await flush();
  }

  void onFrame(double low, double vocal, double high) {
    final t = ctrl.current;
    if (t == null || t.isAmbient || !ctrl.player.playing) return;
    final p = _p;
    if (_id != t.id || p == null) {
      _bind(t);
      return;
    }
    final ms = ctrl.player.position.inMilliseconds;
    final k = ms * kProfileHz ~/ 1000;
    if (k < 0 || k >= p.slots) return;
    int b(double v) => (v * 255).round().clamp(0, 255).toInt();
    if (p.seen[k] == 0) {
      p.low[k] = b(low);
      p.vocal[k] = b(vocal);
      p.high[k] = b(high);
      p.seen[k] = 1;
    } else {
      p.low[k] = (p.low[k] + b(low)) ~/ 2;
      p.vocal[k] = (p.vocal[k] + b(vocal)) ~/ 2;
      p.high[k] = (p.high[k] + b(high)) ~/ 2;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastNotify > 500) {
      _lastNotify = now;
      notifyListeners();
    }
  }

  Future<void> _bind(Track t) async {
    if (_binding) return;
    _binding = true;
    try {
      await flush();
      final dur = ctrl.player.duration?.inMilliseconds ?? t.durationMs;
      if (dur <= 0) return;
      final old = await SongProfile.load(t.id);
      _p = (old != null && (old.durationMs - dur).abs() < 3000) ? old : SongProfile.empty(dur);
      _savedCov = _p!.coverage;
      _id = t.id;
    } finally {
      _binding = false;
    }
  }

  Future<void> flush() async {
    final p = _p;
    final id = _id;
    if (p == null || id == null) return;
    final cov = p.coverage;
    if (cov >= 0.5 && cov - _savedCov >= 0.03) {
      await p.save(id);
      _savedCov = cov;
      ctrl.prefs.setInt('prof_$id', (cov * 100).round());
      notifyListeners();
    }
  }
}

final profileRecorder = ProfileRecorder();

// ---------------------------------------------------------------------------
// ALGORITMOS DE SINCRONIZACIÓN (probados con canciones simuladas)
// ---------------------------------------------------------------------------
int estimateSyllables(String s) {
  var n = 0;
  final vowels = RegExp(r'[aeiouáéíóúüy]+');
  for (final w in s.toLowerCase().split(RegExp(r"[^a-záéíóúüñ']+"))) {
    if (w.isEmpty) continue;
    n += max(1, vowels.allMatches(w).length);
  }
  return max(1, n);
}

class Seg {
  final int a; // inicio en ms
  final int b; // fin en ms
  const Seg(this.a, this.b);
}

/// Tramos de la canción donde se canta (voz).
List<Seg> findVocalSegments(Uint8List vocal) {
  final n = vocal.length;
  if (n < 20) return [];
  final sm = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final a = max(0, i - 2);
    final b = min(n - 1, i + 2);
    var s = 0.0;
    for (var j = a; j <= b; j++) {
      s += vocal[j];
    }
    sm[i] = s / (b - a + 1);
  }
  final srt = List<double>.from(sm)..sort();
  final p35 = srt[(n * 0.35).floor()];
  final p90 = srt[min(n - 1, (n * 0.9).floor())];
  final thr = p35 + 0.35 * (p90 - p35);
  final raw = <List<int>>[];
  int? start;
  for (var i = 0; i < n; i++) {
    final v = sm[i];
    if (v > thr && start == null) start = i;
    if ((v <= thr || i == n - 1) && start != null) {
      raw.add([start, v <= thr ? i : i + 1]);
      start = null;
    }
  }
  final merged = <List<int>>[];
  for (final r in raw) {
    if (merged.isNotEmpty && r[0] - merged.last[1] < 4) {
      merged.last[1] = r[1];
    } else {
      merged.add([r[0], r[1]]);
    }
  }
  return [
    for (final m in merged)
      if (m[1] - m[0] >= 6) Seg(m[0] * 1000 ~/ kProfileHz, m[1] * 1000 ~/ kProfileHz),
  ];
}

/// Reparte las líneas SOLO dentro de los tramos donde se canta, según sus sílabas.
List<int>? alignByVocal(List<String> lines, List<Seg> segs) {
  final w = [for (final l in lines) estimateSyllables(l)];
  final tw = w.fold<int>(0, (a, b) => a + b);
  var total = 0;
  for (final s in segs) {
    total += s.b - s.a;
  }
  if (total <= 0 || tw <= 0 || segs.isEmpty) return null;
  int toAbs(int tauIn) {
    var tau = tauIn;
    for (final s in segs) {
      final d = s.b - s.a;
      if (tau < d - 150) return s.a + tau; // si cae al final de un tramo, empieza en el siguiente
      tau -= d;
    }
    return segs.last.b;
  }

  final starts = <int>[];
  var cum = 0;
  for (final wi in w) {
    starts.add(toAbs((total * cum / tw).floor()));
    cum += wi;
  }
  final out = <int>[];
  var last = -10000;
  for (var st in starts) {
    var best = segs.first.a;
    for (final s in segs) {
      if ((s.a - st).abs() < (best - st).abs()) best = s.a;
    }
    if ((best - st).abs() <= 1200 && best > last + 400) st = best;
    if (st < last + 400) st = last + 400;
    out.add(st);
    last = st;
  }
  return out;
}

/// Reparto simple entre el primer y el último toque.
List<int> alignLinear(List<String> lines, int startMs, int endMs) {
  final w = [for (final l in lines) estimateSyllables(l)];
  final tw = w.fold<int>(0, (a, b) => a + b);
  final out = <int>[];
  var cum = 0;
  for (final wi in w) {
    out.add((startMs + (endMs - startMs) * cum / tw).floor());
    cum += wi;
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
// AJUSTES: "Aprender mis canciones"
// ---------------------------------------------------------------------------
class LearnTile extends StatefulWidget {
  const LearnTile({super.key});
  @override
  State<LearnTile> createState() => _LearnTileState();
}

class _LearnTileState extends State<LearnTile> {
  bool get _on => ctrl.prefs.getBool('learn') ?? false;

  Future<void> _toggle(bool v) async {
    if (v) {
      final ok = await realViz.start();
      if (!ok) {
        if (mounted) {
          snack(
            context,
            tr('Sin el permiso de micrófono no se puede aprender. La app no graba audio.',
                'Without the microphone permission it cannot learn. The app records no audio.'),
          );
        }
        return;
      }
      await ctrl.prefs.setBool('learn', true);
      profileRecorder.startTimer();
    } else {
      await ctrl.prefs.setBool('learn', false);
      await profileRecorder.stopTimer();
      if (!realViz.wantedByPage) await realViz.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.psychology_alt_outlined),
      title: Text(tr('Aprender mis canciones', 'Learn my songs')),
      subtitle: Text(tr(
          'Guarda solo números del sonido (no audio) para sincronizar letras y hacer que la luz palpite con la música. Pide el permiso de micrófono.',
          'Stores only numbers about the sound (no audio) to sync lyrics and make the light pulse with the music. Asks for the microphone permission.')),
      trailing: Switch(value: _on, onChanged: _toggle),
    );
  }
}

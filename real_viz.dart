// ===========================================================================
// VISUALIZADOR REAL
// Lee el espectro del sonido que está saliendo (API "Visualizer" de Android,
// código nativo en MainActivity.kt) y lo convierte en 24 barras.
// Android pide el permiso de micrófono para esto; la app NO graba nada.
// ===========================================================================
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import 'main.dart';
import 'song_profile.dart';

const int kVizBands = 24;

/// Convierte los bytes de la FFT de Android en niveles 0..1 por banda.
/// Formato de Android: fft[0]=DC, fft[1]=Nyquist, luego pares (real, imaginario).
List<double> fftToBands(Uint8List fft, int sampleRateMilliHz,
    {int bands = kVizBands, double fMin = 45, double fMax = 14000}) {
  final n = fft.length; // tamaño de captura
  final hz = sampleRateMilliHz / 1000.0;
  final half = n ~/ 2;
  final mags = List<double>.filled(half, 0);
  for (var k = 1; k < half; k++) {
    final re = fft[2 * k].toSigned(8);
    final im = fft[2 * k + 1].toSigned(8);
    mags[k] = sqrt((re * re + im * im).toDouble());
  }
  final top = min(fMax, hz / 2 * 0.98);
  final out = List<double>.filled(bands, 0);
  var kPrev = 1;
  for (var b = 0; b < bands; b++) {
    final f1 = fMin * pow(top / fMin, (b + 1) / bands);
    final k0 = max(1, min(half - 1, kPrev));
    var k1 = (f1 * n / hz).ceil();
    if (k1 < k0 + 1) k1 = k0 + 1; // cada barra tiene al menos un casillero propio
    if (k1 > half) k1 = half;
    if (k0 >= k1) {
      out[b] = b > 0 ? out[b - 1] : 0;
      continue;
    }
    kPrev = k1;
    var peak = 0.0;
    var sum = 0.0;
    for (var k = k0; k < k1; k++) {
      sum += mags[k];
      if (mags[k] > peak) peak = mags[k];
    }
    final avg = sum / (k1 - k0);
    final m = 0.6 * peak + 0.4 * avg;
    var lvl = (20 * log(m + 1) / ln10) / 40.0; // ~0 dB .. 40 dB -> 0..1
    lvl *= 0.85 + 0.55 * b / (bands - 1); // los agudos suenan más bajos: se compensan
    out[b] = ((lvl - 0.10) / 0.90).clamp(0.0, 1.0).toDouble();
  }
  return out;
}

class RealViz extends ChangeNotifier {
  static const _method = MethodChannel('playmusic/viz');
  static const _events = EventChannel('playmusic/viz/fft');

  final List<double> target = List<double>.filled(kVizBands, 0);
  final List<double> display = List<double>.filled(kVizBands, 0);
  bool active = false;
  bool wantedByPage = false; // la pantalla del visualizador lo está usando
  bool recordOnce = false; // una pasada de aprendizaje pedida desde "Sincronizar letra"
  String status = ''; // 'permiso', 'sin sesion', 'error'
  StreamSubscription? _sub;

  /// Se llama cada cuadro: sube rápido y baja lento (se ve fluido aunque lleguen 20 datos por segundo).
  void step({required bool playing}) {
    for (var i = 0; i < kVizBands; i++) {
      final t = playing ? target[i] : 0.0;
      final d = display[i];
      display[i] = t > d ? d + (t - d) * 0.55 : d + (t - d) * 0.14;
    }
  }

  /// ¿El usuario activó "Aprender mis canciones"?
  bool get learning => ctrl.prefs.getBool('learn') ?? false;

  /// Arranca solo si el permiso YA fue concedido (no muestra ninguna ventana).
  Future<bool> startIfGranted() async {
    if (active) return true;
    final st = await ph.Permission.microphone.status;
    if (!st.isGranted) {
      status = 'permiso';
      notifyListeners();
      return false;
    }
    return start();
  }

  /// Cuando empieza una canción: si se está aprendiendo, se engancha al sonido.
  void ensureForPlayback() {
    if (learning && !active) startIfGranted();
  }

  /// Se cierra la pantalla del visualizador: se apaga, salvo que se esté aprendiendo.
  Future<void> releasePage() async {
    wantedByPage = false;
    if (!learning && !recordOnce) await stop();
  }

  Future<bool> start() async {
    if (active) return true;
    try {
      var st = await ph.Permission.microphone.status;
      if (!st.isGranted) st = await ph.Permission.microphone.request();
      if (!st.isGranted) {
        status = 'permiso';
        notifyListeners();
        return false;
      }
      var id = ctrl.player.androidAudioSessionId;
      id ??= await ctrl.player.androidAudioSessionIdStream
          .firstWhere((e) => e != null)
          .timeout(const Duration(seconds: 3));
      if (id == null) {
        status = 'sin sesion';
        notifyListeners();
        return false;
      }
      final ok = await _method.invokeMethod<bool>('start', {'session': id}) ?? false;
      if (!ok) {
        status = 'error';
        notifyListeners();
        return false;
      }
      _sub = _events.receiveBroadcastStream().listen(_onData, onError: (_) {});
      active = true;
      status = '';
      if (learning) profileRecorder.startTimer();
      notifyListeners();
      return true;
    } catch (_) {
      status = 'error';
      notifyListeners();
      return false;
    }
  }

  Future<void> stop() async {
    await profileRecorder.stopTimer();
    await _sub?.cancel();
    _sub = null;
    if (active) {
      try {
        await _method.invokeMethod('stop');
      } catch (_) {}
    }
    active = false;
    for (var i = 0; i < kVizBands; i++) {
      target[i] = 0;
      display[i] = 0;
    }
  }

  void _onData(dynamic ev) {
    if (ev is! Map) return;
    final raw = ev['fft'];
    final rate = (ev['rate'] as int?) ?? 44100000;
    if (raw is! Uint8List || raw.length < 64) return;
    final b = fftToBands(raw, rate);
    for (var i = 0; i < kVizBands; i++) {
      target[i] = b[i];
    }
    if (learning || recordOnce) {
      final e = fftEnergies(raw, rate);
      profileRecorder.onFrame(e[0], e[1], e[2]);
    }
  }
}

final realViz = RealViz();

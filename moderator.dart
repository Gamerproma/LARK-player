// ===========================================================================
// MODO MODERADOR
// Teclado con contraseña (2008), sonidos de tecla / error / éxito generados por
// código (sin archivos de audio) y panel de herramientas.
// ===========================================================================
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'cosmetics_catalog.dart';
import 'main.dart';
import 'progress.dart';

const String kModeratorPin = '2008';

void openModeratorGate(BuildContext context) {
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => const ModeratorPinPage()),
  );
}

// ---------------------------------------------------------------------------
// SONIDOS (se crean como archivos WAV pequeños al abrir el teclado)
// ---------------------------------------------------------------------------
/// notes: lista de [frecuencia en Hz, duración en ms]. Frecuencia 0 = silencio.
Uint8List _wav(List<List<double>> notes,
    {double vol = 0.45, bool buzz = false, double decay = 3.0, int rate = 22050}) {
  final samples = <int>[];
  for (final n in notes) {
    final f = n[0];
    final count = (rate * n[1] / 1000).round();
    for (var i = 0; i < count; i++) {
      final t = i / rate;
      final attack = min(1.0, i / (rate * 0.004));
      final release = min(1.0, (count - i) / (rate * 0.01));
      final env = attack * release * exp(-decay * i / count);
      double v = 0;
      if (f > 0) {
        v = sin(2 * pi * f * t);
        v += buzz
            ? 0.35 * sin(2 * pi * f * 2 * t) + 0.2 * sin(2 * pi * f * 3 * t)
            : 0.18 * sin(2 * pi * f * 2 * t);
      }
      samples.add((v * env * vol * 32767).round().clamp(-32768, 32767).toInt());
    }
  }
  final total = samples.length;
  final b = ByteData(44 + total * 2);
  void s(int o, String x) {
    for (var i = 0; i < x.length; i++) {
      b.setUint8(o + i, x.codeUnitAt(i));
    }
  }

  s(0, 'RIFF');
  b.setUint32(4, 36 + total * 2, Endian.little);
  s(8, 'WAVE');
  s(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * 2, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  s(36, 'data');
  b.setUint32(40, total * 2, Endian.little);
  for (var i = 0; i < total; i++) {
    b.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

class ModSounds {
  final List<AudioPlayer> _keys = [];
  int _k = 0;
  AudioPlayer? _back;
  AudioPlayer? _err;
  AudioPlayer? _ok;
  bool ready = false;

  // Sin pedir el "foco de audio": así tu música no se pausa al sonar los efectos.
  AudioPlayer _mk() => AudioPlayer(
        handleInterruptions: false,
        androidApplyAudioAttributes: false,
        handleAudioSessionActivation: false,
      );

  Future<AudioPlayer> _load(String path, double vol) async {
    final p = _mk();
    await p.setFilePath(path);
    await p.setVolume(vol);
    return p;
  }

  Future<void> init() async {
    try {
      final dir = await getTemporaryDirectory();
      Future<String> w(String name, Uint8List bytes) async {
        final f = File('${dir.path}/$name');
        await f.writeAsBytes(bytes, flush: true);
        return f.path;
      }

      final key = await w('mod_key.wav', _wav([[1500, 45]], decay: 6));
      final back = await w('mod_back.wav', _wav([[900, 55]], decay: 5));
      // Error: tres notas que bajan, con sonido "áspero"
      final err = await w(
          'mod_err.wav',
          _wav([[392, 150], [330, 150], [262, 340]],
              buzz: true, vol: 0.5, decay: 1.2));
      // Éxito: arpegio que sube (Do-Mi-Sol-Do)
      final ok = await w(
          'mod_ok.wav',
          _wav([[523, 110], [659, 110], [784, 110], [1047, 380]],
              vol: 0.5, decay: 1.6));
      for (var i = 0; i < 4; i++) {
        _keys.add(await _load(key, 0.9));
      }
      _back = await _load(back, 0.9);
      _err = await _load(err, 1.0);
      _ok = await _load(ok, 1.0);
      ready = true;
    } catch (_) {
      ready = false;
    }
  }

  void _play(AudioPlayer? p) {
    if (p == null) return;
    p.seek(Duration.zero);
    p.play();
  }

  void key() {
    HapticFeedback.selectionClick();
    if (!ready) {
      SystemSound.play(SystemSoundType.click);
      return;
    }
    _play(_keys[_k++ % _keys.length]);
  }

  void back() {
    HapticFeedback.selectionClick();
    ready ? _play(_back) : SystemSound.play(SystemSoundType.click);
  }

  void error() {
    HapticFeedback.heavyImpact();
    ready ? _play(_err) : SystemSound.play(SystemSoundType.alert);
  }

  void success() {
    HapticFeedback.mediumImpact();
    ready ? _play(_ok) : SystemSound.play(SystemSoundType.click);
  }

  void dispose() {
    for (final p in [..._keys, _back, _err, _ok]) {
      p?.dispose();
    }
  }
}

// ---------------------------------------------------------------------------
// TECLADO DE CONTRASEÑA
// ---------------------------------------------------------------------------
class ModeratorPinPage extends StatefulWidget {
  const ModeratorPinPage({super.key});
  @override
  State<ModeratorPinPage> createState() => _ModeratorPinPageState();
}

class _ModeratorPinPageState extends State<ModeratorPinPage>
    with SingleTickerProviderStateMixin {
  final ModSounds _snd = ModSounds();
  String _pin = '';
  int _fails = 0;
  int _state = 0; // 0 normal, 1 error, 2 correcto
  bool _busy = false;
  String _msg = '';
  DateTime? _lockUntil;
  late final AnimationController _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void initState() {
    super.initState();
    _snd.init();
  }

  @override
  void dispose() {
    _snd.dispose();
    _shake.dispose();
    super.dispose();
  }

  bool get _locked =>
      _lockUntil != null && DateTime.now().isBefore(_lockUntil!);

  void _tap(String d) {
    if (_busy || _pin.length >= 4) return;
    if (_locked) {
      final left = _lockUntil!.difference(DateTime.now()).inSeconds + 1;
      setState(() => _msg =
          tr('Demasiados intentos. Espera $left s.', 'Too many tries. Wait $left s.'));
      _snd.error();
      return;
    }
    _snd.key();
    setState(() {
      _pin += d;
      _msg = '';
      _state = 0;
    });
    if (_pin.length == 4) _check();
  }

  void _del() {
    if (_busy || _pin.isEmpty) return;
    _snd.back();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _check() async {
    _busy = true;
    await Future<void>.delayed(const Duration(milliseconds: 160));
    if (!mounted) return;
    if (_pin == kModeratorPin) {
      _snd.success();
      setState(() {
        _state = 2;
        _msg = tr('¡Acceso concedido!', 'Access granted!');
      });
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const ModeratorPage()),
      );
    } else {
      _snd.error();
      _shake.forward(from: 0);
      _fails++;
      setState(() {
        _state = 1;
        if (_fails >= 5) {
          _lockUntil = DateTime.now().add(const Duration(seconds: 30));
          _fails = 0;
          _msg = tr('Demasiados intentos. Espera 30 s.',
              'Too many tries. Wait 30 s.');
        } else {
          _msg = tr('Contraseña incorrecta', 'Wrong password');
        }
      });
      await Future<void>.delayed(const Duration(milliseconds: 750));
      if (mounted) {
        setState(() {
          _pin = '';
          _busy = false;
        });
      }
    }
  }

  Widget _key(String label, VoidCallback? onTap, {IconData? icon}) {
    final cs = Theme.of(context).colorScheme;
    if (label.isEmpty && icon == null) return const SizedBox(width: 78, height: 78);
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: cs.surfaceContainerHigh,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 66,
            height: 66,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 26)
                  : Text(label, style: const TextStyle(fontSize: 28)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dotColor = _state == 1
        ? cs.error
        : _state == 2
            ? Colors.green
            : cs.primary;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Modo Moderador', 'Moderator mode'))),
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_state == 2 ? Icons.lock_open : Icons.lock_outline, size: 40),
              const SizedBox(height: 10),
              Text(tr('Escribe la contraseña', 'Enter the password'),
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 18),
              AnimatedBuilder(
                animation: _shake,
                builder: (context, child) => Transform.translate(
                  offset: Offset(
                      sin(_shake.value * pi * 6) * 12 * (1 - _shake.value), 0),
                  child: child,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 4; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        margin: const EdgeInsets.symmetric(horizontal: 8),
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _pin.length ? dotColor : Colors.transparent,
                          border: Border.all(color: dotColor, width: 2),
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: 34,
                child: Center(
                  child: Text(_msg,
                      style: TextStyle(
                          color: _state == 2 ? Colors.green : cs.error,
                          fontWeight: FontWeight.bold)),
                ),
              ),
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [for (final d in row) _key(d, () => _tap(d))],
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _key('', null),
                  _key('0', () => _tap('0')),
                  _key('', _del, icon: Icons.backspace_outlined),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PANEL DEL MODERADOR
// ---------------------------------------------------------------------------
class ModeratorPage extends StatefulWidget {
  const ModeratorPage({super.key});
  @override
  State<ModeratorPage> createState() => _ModeratorPageState();
}

class _ModeratorPageState extends State<ModeratorPage> {
  final ModSounds _snd = ModSounds();

  @override
  void initState() {
    super.initState();
    _snd.init();
  }

  @override
  void dispose() {
    _snd.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancelar', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Aceptar', 'OK')),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            )),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(tr('Modo Moderador', 'Moderator mode'))),
          body: ListView(
            children: [
              Card(
                margin: const EdgeInsets.all(12),
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.verified_user_outlined, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Modo Moderador activo', 'Moderator mode on'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text('${tr('Colección', 'Collection')}: '
                                '${progress.unlocked.length} / ${kCosmetics.length}'),
                            Text('${tr('En la app', 'In the app')}: ${fmtTime(progress.appSec)}'
                                ' · ${tr('Escuchando', 'Listening')}: ${fmtTime(progress.listenSec)}'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _section(tr('Colección', 'Collection')),
              ListTile(
                leading: const Icon(Icons.lock_open),
                title: Text(tr('Desbloquear toda la colección',
                    'Unlock the whole collection')),
                onTap: () {
                  progress.unlockAll();
                  _snd.success();
                  snack(context, tr('¡Todo desbloqueado!', 'Everything unlocked!'));
                },
              ),
              ListTile(
                leading: const Icon(Icons.layers_clear_outlined),
                title: Text(tr('Quitar todo lo equipado', 'Unequip everything')),
                onTap: () {
                  progress.unequipAll();
                  _snd.back();
                  snack(context, tr('Listo: nada equipado.', 'Done: nothing equipped.'));
                },
              ),
              _section(tr('Sumar tiempo (en la app y escuchando)',
                  'Add time (in the app and listening)')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final m in const [10, 60, 600])
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 18),
                        label: Text(m < 60 ? '$m min' : '${m ~/ 60} h'),
                        onPressed: () {
                          progress.addMinutes(m);
                          _snd.key();
                        },
                      ),
                  ],
                ),
              ),
              _section(tr('Zona delicada', 'Danger zone')),
              ListTile(
                leading: Icon(Icons.restart_alt,
                    color: Theme.of(context).colorScheme.error),
                title: Text(tr('Reiniciar progreso', 'Reset progress')),
                subtitle: Text(tr('Borra el tiempo y bloquea todo otra vez',
                    'Erases the time and locks everything again')),
                onTap: () async {
                  final ok = await _confirm(
                    tr('¿Reiniciar progreso?', 'Reset progress?'),
                    tr('Se borrará el tiempo acumulado y todo volverá a estar bloqueado.',
                        'Accumulated time will be erased and everything will be locked again.'),
                  );
                  if (ok) {
                    await progress.reset();
                    _snd.error();
                  }
                },
              ),
              _section(tr('Pruebas de sonido', 'Sound tests')),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.touch_app, size: 18),
                      label: Text(tr('Tecla', 'Key')),
                      onPressed: _snd.key,
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.error_outline, size: 18),
                      label: Text(tr('Error', 'Error')),
                      onPressed: _snd.error,
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(tr('Éxito', 'Success')),
                      onPressed: _snd.success,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),
            ],
          ),
        );
      },
    );
  }
}

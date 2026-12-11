// ===========================================================================
// SINCRONIZAR LETRA
// Tres formas de ponerle tiempos a una letra que no los tiene:
//   - Cada línea (preciso): repites la canción SIN pausar y tocas cuando empieza cada línea.
//   - 2 toques (rápido): tocas cuando empieza la primera línea y cuando termina la última.
//   - Automático: usa lo que la app aprendió de la canción (dónde hay voz).
// El resultado se guarda como una letra normal con tiempos (.lrc) y se usa en
// la pantalla de letras con la luz de color.
// ===========================================================================
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'real_viz.dart';
import 'song_profile.dart';

enum _Mode { tap, quick, auto }

class SyncLyricsPage extends StatefulWidget {
  final Track track;
  final List<String> lines;
  const SyncLyricsPage({super.key, required this.track, required this.lines});
  @override
  State<SyncLyricsPage> createState() => _SyncLyricsPageState();
}

class _SyncLyricsPageState extends State<SyncLyricsPage> {
  _Mode _mode = _Mode.tap;
  bool _running = false;
  bool _slow = false;
  bool _learning = false;
  bool _learnDone = false;
  int _i = 0; // siguiente línea por marcar
  int? _quickStart;
  final List<int> _marks = [];
  List<int>? _result;
  SongProfile? _profile;
  final ScrollController _sc = ScrollController();

  late final List<String> _lines = [
    for (final l in widget.lines)
      if (l.trim().isNotEmpty) l.trim(),
  ];

  SongProfile? get _prof => profileRecorder.profileFor(widget.track.id) ?? _profile;

  @override
  void initState() {
    super.initState();
    SongProfile.load(widget.track.id).then((p) {
      if (mounted) setState(() => _profile = p);
    });
  }

  @override
  void dispose() {
    ctrl.player.setSpeed(ctrl.speed);
    if (realViz.recordOnce) {
      realViz.recordOnce = false;
      if (!realViz.learning && !realViz.wantedByPage) realViz.stop();
    }
    _sc.dispose();
    super.dispose();
  }

  // ----- pasadas de la canción -----
  Future<void> _playFromStart({double speed = 1.0}) async {
    if (ctrl.current?.id != widget.track.id) await ctrl.playTrack(widget.track);
    await ctrl.player.seek(Duration.zero);
    await ctrl.player.setSpeed(speed);
    ctrl.player.play(); // sin esperar: la canción NO se pausa
  }

  Future<void> _start() async {
    _marks.clear();
    _i = 0;
    _quickStart = null;
    _result = null;
    await _playFromStart(speed: _slow ? 0.8 : 1.0);
    if (mounted) setState(() => _running = true);
  }

  Future<void> _learn() async {
    final ok = await realViz.start();
    if (!ok) {
      if (mounted) {
        snack(
          context,
          tr('Necesito el permiso de micrófono para aprender la canción. La app no graba audio.',
              'I need the microphone permission to learn the song. The app records no audio.'),
        );
      }
      return;
    }
    realViz.recordOnce = true;
    profileRecorder.startTimer();
    setState(() {
      _learning = true;
      _learnDone = false;
    });
    await _playFromStart();
  }

  Future<void> _finishLearn() async {
    if (_learnDone) return;
    _learnDone = true;
    await profileRecorder.flush();
    final p = await SongProfile.load(widget.track.id);
    realViz.recordOnce = false;
    if (!realViz.learning && !realViz.wantedByPage) await realViz.stop();
    if (mounted) {
      setState(() {
        _profile = p;
        _learning = false;
      });
    }
  }

  // ----- toques -----
  void _tap() {
    if (!_running) return;
    final pos = ctrl.player.position.inMilliseconds;
    final t = max(0, pos - 120); // compensa lo que tardas en reaccionar
    HapticFeedback.selectionClick();
    switch (_mode) {
      case _Mode.tap:
        _marks.add(t);
        _i++;
        if (_i >= _lines.length) {
          _result = List.of(_marks);
          _running = false;
        }
        break;
      case _Mode.quick:
        if (_quickStart == null) {
          _quickStart = t;
        } else {
          _result = alignLinear(_lines, _quickStart!, t);
          _running = false;
        }
        break;
      case _Mode.auto:
        break;
    }
    setState(() {});
    if (_sc.hasClients && _mode == _Mode.tap) {
      _sc.animateTo(
        max(0.0, (_i - 2) * 56.0),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  void _undo() {
    if (_marks.isEmpty) return;
    _marks.removeLast();
    _i = _marks.length;
    _result = null;
    _running = true;
    setState(() {});
  }

  /// Termina antes de marcar todas: las que faltan se reparten hasta el final de la canción.
  void _finishNow() {
    if (_marks.isEmpty) return;
    final dur = ctrl.player.duration?.inMilliseconds ?? (_marks.last + 60000);
    final rest = _lines.sublist(_marks.length);
    final from = _marks.last + 3000;
    final to = max(from + rest.length * 2000, dur - 6000);
    _result = [..._marks, if (rest.isNotEmpty) ...alignLinear(rest, from, to)];
    _running = false;
    setState(() {});
  }

  void _computeAuto() {
    final p = _prof;
    if (p == null || !p.usable) return;
    final r = alignByVocal(_lines, findVocalSegments(p.vocal));
    if (r == null) {
      snack(context, tr('No pude encontrar dónde se canta. Prueba con "2 toques".',
          'I could not find where it is sung. Try "2 taps".'));
      return;
    }
    setState(() => _result = r);
  }

  Future<void> _save() async {
    final r = _result;
    if (r == null) return;
    await ctrl.saveLyrics(widget.track, buildLrc(_lines, r));
    ctrl.setLyricOffset(widget.track.id, 0);
    if (!mounted) return;
    snack(context, tr('¡Letra sincronizada y guardada!', 'Lyrics synced and saved!'));
    Navigator.pop(context, true);
  }

  void _reset() {
    _marks.clear();
    _i = 0;
    _quickStart = null;
    _result = null;
    _running = false;
    setState(() {});
  }

  // ----- pantalla -----
  String _help() {
    switch (_mode) {
      case _Mode.tap:
        return tr('La canción empieza de nuevo y NO se pausa. Toca el botón justo cuando empiece cada línea. Si te equivocas, toca Deshacer y sigue.',
            'The song restarts and does NOT pause. Tap the button right when each line begins. If you slip, tap Undo and keep going.');
      case _Mode.quick:
        return tr('Toca cuando empiece la PRIMERA línea y otra vez cuando termine la ÚLTIMA. La app reparte las demás.',
            'Tap when the FIRST line starts and again when the LAST line ends. The app spreads the rest.');
      case _Mode.auto:
        return tr('Usa lo que la app aprendió de la canción (dónde se canta). Es aproximado: después puedes afinarla con las flechas de la letra.',
            'Uses what the app learned about the song (where it is sung). It is approximate: you can fine-tune it later with the lyrics arrows.');
    }
  }

  String _fmt(int ms) {
    final s = ms / 1000;
    final m = s ~/ 60;
    return '$m:${(s % 60).toStringAsFixed(1).padLeft(4, '0')}';
  }

  Widget _list() {
    final cs = Theme.of(context).colorScheme;
    return ListView.builder(
      controller: _sc,
      itemExtent: 56,
      itemCount: _lines.length,
      itemBuilder: (context, i) {
        int? time;
        if (_result != null && i < _result!.length) {
          time = _result![i];
        } else if (_mode == _Mode.tap && i < _marks.length) {
          time = _marks[i];
        }
        final current = _running && _mode == _Mode.tap && i == _i;
        return ListTile(
          dense: true,
          tileColor: current ? cs.primary.withAlpha(40) : null,
          leading: SizedBox(
            width: 52,
            child: Text(
              time != null ? _fmt(time) : '—',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: time != null ? cs.primary : cs.onSurface.withAlpha(120),
              ),
            ),
          ),
          title: Text(_lines[i], maxLines: 1, overflow: TextOverflow.ellipsis),
        );
      },
    );
  }

  Widget _bottom() {
    if (_result != null) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton(onPressed: _reset, child: Text(tr('Repetir', 'Redo'))),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: Text(tr('Guardar', 'Save')),
              ),
            ),
          ],
        ),
      );
    }
    if (_mode == _Mode.auto) {
      final p = _prof;
      if (p != null && p.usable) {
        return Padding(
          padding: const EdgeInsets.all(12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _computeAuto,
              icon: const Icon(Icons.auto_fix_high),
              label: Text(tr('Sincronizar con lo aprendido', 'Sync with what was learned')),
            ),
          ),
        );
      }
      return ListenableBuilder(
        listenable: profileRecorder,
        builder: (context, _) {
          final cov = (profileRecorder.trackId == widget.track.id
                  ? profileRecorder.coverage
                  : (p?.coverage ?? 0.0))
              .clamp(0.0, 1.0)
              .toDouble();
          if (_learning && cov >= 0.9) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _finishLearn());
          }
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr('Todavía no conozco esta canción (${(cov * 100).round()} %). Hay que escucharla completa una vez.',
                      'I do not know this song yet (${(cov * 100).round()} %). It has to be heard in full once.'),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                if (_learning) ...[
                  LinearProgressIndicator(value: cov),
                  const SizedBox(height: 6),
                  Text(tr('Escuchando… no cierres esta pantalla.', 'Listening… do not close this screen.'),
                      style: const TextStyle(fontSize: 12)),
                ] else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _learn,
                      icon: const Icon(Icons.replay),
                      label: Text(tr('Repetir la canción y aprenderla', 'Replay the song and learn it')),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }
    if (_running) {
      final label = _mode == _Mode.tap
          ? (_i < _lines.length
              ? '${tr('TOCA cuando empiece', 'TAP when it starts')}:\n«${_lines[_i]}»'
              : '')
          : (_quickStart == null
              ? tr('TOCA cuando empiece la PRIMERA línea', 'TAP when the FIRST line starts')
              : tr('TOCA cuando TERMINE la última línea', 'TAP when the LAST line ends'));
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 92,
              child: FilledButton(
                onPressed: _tap,
                child: Text(label, textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (_mode == _Mode.tap)
                  TextButton(onPressed: _marks.isEmpty ? null : _undo, child: Text(tr('Deshacer', 'Undo'))),
                if (_mode == _Mode.tap)
                  TextButton(onPressed: _marks.isEmpty ? null : _finishNow, child: Text(tr('Terminar ahora', 'Finish now'))),
                TextButton(onPressed: _reset, child: Text(tr('Cancelar', 'Cancel'))),
              ],
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SwitchListTile(
            dense: true,
            title: Text(tr('Más lenta (0.8x) para tocar mejor', 'Slower (0.8x) to tap better')),
            value: _slow,
            onChanged: (v) => setState(() => _slow = v),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.replay),
              label: Text(tr('Repetir la canción desde el principio', 'Replay the song from the start')),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Sincronizar letra', 'Sync lyrics'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_Mode>(
                segments: [
                  ButtonSegment(value: _Mode.tap, label: Text(tr('Cada línea', 'Each line'))),
                  ButtonSegment(value: _Mode.quick, label: Text(tr('2 toques', '2 taps'))),
                  ButtonSegment(value: _Mode.auto, label: Text(tr('Automático', 'Auto'))),
                ],
                selected: {_mode},
                onSelectionChanged: _running || _learning
                    ? null
                    : (s) => setState(() {
                          _mode = s.first;
                          _result = null;
                        }),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(_help(), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
          ),
          const SizedBox(height: 8),
          Expanded(child: _list()),
          SafeArea(top: false, child: _bottom()),
        ],
      ),
    );
  }
}

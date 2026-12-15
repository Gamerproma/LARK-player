// ===========================================================================
// SINCRONIZAR LETRA
// Le pones tiempos a una letra que no los tiene, repitiendo la canción SIN pausar:
// Cada línea (preciso): tocas cuando empieza cada línea. (Se probó un modo de "2 toques"
// y otro automático por sonido, pero eran poco precisos y no se incluyeron.)
// El resultado se guarda como una letra normal con tiempos y se usa en la pantalla
// de letras con la luz de color.
// ===========================================================================
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'song_profile.dart';

class SyncLyricsPage extends StatefulWidget {
  final Track track;
  final List<String> lines;
  const SyncLyricsPage({super.key, required this.track, required this.lines});
  @override
  State<SyncLyricsPage> createState() => _SyncLyricsPageState();
}

class _SyncLyricsPageState extends State<SyncLyricsPage> {
  bool _running = false;
  bool _slow = false;
  int _i = 0; // siguiente línea por marcar
  final List<int> _marks = [];
  List<int>? _result;
  final ScrollController _sc = ScrollController();

  late final List<String> _lines = [
    for (final l in widget.lines)
      if (l.trim().isNotEmpty) l.trim(),
  ];

  @override
  void dispose() {
    ctrl.player.setSpeed(ctrl.speed); // devuelve la velocidad normal
    _sc.dispose();
    super.dispose();
  }

  // ----- repetir la canción (sin pausar) -----
  Future<void> _start() async {
    _marks.clear();
    _i = 0;
    _result = null;
    if (ctrl.current?.id != widget.track.id) await ctrl.playTrack(widget.track);
    await ctrl.player.seek(Duration.zero);
    await ctrl.player.setSpeed(_slow ? 0.8 : 1.0);
    ctrl.player.play(); // sin esperar: la canción NO se pausa
    if (mounted) setState(() => _running = true);
  }

  // ----- toques -----
  void _tap() {
    if (!_running) return;
    final pos = ctrl.player.position.inMilliseconds; // tiempo real de la canción (no depende de la velocidad)
    final t = max(0, pos - 120); // compensa lo que tardas en reaccionar
    HapticFeedback.selectionClick();
    _marks.add(t);
    _i++;
    if (_i >= _lines.length) {
      _result = List.of(_marks);
      _running = false;
    }
    setState(() {});
    if (_sc.hasClients) {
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

  /// Terminas antes de marcar todas: las que faltan se reparten hasta el final de la canción.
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
    _result = null;
    _running = false;
    setState(() {});
  }

  // ----- pantalla -----
  String _help() => tr(
      'La canción empieza de nuevo y NO se pausa. Toca el botón justo cuando empiece cada línea. Si te equivocas, toca Deshacer y sigue.',
      'The song restarts and does NOT pause. Tap the button right when each line begins. If you slip, tap Undo and keep going.');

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
        } else if (i < _marks.length) {
          time = _marks[i];
        }
        final current = _running && i == _i;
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
    if (_running) {
      final label = _i < _lines.length
          ? '${tr('TOCA cuando empiece', 'TAP when it starts')}:\n«${_lines[_i]}»'
          : '';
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
                TextButton(onPressed: _marks.isEmpty ? null : _undo, child: Text(tr('Deshacer', 'Undo'))),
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
          const SizedBox(height: 12),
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

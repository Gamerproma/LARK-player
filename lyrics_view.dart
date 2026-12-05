
// ===========================================================================
// LETRAS SINCRONIZADAS - versión estable
//
// Qué se corrigió respecto a la versión anterior (la letra "subía y bajaba"):
//  1) Todas las líneas tienen el MISMO tamaño y peso de letra; el resaltado solo
//     cambia el color y una pequeña escala. Así nada cambia de altura y el
//     movimiento no tiembla.
//  2) La altura de cada línea se mide una vez y el desplazamiento se calcula con
//     una fórmula continua del tiempo de la canción: la línea actual se queda
//     quieta mientras se canta y, justo antes de la siguiente, se desliza suave.
//  3) La posición se lee en cada cuadro (60 veces por segundo), no cada 200 ms.
//  4) Si adelantas o retrasas la canción, la letra salta a su lugar en seguida.
// ===========================================================================
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';

import 'lyrics_auto.dart';
import 'main.dart';

/// Lógica pura del movimiento (se probó aparte con simulaciones).
class LyricsMotion {
  /// Última línea cuyo tiempo ya llegó (-1 si todavía no empieza la primera).
  static int activeIndex(List<int> times, int tMs) {
    var lo = 0;
    var hi = times.length - 1;
    var ans = -1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      if (times[mid] <= tMs) {
        ans = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }
    return ans;
  }

  /// Posición (centro de la línea que debe quedar en medio de la pantalla).
  static double target(int tMs, List<int> times, List<double> centers,
      {int glideMs = 450}) {
    if (times.isEmpty) return 0;
    final i = activeIndex(times, tMs);
    if (i < 0) return centers.first;
    if (i >= times.length - 1) return centers[i];
    final gap = times[i + 1] - times[i];
    final glide = min(glideMs, (gap * 0.6).round());
    if (glide <= 0) return centers[i + 1];
    final start = times[i + 1] - glide;
    final f = ((tMs - start) / glide).clamp(0.0, 1.0).toDouble();
    final e = f * f * (3 - 2 * f); // suavizado
    return centers[i] + (centers[i + 1] - centers[i]) * e;
  }
}

class LyricsView extends StatefulWidget {
  final Track track;
  const LyricsView(this.track, {super.key});
  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> with SingleTickerProviderStateMixin {
  static const double _pad = 11; // espacio arriba y abajo de cada línea

  Lyrics? _lyr;
  bool _loading = true;
  bool _searching = false;
  int _offset = 0; // ms; positivo = la letra aparece antes

  List<int> _times = [];
  List<String> _texts = [];
  List<double> _heights = [];
  List<double> _centers = [];
  double _layoutWidth = -1;
  double _viewH = 0;

  final ScrollController _sc = ScrollController();
  final ValueNotifier<int> _active = ValueNotifier<int>(-1);
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  double _pos = 0; // posición suavizada (centro de línea)
  bool _snap = true;
  bool _follow = true;
  Timer? _resume;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
    _load();
  }

  @override
  void didUpdateWidget(LyricsView old) {
    super.didUpdateWidget(old);
    if (old.track.id != widget.track.id) {
      _loading = true;
      _lyr = null;
      _active.value = -1;
      _load();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _resume?.cancel();
    _active.dispose();
    _sc.dispose();
    super.dispose();
  }

  // ----- carga -----
  Future<void> _load() async {
    final t = widget.track;
    var l = await ctrl.loadLyrics(t);
    if (!mounted || widget.track.id != t.id) return;
    if (l == null && lyricsAuto.enabled) {
      setState(() => _searching = true);
      l = await lyricsAutoFetch(t);
      if (!mounted || widget.track.id != t.id) return;
      setState(() => _searching = false);
    }
    _apply(l);
  }

  void _apply(Lyrics? l) {
    setState(() {
      _lyr = l;
      _loading = false;
      _active.value = -1;
      _layoutWidth = -1;
      _offset = ctrl.lyricOffset(widget.track.id);
      _follow = true;
      _snap = true;
      if (l != null && l.synced) {
        _times = [for (final x in l.lines) x.time.inMilliseconds];
        _texts = [for (final x in l.lines) x.text.isEmpty ? '♪' : x.text];
      } else {
        _times = [];
        _texts = [];
      }
    });
  }

  // ----- medidas (una vez por ancho) -----
  TextStyle _style(BuildContext context) =>
      (Theme.of(context).textTheme.titleLarge ?? const TextStyle()).copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
        height: 1.25,
      );

  void _measure(BuildContext context, double width, double viewH) {
    _viewH = viewH;
    if (width == _layoutWidth && _heights.length == _texts.length) return;
    _layoutWidth = width;
    final style = _style(context);
    final scaler = MediaQuery.textScalerOf(context);
    final avail = max(40.0, width - 32);
    _heights = [];
    _centers = [];
    var y = 0.0;
    for (final t in _texts) {
      final tp = TextPainter(
        text: TextSpan(text: t, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout(maxWidth: avail);
      final h = tp.height + 2 * _pad;
      _heights.add(h);
      _centers.add(y + h / 2);
      y += h;
    }
  }

  // ----- movimiento (cada cuadro) -----
  void _onTick(Duration elapsed) {
    final l = _lyr;
    if (l == null || !l.synced || _centers.isEmpty || !_sc.hasClients) return;
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    final t = ctrl.player.position.inMilliseconds + _offset;
    final idx = LyricsMotion.activeIndex(_times, t);
    if (idx != _active.value) _active.value = idx;
    if (!_follow) return;
    final target = LyricsMotion.target(t, _times, _centers);
    if (_snap || (target - _pos).abs() > _viewH * 1.2) {
      _pos = target;
      _snap = false;
    } else {
      _pos += (target - _pos) * (1 - exp(-dt.clamp(0.0, 0.1) * 14));
    }
    final maxExt = _sc.position.maxScrollExtent;
    _sc.jumpTo(_pos.clamp(0.0, maxExt).toDouble());
  }

  void _bump(int d) {
    setState(() => _offset += d);
    ctrl.setLyricOffset(widget.track.id, _offset);
    _snap = false;
  }

  Future<void> _online() async {
    setState(() => _searching = true);
    final t = widget.track;
    final l = await lyricsAutoFetch(t, force: true);
    if (!mounted || widget.track.id != t.id) return;
    setState(() => _searching = false);
    if (l == null) {
      snack(context, tr('No encontré letra para esta canción.', 'No lyrics found for this song.'));
      return;
    }
    _apply(l);
  }

  Future<void> _paste() async {
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Pegar letra', 'Paste lyrics')),
        content: TextField(
          controller: t,
          maxLines: 10,
          decoration: InputDecoration(
            hintText: tr('Texto simple o formato .lrc con tiempos [00:12.50]',
                'Plain text or .lrc format with times [00:12.50]'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancelar', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Guardar', 'Save'))),
        ],
      ),
    );
    if (ok == true && t.text.trim().isNotEmpty) {
      await ctrl.saveLyrics(widget.track, t.text);
      final l = await ctrl.loadLyrics(widget.track);
      if (mounted) _apply(l);
    }
  }

  // ----- pantallas -----
  Widget _empty() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tr('No hay letra para esta canción.', 'No lyrics for this song.')),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _searching ? null : _online,
            icon: _searching
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_download),
            label: Text(tr('Buscar en internet', 'Search online')),
          ),
          TextButton(onPressed: _paste, child: Text(tr('Pegar letra manualmente', 'Paste lyrics'))),
        ],
      ),
    );
  }

  Widget _plain(Lyrics l) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            children: [
              Text(
                tr('Esta letra no tiene tiempos, por eso no se mueve sola.',
                    'These lyrics have no timestamps, so they do not scroll by themselves.'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
              TextButton.icon(
                onPressed: _searching ? null : _online,
                icon: const Icon(Icons.sync, size: 18),
                label: Text(tr('Buscar versión sincronizada', 'Find a synced version')),
              ),
            ],
          ),
        ),
        for (final line in l.lines)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(line.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          ),
      ],
    );
  }

  Widget _synced(Lyrics l) {
    return LayoutBuilder(
      builder: (context, box) {
        _measure(context, box.maxWidth, box.maxHeight);
        final cs = Theme.of(context).colorScheme;
        final style = _style(context);
        return NotificationListener<UserScrollNotification>(
          onNotification: (n) {
            if (n.direction != ScrollDirection.idle) {
              _resume?.cancel();
              if (_follow) setState(() => _follow = false);
            } else {
              _resume?.cancel();
              _resume = Timer(const Duration(seconds: 3), () {
                if (mounted) setState(() => _follow = true);
              });
            }
            return false;
          },
          child: Stack(
            children: [
              SingleChildScrollView(
                controller: _sc,
                padding: EdgeInsets.symmetric(vertical: box.maxHeight / 2, horizontal: 16),
                child: ValueListenableBuilder<int>(
                  valueListenable: _active,
                  builder: (context, active, _) => Column(
                    children: [
                      for (var i = 0; i < _texts.length; i++)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _follow = true;
                            _snap = false;
                            ctrl.player.seek(Duration(milliseconds: max(0, _times[i] - _offset)));
                          },
                          child: SizedBox(
                            height: _heights[i],
                            child: Center(
                              child: AnimatedScale(
                                scale: i == active ? 1.07 : 1.0,
                                duration: const Duration(milliseconds: 250),
                                child: AnimatedDefaultTextStyle(
                                  duration: const Duration(milliseconds: 250),
                                  textAlign: TextAlign.center,
                                  style: style.copyWith(
                                    color: i == active
                                        ? cs.primary
                                        : cs.onSurface.withAlpha(i < active ? 105 : 165),
                                  ),
                                  child: Text(_texts[i], textAlign: TextAlign.center),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (!_follow)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: FloatingActionButton.small(
                    onPressed: () {
                      _resume?.cancel();
                      setState(() => _follow = true);
                    },
                    child: const Icon(Icons.my_location),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _offsetBar() {
    final s = _offset / 1000;
    final label = '${s >= 0 ? '+' : ''}${s.toStringAsFixed(1)} s';
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: tr('Retrasar 0.5 s', 'Delay 0.5 s'),
              icon: const Icon(Icons.keyboard_double_arrow_left),
              onPressed: () => _bump(-500),
            ),
            IconButton(
              tooltip: tr('Retrasar 0.1 s', 'Delay 0.1 s'),
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _bump(-100),
            ),
            GestureDetector(
              onLongPress: () => _bump(-_offset),
              child: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            IconButton(
              tooltip: tr('Adelantar 0.1 s', 'Advance 0.1 s'),
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _bump(100),
            ),
            IconButton(
              tooltip: tr('Adelantar 0.5 s', 'Advance 0.5 s'),
              icon: const Icon(Icons.keyboard_double_arrow_right),
              onPressed: () => _bump(500),
            ),
            IconButton(
              tooltip: tr('Buscar otra letra', 'Find another lyric'),
              icon: const Icon(Icons.cloud_download_outlined),
              onPressed: _searching ? null : _online,
            ),
            IconButton(
              tooltip: tr('Pegar letra', 'Paste lyrics'),
              icon: const Icon(Icons.edit_note),
              onPressed: _paste,
            ),
          ],
        ),
        Text(
          tr('Si la letra llega tarde, adelántala (+). Mantén pulsado el valor para reiniciar.',
              'If lyrics come late, advance them (+). Long-press the value to reset.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return MusicLoader(
          text: _searching ? tr('Buscando la letra…', 'Looking for the lyrics…') : null);
    }
    final l = _lyr;
    if (l == null) return _empty();
    return Column(
      children: [
        if (l.diffMs > 3000)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer.withAlpha(160),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              tr('Esta letra es de una versión que dura ~${(l.diffMs / 1000).round()} s distinto. Ajusta con las flechas o busca otra.',
                  'These lyrics are from a version that differs by ~${(l.diffMs / 1000).round()} s. Adjust with the arrows or find another.'),
              style: const TextStyle(fontSize: 12),
            ),
          ),
        Expanded(child: l.synced ? _synced(l) : _plain(l)),
        if (l.synced) _offsetBar(),
      ],
    );
  }
}

// ===========================================================================
// VISTA PREVIA ANIMADA (botón "?")
// Pantalla dividida: arriba SIN equipar, abajo EQUIPADO. Funciona con cualquier
// cosmético, esté desbloqueado o no (como la vista previa de un objeto en un juego).
// ===========================================================================
import 'dart:math';

import 'package:flutter/material.dart';

import 'cosmetics_catalog.dart';
import 'effects.dart';
import 'fonts.dart';
import 'main.dart';
import 'progress.dart';

Future<void> showCosDemo(BuildContext context, Cosmetic c,
    {bool category = false}) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(14),
      child: CosDemo(c: c, category: category),
    ),
  );
}

class CosDemo extends StatefulWidget {
  final Cosmetic c;
  final bool category;
  const CosDemo({super.key, required this.c, this.category = false});
  @override
  State<CosDemo> createState() => _CosDemoState();
}

class _CosDemoState extends State<CosDemo> with SingleTickerProviderStateMixin {
  Future<String?>? _fontFut;

  @override
  void initState() {
    super.initState();
    if (widget.c.cat == CosCat.font) {
      _fontFut = AppFonts.ensure(widget.c.id.substring(4));
    }
  }

  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 8))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String _what() {
    switch (widget.c.cat) {
      case CosCat.button:
        return tr('Cambia la forma y el estilo del botón de reproducir/pausar en el reproductor grande.',
            'Changes the shape and style of the play/pause button in the full player.');
      case CosCat.vinyl:
        return tr('Cambia el diseño del disco que gira cuando pones el teléfono en horizontal.',
            'Changes the design of the disc that spins when you turn the phone sideways.');
      case CosCat.frame:
        return tr('Pone un marco alrededor de la carátula en el reproductor grande.',
            'Adds a frame around the cover in the full player.');
      case CosCat.viz:
        return tr('Cambia el estilo del ecualizador animado del Visualizador (menú ⋮ de una canción).',
            'Changes the style of the animated equalizer in the Visualizer (song ⋮ menu).');
      case CosCat.particles:
        return tr('Agrega partículas animadas sobre la pantalla principal y el reproductor.',
            'Adds animated particles over the main screen and the player.');
      case CosCat.theme:
        return tr('Cambia el color de acento de toda la app: botones, barras y etiquetas.',
            'Changes the accent color across the app: buttons, bars and labels.');
      case CosCat.transition:
        return tr('Cambia cómo se desliza la carátula al pasar de una canción a otra.',
            'Changes how the cover slides when you move between songs.');
      case CosCat.font:
        return tr('Cambia la letra de TODA la app (menús, títulos, listas y letras de canciones).',
            'Changes the font of the WHOLE app (menus, titles, lists and song lyrics).');
      case CosCat.title:
        return tr('Muestra tu título debajo de "Play Music" en Ajustes y en la tienda.',
            'Shows your title under "Play Music" in Settings and in the store.');
    }
  }

  Widget _cover(double s) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF7C3AED), Color(0xFFEC4899)],
          ),
        ),
        child: Icon(Icons.music_note, color: Colors.white, size: s * 0.45),
      );

  Widget _chip(Color bg, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Text(label,
            style: const TextStyle(fontSize: 11, color: Colors.white)),
      );

  Widget _mock(bool on, double t) {
    final c = widget.c;
    final cs = Theme.of(context).colorScheme;
    switch (c.cat) {
      case CosCat.button:
        final playing = (t * 4).floor().isEven;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.skip_previous, size: 34),
            const SizedBox(width: 14),
            on
                ? StyledPlayButton(style: c, playing: playing, size: 64)
                : Icon(playing ? Icons.pause_circle : Icons.play_circle,
                    size: 64),
            const SizedBox(width: 14),
            const Icon(Icons.skip_next, size: 34),
          ],
        );
      case CosCat.vinyl:
        return Center(
          child: Transform.rotate(
            angle: t * 2 * pi * 2,
            child: VinylDisc(
              d: 116,
              skin: on ? VinylSkin.fromCosmetic(c) : VinylSkin.classic,
              center: Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFFEC4899)]),
                ),
                child:
                    const Icon(Icons.music_note, color: Colors.white, size: 22),
              ),
            ),
          ),
        );
      case CosCat.frame:
        return Center(
          child: CoverFrame(style: on ? c : null, radius: 10, child: _cover(88)),
        );
      case CosCat.viz:
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 26, 16, 12),
          child: CustomPaint(
            size: Size.infinite,
            painter: VizPainter(
              style: on ? c.a : 0,
              t: t,
              playing: true,
              c1: on ? Color(c.c1) : cs.primary,
              c2: on ? Color(c.c2) : cs.primary,
            ),
          ),
        );
      case CosCat.particles:
        return Stack(
          children: [
            Positioned.fill(child: Container(color: const Color(0xFF1B1530))),
            if (on)
              Positioned.fill(
                child: CustomPaint(
                  painter: ParticlePainter(
                      kind: c.a, color: Color(c.c1), t: t, count: 22),
                ),
              ),
            Center(child: _cover(66)),
          ],
        );
      case CosCat.theme:
        final seed = on ? Color(c.c1) : cs.primary;
        final sch =
            ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark);
        return Container(
          color: sch.surface,
          padding: const EdgeInsets.fromLTRB(14, 26, 14, 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                height: 22,
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: sch.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('Play Music',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: sch.onPrimaryContainer)),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _chip(sch.primary, 'Play'),
                  const SizedBox(width: 8),
                  _chip(sch.secondaryContainer, 'Mix'),
                  const SizedBox(width: 8),
                  _chip(sch.tertiaryContainer, 'Top'),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: 0.2 + 0.6 * t,
                  minHeight: 6,
                  color: sch.primary,
                  backgroundColor: sch.surfaceContainerHighest,
                ),
              ),
            ],
          ),
        );
      case CosCat.transition:
        final page = 1 + sin(t * 2 * pi); // va y viene entre 0 y 2
        final order = [0, 1, 2]
          ..sort((a, b) => (b - page).abs().compareTo((a - page).abs()));
        return LayoutBuilder(
          builder: (context, box) {
            final cx = box.maxWidth / 2;
            return Stack(
              children: [
                for (final i in order)
                  Positioned(
                    left: cx + (i - page) * 80 - 40,
                    top: (box.maxHeight - 80) / 2,
                    child: cosTransition(on ? c : null, page - i, _cover(80)),
                  ),
              ],
            );
          },
        );
      case CosCat.font:
        return FutureBuilder<String?>(
          future: _fontFut,
          builder: (context, s) {
            final fam = on ? s.data : null;
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Play Music',
                      style: TextStyle(fontFamily: fam, fontSize: 30)),
                  const SizedBox(height: 6),
                  Text(tr('Tu música. Sin anuncios.', 'Your music. No ads.'),
                      style: TextStyle(fontFamily: fam, fontSize: 15)),
                  if (on && s.connectionState == ConnectionState.done && s.data == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        tr('(fuente no incluida en esta versión)', '(font not included in this build)'),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      case CosCat.title:
        return Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const PlayLogo(size: 52),
              const SizedBox(width: 12),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Play Music',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  if (on)
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Color(c.c1).withAlpha(40),
                        border: Border.all(color: Color(c.c1)),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(tr(c.es, c.en),
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(c.c1))),
                    )
                  else
                    Text(tr('Tu música. Sin anuncios.', 'Your music. No ads.')),
                ],
              ),
            ],
          ),
        );
    }
  }

  Widget _panel(String label, bool on, double t) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 156,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withAlpha(120),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: on ? cs.primary : cs.outlineVariant, width: on ? 2 : 1),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: _mock(on, t)),
          Positioned(
            left: 8,
            top: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: on ? cs.primary : cs.outline,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: on ? cs.onPrimary : cs.surface)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final locked = !progress.isUnlocked(c);
    return ConstrainedBox(
      constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.92, maxWidth: 440),
      child: SingleChildScrollView(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                  child: Row(
                    children: [
                      Icon(catIcon(c.cat)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.category
                                  ? catName(c.cat, ctrl.lang == 'es')
                                  : tr(c.es, c.en),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (widget.category)
                              Text(
                                '${tr('Ejemplo', 'Example')}: ${tr(c.es, c.en)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                _panel(tr('SIN EQUIPAR', 'NOT EQUIPPED'), false, t),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Icon(Icons.keyboard_double_arrow_down),
                ),
                _panel(tr('EQUIPADO', 'EQUIPPED'), true, t),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(_what(), textAlign: TextAlign.center),
                ),
                if (locked)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      '🔒 ${tr('Aún bloqueado: faltan', 'Still locked: left')} '
                      '${fmtTime(progress.remaining(c))} '
                      '${c.listen ? tr('de escucha', 'of listening') : tr('en la app', 'in the app')}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(tr('Cerrar', 'Close')),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

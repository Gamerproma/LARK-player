// ===========================================================================
// FONDOS: galería HD y fondos animados
// ===========================================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'main.dart';

Future<List<dynamic>> _loadIndex(String dir) async {
  try {
    return jsonDecode(await rootBundle.loadString('assets/$dir/index.json')) as List;
  } catch (_) {
    return [];
  }
}

// ---------------------------------------------------------------------------
// GALERÍA DE FONDOS HD
// ---------------------------------------------------------------------------
class WallpaperGalleryPage extends StatefulWidget {
  const WallpaperGalleryPage({super.key});
  @override
  State<WallpaperGalleryPage> createState() => _WallpaperGalleryPageState();
}

class _WallpaperGalleryPageState extends State<WallpaperGalleryPage> {
  late final Future<List<dynamic>> _f = _loadIndex('wallpapers');

  void _preview(Map it) {
    final file = it['file'] as String;
    final name = tr(it['es'] as String, it['en'] as String);
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: AspectRatio(
                aspectRatio: 9 / 20,
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  child: Image.asset('assets/wallpapers/$file', fit: BoxFit.cover),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(tr('Cerrar', 'Close')),
                  ),
                  FilledButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await ctrl.setBackgroundFromAsset('assets/wallpapers/$file');
                      if (mounted) snack(context, tr('Fondo aplicado.', 'Background applied.'));
                    },
                    child: Text(tr('Usar', 'Use')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Fondos HD', 'HD wallpapers'))),
      body: FutureBuilder<List<dynamic>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const MusicLoader();
          final list = snap.data ?? [];
          if (list.isEmpty) {
            return Center(
              child: Text(tr('Esta versión no incluye fondos.', 'This version has no wallpapers.')),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 216 / 480,
            ),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final it = list[i] as Map;
              final f = it['file'] as String;
              return GestureDetector(
                onTap: () => _preview(it),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset('assets/wallpapers/${f.replaceFirst('wp_', 'th_')}',
                          fit: BoxFit.cover),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                          color: Colors.black54,
                          padding: const EdgeInsets.all(4),
                          child: Text(
                            tr(it['es'] as String, it['en'] as String),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 10, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// FONDOS ANIMADOS (videos en bucle)
// ---------------------------------------------------------------------------
String posterOf(String file) =>
    'assets/videos/${file.replaceFirst('vid_', 'vp_').replaceAll('.mp4', '.jpg')}';

class AnimatedBgPage extends StatefulWidget {
  const AnimatedBgPage({super.key});
  @override
  State<AnimatedBgPage> createState() => _AnimatedBgPageState();
}

class _AnimatedBgPageState extends State<AnimatedBgPage> {
  late final Future<List<dynamic>> _f = _loadIndex('videos');

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(tr('Fondos animados', 'Animated backgrounds'))),
        body: FutureBuilder<List<dynamic>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const MusicLoader();
            final list = snap.data ?? [];
            if (list.isEmpty) {
              return Center(
                child: Text(tr('Esta versión no incluye fondos animados.',
                    'This version has no animated backgrounds.')),
              );
            }
            return Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.block),
                  title: Text(tr('Sin fondo animado', 'No animated background')),
                  subtitle: Text(tr('Los fondos animados gastan un poco más de batería.',
                      'Animated backgrounds use a bit more battery.')),
                  selected: ctrl.animBg == null,
                  onTap: () => ctrl.setAnimBg(null),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(10),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      childAspectRatio: 216 / 384,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final it = list[i] as Map;
                      final f = it['file'] as String;
                      final sel = ctrl.animBg == f;
                      final cs = Theme.of(context).colorScheme;
                      return GestureDetector(
                        onTap: () {
                          ctrl.setAnimBg(f);
                          snack(context, tr('Fondo animado activado.', 'Animated background on.'));
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: sel ? cs.primary : Colors.transparent, width: 3),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(9),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.asset(posterOf(f), fit: BoxFit.cover),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    color: Colors.black54,
                                    padding: const EdgeInsets.all(4),
                                    child: Text(
                                      tr(it['es'] as String, it['en'] as String),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 10, color: Colors.white),
                                    ),
                                  ),
                                ),
                                if (sel)
                                  const Positioned(
                                    top: 4,
                                    right: 4,
                                    child: Icon(Icons.check_circle, color: Colors.white),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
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

/// El video que se usa como fondo de la pantalla principal.
class AnimBackground extends StatefulWidget {
  final String file;
  const AnimBackground({super.key, required this.file});
  @override
  State<AnimBackground> createState() => _AnimBackgroundState();
}

class _AnimBackgroundState extends State<AnimBackground> with WidgetsBindingObserver {
  VideoPlayerController? _c;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void didUpdateWidget(AnimBackground old) {
    super.didUpdateWidget(old);
    if (old.file != widget.file) {
      final c = _c;
      _c = null;
      c?.dispose();
      _init();
    }
  }

  Future<void> _init() async {
    final f = widget.file;
    final c = VideoPlayerController.asset(
      'assets/videos/$f',
      // mixWithOthers: el video no le quita el sonido a tu música
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      await c.play();
    } catch (_) {
      c.dispose();
      return;
    }
    if (!mounted || widget.file != f) {
      c.dispose();
      return;
    }
    setState(() => _c = c);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // se pausa cuando la app no se ve (ahorra batería)
    if (state == AppLifecycleState.resumed) {
      _c?.play();
    } else {
      _c?.pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(posterOf(widget.file), fit: BoxFit.cover),
        if (c != null && c.value.isInitialized)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: c.value.size.width,
              height: c.value.size.height,
              child: VideoPlayer(c),
            ),
          ),
      ],
    );
  }
}

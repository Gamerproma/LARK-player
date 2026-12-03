// ===========================================================================
// SONIDOS PARA RELAJAR Y DORMIR
// Son archivos incluidos en la app (lluvia, mar, fogata...). Suenan por el mismo
// reproductor que tu música: se ven en la notificación, siguen sonando con la
// pantalla apagada y el temporizador los apaga poco a poco.
// ===========================================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';

const _ambientIcons = [
  Icons.water_drop,
  Icons.waves,
  Icons.local_fire_department,
  Icons.park,
  Icons.water,
  Icons.thunderstorm,
  Icons.graphic_eq,
];

class AmbientSound {
  final String file;
  final String es;
  final String en;
  final IconData icon;
  const AmbientSound(this.file, this.es, this.en, this.icon);
  String get title => tr(es, en);
}

Future<List<AmbientSound>> loadAmbient() async {
  try {
    final raw = await rootBundle.loadString('assets/sounds/index.json');
    final list = jsonDecode(raw) as List;
    return [
      for (var i = 0; i < list.length; i++)
        AmbientSound(list[i]['file'] as String, list[i]['es'] as String,
            list[i]['en'] as String, _ambientIcons[i % _ambientIcons.length]),
    ];
  } catch (_) {
    return [];
  }
}

Track ambientTrack(AmbientSound s) => Track(
      id: -(900000 + s.file.codeUnits.fold<int>(0, (a, b) => a + b)),
      msId: null,
      albumId: null,
      title: s.title,
      artist: tr('Sonidos para dormir', 'Sleep sounds'),
      path: 'assets/sounds/${s.file}',
      uri: 'asset:///assets/sounds/${s.file}',
      durationMs: 0,
      addedMs: 0,
      isAmbient: true,
    );

class SleepSoundsPage extends StatefulWidget {
  const SleepSoundsPage({super.key});
  @override
  State<SleepSoundsPage> createState() => _SleepSoundsPageState();
}

class _SleepSoundsPageState extends State<SleepSoundsPage> {
  late final Future<List<AmbientSound>> _f = loadAmbient();
  int? _selMin;

  bool _isThis(AmbientSound s) {
    final c = ctrl.current;
    return c != null && c.isAmbient && c.path.endsWith(s.file);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ctrl,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(title: Text(tr('Sonidos para dormir', 'Sleep sounds'))),
          body: FutureBuilder<List<AmbientSound>>(
            future: _f,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const MusicLoader();
              }
              final sounds = snap.data ?? [];
              if (sounds.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      tr('Esta versión no incluye los sonidos.', 'This version does not include the sounds.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (final s in sounds)
                    StreamBuilder<bool>(
                      stream: ctrl.player.playingStream,
                      builder: (context, ps) {
                        final on = _isThis(s);
                        final playing = on && (ps.data ?? false);
                        return Card(
                          color: on ? cs.primaryContainer : null,
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: cs.primary.withAlpha(40),
                              child: Icon(s.icon, color: cs.primary),
                            ),
                            title: Text(s.title,
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(tr('Se repite sin cortes', 'Loops without gaps')),
                            trailing: Icon(playing ? Icons.pause_circle : Icons.play_circle, size: 36),
                            onTap: () {
                              if (on) {
                                playing ? ctrl.player.pause() : ctrl.player.play();
                              } else {
                                ctrl.playList([ambientTrack(s)], 0, ambient: true);
                              }
                            },
                          ),
                        );
                      },
                    ),
                  const SizedBox(height: 8),
                  Text(tr('Volumen', 'Volume'), style: Theme.of(context).textTheme.titleSmall),
                  StreamBuilder<double>(
                    stream: ctrl.player.volumeStream,
                    builder: (context, v) => Slider(
                      value: (v.data ?? 1.0).clamp(0.0, 1.0).toDouble(),
                      onChanged: ctrl.player.setVolume,
                    ),
                  ),
                  Text(tr('Apagar solo en…', 'Turn off in…'),
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final m in const [15, 30, 45, 60, 90, 120])
                        ChoiceChip(
                          label: Text('$m min'),
                          selected: ctrl.sleepEnd != null && _selMin == m,
                          onSelected: (_) {
                            ctrl.setSleep(m);
                            setState(() => _selMin = m);
                          },
                        ),
                      ChoiceChip(
                        label: Text(tr('Sin límite', 'No limit')),
                        selected: ctrl.sleepEnd == null,
                        onSelected: (_) {
                          ctrl.setSleep(null);
                          setState(() => _selMin = null);
                        },
                      ),
                    ],
                  ),
                  if (ctrl.sleepEnd != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${tr('Se apagará poco a poco a las', 'It will fade out at')} '
                        '${TimeOfDay.fromDateTime(ctrl.sleepEnd!).format(context)}',
                      ),
                    ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: Text(tr('Detener', 'Stop')),
                    onPressed: ctrl.player.pause,
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

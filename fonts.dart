// ===========================================================================
// TIPOGRAFÍAS (categoría "Fuentes" de la tienda)
// Las fuentes se descargan al compilar la app (licencia abierta) y se cargan
// solo cuando hacen falta, así no gastan memoria.
// ===========================================================================
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppFonts {
  static final Map<String, String> _files = {}; // id -> archivo (solo las que existen)
  static final Map<String, String> _families = {}; // id -> familia ya cargada
  static final Map<String, Future<String?>> _pending = {};

  static Future<void> init() async {
    try {
      final raw = await rootBundle.loadString('assets/fonts/index.json');
      for (final e in jsonDecode(raw) as List) {
        final f = e['file'];
        if (f is String) _files[e['id'] as String] = f;
      }
    } catch (_) {}
  }

  static bool available(String id) => _files.containsKey(id);

  static String? familyIfLoaded(String id) => _families[id];

  /// Carga la fuente y devuelve el nombre de su familia (null si no está disponible).
  static Future<String?> ensure(String id) {
    final f = _files[id];
    if (f == null) return Future<String?>.value(null);
    return _pending.putIfAbsent(id, () async {
      try {
        final fam = 'pm_$id';
        final loader = FontLoader(fam)..addFont(rootBundle.load('assets/fonts/$f'));
        await loader.load();
        _families[id] = fam;
        return fam;
      } catch (_) {
        return null;
      }
    });
  }
}

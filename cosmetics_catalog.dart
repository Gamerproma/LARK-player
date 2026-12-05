// ===========================================================================
// CATÁLOGO DE COSMÉTICOS Y MEJORAS (68 elementos)
// Solo datos: aquí se agregan, quitan o reordenan elementos sin tocar el resto.
// ===========================================================================
import 'package:flutter/material.dart';

enum CosCat { button, vinyl, frame, viz, particles, theme, transition, title, font }

String catName(CosCat c, bool es) {
  switch (c) {
    case CosCat.button:
      return es ? 'Botones de reproducción' : 'Play buttons';
    case CosCat.vinyl:
      return es ? 'Vinilos y discos' : 'Vinyls and discs';
    case CosCat.frame:
      return es ? 'Marcos de carátula' : 'Cover frames';
    case CosCat.viz:
      return es ? 'Ecualizadores visuales' : 'Visual equalizers';
    case CosCat.particles:
      return es ? 'Partículas y efectos' : 'Particles and effects';
    case CosCat.theme:
      return es ? 'Temas y acentos' : 'Themes and accents';
    case CosCat.transition:
      return es ? 'Transiciones del carrusel' : 'Carousel transitions';
    case CosCat.title:
      return es ? 'Títulos de perfil' : 'Profile titles';
    case CosCat.font:
      return es ? 'Tipografías' : 'Fonts';
  }
}

IconData catIcon(CosCat c) {
  switch (c) {
    case CosCat.button:
      return Icons.play_circle_outline;
    case CosCat.vinyl:
      return Icons.album;
    case CosCat.frame:
      return Icons.filter_frames_outlined;
    case CosCat.viz:
      return Icons.graphic_eq;
    case CosCat.particles:
      return Icons.auto_awesome;
    case CosCat.theme:
      return Icons.palette_outlined;
    case CosCat.transition:
      return Icons.view_carousel_outlined;
    case CosCat.title:
      return Icons.military_tech_outlined;
    case CosCat.font:
      return Icons.text_fields;
  }
}

class Cosmetic {
  final String id;
  final CosCat cat;
  final String es;
  final String en;
  final int minutes; // minutos necesarios para desbloquearlo
  final bool listen; // true = tiempo escuchando música; false = tiempo en la app
  final int a; // variante principal (forma / patrón / estilo)
  final int b; // variante secundaria (relleno, etc.)
  final int c1;
  final int c2;
  final int c3;
  const Cosmetic(
    this.id,
    this.cat,
    this.es,
    this.en,
    this.minutes,
    this.listen, {
    this.a = 0,
    this.b = 0,
    this.c1 = 0xFFFFFFFF,
    this.c2 = 0xFFFFFFFF,
    this.c3 = 0xFFFFFFFF,
  });
}

/// Los 165 elementos, ordenados por categoría y por tiempo de desbloqueo.
/// Tiempos desde 2 minutos hasta 150 horas (9000 min). Todo se dibuja con código
/// (sin imágenes ni audio), por eso la colección casi no pesa.
const List<Cosmetic> kCosmetics = [
  // ---- Botones de reproducción (22) · tiempo escuchando ----
  Cosmetic('btn_pink', CosCat.button, 'Redondo Rosa', 'Pink Round', 3, true, a: 0, b: 0, c1: 0xFFEC4899),
  Cosmetic('btn_coral', CosCat.button, 'Corazón Coral', 'Coral Heart', 10, true, a: 8, b: 0, c1: 0xFFfb7185),
  Cosmetic('btn_mint', CosCat.button, 'Cápsula Menta', 'Mint Capsule', 20, true, a: 6, b: 1, c1: 0xFF10B981, c2: 0xFF6EE7B7),
  Cosmetic('btn_lime', CosCat.button, 'Pentágono Lima', 'Lime Pentagon', 30, true, a: 7, b: 1, c1: 0xFFa3e635, c2: 0xFF16a34a),
  Cosmetic('btn_blue', CosCat.button, 'Cuadrado Suave', 'Soft Square', 45, true, a: 1, b: 0, c1: 0xFF3B82F6),
  Cosmetic('btn_night', CosCat.button, 'Medianoche', 'Midnight', 60, true, a: 0, b: 5, c1: 0xFF4f46e5, c2: 0xFF6b6d4),
  Cosmetic('btn_hex', CosCat.button, 'Hexágono Ámbar', 'Amber Hexagon', 90, true, a: 2, b: 1, c1: 0xFFF59E0B, c2: 0xFFFBBF24),
  Cosmetic('btn_cherry', CosCat.button, 'Cápsula Cereza', 'Cherry Capsule', 110, true, a: 6, b: 0, c1: 0xFFbe123c),
  Cosmetic('btn_diamond', CosCat.button, 'Diamante Neón', 'Neon Diamond', 150, true, a: 3, b: 3, c1: 0xFF22D3EE),
  Cosmetic('btn_sun', CosCat.button, 'Sol', 'Sun', 180, true, a: 9, b: 1, c1: 0xFFfbbf24, c2: 0xFFf97316),
  Cosmetic('btn_octa', CosCat.button, 'Octágono Lava', 'Lava Octagon', 240, true, a: 5, b: 1, c1: 0xFFEF4444, c2: 0xFFF97316),
  Cosmetic('btn_ghost', CosCat.button, 'Fantasma', 'Ghost', 300, true, a: 1, b: 2, c1: 0xFFffffff),
  Cosmetic('btn_ring', CosCat.button, 'Anillo Plata', 'Silver Ring', 360, true, a: 0, b: 2, c1: 0xFFE5E7EB),
  Cosmetic('btn_heartneon', CosCat.button, 'Corazón Neón', 'Neon Heart', 450, true, a: 8, b: 6, c1: 0xFFf472b6),
  Cosmetic('btn_star', CosCat.button, 'Estrella Dorada', 'Golden Star', 600, true, a: 4, b: 1, c1: 0xFFF59E0B, c2: 0xFFFDE047),
  Cosmetic('btn_ice', CosCat.button, 'Diamante Hielo', 'Ice Diamond', 720, true, a: 3, b: 1, c1: 0xFF7dd3fc, c2: 0xFFe0f2fe),
  Cosmetic('btn_glass', CosCat.button, 'Cristal', 'Glass', 900, true, a: 1, b: 4, c1: 0xFFFFFFFF),
  Cosmetic('btn_hexneon', CosCat.button, 'Hexágono Eléctrico', 'Electric Hexagon', 1100, true, a: 2, b: 6, c1: 0xFFa3e635),
  Cosmetic('btn_galaxy', CosCat.button, 'Aura Galaxia', 'Galaxy Aura', 1500, true, a: 0, b: 5, c1: 0xFF7C3AED, c2: 0xFF2563EB),
  Cosmetic('btn_royal', CosCat.button, 'Estrella Real', 'Royal Star', 1800, true, a: 4, b: 5, c1: 0xFF7c3aed, c2: 0xFFec4899),
  Cosmetic('btn_ruby', CosCat.button, 'Octágono Rubí', 'Ruby Octagon', 2600, true, a: 5, b: 5, c1: 0xFFe11d48, c2: 0xFF9f1239),
  Cosmetic('btn_cosmic', CosCat.button, 'Cósmico', 'Cosmic', 4000, true, a: 9, b: 5, c1: 0xFF22d3ee, c2: 0xFF8b5cf6),

  // ---- Vinilos y discos (22) · tiempo escuchando ----
  Cosmetic('vin_red', CosCat.vinyl, 'Clásico Rojo', 'Classic Red', 5, true, a: 0, c1: 0xFF111118, c2: 0xFF343442, c3: 0xFFDC2626),
  Cosmetic('vin_mint', CosCat.vinyl, 'Menta', 'Mint', 15, true, a: 2, c1: 0xFFd1fae5, c2: 0xFF10b981, c3: 0xFF64e3b),
  Cosmetic('vin_aurora', CosCat.vinyl, 'Aurora', 'Aurora', 30, true, a: 1, c1: 0xFF10B981, c2: 0xFF3B82F6, c3: 0xFFFFFFFF),
  Cosmetic('vin_split', CosCat.vinyl, 'Mitad y Mitad', 'Half and Half', 45, true, a: 6, c1: 0xFFef4444, c2: 0xFFffffff, c3: 0xFF111827),
  Cosmetic('vin_galaxy', CosCat.vinyl, 'Galaxia', 'Galaxy', 60, true, a: 2, c1: 0xFF6D28D9, c2: 0xFF0B1026, c3: 0xFFEC4899),
  Cosmetic('vin_target', CosCat.vinyl, 'Diana', 'Bullseye', 90, true, a: 7, c1: 0xFF111827, c2: 0xFFf59e0b, c3: 0xFFef4444),
  Cosmetic('vin_gold', CosCat.vinyl, 'Oro Líquido', 'Liquid Gold', 120, true, a: 1, c1: 0xFFFDE047, c2: 0xFFB45309, c3: 0xFF1F2937),
  Cosmetic('vin_sunburst', CosCat.vinyl, 'Rayos de Sol', 'Sunburst', 160, true, a: 8, c1: 0xFFfde047, c2: 0xFFf97316, c3: 0xFF7c2d12),
  Cosmetic('vin_ice', CosCat.vinyl, 'Hielo', 'Ice', 200, true, a: 2, c1: 0xFFE0F2FE, c2: 0xFF38BDF8, c3: 0xFF0369A1),
  Cosmetic('vin_ocean', CosCat.vinyl, 'Océano Profundo', 'Deep Ocean', 250, true, a: 2, c1: 0xFFea5e9, c2: 0xFFc4a6e, c3: 0xFFe0f2fe),
  Cosmetic('vin_fire', CosCat.vinyl, 'Fuego', 'Fire', 300, true, a: 1, c1: 0xFFEF4444, c2: 0xFFFBBF24, c3: 0xFF7F1D1D),
  Cosmetic('vin_sakura', CosCat.vinyl, 'Sakura', 'Sakura', 380, true, a: 1, c1: 0xFFfbcfe8, c2: 0xFFf472b6, c3: 0xFF831843),
  Cosmetic('vin_neon', CosCat.vinyl, 'Neón', 'Neon', 480, true, a: 0, c1: 0xFF0A0A14, c2: 0xFF22D3EE, c3: 0xFFEC4899),
  Cosmetic('vin_toxic', CosCat.vinyl, 'Tóxico', 'Toxic', 560, true, a: 1, c1: 0xFFa3e635, c2: 0xFF1a2e05, c3: 0xFFbef264),
  Cosmetic('vin_cd', CosCat.vinyl, 'CD Plateado', 'Silver CD', 720, true, a: 4, c1: 0xFFE5E7EB, c2: 0xFF9CA3AF, c3: 0xFFF3F4F6),
  Cosmetic('vin_duo', CosCat.vinyl, 'Doble Tono', 'Two Tone', 900, true, a: 6, c1: 0xFF6366f1, c2: 0xFF22d3ee, c3: 0xFFffffff),
  Cosmetic('vin_marble', CosCat.vinyl, 'Mármol', 'Marble', 1200, true, a: 2, c1: 0xFFF3F4F6, c2: 0xFF6B7280, c3: 0xFF111827),
  Cosmetic('vin_eclipse', CosCat.vinyl, 'Eclipse', 'Eclipse', 1500, true, a: 2, c1: 0xFFf59e0b, c2: 0xFFb0b0f, c3: 0xFF111827),
  Cosmetic('vin_candy', CosCat.vinyl, 'Caramelo', 'Candy', 2000, true, a: 8, c1: 0xFFf472b6, c2: 0xFFffffff, c3: 0xFFec4899),
  Cosmetic('vin_rainbow', CosCat.vinyl, 'Arcoíris', 'Rainbow', 2400, true, a: 5, c3: 0xFFFFFFFF),
  Cosmetic('vin_vapor', CosCat.vinyl, 'Vaporwave', 'Vaporwave', 3200, true, a: 1, c1: 0xFFf0abfc, c2: 0xFF67e8f9, c3: 0xFFc084fc),
  Cosmetic('vin_obsidian', CosCat.vinyl, 'Obsidiana', 'Obsidian', 4500, true, a: 7, c1: 0xFFa0a0f, c2: 0xFF3b3b4f, c3: 0xFFa78bfa),

  // ---- Marcos de carátula (16) · tiempo en la app ----
  Cosmetic('frm_white', CosCat.frame, 'Fino Blanco', 'Thin White', 4, false, a: 0, c1: 0xFFFFFFFF),
  Cosmetic('frm_red', CosCat.frame, 'Rojo Intenso', 'Deep Red', 12, false, a: 10, c1: 0xFFdc2626),
  Cosmetic('frm_gold', CosCat.frame, 'Doble Dorado', 'Double Gold', 25, false, a: 1, c1: 0xFFFBBF24, c2: 0xFFB45309),
  Cosmetic('frm_dash', CosCat.frame, 'Punteado Menta', 'Mint Dashed', 35, false, a: 8, c1: 0xFF34d399),
  Cosmetic('frm_cyan', CosCat.frame, 'Neón Cian', 'Cyan Neon', 50, false, a: 2, c1: 0xFF22D3EE),
  Cosmetic('frm_film', CosCat.frame, 'Cinta de Cine', 'Film Strip', 75, false, a: 9, c1: 0xFF111827, c2: 0xFFf9fafb),
  Cosmetic('frm_sunset', CosCat.frame, 'Atardecer', 'Sunset', 100, false, a: 3, c1: 0xFFF97316, c2: 0xFFEC4899),
  Cosmetic('frm_ocean', CosCat.frame, 'Marco Océano', 'Ocean Frame', 140, false, a: 10, c1: 0xFF284c7),
  Cosmetic('frm_polaroid', CosCat.frame, 'Polaroid', 'Polaroid', 180, false, a: 4, c1: 0xFFFFFFFF),
  Cosmetic('frm_dashgold', CosCat.frame, 'Punteado Dorado', 'Gold Dashed', 240, false, a: 8, c1: 0xFFfbbf24),
  Cosmetic('frm_corners', CosCat.frame, 'Esquinas Rosa', 'Pink Corners', 300, false, a: 5, c1: 0xFFF472B6),
  Cosmetic('frm_dglow', CosCat.frame, 'Doble Resplandor', 'Double Glow', 450, false, a: 11, c1: 0xFFec4899, c2: 0xFF22d3ee),
  Cosmetic('frm_ice', CosCat.frame, 'Cristal Helado', 'Frosted Glass', 600, false, a: 6, c1: 0xFFBAE6FD),
  Cosmetic('frm_violet', CosCat.frame, 'Neón Violeta', 'Violet Neon', 900, false, a: 2, c1: 0xFFa855f7),
  Cosmetic('frm_aura', CosCat.frame, 'Corona de Luz', 'Crown of Light', 1200, false, a: 7, c1: 0xFFA855F7, c2: 0xFF22D3EE),
  Cosmetic('frm_borealis', CosCat.frame, 'Aurora Boreal', 'Northern Lights', 1800, false, a: 3, c1: 0xFF34d399, c2: 0xFF6366f1),

  // ---- Ecualizadores visuales (16) · tiempo escuchando ----
  Cosmetic('viz_bars', CosCat.viz, 'Barras Clásicas', 'Classic Bars', 8, true, a: 0, c1: 0xFFA78BFA),
  Cosmetic('viz_caps', CosCat.viz, 'Barras con Cima', 'Capped Bars', 20, true, a: 8, c1: 0xFF38bdf8),
  Cosmetic('viz_lines', CosCat.viz, 'Líneas Finas', 'Thin Lines', 35, true, a: 1, c1: 0xFF22D3EE),
  Cosmetic('viz_led', CosCat.viz, 'Matriz LED', 'LED Matrix', 55, true, a: 9, c1: 0xFF22c55e, c2: 0xFFef4444),
  Cosmetic('viz_dots', CosCat.viz, 'Puntos Rítmicos', 'Rhythm Dots', 75, true, a: 2, c1: 0xFFF472B6),
  Cosmetic('viz_mwave', CosCat.viz, 'Onda Espejo', 'Mirror Wave', 100, true, a: 10, c1: 0xFFf472b6),
  Cosmetic('viz_mirror', CosCat.viz, 'Espejo', 'Mirror', 130, true, a: 3, c1: 0xFF34D399),
  Cosmetic('viz_ring', CosCat.viz, 'Anillo de Puntos', 'Dot Ring', 190, true, a: 11, c1: 0xFFfbbf24),
  Cosmetic('viz_wave', CosCat.viz, 'Onda Líquida', 'Liquid Wave', 270, true, a: 4, c1: 0xFF60A5FA),
  Cosmetic('viz_ledice', CosCat.viz, 'LED Hielo', 'Ice LED', 340, true, a: 9, c1: 0xFF7dd3fc, c2: 0xFF6366f1),
  Cosmetic('viz_radial', CosCat.viz, 'Radial', 'Radial', 420, true, a: 5, c1: 0xFFFBBF24),
  Cosmetic('viz_capsgold', CosCat.viz, 'Cima Dorada', 'Golden Caps', 600, true, a: 8, c1: 0xFFfde047),
  Cosmetic('viz_grad', CosCat.viz, 'Barras Degradé', 'Gradient Bars', 840, true, a: 6, c1: 0xFFEC4899, c2: 0xFF3B82F6),
  Cosmetic('viz_mwave2', CosCat.viz, 'Onda Neón', 'Neon Wave', 1200, true, a: 10, c1: 0xFFa3e635),
  Cosmetic('viz_pulse', CosCat.viz, 'Pulso de Anillos', 'Ring Pulse', 1800, true, a: 7, c1: 0xFFF87171),
  Cosmetic('viz_ring2', CosCat.viz, 'Corona de Puntos', 'Dot Crown', 2600, true, a: 11, c1: 0xFFf87171),

  // ---- Partículas y efectos (22) · tiempo en la app ----
  Cosmetic('par_notes', CosCat.particles, 'Notas Flotantes', 'Floating Notes', 6, false, a: 0, c1: 0xFFFFFFFF),
  Cosmetic('par_petals', CosCat.particles, 'Pétalos Sakura', 'Sakura Petals', 10, false, a: 10, c1: 0xFFfbcfe8),
  Cosmetic('par_stars', CosCat.particles, 'Lluvia de Estrellas', 'Star Shower', 15, false, a: 1, c1: 0xFFFDE047),
  Cosmetic('par_leaves', CosCat.particles, 'Hojas de Otoño', 'Autumn Leaves', 25, false, a: 11, c1: 0xFFfb923c),
  Cosmetic('par_bubbles', CosCat.particles, 'Burbujas', 'Bubbles', 40, false, a: 2, c1: 0xFF7DD3FC),
  Cosmetic('par_pixels', CosCat.particles, 'Píxeles Matrix', 'Matrix Pixels', 60, false, a: 13, c1: 0xFF22c55e),
  Cosmetic('par_snow', CosCat.particles, 'Nieve', 'Snow', 80, false, a: 3, c1: 0xFFFFFFFF),
  Cosmetic('par_orbs', CosCat.particles, 'Orbes Suaves', 'Soft Orbs', 100, false, a: 15, c1: 0xFFa78bfa),
  Cosmetic('par_fireflies', CosCat.particles, 'Luciérnagas', 'Fireflies', 140, false, a: 4, c1: 0xFFFDE68A),
  Cosmetic('par_comets', CosCat.particles, 'Cometas', 'Comets', 180, false, a: 14, c1: 0xFFe0f2fe),
  Cosmetic('par_confetti', CosCat.particles, 'Confeti', 'Confetti', 220, false, a: 5, c1: 0xFFF472B6),
  Cosmetic('par_gems', CosCat.particles, 'Gemas', 'Gems', 300, false, a: 12, c1: 0xFF67e8f9),
  Cosmetic('par_hearts', CosCat.particles, 'Corazones', 'Hearts', 400, false, a: 6, c1: 0xFFF472B6),
  Cosmetic('par_leaves2', CosCat.particles, 'Hojas Verdes', 'Green Leaves', 500, false, a: 11, c1: 0xFF4ade80),
  Cosmetic('par_embers', CosCat.particles, 'Brasas', 'Embers', 800, false, a: 7, c1: 0xFFFB923C),
  Cosmetic('par_petals2', CosCat.particles, 'Pétalos Rojos', 'Red Petals', 1000, false, a: 10, c1: 0xFFf43f5e),
  Cosmetic('par_rain', CosCat.particles, 'Lluvia', 'Rain', 1500, false, a: 8, c1: 0xFF93C5FD),
  Cosmetic('par_orbs2', CosCat.particles, 'Orbes Dorados', 'Golden Orbs', 1800, false, a: 15, c1: 0xFFfbbf24),
  Cosmetic('par_pixels2', CosCat.particles, 'Píxeles Neón', 'Neon Pixels', 2400, false, a: 13, c1: 0xFFf0abfc),
  Cosmetic('par_sparkles', CosCat.particles, 'Destellos', 'Sparkles', 3000, false, a: 9, c1: 0xFFE9D5FF),
  Cosmetic('par_rubies', CosCat.particles, 'Rubíes', 'Rubies', 4000, false, a: 12, c1: 0xFFf87171),
  Cosmetic('par_comets2', CosCat.particles, 'Cometas Dorados', 'Golden Comets', 5000, false, a: 14, c1: 0xFFfde047),

  // ---- Temas y acentos (30) · tiempo en la app ----
  Cosmetic('th_aurora', CosCat.theme, 'Aurora', 'Aurora', 10, false, c1: 0xFF14B8A6),
  Cosmetic('th_turq', CosCat.theme, 'Turquesa', 'Turquoise', 14, false, c1: 0xFF6b6d4),
  Cosmetic('th_sunset', CosCat.theme, 'Atardecer', 'Sunset', 18, false, c1: 0xFFFB7185),
  Cosmetic('th_lav', CosCat.theme, 'Lavanda', 'Lavender', 22, false, c1: 0xFFa78bfa),
  Cosmetic('th_ocean', CosCat.theme, 'Océano', 'Ocean', 28, false, c1: 0xFF0284C7),
  Cosmetic('th_ruby', CosCat.theme, 'Rubí', 'Ruby', 35, false, c1: 0xFFe11d48),
  Cosmetic('th_emerald', CosCat.theme, 'Esmeralda', 'Emerald', 45, false, c1: 0xFF10b981),
  Cosmetic('th_forest', CosCat.theme, 'Bosque', 'Forest', 55, false, c1: 0xFF16A34A),
  Cosmetic('th_orange', CosCat.theme, 'Mandarina', 'Tangerine', 70, false, c1: 0xFFf97316),
  Cosmetic('th_indigo', CosCat.theme, 'Índigo', 'Indigo', 90, false, c1: 0xFF6366f1),
  Cosmetic('th_sakura', CosCat.theme, 'Sakura', 'Sakura', 110, false, c1: 0xFFF472B6),
  Cosmetic('th_cherry', CosCat.theme, 'Cereza', 'Cherry', 130, false, c1: 0xFFbe185d),
  Cosmetic('th_lemon', CosCat.theme, 'Limón', 'Lemon', 150, false, c1: 0xFFfacc15),
  Cosmetic('th_midnight', CosCat.theme, 'Medianoche', 'Midnight', 170, false, c1: 0xFF4F46E5),
  Cosmetic('th_sky', CosCat.theme, 'Cielo', 'Sky', 200, false, c1: 0xFFea5e9),
  Cosmetic('th_violet', CosCat.theme, 'Violeta', 'Violet', 230, false, c1: 0xFF7c3aed),
  Cosmetic('th_lava', CosCat.theme, 'Lava', 'Lava', 260, false, c1: 0xFFDC2626),
  Cosmetic('th_coffee', CosCat.theme, 'Café', 'Coffee', 320, false, c1: 0xFF92400e),
  Cosmetic('th_mint', CosCat.theme, 'Menta', 'Mint', 390, false, c1: 0xFF2DD4BF),
  Cosmetic('th_bubble', CosCat.theme, 'Chicle', 'Bubblegum', 450, false, c1: 0xFFec4899),
  Cosmetic('th_gold', CosCat.theme, 'Dorado', 'Gold', 540, false, c1: 0xFFEAB308),
  Cosmetic('th_pine', CosCat.theme, 'Pino', 'Pine', 650, false, c1: 0xFF166534),
  Cosmetic('th_neon', CosCat.theme, 'Neón', 'Neon', 780, false, c1: 0xFF84CC16),
  Cosmetic('th_cobalt', CosCat.theme, 'Cobalto', 'Cobalt', 900, false, c1: 0xFF1d4ed8),
  Cosmetic('th_ice', CosCat.theme, 'Hielo', 'Ice', 1100, false, c1: 0xFF38BDF8),
  Cosmetic('th_slate', CosCat.theme, 'Pizarra', 'Slate', 1300, false, c1: 0xFF475569),
  Cosmetic('th_peach', CosCat.theme, 'Durazno', 'Peach', 1600, false, c1: 0xFFfdba74),
  Cosmetic('th_galaxy', CosCat.theme, 'Galaxia', 'Galaxy', 2000, false, c1: 0xFF9333EA),
  Cosmetic('th_orchid', CosCat.theme, 'Orquídea', 'Orchid', 2600, false, c1: 0xFFc026d3),
  Cosmetic('th_bronze', CosCat.theme, 'Bronce', 'Bronze', 3500, false, c1: 0xFFb45309),

  // ---- Transiciones del carrusel (10) · tiempo escuchando ----
  Cosmetic('trn_tilt', CosCat.transition, 'Inclinación 3D', '3D Tilt', 12, true, a: 0),
  Cosmetic('trn_flip', CosCat.transition, 'Volteo Vertical', 'Vertical Flip', 25, true, a: 4),
  Cosmetic('trn_zoom', CosCat.transition, 'Zoom Dinámico', 'Dynamic Zoom', 95, true, a: 1),
  Cosmetic('trn_swing', CosCat.transition, 'Columpio', 'Swing', 160, true, a: 5),
  Cosmetic('trn_spin', CosCat.transition, 'Giro Suave', 'Soft Spin', 360, true, a: 2),
  Cosmetic('trn_bounce', CosCat.transition, 'Rebote', 'Bounce', 500, true, a: 6),
  Cosmetic('trn_stack', CosCat.transition, 'Pila', 'Stack', 750, true, a: 7),
  Cosmetic('trn_cascade', CosCat.transition, 'Cascada', 'Cascade', 1000, true, a: 3),
  Cosmetic('trn_cube', CosCat.transition, 'Cubo 3D', '3D Cube', 1500, true, a: 8),
  Cosmetic('trn_spiral', CosCat.transition, 'Espiral', 'Spiral', 2200, true, a: 9),

  // ---- Títulos de perfil (12) · tiempo en la app ----
  Cosmetic('ttl_1', CosCat.title, 'Primer Acorde', 'First Chord', 2, false, c1: 0xFF94A3B8),
  Cosmetic('ttl_7', CosCat.title, 'Explorador Sonoro', 'Sound Explorer', 15, false, c1: 0xFF38bdf8),
  Cosmetic('ttl_2', CosCat.title, 'Oyente Curioso', 'Curious Listener', 60, false, c1: 0xFF60A5FA),
  Cosmetic('ttl_8', CosCat.title, 'Coleccionista', 'Collector', 120, false, c1: 0xFFf59e0b),
  Cosmetic('ttl_3', CosCat.title, 'Melómano', 'Music Lover', 300, false, c1: 0xFF34D399),
  Cosmetic('ttl_9', CosCat.title, 'Rey del Playlist', 'Playlist King', 600, false, c1: 0xFFec4899),
  Cosmetic('ttl_4', CosCat.title, 'Audiófilo', 'Audiophile', 1200, false, c1: 0xFFFBBF24),
  Cosmetic('ttl_10', CosCat.title, 'Guardián del Ritmo', 'Rhythm Guardian', 2000, false, c1: 0xFF22d3ee),
  Cosmetic('ttl_5', CosCat.title, 'Leyenda del Ritmo', 'Rhythm Legend', 3000, false, c1: 0xFFF472B6),
  Cosmetic('ttl_11', CosCat.title, 'Inmortal del Beat', 'Beat Immortal', 4500, false, c1: 0xFFf87171),
  Cosmetic('ttl_6', CosCat.title, 'Maestro de Play Music', 'Play Music Master', 6000, false, c1: 0xFFA78BFA),
  Cosmetic('ttl_12', CosCat.title, 'Leyenda Eterna', 'Eternal Legend', 9000, false, c1: 0xFFfde047),

  // ---- Tipografías (15) · tiempo en la app ----
  Cosmetic('fnt_pacifico', CosCat.font, 'Pacifico', 'Pacifico', 8, false),
  Cosmetic('fnt_lobster', CosCat.font, 'Lobster', 'Lobster', 30, false),
  Cosmetic('fnt_bebas', CosCat.font, 'Bebas Neue', 'Bebas Neue', 65, false),
  Cosmetic('fnt_marker', CosCat.font, 'Permanent Marker', 'Permanent Marker', 120, false),
  Cosmetic('fnt_righteous', CosCat.font, 'Righteous', 'Righteous', 200, false),
  Cosmetic('fnt_anton', CosCat.font, 'Anton', 'Anton', 320, false),
  Cosmetic('fnt_pixel', CosCat.font, 'Press Start 2P', 'Press Start 2P', 480, false),
  Cosmetic('fnt_monoton', CosCat.font, 'Monoton', 'Monoton', 700, false),
  Cosmetic('fnt_bangers', CosCat.font, 'Bangers', 'Bangers', 1000, false),
  Cosmetic('fnt_audiowide', CosCat.font, 'Audiowide', 'Audiowide', 1400, false),
  Cosmetic('fnt_satisfy', CosCat.font, 'Satisfy', 'Satisfy', 1900, false),
  Cosmetic('fnt_abril', CosCat.font, 'Abril Fatface', 'Abril Fatface', 2500, false),
  Cosmetic('fnt_russo', CosCat.font, 'Russo One', 'Russo One', 3300, false),
  Cosmetic('fnt_shadows', CosCat.font, 'Shadows Into Light', 'Shadows Into Light', 4200, false),
  Cosmetic('fnt_lilita', CosCat.font, 'Lilita One', 'Lilita One', 5500, false),

];

import 'package:material_ui/material_ui.dart';

/// Brand-blue palette — bright [brand] for marketing; calmer blues for UI chrome.
abstract final class DootColors {
  static const Color ink = Color(0xFF1A2438);
  static const Color inkMuted = Color(0xFF4A5568);

  /// Primary UI accent — same family as [brand], toned down for everyday chrome.
  static const Color sea = Color(0xFF2451C7);

  /// Lighter primary for dark surfaces.
  static const Color seaSoft = Color(0xFF7AA2FF);

  /// Full-strength brand blue (onboarding, mark backgrounds).
  static const Color brand = Color(0xFF1962F8);
  static const Color foam = Color(0xFFE8EEFA);
  static const Color sand = Color(0xFFF6F1E8);
  static const Color coral = Color(0xFFC45C4A);
  static const Color moss = Color(0xFF3D7A5A);
  static const Color amber = Color(0xFFC4922A);
  static const Color cloud = Color(0xFFF6F8FC);
  static const Color line = Color(0xFFD4DCEC);

  static const Color darkSurface = Color(0xFF12161E);
  static const Color darkCard = Color(0xFF1C222E);
  static const Color darkInk = Color(0xFFE6EAF0);
}

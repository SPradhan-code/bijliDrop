import 'package:material_ui/material_ui.dart';

/// Material 3 light and dark themes for BijliDrop.
class BijliTheme {
  BijliTheme._();

  static const Color _seed = Color(0xFF006D77);

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: Brightness.light,
      ),
    );
  }

  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: Brightness.dark,
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

export 'package:material_ui/material_ui.dart';

const gaugeSpring = Springs.expressiveDefaultSpatial;
const pageSpring = Springs.expressiveSlowEffects;
const directoryLoader = LoadingIndicator();

OutlinedBorder emblem(bool active) => MaterialShapeBorder(
  shape: active ? MaterialShapes.cookie9Sided : MaterialShapes.square,
);

ThemeData expressiveTheme(ThemeData base) {
  const style = StyleVariant.material3Expressive;
  return base.copyWith(
    filledButtonTheme: const FilledButtonThemeData(variant: style),
    outlinedButtonTheme: const OutlinedButtonThemeData(variant: style),
    textButtonTheme: const TextButtonThemeData(variant: style),
    iconButtonTheme: const IconButtonThemeData(variant: style),
    elevatedButtonTheme: const ElevatedButtonThemeData(variant: style),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      variant: style,
    ),
  );
}

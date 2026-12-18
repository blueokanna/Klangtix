// CPF-Flutter adds TargetPlatform.ohos to its SDK Material implementation.
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

export 'package:flutter/material.dart';
export 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalMaterialLocalizations;

final gaugeSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 380,
  ratio: .8,
);
final pageSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 800,
  ratio: 1,
);
const directoryLoader = CircularProgressIndicator(strokeCap: StrokeCap.round);

OutlinedBorder emblem(bool active) => RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(active ? 28 : 14),
);

ThemeData expressiveTheme(ThemeData base) {
  final shape = WidgetStateProperty.resolveWith<OutlinedBorder>((states) {
    final pressed = states.contains(WidgetState.pressed);
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(pressed ? 12 : 28),
    );
  });
  final button = ButtonStyle(
    animationDuration: const Duration(milliseconds: 180),
    minimumSize: const WidgetStatePropertyAll(Size(64, 48)),
    shape: shape,
  );
  return base.copyWith(
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    iconButtonTheme: IconButtonThemeData(
      style: button.copyWith(
        minimumSize: const WidgetStatePropertyAll(Size.square(48)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(style: button),
  );
}

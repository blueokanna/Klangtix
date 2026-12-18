import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'src/controller.dart';
import 'src/ui/design.dart';
import 'src/ui/shell.dart';
import 'src/ui/translations.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Klangtix',
    ], await rootBundle.loadString('LICENSE'));
    yield LicenseEntryWithLineBreaks([
      'spiritLHLS · node directories',
    ], await rootBundle.loadString('assets/nodes/LICENSE'));
  });
  LicenseRegistry.addLicense(() async* {
    for (final name in [
      'NotoSans',
      'NotoSansArabic',
      'NotoSansSC',
      'NotoSansTC',
      'NotoSansJP',
      'NotoSansKR',
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/$name-OFL.txt'));
    }
  });
  runApp(const Klangtix());
}

class Klangtix extends StatefulWidget {
  const Klangtix({super.key, this.dashboard});
  final Dashboard? dashboard;

  @override
  State<Klangtix> createState() => _KlangtixState();
}

class _KlangtixState extends State<Klangtix> with WidgetsBindingObserver {
  ThemeMode mode = ThemeMode.system;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (locale == null) setState(() {});
  }

  late final Dashboard dashboard = widget.dashboard ?? Dashboard();
  Locale? locale;
  final _themes = <(Brightness, Locale), ThemeData>{};
  ThemeData _theme(Brightness brightness, Locale current) =>
      _themes.putIfAbsent((brightness, current), () {
        final scheme = ColorScheme.fromSeed(
          seedColor: const Color(0xff006d59),
          brightness: brightness,
          dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
        );
        return expressiveTheme(
          ThemeData(
            useMaterial3: true,
            colorScheme: scheme,
            scaffoldBackgroundColor: scheme.surface,
            fontFamily: 'Noto Sans',
            fontFamilyFallback: fontFallback(current),
            bottomSheetTheme: BottomSheetThemeData(
              backgroundColor: scheme.surfaceContainerLow,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
              ),
            ),
            popupMenuTheme: PopupMenuThemeData(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
            inputDecorationTheme: InputDecorationThemeData(
              filled: true,
              fillColor: scheme.surfaceContainerHigh,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(20),
                borderSide: BorderSide(color: scheme.primary, width: 2),
              ),
            ),
            snackBarTheme: SnackBarThemeData(
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        );
      });

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.dashboard == null) dashboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current =
        locale ??
        resolveAppLocale(
          WidgetsBinding.instance.platformDispatcher.locales,
          appLocales,
        );
    return MaterialApp(
      title: 'Klangtix',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light, current),
      darkTheme: _theme(Brightness.dark, current),
      themeMode: mode,
      themeAnimationDuration:
          MediaQuery.maybeDisableAnimationsOf(context) == true
          ? Duration.zero
          : const Duration(milliseconds: 340),
      themeAnimationCurve: Curves.easeOutCubic,
      locale: locale,
      supportedLocales: appLocales,
      localeListResolutionCallback: resolveAppLocale,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: AppShell(
        dashboard: dashboard,
        mode: mode,
        locale: locale,
        onLocale: (value) => setState(() => locale = value),
        onTheme: (value) => setState(() => mode = value),
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:klangtix/src/network/model.dart';
import 'package:klangtix/src/ui/design.dart';
import 'package:klangtix/src/ui/formatting.dart';
import 'package:klangtix/src/ui/i18n_catalog.dart';
import 'package:klangtix/src/ui/labels.dart';
import 'package:klangtix/src/ui/translations.dart';

void main() {
  test('all bilingual UI calls have a catalog entry', () {
    final call = RegExp(r"\bt\(\s*'([^']*)'\s*,\s*'([^']*)'\s*,?\s*\)");
    final interpolation = RegExp(r'\$\{[^}]+\}');
    final keys = <String>{};
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>();
    for (final file in sources) {
      if (!file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      final matches = call.allMatches(source);
      expect(
        matches.length,
        RegExp(r'\bt\((?!String\s)').allMatches(source).length,
        reason: 'Unrecognized translation call in ${file.path}',
      );
      for (final match in matches) {
        final zh = match[1]!;
        final en = match[2]!;
        expect(zh.trim(), isNotEmpty, reason: en);
        expect(
          interpolation.hasMatch(zh),
          interpolation.hasMatch(en),
          reason: en,
        );
        keys.add(en.replaceAll(interpolation, '{value}'));
      }
    }
    expect(keys, isNotEmpty);
    expect(keys.difference(catalog.keys.toSet()), isEmpty);
    expect(simplifiedChinese.keys.toSet().difference(keys), isEmpty);
  });

  test('every catalog language renders both interpolated values', () {
    for (final locale in appLocales) {
      if (locale.scriptCode == 'Hans') continue;
      for (final key in catalog.keys) {
        final value = key.replaceFirst('{value}', '429');
        final text = translate(locale, '', value);
        final reason = '$locale, $key';
        expect(text.trim(), isNotEmpty, reason: reason);
        expect(text, isNot(contains('{value}')), reason: reason);
        if (key.contains('{value}')) {
          expect(text, contains('429'), reason: reason);
          if (locale.languageCode != 'en') {
            expect(text, isNot(value), reason: reason);
          }
        }
      }
    }
    expect(
      translate(
        const Locale('fr', 'CA'),
        '',
        'Up to 1 024 MiB of combined payload',
      ),
      'Jusqu’à 1 024 MiB de données utiles au total',
    );
    expect(translate(const Locale('ja'), '', '4 streams'), '4 ストリーム');
    expect(translate(const Locale('de'), '', 'iperf3'), 'iperf3');
    expect(translate(const Locale('nl'), '', 'Ready'), 'Ready');
  });

  test('Simplified Chinese preserves context and localized payload values', () {
    const cn = Locale('zh', 'CN');
    expect(translate(cn, '清空', 'Clear'), '清空');
    expect(translate(cn, '清除', 'Clear'), '清除');
    expect(translate(cn, '检测链路', 'Check link'), '检测链路');
    expect(translate(cn, '启动服务', 'Start server'), '启动服务器');
    expect(
      translate(const Locale('zh', 'TW'), '启动服务', 'Start server'),
      '啟動伺服器',
    );
    expect(
      translate(cn, '合计 1,024 MiB', 'Up to 1,024 MiB of combined payload'),
      '下载和上传的有效数据合计不超过 1,024 MiB',
    );
  });

  test('German keeps the HTTP status, units and connection counts', () {
    const de = Locale('de', 'AT');
    expect(
      translate(de, '', 'The node rejected the request (HTTP 503).'),
      'Der Testserver hat die Anfrage abgelehnt (HTTP 503).',
    );
    expect(
      translate(de, '', 'Up to 1.024 MiB of combined payload'),
      'Bis zu 1.024 MiB Nutzdaten für Download und Upload zusammen',
    );
    expect(translate(de, '', '4 streams'), '4 parallele Verbindungen');
    expect(translate(de, '', '1 stream'), '1 Verbindung');
  });

  test(
    'locale preferences honor explicit scripts before regional defaults',
    () {
      const hans = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans');
      const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
      for (final region in ['HK', 'TW', 'MO']) {
        final locale = Locale('zh', region);
        expect(resolveAppLocale([locale], appLocales), hant);
        expect(localeName(locale), '繁體中文');
        expect(translate(locale, '下载', 'Download'), '下載');
      }
      for (final locale in const [
        Locale('zh'),
        Locale('zh', 'SG'),
        Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hans',
          countryCode: 'HK',
        ),
      ]) {
        expect(resolveAppLocale([locale], appLocales), hans);
      }
      expect(
        resolveAppLocale(const [Locale('nl'), Locale('pt', 'BR')], appLocales),
        const Locale('pt'),
      );
      expect(resolveAppLocale(null, appLocales), const Locale('en'));
      expect(
        resolveAppLocale(const [Locale('nl')], const [Locale('fr')]),
        const Locale('fr'),
      );
    },
  );

  test('only the active script adds a bundled fallback font', () {
    const families = {
      'zh-Hans': ['Noto Sans SC'],
      'zh-Hant': ['Noto Sans TC'],
      'ja': ['Noto Sans JP'],
      'ko': ['Noto Sans KR'],
      'ar': ['Noto Sans Arabic'],
    };
    for (final locale in appLocales) {
      expect(
        fontFallback(locale),
        families[locale.toLanguageTag()] ?? const <String>[],
        reason: locale.toLanguageTag(),
      );
    }
    expect(fontFallback(const Locale('zh', 'HK')), ['Noto Sans TC']);
    expect(fontFallback(const Locale('zh', 'SG')), ['Noto Sans SC']);
    expect(fontFallback(const Locale('ar', 'EG')), ['Noto Sans Arabic']);
    expect(fontFallback(const Locale('de', 'AT')), isEmpty);
  });

  testWidgets('foreign node names select bundled scripts independently of the UI locale', (tester) async {
    const marker = SizedBox(key: ValueKey('location'));
    await tester.pumpWidget(const MaterialApp(home: marker));
    final context = tester.element(find.byWidget(marker));
    const base = TextStyle(fontSize: 18);
    expect(context.nodeStyle(Node.edge, base: base), same(base));
    for (final (region, city, script) in [
      ('Hong Kong', '香港', 'TC'),
      ('Japan', '东京', 'JP'),
      ('China', '苏州', 'SC'),
      ('South Korea', '서울', 'KR'),
      ('Egypt', 'القاهرة', 'Arabic'),
    ]) {
      final node = Node.parse('speed.example.org', region: region, city: city)!;
      final style = context.nodeStyle(node, base: base)!;
      expect(style.fontFamilyFallback!.first, 'Noto Sans $script');
      expect(style.fontSize, base.fontSize);
    }
  });

  testWidgets('transfer colors follow the active theme seed', (tester) async {
    const sample = SizedBox(key: ValueKey('sample'));
    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: Colors.indigo,
        brightness: brightness,
      );
      await tester.pumpWidget(
        Theme(
          data: ThemeData(colorScheme: scheme),
          child: sample,
        ),
      );
      final context = tester.element(find.byWidget(sample));
      expect(context.downColor, scheme.primary);
      expect(context.upColor, scheme.tertiary);
    }
  });

  testWidgets('Arabic labels keep HTTP status and payload in LTR runs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        supportedLocales: appLocales,
        localeListResolutionCallback: resolveAppLocale,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        locale: const Locale('ar', 'EG'),
        home: Builder(
          builder: (context) => Text(
            context.describe(const MeasurementException(Failure.rejected, 503)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final message = find.text('رفضت العقدة الطلب (\u2066HTTP 503\u2069).');
    expect(message, findsOneWidget);
    final context = tester.element(message);
    expect(Directionality.of(context), TextDirection.rtl);
    expect(
      context.t('', 'Up to ١٠٢٤ MiB of combined payload'),
      contains('\u2066١٠٢٤ MiB\u2069'),
    );
  });
}

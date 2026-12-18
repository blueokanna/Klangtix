import 'design.dart';
import 'i18n_catalog.dart';

const List<Locale> appLocales = [
  Locale('en'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  Locale('ja'),
  Locale('ko'),
  Locale('fr'),
  Locale('de'),
  Locale('es'),
  Locale('pt'),
  Locale('ru'),
  Locale('ar'),
  Locale('it'),
];

String _language(Locale locale) {
  if (locale.languageCode != 'zh') return locale.languageCode;
  return switch (locale.scriptCode) {
    'Hans' => 'zh-Hans',
    'Hant' => 'zh-Hant',
    _ => switch (locale.countryCode) {
      'TW' || 'HK' || 'MO' => 'zh-Hant',
      _ => 'zh-Hans',
    },
  };
}

Locale resolveAppLocale(List<Locale>? preferred, Iterable<Locale> supported) {
  for (final locale in preferred ?? const <Locale>[]) {
    final language = _language(locale);
    Locale? scriptMatch;
    Locale? languageMatch;
    for (final candidate in supported) {
      if (candidate == locale) return candidate;
      if (candidate.languageCode != locale.languageCode) continue;
      if (_language(candidate) == language) scriptMatch ??= candidate;
      languageMatch ??= candidate;
    }
    if (scriptMatch != null) return scriptMatch;
    if (languageMatch != null) return languageMatch;
  }
  return supported.firstWhere(
    (locale) => locale.languageCode == 'en',
    orElse: () => supported.firstOrNull ?? const Locale('en'),
  );
}

String localeName(Locale locale) => switch (_language(locale)) {
  'en' => 'English',
  'zh-Hans' => '简体中文',
  'zh-Hant' => '繁體中文',
  'ja' => '日本語',
  'ko' => '한국어',
  'fr' => 'Français',
  'de' => 'Deutsch',
  'es' => 'Español',
  'pt' => 'Português',
  'ru' => 'Русский',
  'ar' => 'العربية',
  'it' => 'Italiano',
  _ => locale.toLanguageTag(),
};

List<String> fontFallback(Locale locale) {
  final first = switch (_language(locale)) {
    'zh-Hans' => 'Noto Sans SC',
    'zh-Hant' => 'Noto Sans TC',
    'ja' => 'Noto Sans JP',
    'ko' => 'Noto Sans KR',
    'ar' => 'Noto Sans Arabic',
    _ => 'Noto Sans',
  };
  return <String>{
    first,
    'Noto Sans',
    'Noto Sans Arabic',
    'Noto Sans SC',
    'Noto Sans TC',
    'Noto Sans JP',
    'Noto Sans KR',
  }.toList(growable: false);
}

// Callers interpolate these values before invoking t. Match the complete English
// sentence so unrelated numbers, such as stream counts, stay literal keys.
final _parameters = {
  for (final key in [payloadMessage, rejectionMessage])
    RegExp('^${key.split('{value}').map(RegExp.escape).join('(.+)')}\$'): key,
};

String translate(Locale locale, String zh, String en) {
  final language = _language(locale);
  if (language == 'zh-Hans') return zh;
  if (language == 'en') return en;

  var entry = catalog[en];
  String? value;
  if (entry == null) {
    for (final pattern in _parameters.entries) {
      final match = pattern.key.firstMatch(en);
      if (match == null) continue;
      entry = catalog[pattern.value];
      value = match[1];
      break;
    }
  }
  if (entry == null) return language == 'zh-Hant' ? zh : en;
  final text = entry.inLanguage(language) ?? en;
  return value == null ? text : text.replaceFirst('{value}', value);
}

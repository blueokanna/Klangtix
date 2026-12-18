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

List<String> fontFallback(Locale locale) => switch (_language(locale)) {
  'zh-Hans' => const ['Noto Sans SC'],
  'zh-Hant' => const ['Noto Sans TC'],
  'ja' => const ['Noto Sans JP'],
  'ko' => const ['Noto Sans KR'],
  'ar' => const ['Noto Sans Arabic'],
  _ => const [],
};

// Callers interpolate these values before invoking t. Match the complete English
// sentence so unrelated numbers, such as stream counts, stay literal keys.
final _parameters = {
  for (final key in [payloadMessage, rejectionMessage])
    RegExp('^${key.split('{value}').map(RegExp.escape).join('(.+)')}\$'): key,
};

String translate(Locale locale, String zh, String en) {
  final language = _language(locale);
  if (language == 'en') return en;

  String? lookup(String key) => language == 'zh-Hans'
      ? simplifiedChinese[key]
      : catalog[key]?.inLanguage(language);

  final text = lookup(en);
  if (text != null) return text;
  for (final pattern in _parameters.entries) {
    final match = pattern.key.firstMatch(en);
    if (match == null) continue;
    final template = lookup(pattern.value);
    if (template != null) return template.replaceFirst('{value}', match[1]!);
    break;
  }
  return locale.languageCode == 'zh' ? zh : en;
}

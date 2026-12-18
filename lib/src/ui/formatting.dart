import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../network/model.dart';
import 'design.dart';
import 'translations.dart';

final _han = RegExp(r'[\u3400-\u9fff]');
final _kana = RegExp(r'[\u3040-\u30ff]');
final _hangul = RegExp(r'[\uac00-\ud7af]');
final _arabic = RegExp(r'[\u0600-\u06ff]');

final _formats = <(String, int), NumberFormat>{};

final _localizedDigits = RegExp(r'[٠-٩۰-۹０-９．]');

// Keep offsets unchanged and leave active IME composition intact.
final networkDigits = TextInputFormatter.withFunction((_, value) {
  if (!value.composing.isCollapsed || !_localizedDigits.hasMatch(value.text)) return value;
  final text = value.text.replaceAllMapped(_localizedDigits, (match) {
    final code = match[0]!.codeUnitAt(0);
    if (code == 0xff0e) return '.';
    return String.fromCharCode(0x30 + (code & 0xf));
  });
  return value.copyWith(text: text);
});

extension ReadingFormat on BuildContext {
  TextStyle? nodeStyle(Node node, {TextStyle? base}) {
    final text = '${node.name} ${node.region}';
    final han = _han.hasMatch(text);
    final kana = _kana.hasMatch(text);
    final hangul = _hangul.hasMatch(text);
    final arabic = _arabic.hasMatch(text);
    if (!han && !kana && !hangul && !arabic) return base;
    final locale = Localizations.localeOf(this);
    final families = {
      if (kana || han && node.region == 'Japan') 'Noto Sans JP',
      if (hangul) 'Noto Sans KR',
      if (han) ...[
        if (node.source == Source.mainland) 'Noto Sans SC',
        if (const {'Taiwan', 'Hong Kong', 'Macao'}.contains(node.region)) 'Noto Sans TC',
        ...fontFallback(locale),
        'Noto Sans SC',
      ],
      if (arabic) 'Noto Sans Arabic',
    };
    return (base ?? const TextStyle()).copyWith(fontFamilyFallback: families.toList());
  }

  String metric(double? value, {int? digits}) {
    if (value == null) return '—';
    final locale = Localizations.localeOf(this).languageCode;
    final precision =
        digits ??
        (value >= 1000
            ? 0
            : value < 10
            ? 2
            : 1);
    final format = _formats.putIfAbsent(
      (locale, precision),
      () => NumberFormat.decimalPattern(locale)
        ..turnOffGrouping()
        ..minimumFractionDigits = precision
        ..maximumFractionDigits = precision,
    );
    return format.format(value);
  }

  String integer(int value) => metric(value.toDouble(), digits: 0);
  String dataSize(int bytes) => '${metric(bytes / 1048576, digits: 1)} MiB';
  String localTime(DateTime date) {
    final local = date.toLocal();
    final material = MaterialLocalizations.of(this);
    return '${material.formatShortDate(local)} · ${material.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(this))}';
  }
}

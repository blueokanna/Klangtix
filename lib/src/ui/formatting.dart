import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'design.dart';

final _formats = <(String, int), NumberFormat>{};

// Keep offsets unchanged and leave active IME composition intact.
final networkDigits = TextInputFormatter.withFunction((_, value) {
  if (!value.composing.isCollapsed) return value;
  final text = value.text.replaceAllMapped(RegExp(r'[٠-٩۰-۹０-９．]'), (match) {
    final code = match[0]!.codeUnitAt(0);
    if (code == 0xff0e) return '.';
    return String.fromCharCode(0x30 + (code & 0xf));
  });
  return value.copyWith(text: text);
});

extension ReadingFormat on BuildContext {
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

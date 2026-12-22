/// The account export's two rule sets (OPH-506, ADR-0076): a CSV a spreadsheet
/// opens without running it, and file names every platform accepts.
library;

import 'dart:convert';

import '../../../core/fold.dart';

final _formulaStart = RegExp(r'^[=+\-@\t\r]');
final _needsQuotes = RegExp('[",\r\n]');

/// One RFC 4180 record. A cell a spreadsheet would read as a formula gets an
/// apostrophe in front, the way Excel itself marks text.
String csvRow(Iterable<String> cells) {
  final row = cells.map((cell) {
    final safe = _formulaStart.hasMatch(cell) ? "'$cell" : cell;
    return _needsQuotes.hasMatch(safe)
        ? '"${safe.replaceAll('"', '""')}"'
        : safe;
  });
  return '${row.join(',')}\r\n';
}

/// What a name must not hold: Windows' own list, control characters, and the
/// marks that flip the direction a name is read in.
final _forbidden = RegExp(
  r'[\\/:*?"<>|\u0000-\u001F\u007F-\u009F\u200E\u200F\u202A-\u202E\u2066-\u2069]',
);
final _edges = RegExp(r'^[. ]+|[. ]+$');

/// Device names: Windows refuses them with any ending behind them too.
final _reserved = RegExp(
  r'^(con|prn|aux|nul|conin\$|conout\$|(com|lpt)[0-9¹²³]) *(\.|$)',
  caseSensitive: false,
);

/// Hands out file names for ONE folder: safe on Windows, and unique on a file
/// system that ignores case.
class ExportNames {
  final _taken = <String>{};
  final _next = <String, int>{};

  /// A name's longest part before its ending, in UTF-8 bytes. File systems
  /// stop at 255 bytes, and Windows at 260 characters for the whole path.
  static const _maxBytes = 120;

  /// A name for [raw] nobody in this folder has yet, ending in [extension].
  String take(String raw, {String extension = '', String fallback = 'file'}) {
    var base = _clip(
      raw
          .replaceAll(_forbidden, ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .replaceAll(_edges, ''),
    ).replaceAll(_edges, '');
    if (base.isEmpty) base = fallback;
    if (_reserved.hasMatch(base)) base = '_$base';

    // The search fold, because it also settles the dotted and dotless i. It
    // drops accents too, so "ders" and "derş" are numbered: harmless, where
    // two notes in one file would not be.
    final key = foldSearchText('$base$extension');
    if (_taken.add(key)) return '$base$extension';
    var n = _next[key] ?? 2;
    while (!_taken.add(foldSearchText('$base ($n)$extension'))) {
      n++;
    }
    _next[key] = n + 1;
    return '$base ($n)$extension';
  }

  static String _clip(String name) {
    final out = StringBuffer();
    var bytes = 0;
    for (final rune in name.runes) {
      final char = String.fromCharCode(rune);
      bytes += utf8.encode(char).length;
      if (bytes > _maxBytes) break;
      out.write(char);
    }
    return out.toString();
  }
}

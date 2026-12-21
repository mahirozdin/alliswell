import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:alliswell/src/features/export/data/export_files.dart';

/// OPH-506 — the two rule sets of the export's files: a CSV a spreadsheet
/// opens without running it, and names every file system accepts.
void main() {
  group('csvRow', () {
    test('plain cells are joined with commas and end in CRLF', () {
      expect(csvRow(['a', '', 'ışık']), 'a,,ışık\r\n');
    });

    test('comma, quote and line breaks are quoted (RFC 4180)', () {
      expect(
        csvRow(['a,b', 'say "hi"', 'one\ntwo', 'x\r\ny']),
        '"a,b","say ""hi""","one\ntwo","x\r\ny"\r\n',
      );
    });

    test('a cell a spreadsheet would run is neutralised', () {
      expect(
        csvRow(['=1+1', '+90', '-5', '@SUM(A1)', '\tx']),
        "'=1+1,'+90,'-5,'@SUM(A1),'\tx\r\n",
      );
      expect(csvRow(['\rx']), "\"'\rx\"\r\n");
      expect(csvRow(['=HYPERLINK("a,b")']), "\"'=HYPERLINK(\"\"a,b\"\")\"\r\n");
    });

    test('the same characters inside a cell are left alone', () {
      expect(csvRow(['a=b', 'x-y', 'me@a.b']), 'a=b,x-y,me@a.b\r\n');
    });
  });

  group('ExportNames', () {
    String one(String raw) => ExportNames().take(raw, extension: '.md');

    test('Turkish letters stay', () {
      expect(one('Çığ İçin Şöyle Üğüt'), 'Çığ İçin Şöyle Üğüt.md');
    });

    test('characters Windows refuses become spaces', () {
      expect(one(r'a/b\c:d*e?f"g<h>i|j'), 'a b c d e f g h i j.md');
      expect(one('line\nbreak\ttab\u0000nul'), 'line break tab nul.md');
    });

    test('a name can neither climb out of its folder nor hide', () {
      expect(one('../../etc/passwd'), 'etc passwd.md');
      expect(one('.env'), 'env.md');
    });

    test('trailing dots and spaces go — Windows drops them silently', () {
      expect(ExportNames().take('Ev... '), 'Ev');
    });

    test('names Windows reserves are changed, with or without an ending', () {
      for (final name in ['CON', 'nul', 'Com1', 'LPT9', 'aux.txt', 'COM¹']) {
        expect(one(name), '_$name.md');
      }
      expect(one('Console'), 'Console.md');
    });

    test('an empty or unusable title gets the fallback', () {
      for (final raw in ['', '   ', '???', '...']) {
        expect(
          ExportNames().take(raw, extension: '.md', fallback: 'note'),
          'note.md',
        );
      }
    });

    test(
      'names are unique without case, the dotted and dotless i included',
      () {
        final names = ExportNames();
        expect(
          [
            for (final raw in ['Plan', 'plan', 'PLAN', 'ISI', 'ısı', 'İsi'])
              names.take(raw, extension: '.md'),
          ],
          [
            'Plan.md',
            'plan (2).md',
            'PLAN (3).md',
            'ISI.md',
            'ısı (2).md',
            'İsi (3).md',
          ],
        );
      },
    );

    test('a numbered name does not run into one that is already there', () {
      final names = ExportNames()..take('a (2)');
      expect(names.take('a'), 'a');
      expect(names.take('A'), 'A (3)');
    });

    test('a long title is cut by bytes, never inside a character', () {
      final name = one('😀' * 200);
      expect(utf8.encode(name).length, lessThanOrEqualTo(130));
      expect(name, matches(RegExp(r'^(?:😀)+\.md$', unicode: true)));
    });
  });
}

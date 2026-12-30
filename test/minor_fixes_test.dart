import 'dart:io';

import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  const parser = TokenParser();

  test('a 1 in a 0..255 rgb map is 1, not full intensity', () {
    expect(ColorValueParser.parse({'r': 0, 'g': 1, 'b': 128}), 0xFF000180);
    expect(ColorValueParser.parse({'r': 1, 'g': 1, 'b': 1}), 0xFFFFFFFF);
    expect(ColorValueParser.parse({'r': 0.5, 'g': 0, 'b': 1}), 0xFF8000FF);
    expect(
      ColorValueParser.parse({'r': 1.0000001, 'g': 0.5, 'b': 0}),
      0xFFFF8000,
    );
  });

  test('non-finite channels are not colours', () {
    for (final bad in ['NaN', 'Infinity', double.infinity]) {
      expect(ColorValueParser.parse({'r': bad, 'g': 0, 'b': 0}), isNull);
    }
    expect(ColorValueParser.parse('rgb(${'9' * 400}, 0, 0)'), isNull);
  });

  test('non-finite numbers are reported, never emitted', () {
    final tokens = parser.parseJson('''
{"s": {
  "a": {"\$type": "dimension", "\$value": 1e999},
  "b": {"\$type": "opacity", "\$value": "NaN"},
  "c": {"\$type": "fontWeight", "\$value": "#fff"},
  "d": {"\$type": "typography", "\$value": {"fontWeight": 1e999}},
  "e": {"\$type": "gradient", "\$value": {"angle": "Infinity",
        "stops": [{"color": "#000"}, {"color": "#fff"}]}},
  "f": {"\$type": "duration", "\$value": 1e999}
}}''');

    expect(tokens.tokenCount, 0);
    expect(tokens.issues, hasLength(5));
  });

  test('a newline in a name cannot break out of a comment', () {
    final tokens = parser.parseJson(
      '{"c\\nint x;": {"\$type": "color", "a": "#fff"}}',
    );
    for (final TokenEmitter emitter in const [
      DartColorsEmitter(),
      ThemeExtensionEmitter(),
      DartConstantsEmitter(),
    ]) {
      expect(emitter.emit(tokens), isNot(contains('\nint x;')));
    }
  });

  test('members every object has are renamed', () {
    final tokens = parser
        .parseJson(
      '{"hash": {"code": "#000"}, "copy": {"with": "#111"}, '
      '"high": {"contrast": "#222"}}',
    )
        .withThemes({'high contrast': parser.parseJson('{}')});

    expect(
      const DartColorsEmitter().emit(tokens),
      contains('Color hashCode2 ='),
    );
    final theme = const ThemeExtensionEmitter().emit(tokens);
    expect(theme, contains('final Color hashCode2;'));
    expect(theme, contains('final Color copyWith2;'));
    expect(theme, contains('final Color highContrast2;'));
    expect(theme, contains('AppColorsTheme highContrast ='));
  });

  test('a CRLF config keeps its comments out of the values', () {
    expect(
      parseConfig('input: a # c\r\nexclude:\r\n  - b # d\r\n'),
      {
        'input': 'a',
        'exclude': ['b'],
      },
    );
  });

  test('doubling expressions are evaluated once each', () {
    final scale = {
      r'$type': 'dimension',
      't0': 1,
      't1': 1,
      for (var i = 2; i < 32; i++) 't$i': '{s.t${i - 1}} + {s.t${i - 2}}',
    };

    final tokens = parser.parseMap({'s': scale});

    expect(tokens.spacings.last.value, 2178309);
  });

  test('loads more files than may be open at once', () async {
    final dir = Directory.systemTemp.createTempSync('figma_many');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (var i = 0; i < 1500; i++) {
      File(p.join(dir.path, '$i.json'))
          .writeAsStringSync('{"c": {"a$i": "#fff"}}');
    }

    expect((await TokenConverter().load(dir.path)).colorCount, 1500);
  });
}

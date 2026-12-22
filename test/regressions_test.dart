import 'dart:io';

import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../bin/figma_tokens_gen.dart' show touchesTokens;

void main() {
  late Directory sandbox;

  setUp(() => sandbox = Directory.systemTemp.createTempSync('figma_reg'));
  tearDown(() => sandbox.deleteSync(recursive: true));

  String write(String name, String contents) {
    final file = File(p.join(sandbox.path, name))
      ..createSync(recursive: true)
      ..writeAsStringSync(contents);
    return file.path;
  }

  test('a warning only a theme raises is reported', () async {
    final base = write('base/a.json', r'{"c": {"a": {"$value": "#FFFFFF"}}}');
    final dark = write('dark/a.json', r'{"c": {"a": {"$value": "{c.nope}"}}}');

    final result = await TokenConverter().convert(
      inputPath: base,
      outputPath: p.join(sandbox.path, 'out'),
      themePaths: {'dark': dark},
    );

    expect(result.warnings, hasLength(1));
    expect(result.warnings.single, startsWith('[dark] '));
  });

  test('a theme override without a type keeps the type it overrides', () {
    final tokens = const TokenParser().parseThemes(
      [
        {
          'space': {
            'm': {r'$type': 'dimension', r'$value': '8px'},
            'l': {'type': 'spacing', 'value': '16px'},
          },
        },
      ],
      {
        'dense': [
          {
            'space': {
              'm': {r'$value': '4px'},
              'l': {'value': '12px'},
            },
          },
        ],
      },
    );

    expect(tokens.themes['dense']!.spacings.map((t) => t.value), [4, 12]);
  });

  test('an alias to a name containing a dot resolves', () {
    final tokens = const TokenParser().parseJson(r'''
      {"space": {"$type": "dimension",
        "0": {"$value": "0px"},
        "0.5": {"$value": "2px"},
        "half": {"$value": "{space.0.5}"}}}
    ''');

    expect(tokens.warnings, isEmpty);
    expect(tokens.spacings.last.value, 2);
  });

  test('--check sees a change inside a string literal', () async {
    final base = write('base/a.json', r'{"c": {"ab": {"$value": "#FFFFFF"}}}');
    final out = p.join(sandbox.path, 'out');
    final converter = TokenConverter();
    final first = await converter.convert(inputPath: base, outputPath: out);
    final file = File(first.outputFile);
    file.writeAsStringSync(
      file.readAsStringSync().replaceAll("'ab'", "'a, b'"),
    );

    final checked = await converter.convert(
      inputPath: base,
      outputPath: out,
      checkOnly: true,
    );

    expect(checked.isStale, isTrue);
  });

  test('a temp file renamed onto a token file is a token change', () {
    expect(touchesTokens('tokens/.a.tmp', 'tokens/a.json'), isTrue);
    expect(touchesTokens('tokens/a.JSON', null), isTrue);
    expect(touchesTokens('tokens/a.tmp', null), isFalse);
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

TokenSet parse(String json) => const TokenParser().parseJson(json);

void main() {
  const base = r'''
    {"color": {
       "primary": {"$value": "#336699"},
       "on-primary": {"$value": "#FFFFFF"}},
     "space": {"$type": "dimension", "m": {"$value": "8px"}},
     "type": {"body": {"$type": "typography",
       "$value": {"fontFamily": "Inter", "fontSize": "14px"}}},
     "shadow": {"low": {"$type": "shadow",
       "$value": {"x": 0, "y": 1, "blur": 2, "color": "#00000080"}}},
     "motion": {"fast": {"$type": "duration", "$value": "150ms"}}}
  ''';

  TokenSet themed() => const TokenParser().parseThemes(
        [jsonDecode(base) as Map<String, Object?>],
        {
          'dark': [
            {
              'color': {
                'primary': {r'$value': '#000000'},
              },
            },
          ],
        },
      );

  test('CSS: variables on :root, a theme holds only what differs', () {
    final css = const CssVariablesEmitter().emit(themed());

    expect(css, contains('  --color-primary: #336699;\n'));
    expect(css, contains('  --space-m: 8px;\n'));
    expect(css, contains('  --type-body-font-family: "Inter";\n'));
    expect(css, contains('  --type-body-font-size: 14px;\n'));
    expect(css, contains('  --shadow-low: 0px 1px 2px 0px #00000080;\n'));
    expect(css, contains('  --motion-fast: 150ms;\n'));
    expect(
      css,
      contains('[data-theme="dark"] {\n  --color-primary: #000000;\n}'),
    );
  });

  test('JSON manifest lists resolved values per theme', () {
    final json = jsonDecode(const JsonManifestEmitter().emit(themed())) as Map;

    expect((json['tokens'] as List).first, {
      'name': 'color/primary',
      'type': 'color',
      'value': '#336699',
    });
    final dark = (json['themes'] as Map)['dark'] as List;
    expect((dark.first as Map)['value'], '#000000');
  });

  test('config: scalars, lists, maps and comments', () {
    final config = parseConfig('''
# a comment
input: tokens   # trailing
class-name: "Brand # not a comment"
include: [color, space]
exclude:
  - motion
theme:
  dark: tokens/dark
''');

    expect(config, {
      'input': 'tokens',
      'class-name': 'Brand # not a comment',
      'include': ['color', 'space'],
      'exclude': ['motion'],
      'theme': {'dark': 'tokens/dark'},
    });
  });

  test('config: what it does not understand is an error', () {
    for (final source in ['a: {b: 1}', '  a: 1', 'just text', 'a: 1\na: 2']) {
      expect(() => parseConfig(source), throwsFormatException, reason: source);
    }
  });

  test('include and exclude filter every kind and theme', () {
    final only = themed().filterCategories(include: {'Color', 'space'});
    final without = themed().filterCategories(exclude: {'color'});

    expect(only.categories.single.name, 'color');
    expect(only.spacings, hasLength(1));
    expect(only.shadows, isEmpty);
    expect(only.themes['dark']!.typographies, isEmpty);
    expect(without.categories, isEmpty);
    expect(without.themes['dark']!.categories, isEmpty);
    expect(without.durations, hasLength(1));
  });

  test('a filtered-out category does not report its issues', () {
    final tokens = parse(r'{"a": {"x": {"$value": "{no.such}"}}}');

    expect(tokens.filterCategories(exclude: {'a'}).warnings, isEmpty);
    expect(tokens.filterCategories(include: {'a'}).warnings, hasLength(1));
  });

  test('radial and sweep gradients become their Flutter classes', () {
    const stops = '[{"color": "#000000"}, {"color": "#FFFFFF"}]';
    final tokens = parse('''
      {"g": {
        "r": {"\$type": "radialGradient", "\$value": $stops},
        "s": {"\$type": "gradient",
              "\$value": {"type": "conic", "angle": 90, "stops": $stops}}}}
    ''');

    expect(tokens.gradients.map((g) => g.kind), [
      GradientKind.radial,
      GradientKind.sweep,
    ]);
    final dart = const ThemeExtensionEmitter().emit(tokens);
    expect(dart, contains('final RadialGradient gR;'));
    expect(dart, contains('SweepGradient(transform: GradientRotation(0.0)'));
    expect(dart, contains('SweepGradient.lerp(gS, other.gS, t)!'));
    final css = const CssVariablesEmitter().emit(tokens);
    expect(css, contains('radial-gradient(circle, #000000 0%, #FFFFFF 100%)'));
    expect(css, contains('conic-gradient(from 90deg,'));
  });

  group('colour modifiers', () {
    String token(String modify, [String value = '#804020']) =>
        '{"\$value": "$value", "\$extensions": '
        '{"studio.tokens": {"modify": $modify}}}';

    int color(String modify) => const TokenParser(applyColorModifiers: true)
        .parseJson('{"c": {"a": ${token(modify)}}}')
        .categories
        .single
        .tokens
        .single
        .argb;

    test('follow the Tokens Studio formulas', () {
      expect(color('{"type": "lighten", "value": "0.5"}'), 0xFFC0A090);
      expect(color('{"type": "darken", "value": 0.5}'), 0xFF402010);
      expect(
        color('{"type": "mix", "value": 0.5, "color": "#000000"}'),
        0xFF402010,
      );
      expect(color('{"type": "alpha", "value": 0.5}'), 0x80804020);
      expect(
        color('{"type": "darken", "value": 0.5, "space": "hsl"}'),
        0xFF402010,
      );
    });

    test('are ignored unless asked for', () {
      final tokens = parse(
        '{"c": {"a": ${token('{"type": "darken", "value": 1}')}}}',
      );

      expect(tokens.categories.single.tokens.single.argb, 0xFF804020);
    });

    test('an unsupported one is reported and the token skipped', () {
      final tokens = const TokenParser(applyColorModifiers: true).parseJson(
        '{"c": {"a": ${token('{"type": "darken", "value": 1, '
            '"space": "lch"}')}}}',
      );

      expect(tokens.categories, isEmpty);
      expect(tokens.warnings.single, contains('lch'));
    });
  });

  group('math expressions', () {
    test('resolve references, units and precedence', () {
      final tokens = parse(r'''
        {"s": {"$type": "dimension",
          "base": {"$value": "4px"},
          "double": {"$value": "{s.base} * 2"},
          "mix": {"$value": "({s.double} + 1rem) / 2 - -1"},
          "via": {"$value": "{s.double}"}}}
      ''');

      expect(tokens.warnings, isEmpty);
      expect(tokens.spacings.map((t) => t.value), [4, 8, 13, 8]);
    });

    test('work inside composite values', () {
      final tokens = parse(r'''
        {"s": {"base": {"$type": "dimension", "$value": "4px"}},
         "t": {"body": {"$type": "typography",
           "$value": {"fontSize": "{s.base} * 4", "fontFamily": "A-B"}}}}
      ''');

      expect(tokens.typographies.single.fontSize, 16);
      expect(tokens.typographies.single.fontFamily, 'A-B');
    });

    test('a broken one is reported', () {
      for (final value in [
        '1 / 0',
        '4px 8px',
        '{s.x} +',
        '{s.a} * 2',
        '2 * {s.nope}',
      ]) {
        final tokens = parse(
          '{"s": {"\$type": "dimension", "a": {"\$value": "$value"}}}',
        );

        expect(tokens.spacings, isEmpty, reason: value);
        expect(tokens.warnings, isNotEmpty, reason: value);
      }
    });
  });

  test('Material: named roles, a scheme and ThemeData per theme', () {
    final dart = const MaterialThemeEmitter().emit(themed());

    expect(dart, contains('static final ColorScheme figmaScheme'));
    expect(dart, contains('onPrimary: const Color(0xFFFFFFFF),'));
    expect(dart, contains('brightness: Brightness.dark,'));
    expect(
      dart,
      contains(
        'static final ThemeData dark = ThemeData(colorScheme: darkScheme);',
      ),
    );
    expect(
      () => const MaterialThemeEmitter().emit(const TokenSet([])),
      throwsA(isA<TokenParseException>()),
    );
  });

  test('WCAG contrast: ratios, onX pairs, explicit pairs', () {
    expect(contrastRatio(0xFF000000, 0xFFFFFFFF), closeTo(21, 0.001));
    expect(contrastRatio(0x00000000, 0xFFFFFFFF), 1);

    final automatic = checkContrast(themed());
    expect(automatic, hasLength(2));
    expect(automatic.every((r) => r.passes), isTrue);

    final explicit = checkContrast(
      themed(),
      pairs: [('color.primary', 'color/primary')],
    );
    expect(explicit.first.passes, isFalse);
    expect(explicit.last.theme, 'dark');
    expect(
      () => checkContrast(themed(), pairs: [('nope', 'color/primary')]),
      throwsFormatException,
    );
  });

  test('diff: added, removed and changed tokens', () {
    final before = parse(r'''
      {"c": {"same": {"$value": "#000"}, "old": {"$value": "#111"},
             "edit": {"$value": "#222"}}}
    ''');
    final after = parse(r'''
      {"c": {"same": {"$value": "#000"}, "new": {"$value": "#333"},
             "edit": {"$value": "#444"}}}
    ''');

    final diff = TokenDiff.between(before, after);

    expect(diff.added.single.name, 'c/new');
    expect(diff.removed.single.name, 'c/old');
    expect(diff.changed.single.after, '#444444');
    expect(diff.toText(), contains('~ c/edit (color): #222222 -> #444444'));
    expect((diff.toJson()['added']! as List), hasLength(1));
    expect(TokenDiff.between(before, before).isEmpty, isTrue);
  });

  group('CLI', () {
    late Directory sandbox;

    setUp(() => sandbox = Directory.systemTemp.createTempSync('figma_feat'));
    tearDown(() => sandbox.deleteSync(recursive: true));

    String path(String name) => p.join(sandbox.path, name);
    void write(String name, String contents) => File(path(name))
      ..createSync(recursive: true)
      ..writeAsStringSync(contents);

    final script = p.absolute('bin/figma_tokens_gen.dart');
    final packages = p.absolute('.dart_tool/package_config.json');
    Future<ProcessResult> run(List<String> args) => Process.run(
          Platform.resolvedExecutable,
          ['--packages=$packages', script, ...args],
          workingDirectory: sandbox.path,
          environment: {'NO_COLOR': '1'},
        );

    test('reads figma_tokens_gen.yaml; the command line wins', () async {
      write('t/a.json', base);
      write(
        'figma_tokens_gen.yaml',
        'input: t\noutput: out\nemitter: css\nexclude: [motion]\n'
            'file-name: from-config.css\n',
      );

      final result = await run(['--file-name', 'x.css']);

      expect(result.exitCode, 0, reason: '${result.stderr}');
      final css = File(path('out/x.css')).readAsStringSync();
      expect(css, isNot(contains('--motion-fast')));
      expect((await run(['--file-name', 'x.css', '--check'])).exitCode, 0);
    });

    test('rejects an unknown config key', () async {
      write('t/a.json', base);
      write('c.yaml', 'inptu: t\n');

      final result = await run(['--config', 'c.yaml']);

      expect(result.exitCode, 64);
      expect('${result.stderr}', contains('inptu'));
    });

    test('--contrast fails --strict, --diff prints the changes', () async {
      write('old/a.json', r'{"c": {"x": {"$value": "#FFFFFF"}}}');
      write(
        'new/a.json',
        r'{"c": {"x": {"$value": "#FFFFFF"}, "on-x": {"$value": "#EEEEEE"}}}',
      );

      final result = await run([
        '-i', 'new', '-o', 'out', '-q', //
        '--contrast', '--strict', '--diff', 'old',
      ]);

      expect(result.exitCode, 1);
      expect('${result.stderr}', contains('below 4.5:1'));
      expect('${result.stdout}', contains('+ c/on-x (color): #EEEEEE'));
    });
  });
}

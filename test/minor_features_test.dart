import 'dart:convert';
import 'dart:io';

import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

const _json = r'''
{
  "blue": {"100": "#BBDEFB", "500": "#2196F3"},
  "color": {"red": {"500": "#F44336"}, "grey": {"100": "#F5F5F5"}},
  "space": {"$type": "dimension", "2xl": "32px"},
  "type": {"$type": "typography",
    "body": {"$value": {"fontFamily": "Inter", "fontSize": "14px",
      "fontWeight": 500, "lineHeight": 1.5}}},
  "fx": {"$type": "shadow",
    "low": {"$value": {"x": 0, "y": 1, "blur": 2, "color": "#00000040"}}},
  "gradient": {"$type": "gradient",
    "hero": {"$value": [{"color": "#000"}, {"color": "#fff"}]},
    "side": {"$value": {"angle": 90,
      "stops": [{"color": "#000"}, {"color": "#fff"}]}}},
  "line": {"$type": "border", "thin": {"$value": {"color": "#ccc"}}},
  "motion": {
    "fast": {"$type": "duration", "$value": "150ms"},
    "ease": {"$type": "cubicBezier", "$value": [0.4, 0, 0.2, 1]}},
  "fade": {"$type": "opacity", "disabled": "38%"}
}
''';

void main() {
  const parser = TokenParser();
  final dark = parser.parseJson('{"blue": {"500": "#000000"}}');
  final tokens = parser.parseJson(_json).withThemes({'dark': dark});

  test('DartConstantsEmitter declares every kind, a class per theme', () {
    final source = const DartConstantsEmitter().emit(tokens);

    expect(source, contains('abstract final class AppTokens {'));
    expect(source, contains('abstract final class AppTokensDark {'));
    expect(source, contains('static const double space2xl = 32.0;'));
    expect(source, contains('static const Duration motionFast ='));
    expect(source, contains('static const TextStyle typeBody = TextStyle('));
    expect(source, contains('static const Color blue500 = Color(0xFF000000);'));
  });

  test('emitSwatches declares a MaterialColor per group with a 500', () {
    final source = const DartColorsEmitter(emitSwatches: true).emit(tokens);

    expect(
      source,
      contains('MaterialColor blueSwatch = MaterialColor(0xFF2196F3'),
    );
    expect(source, contains('    100: Color(0xFFBBDEFB),'));
    expect(source, contains('MaterialColor colorRedSwatch ='));
    expect(source, isNot(contains('colorGreySwatch')));
    expect(
      const DartColorsEmitter().emit(tokens),
      isNot(contains('MaterialColor')),
    );
  });

  test('CSS takes a prefix and a dark media query', () {
    final css = const CssVariablesEmitter(prefix: 'ds', darkMediaQuery: true)
        .emit(tokens);

    expect(css, contains('  --ds-blue-500: #2196F3;'));
    expect(css, contains('@media (prefers-color-scheme: dark) {'));
    expect(css, contains(':root:not([data-theme]) {'));
    expect(
      const CssVariablesEmitter().emit(tokens),
      isNot(contains('@media')),
    );
  });

  test('only one dark theme follows the system setting', () {
    final themed = tokens.withThemes({
      'dark contrast': parser.parseJson('{"blue": {"500": "#111111"}}'),
      'dark': dark,
    });

    final css = const CssVariablesEmitter(darkMediaQuery: true).emit(themed);

    expect('@media'.allMatches(css), hasLength(1));
    expect(css.split('@media').last.split('}').first, contains('#000000'));
  });

  test('ScssEmitter writes variables and theme changes', () {
    final scss = const ScssEmitter().emit(tokens);

    expect(scss, contains(r'$blue-500: #2196F3;'));
    expect(scss, contains(r'$dark-blue-500: #000000;'));
    expect(scss, isNot(contains(r'$dark-blue-100')));
  });

  test('MarkdownEmitter has a table per type with theme columns', () {
    final page = const MarkdownEmitter().emit(tokens);

    expect(page, contains('## color'));
    expect(page, contains('| Token | Value | dark |'));
    expect(page, contains('| blue/500 | #2196F3 | #000000 |'));
    expect(page, contains('| blue/100 | #BBDEFB | #BBDEFB |'));
  });

  test('DtcgEmitter output reads back as the same tokens', () {
    final source = const DtcgEmitter().emit(tokens);
    final again = parser.parseJson(source);

    expect(again.warnings, isEmpty);
    expect(TokenDiff.between(tokens, again).toText(), 'No token changes.\n');
    expect(source, contains('"figma_tokens_gen"'));
  });

  test('filterTypes keeps and drops types, themes included', () {
    final colors = tokens.filterTypes(include: {'COLOR'});
    expect(colors.tokenCount, colors.colorCount);
    expect(colors.themes['dark']!.colorCount, 1);

    final rest = tokens.filterTypes(exclude: {'color', 'cubicBezier'});
    expect(rest.colorCount, 0);
    expect(rest.easings, isEmpty);
    expect(rest.spacings, hasLength(1));
  });

  test('TokenDiff.toMarkdown lists each change', () {
    final diff = TokenDiff.between(
      parser.parseJson('{"c": {"a": "#000", "b": "#111"}}'),
      parser.parseJson('{"c": {"a": "#fff", "d|e": "#222"}}'),
    );

    final text = diff.toMarkdown();

    expect(text, contains('**1 added, 1 removed, 1 changed.**'));
    expect(text, contains(r'| added | c/d\|e | color |  | #222222 |'));
    expect(text, contains('| removed | c/b | color | #111111 |  |'));
    expect(text, contains('| changed | c/a | color | #000000 | #FFFFFF |'));
  });

  group('converter and CLI', () {
    late Directory sandbox;
    late String input;
    late String output;

    setUp(() {
      sandbox = Directory.systemTemp.createTempSync('figma_new');
      input = p.join(sandbox.path, 'a.json');
      output = p.join(sandbox.path, 'out');
      File(input).writeAsStringSync(_json);
    });
    tearDown(() => sandbox.deleteSync(recursive: true));

    Future<ProcessResult> run(List<String> args) => Process.run(
          Platform.resolvedExecutable,
          [
            'run',
            'bin/figma_tokens_gen.dart',
            '-i',
            input,
            '-o',
            output,
            ...args
          ],
          environment: {'NO_COLOR': '1'},
        );

    test('dryRun writes nothing and returns the source', () async {
      final result = await TokenConverter().convert(
        inputPath: input,
        outputPath: output,
        dryRun: true,
        includeTypes: {'color'},
      );

      expect(result.source, contains('class AppColors'));
      expect(result.tokens.spacings, isEmpty);
      expect(Directory(output).existsSync(), isFalse);
    });

    test('--stdout, --header-file, --type and --prefix', () async {
      final header = p.join(sandbox.path, 'header.txt');
      File(header).writeAsStringSync('Mine.\r\nSecond.\n');

      final dart = await run(
        ['--stdout', '--header-file', header, '-e', 'constants'],
      );
      expect(dart.exitCode, 0, reason: '${dart.stderr}');
      expect('${dart.stdout}', contains('/// Mine.\n/// Second.\n'));
      expect(Directory(output).existsSync(), isFalse);

      final scss = await run(
        ['--stdout', '-e', 'scss', '--prefix', 'x', '--type', 'dimension'],
      );
      expect('${scss.stdout}', contains(r'$x-space-2xl: 32px;'));
      expect('${scss.stdout}', isNot(contains('blue')));
    });

    test('--fail-on-removed and --diff-format json', () async {
      final old = p.join(sandbox.path, 'old.json');
      File(old).writeAsStringSync('{"c": {"gone": "#000"}}');

      final result = await run([
        '--diff',
        old,
        '--diff-format',
        'json',
        '--fail-on-removed',
      ]);

      expect(result.exitCode, 1);
      final diff = jsonDecode('${result.stdout}') as Map;
      expect(diff['removed'], hasLength(1));
      expect('${result.stderr}', contains('removed'));
    });

    test('contradicting flags are refused', () async {
      expect((await run(['--stdout', '--check'])).exitCode, 1);
      expect((await run(['--fail-on-removed'])).exitCode, 1);
    });
  });
}

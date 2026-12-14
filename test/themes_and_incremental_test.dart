import 'dart:io';

import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory sandbox;
  late String input;
  late String output;

  setUp(() {
    sandbox = Directory.systemTemp.createTempSync('figma_tokens_gen_inc');
    input = p.join(sandbox.path, 'tokens');
    output = p.join(sandbox.path, 'out');
    Directory(input).createSync(recursive: true);
  });

  tearDown(() => sandbox.deleteSync(recursive: true));

  final long = DateTime.utc(2020);

  File write(String dir, String name, String contents, {bool old = true}) {
    Directory(dir).createSync(recursive: true);
    final file = File(p.join(dir, name))..writeAsStringSync(contents);
    if (old) file.setLastModifiedSync(long);
    return file;
  }

  const emitter = ThemeExtensionEmitter();

  group('themes', () {
    test('a theme is the base with its own files merged over it', () async {
      write(
        input,
        'base.json',
        '{"color": {"brand": {"\$value": "#FFFFFF"}, '
            '"text": {"\$value": "{color.brand}"}}}',
      );
      final darkDir = p.join(sandbox.path, 'dark');
      write(
        darkDir,
        'dark.json',
        '{"color": {"brand": {"\$value": "#000000"}}}',
      );

      final result = await TokenConverter(emitter: emitter).convert(
        inputPath: input,
        outputPath: output,
        themePaths: {'dark': darkDir},
      );

      final dark = result.tokens.themes['dark']!;
      // The alias in the base follows the override.
      expect(dark.categories.single.tokens.map((t) => t.argb), [
        0xFF000000,
        0xFF000000,
      ]);
      expect(result.tokens.categories.single.tokens.first.argb, 0xFFFFFFFF);
      final source = File(result.outputFile).readAsStringSync();
      expect(source, contains('static const AppColorsTheme dark ='));
    });

    test('a missing theme path is a clear error', () {
      write(input, 'a.json', '{"c": {"a": {"\$value": "#000000"}}}');

      expect(
        TokenConverter().convert(
          inputPath: input,
          outputPath: output,
          themePaths: {'dark': p.join(sandbox.path, 'nope')},
        ),
        throwsA(
          isA<ConversionException>().having(
            (e) => e.message,
            'message',
            contains('dark'),
          ),
        ),
      );
    });
  });

  group('incremental processing', () {
    test('an unchanged file is not read or decoded again', () async {
      write(input, 'a.json', '{"c": {"a": {"\$value": "#000000"}}}');
      write(input, 'b.json', '{"c": {"b": {"\$value": "#111111"}}}');
      final converter = TokenConverter();

      final first = await converter.convert(
        inputPath: input,
        outputPath: output,
      );
      final second = await converter.convert(
        inputPath: input,
        outputPath: output,
      );

      expect(first.reparsedFiles, 2);
      expect(second.reparsedFiles, 0);
      expect(second.colorCount, 2);
    });

    test('only the file that changed is reparsed', () async {
      write(input, 'a.json', '{"c": {"a": {"\$value": "#000000"}}}');
      write(input, 'b.json', '{"c": {"b": {"\$value": "#111111"}}}');
      final converter = TokenConverter();
      await converter.convert(inputPath: input, outputPath: output);

      write(
        input,
        'b.json',
        '{"c": {"b": {"\$value": "#222222"}}}',
        old: false,
      );
      final result = await converter.convert(
        inputPath: input,
        outputPath: output,
      );

      expect(result.reparsedFiles, 1);
      expect(
        File(result.outputFile).readAsStringSync(),
        contains('0xFF222222'),
      );
    });

    test('a file saved a moment ago is never trusted from the cache', () async {
      write(
        input,
        'a.json',
        '{"c": {"a": {"\$value": "#000000"}}}',
        old: false,
      );
      final converter = TokenConverter();
      await converter.convert(inputPath: input, outputPath: output);

      write(
        input,
        'a.json',
        '{"c": {"a": {"\$value": "#111111"}}}',
        old: false,
      );
      final result = await converter.convert(
        inputPath: input,
        outputPath: output,
      );

      expect(result.reparsedFiles, 1);
      expect(
        File(result.outputFile).readAsStringSync(),
        contains('0xFF111111'),
      );
    });

    test('a deleted file leaves the result', () async {
      write(input, 'a.json', '{"c": {"a": {"\$value": "#000000"}}}');
      final b = write(input, 'b.json', '{"c": {"b": {"\$value": "#111111"}}}');
      final converter = TokenConverter();
      await converter.convert(inputPath: input, outputPath: output);

      b.deleteSync();
      final result = await converter.convert(
        inputPath: input,
        outputPath: output,
      );

      expect(result.colorCount, 1);
    });

    test('incremental: false rereads everything', () async {
      write(input, 'a.json', '{"c": {"a": {"\$value": "#000000"}}}');
      final converter = TokenConverter(incremental: false);
      await converter.convert(inputPath: input, outputPath: output);

      final result = await converter.convert(
        inputPath: input,
        outputPath: output,
      );

      expect(result.reparsedFiles, 1);
    });
  });
}

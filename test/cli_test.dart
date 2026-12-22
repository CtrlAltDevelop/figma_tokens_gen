import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory sandbox;

  setUp(() => sandbox = Directory.systemTemp.createTempSync('figma_cli'));
  tearDown(() => sandbox.deleteSync(recursive: true));

  Future<ProcessResult> run(List<String> args) => Process.run(
        Platform.resolvedExecutable,
        ['run', 'bin/figma_tokens_gen.dart', ...args],
        environment: {'NO_COLOR': '1'},
      );

  String write(String name, String contents) {
    final file = File(p.join(sandbox.path, name))
      ..createSync(recursive: true)
      ..writeAsStringSync(contents);
    return file.path;
  }

  test('--theme adds an instance per theme to the ThemeExtension', () async {
    final base = write('base/a.json', '{"c": {"a": {"\$value": "#FFFFFF"}}}');
    final dark = write('dark/a.json', '{"c": {"a": {"\$value": "#000000"}}}');
    final out = p.join(sandbox.path, 'out');

    final result = await run([
      '-i',
      p.dirname(base),
      '-o',
      out,
      '-e',
      'theme-extension',
      '--theme',
      'dark=${p.dirname(dark)}',
    ]);

    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(
      File(p.join(out, 'app_colors_theme.dart')).readAsStringSync(),
      contains('static const AppColorsTheme dark ='),
    );
  });

  test('a malformed --theme is a usage error', () async {
    final base = write('base/a.json', '{"c": {"a": {"\$value": "#FFFFFF"}}}');

    final result = await run(['-i', p.dirname(base), '--theme', 'dark']);

    expect(result.exitCode, 1);
    expect('${result.stderr}', contains('name=path'));
  });

  test('--report writes JSON listing the skipped tokens', () async {
    final base = write(
      'base/a.json',
      '{"c": {"a": {"\$value": "#FFFFFF"}, "b": {"\$value": "{c.nope}"}}}',
    );
    final report = p.join(sandbox.path, 'report.json');

    final result = await run([
      '-i',
      p.dirname(base),
      '-o',
      p.join(sandbox.path, 'out'),
      '--report',
      report,
    ]);

    expect(result.exitCode, 0);
    final json = jsonDecode(File(report).readAsStringSync()) as Map;
    expect((json['summary'] as Map)['unresolvedReference'], 1);
  });

  test('--report - prints the text report', () async {
    final base = write('base/a.json', '{"c": {"a": {"\$value": "#FFFFFF"}}}');

    final result = await run([
      '-i',
      p.dirname(base),
      '-o',
      p.join(sandbox.path, 'out'),
      '--report',
      '-',
      '-q',
    ]);

    expect('${result.stdout}', contains('No invalid or unresolved tokens'));
  });
}

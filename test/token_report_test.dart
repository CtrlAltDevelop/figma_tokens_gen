import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

TokenSet _parse(String json) => const TokenParser().parseJson(json);

void main() {
  final set = _parse('''
{
  "color": {
    "ok": {"\$value": "#112233"},
    "gone": {"\$value": "{color.missing}"},
    "bad": {"\$type": "color", "\$value": "banana"}
  },
  "space": {"\$type": "dimension", "x": {"\$value": "wide"}}
}''');

  test('counts issues by kind and lists each token', () {
    final report = TokenReport.of(set);

    expect(report.isClean, isFalse);
    expect(report.countsByKind, {
      TokenIssueKind.unresolvedReference: 1,
      TokenIssueKind.invalidValue: 2,
    });
  });

  test('renders text grouped by kind', () {
    final text = TokenReport.of(set).toText();

    expect(text, contains('Unresolved references (1)'));
    expect(text, contains('Invalid values (2)'));
    expect(text, contains('color/gone'));
  });

  test('renders JSON with a summary and issues', () {
    final json = TokenReport.of(set).toJson();

    expect(json['tokens'], 1);
    expect((json['issues'] as List), hasLength(3));
    expect((json['summary'] as Map)['invalidValue'], 2);
  });

  test('includes theme issues, labelled with the theme', () {
    final themed = _parse(
      '{"c": {"a": {"\$value": "#000000"}}}',
    ).withThemes({'dark': _parse('{"c": {"a": {"\$value": "{c.zzz}"}}}')});

    final report = TokenReport.of(themed);

    expect(report.issues.single.token, 'c/a');
    expect(report.toText(), contains('[dark]'));
  });

  test('a clean set says so', () {
    final report = TokenReport.of(
      _parse('{"c": {"a": {"\$value": "#000000"}}}'),
    );

    expect(report.isClean, isTrue);
    expect(report.toText(), contains('No invalid or unresolved tokens'));
  });
}

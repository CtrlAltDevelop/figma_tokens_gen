import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

TokenSet _parse(String json) => const TokenParser().parseJson(json);

void main() {
  test('reads spacing tokens with units and aliases', () {
    // Arrange / Act
    final set = _parse('''
{
  "space": {
    "\$type": "dimension",
    "base": {"\$value": "4px"},
    "gap": {"\$value": "{space.base}"},
    "big": {"\$value": "1rem"},
    "plain": {"\$value": 12}
  }
}''');

    // Assert
    expect(set.spacings, [
      const SpacingToken(name: 'space/base', value: 4),
      const SpacingToken(name: 'space/gap', value: 4),
      const SpacingToken(name: 'space/big', value: 16),
      const SpacingToken(name: 'space/plain', value: 12),
    ]);
    expect(set.categories, isEmpty);
    expect(set.warnings, isEmpty);
  });

  test('an untyped alias to a spacing token is a spacing token', () {
    final set = _parse('''
{
  "space": {"base": {"\$type": "spacing", "\$value": 8}},
  "layout": {"pad": {"\$value": "{space.base}"}}
}''');

    expect(set.spacings.map((s) => s.name), ['space/base', 'layout/pad']);
  });

  test('reads typography with weight names, percent line height, aliases', () {
    final set = _parse('''
{
  "font": {"family": {"\$type": "fontFamily", "\$value": "Inter"}},
  "text": {
    "\$type": "typography",
    "title": {"\$value": {
      "fontFamily": "{font.family}",
      "fontSize": "20px",
      "fontWeight": "bold",
      "lineHeight": "150%",
      "letterSpacing": "0.5px"
    }},
    "small": {"\$value": {"fontSize": 12, "lineHeight": "18px"}}
  }
}''');

    expect(set.typographies, const [
      TypographyToken(
        name: 'text/title',
        fontFamily: 'Inter',
        fontSize: 20,
        fontWeight: 700,
        lineHeight: 1.5,
        letterSpacing: 0.5,
      ),
      TypographyToken(name: 'text/small', fontSize: 12, lineHeight: 1.5),
    ]);
  });

  test('reads a single shadow and a list of layers', () {
    final set = _parse('''
{
  "elevation": {
    "\$type": "shadow",
    "one": {"\$value": {
      "offsetX": "0px", "offsetY": "2px", "blur": "4px", "spread": "0px",
      "color": "#00000040"
    }},
    "two": {"\$value": [
      {"x": 0, "y": 1, "blur": 2, "spread": 0, "color": "#000000"},
      {"x": 0, "y": 4, "blur": 8, "spread": 1, "color": "#FF000000"}
    ]}
  }
}''');

    expect(set.shadows.map((s) => s.name), ['elevation/one', 'elevation/two']);
    expect(set.shadows.first.layers.single.argb, 0x40000000);
    expect(set.shadows.first.layers.single.dy, 2);
    expect(set.shadows.last.layers, hasLength(2));
    expect(set.shadows.last.layers.last.spread, 1);
  });

  test('records an issue per skipped token, with its kind', () {
    final set = _parse('''
{
  "space": {
    "\$type": "dimension",
    "bad": {"\$value": "wide"},
    "ghost": {"\$value": "{space.nope}"},
    "a": {"\$value": "{space.b}"},
    "b": {"\$value": "{space.a}"}
  },
  "text": {"\$type": "typography", "t": {"\$value": "nope"}},
  "color": {"gone": {"\$value": "{color.missing}"}}
}''');

    final kinds = {for (final i in set.issues) i.token: i.kind};
    expect(kinds['space/bad'], TokenIssueKind.invalidValue);
    expect(kinds['space/ghost'], TokenIssueKind.unresolvedReference);
    expect(kinds['space/a'], TokenIssueKind.aliasCycle);
    expect(kinds['text/t'], TokenIssueKind.invalidValue);
    expect(kinds['color/gone'], TokenIssueKind.unresolvedReference);
    expect(set.warnings, set.issues.map((i) => i.message).toList());
    expect(set.spacings, isEmpty);
  });

  test('colours are unaffected by the other kinds', () {
    final set = _parse('''
{
  "color": {"main": {"\$value": "#112233"}},
  "space": {"\$type": "dimension", "a": {"\$value": 4}}
}''');

    expect(set.colorCount, 1);
    expect(set.tokenCount, 2);
  });
}

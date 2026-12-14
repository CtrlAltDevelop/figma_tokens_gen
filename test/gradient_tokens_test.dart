import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

const _json = '''
{
  "color": {"white": {"\$value": "#FFFFFF"}},
  "gradient": {
    "\$type": "gradient",
    "hero": {"\$value": {"angle": 90, "stops": [
      {"color": "#FF0000", "position": 0},
      {"color": "{color.white}", "position": "100%"}
    ]}},
    "fade": {"\$value": [{"color": "#000000"}, {"color": "#FFFFFF"}, {"color": "#FF0000"}]},
    "broken": {"\$value": [{"color": "#000000"}]}
  }
}''';

void main() {
  final tokens = const TokenParser().parseJson(_json);

  test('parses gradients with angle, positions and aliased colours', () {
    final hero = tokens.gradients.firstWhere((g) => g.name == 'gradient/hero');

    expect(hero.angle, 90);
    expect(hero.stops.map((s) => s.argb), [0xFFFF0000, 0xFFFFFFFF]);
    expect(hero.stops.map((s) => s.position), [0.0, 1.0]);
  });

  test('spreads stops evenly when no position is given; default is 180deg', () {
    final fade = tokens.gradients.firstWhere((g) => g.name == 'gradient/fade');

    expect(fade.angle, 180);
    expect(fade.stops.map((s) => s.position), [0.0, 0.5, 1.0]);
  });

  test('a gradient with fewer than two stops is reported and skipped', () {
    expect(tokens.gradients.length, 2);
    expect(tokens.issues.single.kind, TokenIssueKind.invalidValue);
    expect(tokens.isEmpty, isFalse);
  });

  test('emits a LinearGradient field with copyWith and lerp', () {
    final source = const ThemeExtensionEmitter().emit(tokens);

    expect(source, contains('final LinearGradient gradientHero;'));
    expect(source, contains('LinearGradient? gradientHero,'));
    expect(
      source,
      contains(
        'gradientHero: LinearGradient(begin: Alignment(-1.0, 0.0), '
        'end: Alignment(1.0, 0.0), '
        'colors: <Color>[Color(0xFFFF0000), Color(0xFFFFFFFF)], '
        'stops: <double>[0.0, 1.0]),',
      ),
    );
    expect(
      source,
      contains(
        'gradientHero: '
        'LinearGradient.lerp(gradientHero, other.gradientHero, t)!,',
      ),
    );
    expect(
      source,
      contains('begin: Alignment(0.0, -1.0), end: Alignment(0.0, 1.0)'),
    );
  });

  test('a theme overrides a gradient', () {
    final dark = const TokenParser().parseJson(
      '{"gradient": {"\$type": "gradient", "hero": {"\$value": '
      '[{"color": "#000000"}, {"color": "#111111"}]}}}',
    );

    final source = const ThemeExtensionEmitter().emit(
      tokens.withThemes({'dark': dark}),
    );

    expect(source.substring(source.indexOf('dark =')), contains('0xFF111111'));
  });
}

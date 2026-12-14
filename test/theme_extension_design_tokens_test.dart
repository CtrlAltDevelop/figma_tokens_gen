import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

const _json = '''
{
  "color": {"surface": {"\$value": "#FFFFFF"}, "accent": {"\$value": "#3366CC"}},
  "space": {"\$type": "dimension", "md": {"\$value": "16px"}},
  "text": {"\$type": "typography", "body": {"\$value": {
    "fontFamily": "Inter", "fontSize": 14, "fontWeight": 500,
    "lineHeight": "150%", "letterSpacing": 0.25
  }}},
  "elevation": {"\$type": "shadow", "card": {"\$value": [
    {"x": 0, "y": 2, "blur": 4, "spread": 0, "color": "#00000040"}
  ]}}
}''';

void main() {
  const emitter = ThemeExtensionEmitter();
  final tokens = const TokenParser().parseJson(_json);

  test('declares a field of the right type for every kind', () {
    final source = emitter.emit(tokens);

    expect(source, contains('final Color colorSurface;'));
    expect(source, contains('final double spaceMd;'));
    expect(source, contains('final TextStyle textBody;'));
    expect(source, contains('final List<BoxShadow> elevationCard;'));
  });

  test('writes const values for the exported instance', () {
    final source = emitter.emit(tokens);

    expect(source, contains('spaceMd: 16.0,'));
    expect(
      source,
      contains(
        "textBody: TextStyle(fontFamily: 'Inter', fontSize: 14.0, "
        'fontWeight: FontWeight.w500, height: 1.5, letterSpacing: 0.25),',
      ),
    );
    expect(
      source,
      contains(
        'elevationCard: <BoxShadow>[BoxShadow(color: Color(0x40000000), '
        'offset: Offset(0.0, 2.0), blurRadius: 4.0, spreadRadius: 0.0)],',
      ),
    );
  });

  test('copyWith and lerp cover each kind', () {
    final source = emitter.emit(tokens);

    expect(source, contains('double? spaceMd,'));
    expect(source, contains('TextStyle? textBody,'));
    expect(source, contains('List<BoxShadow>? elevationCard,'));
    expect(
      source,
      contains('spaceMd: spaceMd + (other.spaceMd - spaceMd) * t,'),
    );
    expect(
      source,
      contains('textBody: TextStyle.lerp(textBody, other.textBody, t)!,'),
    );
    expect(
      source,
      contains(
        'elevationCard: '
        'BoxShadow.lerpList(elevationCard, other.elevationCard, t)!,',
      ),
    );
  });

  test('a theme becomes a const instance that falls back to the default', () {
    final dark = const TokenParser().parseJson(
      '''
{"color": {"surface": {"\$value": "#000000"}}, "space": {"\$type": "dimension", "md": {"\$value": 20}}}''',
    );
    final themed = tokens.withThemes({'dark': dark});

    final source = emitter.emit(themed);

    expect(source, contains('static const AppColorsTheme dark ='));
    final darkBlock = source.substring(source.indexOf('dark ='));
    expect(darkBlock, contains('colorSurface: Color(0xFF000000),'));
    expect(darkBlock, contains('spaceMd: 20.0,'));
    // Not in the theme: taken from the default.
    expect(darkBlock, contains('colorAccent: Color(0xFF3366CC),'));
  });

  test('a theme name that is not an identifier is made into one', () {
    final themed = tokens.withThemes({'High Contrast': tokens});

    expect(
      emitter.emit(themed),
      contains('static const AppColorsTheme highContrast ='),
    );
  });

  test('a colours-only set generates exactly what it did before', () {
    final colours = const TokenParser().parseJson(
      '{"color": {"surface": {"\$value": "#FFFFFF"}}}',
    );

    final source = emitter.emit(colours);

    expect(source, isNot(contains('TextStyle')));
    expect(source, isNot(contains('final double')));
    expect(
      source,
      contains('Color.lerp(colorSurface, other.colorSurface, t)!'),
    );
  });
}

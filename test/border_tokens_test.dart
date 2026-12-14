import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

const _json = '''
{
  "color": {"line": {"\$value": "#CCCCCC"}},
  "border": {
    "\$type": "border",
    "thin": {"\$value": {"color": "{color.line}", "width": "2px"}},
    "off": {"\$value": {"color": "#000000", "width": 1, "style": "none"}},
    "dashed": {"\$value": {"color": "#000000", "style": "dashed"}},
    "bad": {"\$value": {"width": 1}}
  },
  "stroke": {"\$type": "stroke", "hair": {"\$value": {"color": "#FF0000", "width": 0.5}}}
}''';

void main() {
  final tokens = const TokenParser().parseJson(_json);

  test('parses borders and strokes, resolving aliases', () {
    final thin = tokens.borders.firstWhere((b) => b.name == 'border/thin');

    expect(thin.argb, 0xFFCCCCCC);
    expect(thin.width, 2);
    expect(thin.isVisible, isTrue);
    expect(tokens.borders.any((b) => b.name == 'stroke/hair'), isTrue);
  });

  test('width defaults to 1 and style none hides the side', () {
    final off = tokens.borders.firstWhere((b) => b.name == 'border/off');
    final dashed = tokens.borders.firstWhere((b) => b.name == 'border/dashed');

    expect(off.isVisible, isFalse);
    expect(dashed.width, 1);
    expect(dashed.isVisible, isTrue);
  });

  test('a border without a colour is reported and skipped', () {
    expect(tokens.borders.length, 4);
    expect(tokens.issues.single.kind, TokenIssueKind.invalidValue);
  });

  test('emits a BorderSide field with copyWith and lerp', () {
    final source = const ThemeExtensionEmitter().emit(tokens);

    expect(source, contains('final BorderSide borderThin;'));
    expect(source, contains('BorderSide? borderThin,'));
    expect(
      source,
      contains('borderThin: BorderSide(color: Color(0xFFCCCCCC), width: 2.0),'),
    );
    expect(
      source,
      contains(
        'borderOff: BorderSide(color: Color(0xFF000000), width: 1.0, '
        'style: BorderStyle.none),',
      ),
    );
    expect(
      source,
      contains('borderThin: BorderSide.lerp(borderThin, other.borderThin, t),'),
    );
  });
}

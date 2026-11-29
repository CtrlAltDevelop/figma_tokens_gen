// The web-safe entrypoint: the parser and emitter without `dart:io`, so a
// Flutter web app or a browser playground can import the package at all.
// `TokenConverter` is deliberately absent, which is what keeps it web-safe;
// that part is enforced by `dart analyze` on the demo, not here.
import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

void main() {
  test('parses and emits through the core entrypoint alone', () {
    // Arrange
    const json = '{"primary": {"main": {"\$value": "#1A2B3C"}}}';

    // Act
    final tokens = const TokenParser().parseJson(json);
    final source = const DartColorsEmitter().emit(tokens);

    // Assert
    expect(tokens.colorCount, 1);
    expect(
      source,
      contains('static const Color primaryMain = Color(0xFF1A2B3C);'),
    );
    expect(Naming.memberName('primary', 'main'), 'primaryMain');
    expect(ColorValueParser.parse('#1A2B3C'), 0xFF1A2B3C);
  });
}

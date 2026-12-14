import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

const _json = '''
{
  "opacity": {
    "\$type": "opacity",
    "disabled": {"\$value": 0.38},
    "hover": {"\$value": "8%"},
    "alias": {"\$value": "{opacity.disabled}"},
    "tooShort": {"\$value": 1.5},
    "word": {"\$value": "half"}
  }
}''';

void main() {
  final tokens = const TokenParser().parseJson(_json);

  test('reads numbers 0..1 and percentages, following aliases', () {
    final byName = {for (final o in tokens.opacities) o.name: o.value};

    expect(byName['opacity/disabled'], 0.38);
    expect(byName['opacity/hover'], 0.08);
    expect(byName['opacity/alias'], 0.38);
  });

  test('a value outside 0..1 or unreadable is reported and skipped', () {
    expect(tokens.opacities.length, 3);
    expect(tokens.issues.map((i) => i.token), [
      'opacity/tooShort',
      'opacity/word',
    ]);
  });

  test('emits a double field interpolated as a number', () {
    final source = const ThemeExtensionEmitter().emit(tokens);

    expect(source, contains('final double opacityDisabled;'));
    expect(source, contains('opacityDisabled: 0.38,'));
    expect(source, contains('opacityHover: 0.08,'));
    expect(
      source,
      contains(
        'opacityDisabled: opacityDisabled + '
        '(other.opacityDisabled - opacityDisabled) * t,',
      ),
    );
  });
}

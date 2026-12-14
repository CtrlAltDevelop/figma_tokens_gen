import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

const _json = '''
{
  "motion": {
    "fast": {"\$type": "duration", "\$value": "150ms"},
    "slow": {"\$type": "duration", "\$value": "0.5s"},
    "bare": {"\$type": "duration", "\$value": 300},
    "alias": {"\$type": "duration", "\$value": "{motion.fast}"},
    "standard": {"\$type": "cubicBezier", "\$value": [0.4, 0, 0.2, 1]},
    "wrong": {"\$type": "duration", "\$value": "soon"},
    "outside": {"\$type": "cubicBezier", "\$value": [2, 0, 0.2, 1]}
  }
}''';

void main() {
  final tokens = const TokenParser().parseJson(_json);

  test('reads durations in ms, s, or as a bare number of milliseconds', () {
    final byName = {for (final d in tokens.durations) d.name: d.microseconds};

    expect(byName['motion/fast'], 150000);
    expect(byName['motion/slow'], 500000);
    expect(byName['motion/bare'], 300000);
    expect(byName['motion/alias'], 150000);
  });

  test('reads a cubic bezier easing', () {
    final standard = tokens.easings.single;

    expect(standard.name, 'motion/standard');
    expect(
      [standard.x1, standard.y1, standard.x2, standard.y2],
      [0.4, 0, 0.2, 1],
    );
  });

  test('an unreadable duration or an x outside 0..1 is reported', () {
    expect(tokens.issues.map((i) => i.token), [
      'motion/wrong',
      'motion/outside',
    ]);
  });

  test('emits Duration and Cubic fields with copyWith and lerp', () {
    final source = const ThemeExtensionEmitter().emit(tokens);

    expect(source, contains('final Duration motionFast;'));
    expect(source, contains('final Cubic motionStandard;'));
    expect(source, contains('motionFast: Duration(milliseconds: 150),'));
    expect(source, contains('motionStandard: Cubic(0.4, 0.0, 0.2, 1.0),'));
    expect(source, contains('Duration? motionFast,'));
    expect(source, contains('Cubic? motionStandard,'));
    expect(
      source,
      contains(
        'motionFast: Duration(microseconds: (motionFast.inMicroseconds + '
        '(other.motionFast - motionFast).inMicroseconds * t).round()),',
      ),
    );
    expect(
      source,
      contains(
        'motionStandard: t < 0.5 ? motionStandard : other.motionStandard,',
      ),
    );
  });
}

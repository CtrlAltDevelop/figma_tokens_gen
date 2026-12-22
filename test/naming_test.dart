import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:test/test.dart';

void main() {
  group('Naming.words', () {
    test('splits camelCase boundaries', () {
      expect(Naming.words('extraLight'), ['extra', 'Light']);
    });

    test('splits separators', () {
      expect(Naming.words('gray-600'), ['gray', '600']);
      expect(Naming.words('background/paper'), ['background', 'paper']);
      expect(Naming.words('text_soft value'), ['text', 'soft', 'value']);
      expect(Naming.words('backgroundBG'), ['background', 'BG']);
    });

    test('drops empty parts and illegal characters', () {
      expect(Naming.words('  primary--main! '), ['primary', 'main']);
    });

    test('returns an empty list for empty input', () {
      expect(Naming.words('   '), isEmpty);
    });

    // The scanner replaced a chain of regular expressions; these are the
    // cases where the two could plausibly have parted ways.
    test(
      'an illegal character joins its neighbours, it does not split them',
      () {
        expect(Naming.words('a&b'), ['ab']);
        expect(
          Naming.words('a&B'),
          ['aB'],
          reason: 'the camel boundary reads the name as authored, where `a` is '
              'followed by `&`, not by `B`',
        );
      },
    );

    test('splits on whitespace beyond ASCII', () {
      expect(Naming.words('text\u00a0soft'), ['text', 'soft']);
      expect(Naming.words('text\u2003soft'), ['text', 'soft']);
    });

    test('keeps the characters a Dart identifier allows', () {
      expect(Naming.words(r'a$b'), [r'a$b']);
      expect(
          Naming.words('a_b'),
          [
            'a',
            'b',
          ],
          reason: 'an underscore separates words even though Dart allows it');
    });

    test('splits a digit-to-capital boundary, not letter-to-digit', () {
      expect(Naming.words('gray600Dark'), ['gray600', 'Dark']);
    });

    test('a run of capitals is one word, whatever follows it', () {
      // Only lower-or-digit followed by a capital is a boundary, so an
      // acronym absorbs the word after it. `backgroundBG` splits; `BGColor`
      // does not. Long-standing behaviour, pinned here because it surprises.
      expect(Naming.words('BGColor'), ['BGColor']);
      expect(Naming.words('USD'), ['USD']);
      expect(Naming.words('backgroundBG'), ['background', 'BG']);
    });
  });

  group('Naming.memberNameOf', () {
    test('matches memberName with the category already converted', () {
      for (final (category, token) in const [
        ('primary', 'extraLight'),
        ('Background Group', 'bg'),
        ('gray', '600'),
        ('', 'class'),
        ('primary', ''),
        ('!!!', 'main'),
      ]) {
        expect(
          Naming.memberNameOf(Naming.toLowerCamelCase(category), token),
          Naming.memberName(category, token),
          reason: 'for ($category, $token)',
        );
      }
    });
  });

  group('Naming casing', () {
    test('toLowerCamelCase', () {
      expect(Naming.toLowerCamelCase('Extra Light'), 'extraLight');
      expect(Naming.toLowerCamelCase('background'), 'background');
      expect(Naming.toLowerCamelCase(''), '');
    });

    test('toUpperCamelCase', () {
      expect(Naming.toUpperCamelCase('extraLight'), 'ExtraLight');
      expect(Naming.toUpperCamelCase('gray-600'), 'Gray600');
    });

    test('toSnakeCase', () {
      expect(Naming.toSnakeCase('extraLight'), 'extra_light');
      expect(Naming.toSnakeCase('backgroundPaper'), 'background_paper');
    });
  });

  group('Naming.memberName', () {
    test('joins category and token', () {
      expect(Naming.memberName('primary', 'extraLight'), 'primaryExtraLight');
      expect(Naming.memberName('background', 'bg'), 'backgroundBg');
      expect(Naming.memberName('gray', '600'), 'gray600');
    });

    test('falls back to the category when the token is empty', () {
      expect(Naming.memberName('primary', ''), 'primary');
    });

    test('escapes names that would start with a digit', () {
      expect(Naming.memberName('', '600'), r'$600');
    });

    test('escapes Dart reserved words', () {
      expect(Naming.memberName('', 'class'), 'class_');
      expect(Naming.memberName('', 'switch'), 'switch_');
    });
  });
}

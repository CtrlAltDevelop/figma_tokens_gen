import 'package:figma_tokens_gen/core.dart';
import 'package:test/test.dart';

TokenSet _tokens(List<TokenCategory> categories) => TokenSet(categories);

TokenCategory _category(String name, Map<String, int> tokens) => TokenCategory(
      name: name,
      tokens: [
        for (final entry in tokens.entries)
          ColorToken(name: entry.key, argb: entry.value),
      ],
    );

void main() {
  const emitter = ThemeExtensionEmitter();

  final oneCategory = _tokens([
    _category('primary', {'main': 0xFF1A2B3C, 'extraLight': 0xFFE4E9FF}),
  ]);

  test('emits a ThemeExtension subclass over the token set', () {
    // Act
    final source = emitter.emit(oneCategory);

    // Assert
    expect(
      source,
      contains('class AppColorsTheme extends ThemeExtension<AppColorsTheme> {'),
    );
    expect(source, contains('final Color primaryMain;'));
    expect(source, contains('final Color primaryExtraLight;'));
    expect(source, contains('required this.primaryMain,'));
  });

  test('keeps the exported values as a const instance', () {
    // Act
    final source = emitter.emit(oneCategory);

    // Assert
    expect(source, contains('static const AppColorsTheme figma ='));
    expect(source, contains('primaryMain: Color(0xFF1A2B3C),'));
  });

  test('covers every field in copyWith and lerp', () {
    // Act
    final source = emitter.emit(oneCategory);

    // Assert
    expect(source, contains('Color? primaryMain,'));
    expect(source, contains('primaryMain: primaryMain ?? this.primaryMain,'));
    expect(
      source,
      contains('primaryMain: Color.lerp(primaryMain, other.primaryMain, t)!,'),
    );
    expect(
      source,
      contains('if (other is! AppColorsTheme) return this;'),
      reason: 'lerp is handed whatever extension the theme carries',
    );
  });

  test('adds a BuildContext getter named after the class', () {
    // Act
    final source = const ThemeExtensionEmitter(
      className: 'BrandColorsTheme',
    ).emit(oneCategory);

    // Assert
    expect(
      source,
      contains('extension BrandColorsThemeContext on BuildContext {'),
    );
    expect(source, contains('BrandColorsTheme get brandColorsTheme =>'));
    expect(
      source,
      contains('?? BrandColorsTheme.figma;'),
      reason: 'a theme without the extension must not read as null',
    );
  });

  test('renames a field whose name an earlier token already took', () {
    // Arrange — `brand/primary` and `brandPrimary` both want colorBrandPrimary.
    final clashing = _tokens([
      _category('color', {
        'brand/primary': 0xFF000000,
        'brandPrimary': 0xFFFFFFFF,
      }),
    ]);

    // Act
    final source = emitter.emit(clashing);

    // Assert
    expect(source, contains('final Color colorBrandPrimary;'));
    expect(source, contains('final Color colorBrandPrimary2;'));
    expect(source, contains('// Renamed to `colorBrandPrimary2`.'));
  });

  test('names are unique across categories, not only within one', () {
    // Arrange — both camel-case to `aB`.
    final clashing = _tokens([
      _category('a', {'b': 0xFF000000}),
      _category('a', {'b': 0xFFFFFFFF}),
    ]);

    // Act
    final source = emitter.emit(clashing);

    // Assert — one class holds every token, so the whole file shares a
    // namespace, unlike the per-category palette maps.
    expect(source, contains('final Color aB;'));
    expect(source, contains('final Color aB2;'));
  });

  test('an empty token set still emits parseable Dart', () {
    // Act — `({})` is a syntax error, so the parameter block must vanish.
    final source = emitter.emit(const TokenSet([]));

    // Assert
    expect(source, contains('const AppColorsTheme();'));
    expect(
      source,
      contains('static const AppColorsTheme figma = AppColorsTheme('),
    );
    expect(source, isNot(contains('({})')));
  });

  test('uses the import it is given', () {
    // Act
    final source = const ThemeExtensionEmitter(
      materialImport: DartColorsEmitter.legacyMaterialImport,
    ).emit(oneCategory);

    // Assert
    expect(source, contains("import 'package:flutter/material.dart';"));
  });

  test('writes the file name the emitter declares', () {
    expect(emitter.fileName, 'app_colors_theme.dart');
    expect(
      const ThemeExtensionEmitter(fileName: 'brand_theme.dart').fileName,
      'brand_theme.dart',
    );
  });
}

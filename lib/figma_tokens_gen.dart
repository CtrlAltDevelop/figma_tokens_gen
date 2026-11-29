/// Generates Flutter `Color` constants from Figma design-token JSON exports.
///
/// Use it as a command-line tool:
///
/// ```sh
/// dart run figma_tokens_gen --input tokens --output lib/generated/theme
/// ```
///
/// or as a library, when you need to customise parsing or code generation:
///
/// ```dart
/// final converter = TokenConverter(
///   emitter: const DartColorsEmitter(className: 'BrandColors'),
/// );
/// final result = await converter.convert(
///   inputPath: 'tokens',
///   outputPath: 'lib/generated/theme',
/// );
/// print('Generated ${result.colorCount} colours.');
/// ```
///
/// Where `dart:io` is not available — a Flutter web app, a browser
/// playground — import `package:figma_tokens_gen/core.dart` instead. It is
/// this library without [TokenConverter], the one part that reads and writes
/// files.
library;

export 'core.dart';
export 'src/token_converter.dart';

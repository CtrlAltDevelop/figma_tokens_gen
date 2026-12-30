/// Everything in the package that never touches the filesystem: parsing,
/// naming and code generation.
///
/// Import this instead of `figma_tokens_gen.dart` where `dart:io` is not
/// available — a Flutter web app, a browser playground, a sandboxed plugin:
///
/// ```dart
/// import 'package:figma_tokens_gen/core.dart';
///
/// final tokens = const TokenParser().parseJson(jsonFromAnHttpCall);
/// final source = const DartColorsEmitter().emit(tokens);
/// ```
///
/// `figma_tokens_gen.dart` is this library plus [TokenConverter], which reads
/// and writes files and so pulls in `dart:io`.
library;

export 'src/color_value_parser.dart';
export 'src/config_file.dart';
export 'src/contrast.dart';
export 'src/emitter/css_variables_emitter.dart';
export 'src/emitter/dart_constants_emitter.dart';
export 'src/emitter/dtcg_emitter.dart';
export 'src/emitter/markdown_emitter.dart';
export 'src/emitter/json_manifest_emitter.dart';
export 'src/emitter/material_theme_emitter.dart';
export 'src/emitter/dart_colors_emitter.dart';
export 'src/emitter/theme_extension_emitter.dart';
export 'src/emitter/token_emitter.dart';
export 'src/models/color_token.dart';
export 'src/flat_tokens.dart' show FlatToken, flattenTokens;
export 'src/models/design_tokens.dart';
export 'src/token_diff.dart';
export 'src/token_filter.dart';
export 'src/token_report.dart';
export 'src/naming.dart';
export 'src/token_parser.dart';

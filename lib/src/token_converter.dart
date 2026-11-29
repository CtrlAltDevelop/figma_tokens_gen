import 'dart:io';

import 'package:path/path.dart' as p;

import 'emitter/dart_colors_emitter.dart';
import 'emitter/token_emitter.dart';
import 'models/color_token.dart';
import 'token_parser.dart';

/// The outcome of a conversion run.
class ConversionResult {
  const ConversionResult({
    required this.inputFiles,
    required this.outputFile,
    required this.tokens,
    this.isStale = false,
  });

  /// Paths of the token files that were read, in the order they were read.
  final List<String> inputFiles;

  /// Path of the generated Dart file.
  final String outputFile;

  final TokenSet tokens;

  /// Only ever `true` after a check-only run: the file on disk does not match
  /// what the tokens would generate, or does not exist.
  final bool isStale;

  int get colorCount => tokens.colorCount;
  int get categoryCount => tokens.categories.length;

  /// Tokens that were understood but skipped — see [TokenSet.warnings].
  List<String> get warnings => tokens.warnings;
}

/// Thrown when a run cannot produce output.
class ConversionException implements Exception {
  const ConversionException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads Figma token JSON from disk and writes generated Dart source.
///
/// This is the only class in the package that touches the filesystem; parsing
/// and emitting stay pure so they can be tested and reused independently.
class TokenConverter {
  TokenConverter({TokenParser? parser, TokenEmitter? emitter})
    : _parser = parser ?? const TokenParser(),
      _emitter = emitter ?? const DartColorsEmitter();

  final TokenParser _parser;
  final TokenEmitter _emitter;

  /// Converts every `.json` file under [inputPath] into a single generated
  /// file inside [outputPath].
  ///
  /// [inputPath] may be a directory (searched recursively) or a single file.
  ///
  /// With [checkOnly] nothing is written; [ConversionResult.isStale] says
  /// whether the file on disk is out of date. Whitespace and commas are
  /// ignored in the comparison, so a `dart format` pass over the output does
  /// not read as drift.
  Future<ConversionResult> convert({
    required String inputPath,
    required String outputPath,
    bool checkOnly = false,
  }) async {
    final files = _collectInputFiles(inputPath);
    if (files.isEmpty) {
      throw ConversionException('No .json token files found in "$inputPath".');
    }

    // Read together rather than one after another: a token export is many
    // small files, and the run is dominated by waiting on them.
    final sources = await Future.wait(files.map((f) => f.readAsString()));

    // Decoded first and interpreted together, so an alias in one file can
    // point at a token defined in another.
    final documents = [
      for (var i = 0; i < files.length; i++)
        _parser.documentOf(sources[i], source: files[i].path),
    ];

    final tokens = _parser.parseDocuments(documents);
    if (tokens.isEmpty) {
      throw ConversionException(
        'Parsed ${files.length} file(s) but found no colour tokens. '
        'Check that values are under a "\$value" or "value" key.'
        '${tokens.warnings.isEmpty ? '' : '\n${tokens.warnings.join('\n')}'}',
      );
    }

    final outputFile = File(p.join(outputPath, _emitter.fileName));
    final source = _emitter.emit(tokens);
    var stale = false;
    if (checkOnly) {
      stale =
          !outputFile.existsSync() ||
          _significant(await outputFile.readAsString()) != _significant(source);
    } else {
      await Directory(outputPath).create(recursive: true);
      // Left alone when identical: a rewrite bumps the mtime, which wakes
      // the analyzer and hot reload for nothing, most often under --watch.
      final unchanged =
          outputFile.existsSync() && await outputFile.readAsString() == source;
      if (!unchanged) await outputFile.writeAsString(source);
    }

    return ConversionResult(
      inputFiles: files.map((f) => f.path).toList(growable: false),
      outputFile: outputFile.path,
      tokens: tokens,
      isStale: stale,
    );
  }

  /// [source] without what a formatter may change: whitespace and commas.
  static String _significant(String source) =>
      source.replaceAll(RegExp(r'[\s,]+'), '');

  List<File> _collectInputFiles(String inputPath) {
    final asFile = File(inputPath);
    if (asFile.existsSync()) return [asFile];

    final directory = Directory(inputPath);
    if (!directory.existsSync()) {
      throw ConversionException('Input path not found: "$inputPath".');
    }

    final files =
        directory
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .where((file) => p.extension(file.path).toLowerCase() == '.json')
            .where((file) => !_isMetadata(file))
            .toList()
          // Sorted so a repeated token name resolves deterministically rather
          // than depending on filesystem enumeration order.
          ..sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  /// Whether [file] is plugin bookkeeping rather than a token document.
  ///
  /// Tokens Studio writes `$themes.json` (an array, so not a token document
  /// at all) and `$metadata.json` next to the token sets. The parser already
  /// ignores those names as keys; here they are ignored as files, so they do
  /// not fail the run. A file named on its own as the input is still read.
  bool _isMetadata(File file) =>
      _parser.ignoredKeys.contains(p.basenameWithoutExtension(file.path));
}

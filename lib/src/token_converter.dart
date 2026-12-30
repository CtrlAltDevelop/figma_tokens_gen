import 'dart:io';

import 'package:path/path.dart' as p;

import 'emitter/dart_colors_emitter.dart';
import 'emitter/token_emitter.dart';
import 'models/color_token.dart';
import 'token_filter.dart';
import 'token_parser.dart';
import 'token_report.dart';

/// The outcome of a conversion run.
class ConversionResult {
  const ConversionResult({
    required this.inputFiles,
    required this.outputFile,
    required this.tokens,
    this.isStale = false,
    this.reparsedFiles = 0,
    this.source = '',
  });

  /// Paths of the token files that were read, in the order they were read.
  final List<String> inputFiles;

  /// Path of the generated Dart file.
  final String outputFile;

  final TokenSet tokens;

  /// Only ever `true` after a check-only run: the file on disk does not match
  /// what the tokens would generate, or does not exist.
  final bool isStale;

  /// The generated text, whether or not it was written.
  final String source;

  /// How many token files were read and decoded for this run. A converter
  /// keeps what it decoded, so a repeated run — `--watch` — rereads only the
  /// files that changed; the rest are reused.
  final int reparsedFiles;

  int get colorCount => tokens.colorCount;
  int get categoryCount => tokens.categories.length;

  /// Tokens that were understood but skipped — see [TokenSet.warnings] —
  /// including those only a theme skipped, prefixed with `[theme]`.
  List<String> get warnings => [
        ...tokens.warnings,
        for (final issue in TokenReport.of(tokens).issues)
          if (issue.theme != null) '[${issue.theme}] ${issue.message}',
      ];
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
  /// With [incremental] (the default) the converter remembers each file it
  /// has decoded and skips the ones whose size and modification time have not
  /// changed. Pass `false` to read everything on every call.
  TokenConverter({
    TokenParser? parser,
    TokenEmitter? emitter,
    this.incremental = true,
  })  : _parser = parser ?? const TokenParser(),
        _emitter = emitter ?? const DartColorsEmitter();

  final TokenParser _parser;
  final TokenEmitter _emitter;
  final bool incremental;

  final Map<String, _CachedFile> _cache = {};

  /// How many token files are read at once.
  static const int _openFiles = 64;

  /// A file modified within this long of being read is read again next time:
  /// two saves inside one timestamp tick are indistinguishable by size and
  /// modification time alone.
  static const Duration _trustAfter = Duration(seconds: 2);

  /// Converts every `.json` file under [inputPath] into a single generated
  /// file inside [outputPath].
  ///
  /// [inputPath] may be a directory (searched recursively) or a single file.
  ///
  /// [themePaths] maps a theme name to a directory or file of overrides. Each
  /// theme is the files under [inputPath] with that theme's files merged over
  /// them, so it need only state what differs; the generated file gets an
  /// instance per theme (see [ThemeExtensionEmitter]).
  ///
  /// With [checkOnly] nothing is written; [ConversionResult.isStale] says
  /// whether the file on disk is out of date. Whitespace and commas are
  /// ignored in the comparison, so a `dart format` pass over the output does
  /// not read as drift.
  ///
  /// [includeTypes] and [excludeTypes] narrow the token types, as
  /// `filterTypes` does. With [dryRun] nothing is read from or written to
  /// [outputPath]; the text is in [ConversionResult.source].
  Future<ConversionResult> convert({
    required String inputPath,
    required String outputPath,
    bool checkOnly = false,
    Map<String, String> themePaths = const {},
    Set<String> includeCategories = const {},
    Set<String> excludeCategories = const {},
    Set<String> includeTypes = const {},
    Set<String> excludeTypes = const {},
    bool dryRun = false,
  }) async {
    final read = await _read(inputPath, themePaths);
    final files = read.files;
    final reparsed = read.reparsed;
    final tokens = read.tokens
        .filterCategories(
          include: includeCategories,
          exclude: excludeCategories,
        )
        .filterTypes(include: includeTypes, exclude: excludeTypes);
    if (tokens.isEmpty) {
      throw ConversionException(
        'Parsed ${files.length} file(s) but found no colour tokens. '
        'Check that values are under a "\$value" or "value" key'
        '${[
          includeCategories,
          excludeCategories,
          includeTypes,
          excludeTypes,
        ].every((f) => f.isEmpty) ? '' : ', and the include and exclude filters'}.'
        '${tokens.warnings.isEmpty ? '' : '\n${tokens.warnings.join('\n')}'}',
      );
    }
    final outputFile = File(p.join(outputPath, _emitter.fileName));
    final source = _emitter.emit(tokens);
    var stale = false;
    if (checkOnly) {
      stale = !outputFile.existsSync() ||
          !_matches(await outputFile.readAsString(), source);
    } else if (!dryRun) {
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
      reparsedFiles: reparsed.length,
      source: source,
    );
  }

  /// Reads and parses [inputPath] and [themePaths] without generating
  /// anything, for callers that want the tokens themselves — a diff, a check.
  Future<TokenSet> load(
    String inputPath, {
    Map<String, String> themePaths = const {},
  }) async =>
      (await _read(inputPath, themePaths)).tokens;

  Future<({List<File> files, Set<String> reparsed, TokenSet tokens})> _read(
    String inputPath,
    Map<String, String> themePaths,
  ) async {
    final files = _collectInputFiles(inputPath);
    if (files.isEmpty) {
      throw ConversionException('No .json token files found in "$inputPath".');
    }
    final themeFiles = {
      for (final entry in themePaths.entries)
        entry.key: _collectThemeFiles(entry.key, entry.value),
    };

    final reparsed = <String>{};
    // Decoded first and interpreted together, so an alias in one file can
    // point at a token defined in another.
    final base = await _documentsOf(files, reparsed);
    final themes = {
      for (final entry in themeFiles.entries)
        entry.key: await _documentsOf(entry.value, reparsed),
    };
    _forgetUnused({
      ...files.map((f) => f.path),
      ...themeFiles.values.expand((list) => list.map((f) => f.path)),
    });

    return (
      files: files,
      reparsed: reparsed,
      tokens: themes.isEmpty
          ? _parser.parseDocuments(base)
          : _parser.parseThemes(base, themes),
    );
  }

  /// The decoded document of each of [files], in order. A file already
  /// decoded and untouched since is taken from the cache; the others are read
  /// together rather than one after another — a token export is many small
  /// files, and the run is dominated by waiting on them.
  Future<List<Map<String, Object?>>> _documentsOf(
    List<File> files,
    Set<String> reparsed,
  ) async {
    Future<Map<String, Object?>> read(File file) async {
      final stat = file.statSync();
      final cached = incremental ? _cache[file.path] : null;
      if (cached != null && cached.isCurrent(stat)) return cached.document;

      final source = await file.readAsString();
      final document = _parser.documentOf(source, source: file.path);
      reparsed.add(file.path);
      if (incremental) {
        _cache[file.path] = _CachedFile(
          document,
          stat.modified,
          stat.size,
          DateTime.now(),
        );
      }
      return document;
    }

    // In batches: opening every file of a large export at once runs out of
    // file descriptors.
    final documents = <Map<String, Object?>>[];
    for (var i = 0; i < files.length; i += _openFiles) {
      documents.addAll(
        await Future.wait(files.skip(i).take(_openFiles).map(read)),
      );
    }
    return documents;
  }

  void _forgetUnused(Set<String> inUse) =>
      _cache.removeWhere((path, _) => !inUse.contains(path));

  List<File> _collectThemeFiles(String theme, String path) {
    if (!File(path).existsSync() && !Directory(path).existsSync()) {
      throw ConversionException('Theme "$theme": path not found: "$path".');
    }
    final files = _collectInputFiles(path);
    if (files.isEmpty) {
      throw ConversionException('Theme "$theme": no .json files in "$path".');
    }
    return files;
  }

  /// Whether the file on disk says what [source] does. Only Dart is
  /// reformatted after generation; anything else differs if its text does.
  bool _matches(String onDisk, String source) =>
      _emitter.fileName.endsWith('.dart')
          ? _significant(onDisk) == _significant(source)
          : onDisk.replaceAll('\r\n', '\n') == source;

  /// [source] without what a formatter may change: whitespace and commas.
  /// String literals are kept as they are: a formatter never edits those.
  static String _significant(String source) => source.replaceAllMapped(
        _formatting,
        (match) => match[1] ?? match[2]?.replaceAll(RegExp(r'\s+'), '') ?? '',
      );

  /// A string literal, a comment (matched so an apostrophe in one does not
  /// open a string), or what a formatter may change.
  static final RegExp _formatting = RegExp(
    r"""('(?:\\.|[^'\\\n])*')|(//[^\n]*)|[\s,]+""",
  );

  List<File> _collectInputFiles(String inputPath) {
    final asFile = File(inputPath);
    if (asFile.existsSync()) return [asFile];

    final directory = Directory(inputPath);
    if (!directory.existsSync()) {
      throw ConversionException('Input path not found: "$inputPath".');
    }

    final files = directory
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

/// A decoded token file and the facts that say it is still current.
class _CachedFile {
  const _CachedFile(this.document, this.modified, this.size, this.readAt);

  final Map<String, Object?> document;
  final DateTime modified;
  final int size;
  final DateTime readAt;

  bool isCurrent(FileStat stat) =>
      stat.modified == modified &&
      stat.size == size &&
      modified.isBefore(readAt.subtract(TokenConverter._trustAfter));
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:figma_tokens_gen/figma_tokens_gen.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

const _version = '1.6.0';

Future<void> main(List<String> arguments) async {
  final parser = _buildArgParser();

  final ArgResults args;
  try {
    args = _parseWithConfig(parser, arguments);
  } on FileSystemException catch (e) {
    _fail('${e.message} (${e.path})');
    return;
  } on FormatException catch (e) {
    stderr.writeln(e.message);
    stderr.writeln();
    stderr.writeln(_usage(parser));
    exitCode = 64; // EX_USAGE
    return;
  }

  if (args.flag('help')) {
    stdout.writeln(_usage(parser));
    return;
  }
  if (args.flag('version')) {
    stdout.writeln('figma_tokens_gen $_version');
    return;
  }

  final quiet = args.flag('quiet');
  final check = args.flag('check');
  final watch = args.flag('watch');
  if (check && watch) {
    _fail('--check writes nothing, so there is nothing for --watch to redo.');
    return;
  }

  final toStdout = args.flag('stdout');
  final diffBase = args.option('diff');
  if (toStdout && (check || diffBase != null || args.option('report') == '-')) {
    _fail('--stdout cannot be combined with --check, --diff or --report -.');
    return;
  }
  if (args.flag('fail-on-removed') && diffBase == null) {
    _fail('--fail-on-removed needs --diff.');
    return;
  }

  final String? header;
  try {
    final path = args.option('header-file');
    header = path == null ? null : _headerFrom(path);
  } on FileSystemException catch (e) {
    _fail('${e.message} (${e.path})');
    return;
  }

  final input = args.option('input')!;
  final output = args.option('output')!;

  final Map<String, String> themes;
  try {
    themes = _themesFrom(args.multiOption('theme'));
  } on FormatException catch (e) {
    _fail(e.message);
    return;
  }

  final List<(String, String)> contrastPairs;
  final double minContrast;
  try {
    contrastPairs = [
      for (final value in args.multiOption('contrast-pair')) _pairFrom(value),
    ];
    minContrast = double.tryParse(args.option('min-contrast')!) ??
        (throw const FormatException('--min-contrast expects a number.'));
  } on FormatException catch (e) {
    _fail(e.message);
    return;
  }

  final tokenParser = TokenParser(
    applyColorModifiers: args.flag('color-modifiers'),
  );
  final converter = TokenConverter(
    parser: tokenParser,
    emitter: _emitterFrom(args, header),
  );

  Future<void> generate() => _generate(
        converter,
        input: input,
        output: output,
        check: check,
        quiet: quiet,
        strict: args.flag('strict'),
        themes: themes,
        reportPath: args.option('report'),
        include: args.multiOption('include').toSet(),
        exclude: args.multiOption('exclude').toSet(),
        contrast: args.flag('contrast') || contrastPairs.isNotEmpty,
        contrastPairs: contrastPairs,
        minContrast: minContrast,
        diffBase: diffBase,
        diffFormat: args.option('diff-format')!,
        failOnRemoved: args.flag('fail-on-removed'),
        includeTypes: args.multiOption('type').toSet(),
        excludeTypes: args.multiOption('exclude-type').toSet(),
        toStdout: toStdout,
        parser: tokenParser,
      );

  await generate();
  if (watch) {
    await _watch(
      [input, ...themes.values],
      generate,
      quiet: quiet || toStdout,
    );
  }
}

/// The config file read when `--config` is not given.
const _defaultConfig = 'figma_tokens_gen.yaml';

/// [arguments] parsed, with the config file supplying every option the command
/// line leaves out.
ArgResults _parseWithConfig(ArgParser parser, List<String> arguments) {
  final args = parser.parse(arguments);
  final path = args.option('config');
  if (args.flag('help') || args.flag('version')) return args;
  if (path == null && !File(_defaultConfig).existsSync()) return args;
  final config = parseConfig(File(path ?? _defaultConfig).readAsStringSync());
  return parser.parse([...configArguments(parser, config, args), ...arguments]);
}

/// The settings of [config] that [given] does not override, as arguments.
@visibleForTesting
List<String> configArguments(
  ArgParser parser,
  Map<String, Object> config,
  ArgResults given,
) {
  final out = <String>[];
  for (final MapEntry(:key, :value) in config.entries) {
    final option = parser.options[key];
    if (option == null || const {'config', 'help', 'version'}.contains(key)) {
      throw FormatException('Unknown config key "$key".');
    }
    if (given.wasParsed(key)) continue;
    final Iterable<String>? values = switch (value) {
      String() => [value],
      List<String>() when option.isMultiple => value,
      Map<String, String>() when key == 'theme' => [
          for (final theme in value.entries) '${theme.key}=${theme.value}',
        ],
      _ => null,
    };
    if (values == null) {
      throw FormatException('Config key "$key" has the wrong kind of value.');
    }
    if (!option.isFlag) {
      out.addAll(values.map((v) => '--$key=$v'));
    } else if (value == 'true') {
      out.add('--$key');
    } else if (value != 'false') {
      throw FormatException('Config key "$key" expects true or false.');
    } else if (option.negatable!) {
      out.add('--no-$key');
    }
  }
  return out;
}

/// The doc comment in the file at [path].
String _headerFrom(String path) => const LineSplitter()
    .convert(File(path).readAsStringSync().trimRight())
    .join(
      '\n',
    );

/// Parses `--contrast-pair foreground=background`.
(String, String) _pairFrom(String value) {
  final parts = value.split('=');
  if (parts.length != 2 || parts.any((part) => part.trim().isEmpty)) {
    throw FormatException(
      '--contrast-pair expects foreground=background, got "$value".',
    );
  }
  return (parts[0].trim(), parts[1].trim());
}

/// Parses repeated `--theme name=path` options.
Map<String, String> _themesFrom(List<String> values) {
  final themes = <String, String>{};
  for (final value in values) {
    final split = value.indexOf('=');
    if (split < 1 || split == value.length - 1) {
      throw FormatException('--theme expects name=path, got "$value".');
    }
    final name = value.substring(0, split).trim();
    if (themes.containsKey(name)) {
      throw FormatException('--theme "$name" is given twice.');
    }
    themes[name] = value.substring(split + 1).trim();
  }
  return themes;
}

/// Builds the emitter named by `--emitter`.
///
/// `--class-name` and `--file-name` have no single default: each emitter
/// writes a different kind of file, so an unset option falls back to that
/// emitter's own name rather than the colour class's.
TokenEmitter _emitterFrom(ArgResults args, String? header) {
  final name = args.option('emitter')!;
  final className = args.option('class-name');
  final fileName = args.option('file-name');
  final materialImport = args.option('material-import')!;

  return switch (name) {
    'colors' => DartColorsEmitter(
        className: className ?? DartColorsEmitter.defaultClassName,
        paletteClassName: args.option('palette-class-name')!,
        fileName: fileName ?? DartColorsEmitter.defaultFileName,
        materialImport: materialImport,
        emitPalettes: args.flag('palettes'),
        emitSwatches: args.flag('swatches'),
        header: header,
      ),
    'theme-extension' => ThemeExtensionEmitter(
        className: className ?? ThemeExtensionEmitter.defaultClassName,
        fileName: fileName ?? ThemeExtensionEmitter.defaultFileName,
        materialImport: materialImport,
        header: header,
      ),
    'constants' => DartConstantsEmitter(
        className: className ?? DartConstantsEmitter.defaultClassName,
        fileName: fileName ?? DartConstantsEmitter.defaultFileName,
        materialImport: materialImport,
        header: header,
      ),
    'css' => CssVariablesEmitter(
        fileName: fileName ?? CssVariablesEmitter.defaultFileName,
        prefix: args.option('prefix') ?? '',
        darkMediaQuery: args.flag('css-dark-media'),
      ),
    'scss' => ScssEmitter(
        fileName: fileName ?? ScssEmitter.defaultFileName,
        prefix: args.option('prefix') ?? '',
      ),
    'markdown' => MarkdownEmitter(
        fileName: fileName ?? MarkdownEmitter.defaultFileName,
      ),
    'dtcg' => DtcgEmitter(fileName: fileName ?? DtcgEmitter.defaultFileName),
    'json' => JsonManifestEmitter(
        fileName: fileName ?? JsonManifestEmitter.defaultFileName,
      ),
    'material' => MaterialThemeEmitter(
        className: className ?? MaterialThemeEmitter.defaultClassName,
        fileName: fileName ?? MaterialThemeEmitter.defaultFileName,
        materialImport: materialImport,
        header: header,
      ),
    // Unreachable: the parser rejects anything outside `allowed` first.
    _ => throw ArgumentError.value(name, 'emitter', 'Unknown emitter'),
  };
}

/// One conversion run. Every failure is reported and sets [exitCode]; none is
/// allowed to escape, so a watch loop survives a token file saved mid-edit.
Future<void> _generate(
  TokenConverter converter, {
  required String input,
  required String output,
  required bool check,
  required bool quiet,
  required bool strict,
  required TokenParser parser,
  Map<String, String> themes = const {},
  String? reportPath,
  Set<String> include = const {},
  Set<String> exclude = const {},
  bool contrast = false,
  List<(String, String)> contrastPairs = const [],
  double minContrast = 4.5,
  String? diffBase,
  String diffFormat = 'text',
  bool failOnRemoved = false,
  Set<String> includeTypes = const {},
  Set<String> excludeTypes = const {},
  bool toStdout = false,
}) async {
  try {
    final result = await converter.convert(
      inputPath: input,
      outputPath: output,
      checkOnly: check,
      themePaths: themes,
      includeCategories: include,
      excludeCategories: exclude,
      includeTypes: includeTypes,
      excludeTypes: excludeTypes,
      dryRun: toStdout,
    );
    final warnings = [
      ...result.warnings,
      if (contrast)
        for (final checked in checkContrast(
          result.tokens,
          pairs: contrastPairs,
          minimum: minContrast,
        ))
          if (!checked.passes) '$checked',
    ];
    _reportWarnings(warnings);
    var removed = 0;
    if (diffBase != null) {
      // A converter of its own, so --watch keeps its cache of the input.
      final before = await TokenConverter(parser: parser).load(diffBase);
      final diff = TokenDiff.between(
        before
            .filterCategories(include: include, exclude: exclude)
            .filterTypes(include: includeTypes, exclude: excludeTypes),
        result.tokens,
      );
      removed = diff.removed.length;
      stdout.write(switch (diffFormat) {
        'markdown' => diff.toMarkdown(),
        'json' => '${const JsonEncoder.withIndent('  ').convert(diff.toJson())}'
            '\n',
        _ => diff.toText(),
      });
    }
    if (reportPath != null) await _writeReport(result.tokens, reportPath);
    if (result.isStale) {
      _fail(
        '${_shown(result.outputFile)} is out of date. '
        'Run figma_tokens_gen without --check to regenerate it.',
      );
      return;
    }
    if (toStdout) {
      stdout.write(result.source);
    } else if (!quiet && (diffBase == null || diffFormat == 'text')) {
      // A Markdown or JSON diff is piped onward; progress would corrupt it.
      _report(result, check: check);
    }
    if (failOnRemoved && removed > 0) {
      _fail('$removed token(s) removed with --fail-on-removed.');
    }
    if (strict && warnings.isNotEmpty) {
      _fail('${warnings.length} warning(s) with --strict.');
    }
  } on ConversionException catch (e) {
    _fail(e.message);
  } on TokenParseException catch (e) {
    _fail('$e');
  } on FormatException catch (e) {
    _fail(e.message);
  } on FileSystemException catch (e) {
    _fail('${e.message} (${e.path})');
  }
}

/// Writes the invalid/unresolved-token report: to stdout for `-`, as JSON for
/// a `.json` path, as text for any other.
Future<void> _writeReport(TokenSet tokens, String path) async {
  final report = TokenReport.of(tokens);
  if (path == '-') {
    stdout.write(report.toText());
    return;
  }
  final text = path.toLowerCase().endsWith('.json')
      ? '${const JsonEncoder.withIndent('  ').convert(report.toJson())}\n'
      : report.toText();
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsString(text);
}

// --- watch mode ------------------------------------------------------------

/// Regenerates whenever a `.json` file under [input] changes, until the
/// process is interrupted.
///
/// A single file as the input is watched through its directory: an editor
/// saves by replacing the file, which a watch on the file itself does not
/// survive.
Future<void> _watch(
  List<String> inputs,
  Future<void> Function() generate, {
  required bool quiet,
}) async {
  final directories = <Directory>[];
  for (final input in inputs) {
    final directory = Directory(input).existsSync()
        ? Directory(input)
        : File(input).absolute.parent;
    if (!directory.existsSync()) {
      _fail('Nothing to watch: "$input" does not exist.');
      return;
    }
    directories.add(directory);
  }

  if (!quiet) {
    final shown = directories.map((d) => _shown(d.path)).join(', ');
    stdout.writeln(_dim(stdout, 'Watching $shown — Ctrl-C to stop.'));
  }

  // Several directories (the base tokens and each theme) feed one stream.
  final events = StreamController<FileSystemEvent>();
  var open = directories.length;
  for (final directory in directories) {
    directory.watch(recursive: true).listen(
      events.add,
      onError: events.addError,
      onDone: () {
        if (--open == 0) events.close();
      },
    );
  }

  await rebuildOn(
    events.stream.where(
      (event) => touchesTokens(
        event.path,
        event is FileSystemMoveEvent ? event.destination : null,
      ),
    ),
    () async {
      // A failure that has since been fixed should not outlive its run.
      exitCode = 0;
      await generate();
    },
  );
}

/// Whether a file event at [path], renamed to [destination] if it was a move,
/// is about a token file.
@visibleForTesting
bool touchesTokens(String path, String? destination) => [
      path,
      if (destination != null) destination,
    ].any((file) => p.extension(file).toLowerCase() == '.json');

/// Runs [rebuild] once per burst of [events], never two at a time.
///
/// Saving one file produces several events — editors write through a
/// temporary file — so [window] collapses a burst into a single rebuild.
/// Events arriving while a rebuild is running queue exactly one more, so no
/// change is missed and none piles up.
///
/// Returns once [events] is done and the last rebuild has finished.
@visibleForTesting
Future<void> rebuildOn(
  Stream<Object?> events,
  Future<void> Function() rebuild, {
  Duration window = const Duration(milliseconds: 150),
}) async {
  final finished = Completer<void>();
  var dirty = false;
  var closed = false;
  Future<void>? draining;

  Future<void> drain() async {
    while (dirty) {
      await Future<void>.delayed(window);
      // Every event seen up to here is covered by the rebuild about to run.
      dirty = false;
      await rebuild();
    }
    draining = null;
    if (closed && !finished.isCompleted) finished.complete();
  }

  final subscription = events.listen(
    (_) {
      dirty = true;
      draining ??= drain();
    },
    onDone: () {
      closed = true;
      if (draining == null && !finished.isCompleted) finished.complete();
    },
  );

  await finished.future;
  await subscription.cancel();
}

const _tokenTypes = [
  'color',
  'dimension',
  'typography',
  'shadow',
  'gradient',
  'border',
  'duration',
  'cubicBezier',
  'opacity',
];

ArgParser _buildArgParser() => ArgParser()
  ..addOption(
    'input',
    abbr: 'i',
    defaultsTo: 'tokens',
    help: 'Directory (searched recursively) or single Figma token JSON file.',
    valueHelp: 'path',
  )
  ..addOption(
    'output',
    abbr: 'o',
    defaultsTo: 'lib/generated/theme',
    help: 'Directory the generated Dart file is written to.',
    valueHelp: 'path',
  )
  ..addOption(
    'emitter',
    abbr: 'e',
    defaultsTo: 'colors',
    allowed: [
      'colors',
      'theme-extension',
      'constants',
      'material',
      'css',
      'scss',
      'json',
      'dtcg',
      'markdown',
    ],
    allowedHelp: {
      'colors': 'A class of static const Color members, plus palette maps.',
      'theme-extension':
          'A ThemeExtension subclass of colours, spacing, text styles\n'
              'and shadows that travels with the theme and animates\n'
              'between light and dark.',
      'material': 'A ColorScheme and ThemeData per theme.',
      'constants': 'Every token as a static const member.',
      'css': 'CSS custom properties.',
      'scss': 'SCSS variables.',
      'dtcg': 'W3C design-token JSON, aliases resolved.',
      'markdown': 'A reference table of the tokens.',
      'json': 'A JSON manifest of the resolved tokens.',
    },
    help: 'What to generate.',
  )
  ..addOption(
    'class-name',
    help: 'Name of the generated class. Defaults to\n'
        '${DartColorsEmitter.defaultClassName}, or '
        '${ThemeExtensionEmitter.defaultClassName} with\n'
        '--emitter theme-extension.',
    valueHelp: 'name',
  )
  ..addOption(
    'palette-class-name',
    defaultsTo: DartColorsEmitter.defaultPaletteClassName,
    help: 'Name of the generated palette-map class.\n(--emitter colors only.)',
    valueHelp: 'name',
  )
  ..addOption(
    'file-name',
    help: 'Name of the generated file. Defaults to\n'
        '${DartColorsEmitter.defaultFileName}, or '
        '${ThemeExtensionEmitter.defaultFileName} with\n'
        '--emitter theme-extension.',
    valueHelp: 'file.dart',
  )
  ..addOption(
    'material-import',
    defaultsTo: DartColorsEmitter.defaultMaterialImport,
    help: 'Import the generated file uses for Color. Pass\n'
        '${DartColorsEmitter.legacyMaterialImport} on Flutter below 3.47.',
    valueHelp: 'uri',
  )
  ..addMultiOption(
    'theme',
    help: 'A theme as name=path: files merged over the --input tokens.\n'
        'Repeat for more themes, e.g. --theme dark=tokens/dark.\n'
        '(Every emitter but colors.)',
    valueHelp: 'name=path',
  )
  ..addOption(
    'report',
    help: 'Write the invalid and unresolved tokens to a file: JSON for\n'
        'a .json path, text otherwise, or print the text with "-".',
    valueHelp: 'path',
  )
  ..addOption(
    'config',
    help: 'Settings file; options given here win. $_defaultConfig\n'
        'is read when present.',
    valueHelp: 'file.yaml',
  )
  ..addMultiOption(
    'include',
    help: 'Only generate these categories.',
    valueHelp: 'category',
  )
  ..addMultiOption(
    'exclude',
    help: 'Leave these categories out.',
    valueHelp: 'category',
  )
  ..addMultiOption(
    'type',
    help: 'Only generate these token types.',
    allowed: _tokenTypes,
  )
  ..addMultiOption(
    'exclude-type',
    help: 'Leave these token types out.',
    allowed: _tokenTypes,
  )
  ..addOption(
    'header-file',
    help: 'Text replacing the doc comment of a generated Dart file.',
    valueHelp: 'path',
  )
  ..addOption(
    'prefix',
    help: 'Prefix for names. (--emitter css and scss only.)',
    valueHelp: 'name',
  )
  ..addFlag(
    'css-dark-media',
    negatable: false,
    help: 'Also apply the dark theme under prefers-color-scheme.\n'
        '(--emitter css only.)',
  )
  ..addFlag(
    'swatches',
    negatable: false,
    help: 'Also declare a MaterialColor per group of 50–900 shades.\n'
        '(--emitter colors only.)',
  )
  ..addFlag(
    'stdout',
    negatable: false,
    help: 'Print the generated file instead of writing it.',
  )
  ..addFlag(
    'color-modifiers',
    negatable: false,
    help: 'Apply Tokens Studio lighten, darken, mix and alpha modifiers.',
  )
  ..addFlag(
    'contrast',
    negatable: false,
    help: 'Warn when an onX colour has too little WCAG contrast on X.',
  )
  ..addMultiOption(
    'contrast-pair',
    help: 'Check this pair instead. Repeatable.',
    valueHelp: 'foreground=background',
  )
  ..addOption(
    'min-contrast',
    defaultsTo: '4.5',
    help: 'The WCAG contrast ratio to require.',
    valueHelp: 'ratio',
  )
  ..addOption(
    'diff',
    help: 'Print how the tokens differ from those at this path.',
    valueHelp: 'path',
  )
  ..addOption(
    'diff-format',
    defaultsTo: 'text',
    allowed: ['text', 'markdown', 'json'],
    help: 'How --diff is printed. markdown and json print only the diff.',
  )
  ..addFlag(
    'fail-on-removed',
    negatable: false,
    help: 'Exit non-zero if --diff finds a removed token.',
  )
  ..addFlag(
    'palettes',
    defaultsTo: true,
    help: 'Also emit Map<String, Color> palettes grouped by category.\n'
        '(--emitter colors only.)',
  )
  ..addFlag(
    'strict',
    negatable: false,
    help: 'Exit non-zero if any token was skipped, e.g. a broken alias.\n'
        'Warnings are printed either way.',
  )
  ..addFlag(
    'check',
    negatable: false,
    help: 'Write nothing; exit non-zero if the generated file is missing or\n'
        'out of date. For CI.',
  )
  ..addFlag(
    'watch',
    abbr: 'w',
    negatable: false,
    help: 'Regenerate whenever a token file changes, until interrupted.\n'
        'A failing run is reported and watching continues.',
  )
  ..addFlag(
    'quiet',
    abbr: 'q',
    negatable: false,
    help: 'Suppress progress output. Warnings are still printed.',
  )
  ..addFlag('help', abbr: 'h', negatable: false, help: 'Show this usage.')
  ..addFlag('version', negatable: false, help: 'Print the version.');

String _usage(ArgParser parser) => '''
Generate Flutter Color constants from Figma design-token JSON.

Usage: dart run figma_tokens_gen [options]

${parser.usage}''';

/// Printed even under `--quiet`: a skipped token is not progress noise, it is
/// a token missing from the generated file.
void _reportWarnings(List<String> warnings) {
  for (final warning in warnings) {
    stderr.writeln('${_paint(stderr, '33', '⚠')} $warning');
  }
}

void _fail(String message) {
  stderr.writeln('${_paint(stderr, '31', '✗')} $message');
  exitCode = 1;
}

void _report(ConversionResult result, {required bool check}) {
  final files = result.inputFiles.length;
  stdout.writeln(
    _ok('Read ${_bold('$files')} token file${files == 1 ? '' : 's'}'),
  );
  for (final file in result.inputFiles) {
    stdout.writeln('    ${_dim(stdout, _shown(file))}');
  }
  stdout.writeln(
    _ok(
      '${check ? 'Up to date' : 'Wrote'} ${_bold('${result.colorCount}')} '
      'colour${result.colorCount == 1 ? '' : 's'} in '
      '${_bold('${result.categoryCount}')} '
      'categor${result.categoryCount == 1 ? 'y' : 'ies'}',
    ),
  );
  stdout.writeln('    ${_dim(stdout, _shown(result.outputFile))}');
}

// --- output styling --------------------------------------------------------

/// Colour only where it will be read by a person: a terminal, with `NO_COLOR`
/// (https://no-color.org) unset.
bool _colour(Stdout out) =>
    out.hasTerminal && !Platform.environment.containsKey('NO_COLOR');

String _paint(Stdout out, String code, String text) =>
    _colour(out) ? '\x1B[${code}m$text\x1B[0m' : text;

String _ok(String text) => '${_paint(stdout, '32', '✓')} $text';
String _dim(Stdout out, String text) => _paint(out, '2', text);
String _bold(String text) => _paint(stdout, '1', text);

/// A path as the user would type it: relative to where they are.
String _shown(String path) {
  final relative = p.relative(path);
  return relative.startsWith('..') ? path : relative;
}

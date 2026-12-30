# figma_tokens_gen

<p align="center">
  <a href="https://ctrlaltdev.me/figma_tokens_gen/">
    <img src="https://img.shields.io/badge/%E2%96%B6_LIVE_PLAYGROUND-Try_it_in_your_browser-0175C2?style=for-the-badge&logo=dart&logoColor=white&labelColor=0F172A" alt="Live playground: try it in your browser" height="44">
  </a>
</p>

Paste your own export and see the swatches and
the Dart file it generates, without installing anything.

[![pub package](https://img.shields.io/pub/v/figma_tokens_gen.svg)](https://pub.dev/packages/figma_tokens_gen)
[![pub points](https://img.shields.io/pub/points/figma_tokens_gen)](https://pub.dev/packages/figma_tokens_gen/score)
[![pub likes](https://img.shields.io/pub/likes/figma_tokens_gen)](https://pub.dev/packages/figma_tokens_gen/score)
[![CI](https://github.com/CtrlAltDevelop/figma_tokens_gen/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/CtrlAltDevelop/figma_tokens_gen/actions/workflows/ci.yml?query=branch%3Amain)
[![license: BSD-3-Clause](https://img.shields.io/badge/license-BSD--3--Clause-blue.svg)](https://github.com/CtrlAltDevelop/figma_tokens_gen/blob/main/LICENSE)
[![live playground](https://img.shields.io/badge/playground-live-brightgreen)](https://ctrlaltdev.me/figma_tokens_gen/)
[![Dart](https://img.shields.io/badge/Dart-%5E3.4-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-%E2%89%A53.44.0-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![last commit](https://img.shields.io/github/last-commit/CtrlAltDevelop/figma_tokens_gen/main)](https://github.com/CtrlAltDevelop/figma_tokens_gen/commits/main)

Generate Flutter `Color` constants and palette maps from Figma design-token
JSON exports.

Point it at the JSON your design team exports, and get a checked-in Dart file
with one `static const Color` per token — no runtime parsing, no asset lookup,
no string keys in your widget code.

```dart
Container(color: AppColors.primaryMain);
```

Or generate a `ThemeExtension` instead, when the palette has to change between
light and dark — see [ThemeExtension output](#themeextension-output).

## Requirements

| | Version |
| --- | --- |
| Dart SDK | 3.4.0 or newer |
| Flutter (for the generated code) | 3.44.0 or newer with the default `material_ui` import; 3.22.0 or newer with `--material-import package:flutter/material.dart` |

Flutter 3.44 moved the Material widgets into their own
[`material_ui`](https://pub.dev/packages/material_ui) package, so that is what
the generated file imports:

```yaml
dependencies:
  material_ui: ">=1.0.0 <2.0.0"
```

On a project still importing `package:flutter/material.dart`, pass
`--material-import package:flutter/material.dart` and the generated file will
use the old import instead. The generator itself is pure Dart and depends on
neither.

## Install

As a dev dependency in the project you want to generate into:

```bash
dart pub add --dev figma_tokens_gen
```

Or add it to `pubspec.yaml` yourself. It is a build-time tool, so it belongs in
`dev_dependencies` — it never ships in your app:

```yaml
dev_dependencies:
  figma_tokens_gen: ">=1.4.0 <2.0.0"
```

then:

```bash
dart pub get      # or: flutter pub get
```

Or install it globally, to use across projects without adding a dependency:

```bash
dart pub global activate figma_tokens_gen
```

## Use

```bash
dart run figma_tokens_gen --input tokens --output lib/generated/theme
```

| Option | Default | Meaning |
| --- | --- | --- |
| `-i, --input` | `tokens` | Directory (searched recursively) or a single JSON file |
| `-o, --output` | `lib/generated/theme` | Directory the generated file is written to |
| `-e, --emitter` | `colors` | What to generate: `colors`, `theme-extension`, `constants`, `material`, `css`, `scss`, `json`, `dtcg` or `markdown` |
| `--class-name` | per emitter | Name of the generated class |
| `--palette-class-name` | `AppColorPalette` | Name of the palette-map class (`colors` only) |
| `--file-name` | per emitter | Name of the generated file |
| `--material-import` | `package:material_ui/material_ui.dart` | Import the generated file uses for `Color` |
| `--no-palettes` | _(palettes on)_ | Skip the `Map<String, Color>` class (`colors` only) |
| `-w, --watch` | off | Regenerate whenever a token file changes, until interrupted |
| `--check` | off | Write nothing; exit non-zero if the generated file is missing or out of date |
| `--theme name=path` | none | A theme: files merged over `--input` (every emitter but `colors`). Repeatable |
| `--type`, `--exclude-type` | all | Token types to generate or leave out |
| `--swatches` | off | Also declare `MaterialColor` swatches (`colors` only) |
| `--header-file path` | built in | Doc comment of the generated Dart file |
| `--prefix name` | none | Name prefix (`css` and `scss` only) |
| `--css-dark-media` | off | The dark theme also applies under `prefers-color-scheme` (`css` only) |
| `--stdout` | off | Print the generated file instead of writing it |
| `--diff-format` | `text` | How `--diff` prints: `text`, `markdown` or `json` |
| `--fail-on-removed` | off | Exit non-zero if `--diff` finds a removed token |
| `--report path` | none | Write the invalid and unresolved tokens: JSON for `.json`, text otherwise, `-` to print |
| `--strict` | off | Exit non-zero if any token was skipped |
| `-q, --quiet` | off | Suppress progress output (warnings still print) |

## Input

Every top-level object is a **category**; objects inside it are **tokens**, or
further groups of tokens. Three value shapes are accepted, so you should not
have to change your export settings:

```json
{
  "primary": {
    "main":       { "$value": { "hex": "#3B5BFF" }, "$type": "color" },
    "light":      { "$value": "#8FA3FF" },
    "extraLight": "#E4E9FF"
  }
}
```

- **DTCG** — `{"$value": ...}`, the current format: the W3C draft that Figma's
  own variable export and recent Tokens Studio versions write
- **Legacy** — `{"value": ...}`, written by older Figma token plugins
- **Bare** — the value directly

Both the current `$`-prefixed export and older exports work as-is, so upgrading
your Figma plugin does not require changing anything here — and the two shapes
can be mixed within a single file, which is what a partly re-exported token set
looks like in practice.

Colour values may be `#RGB`, `#RGBA`, `#RRGGBB`, `#RRGGBBAA`, a CSS
`rgb()`, `rgba()`, `hsl()` or `hsla()` string, a `{"hex": ...}`
map with an optional `a` (or `alpha`) field, `{"r":…, "g":…, "b":…, "a":…}`
channels in either 0–1 or 0–255 form, or the W3C colour object Figma's variable
export writes — `{"colorSpace": "srgb", "components": [r, g, b], "alpha": …,
"hex": …}`. Its `alpha` is applied to the `hex`, which carries none; components
in a colour space other than `srgb` are not converted, so those tokens need a
`hex`.

Non-colour tokens (spacing, typography) and plugin metadata keys (`$extensions`,
`$themes`, `$metadata`) are skipped. A token is not a colour when it declares
another type — `$type`, or `type` in the legacy shape, on the token or on a
group above it — which is what keeps a font weight of `"700"` from being read
as the hex colour `#770000`. Tokens that declare no type are taken as colours
when their value parses as one. Inside an input directory, Tokens Studio's
`$themes.json` and `$metadata.json` are skipped as files.

### Nested groups

Groups nest to any depth, which is how Figma's own Variables export writes a
name like `color/brand/primary`. The top-level key stays the category and the
rest becomes the token name:

```json
{
  "color": {
    "brand": { "primary": { "$value": "#3B5BFF" } },
    "surface": { "$value": "#F7F8FA" }
  }
}
```

```dart
static const Color colorBrandPrimary = Color(0xFF3B5BFF);
static const Color colorSurface = Color(0xFFF7F8FA);
```

The palette key drops the category the same way it always has, so the token
above is `AppColorPalette.color['brandPrimary']`.

### Aliases

A `{group.token}` value is followed to the token it names — the reference a
semantic layer uses to point at a primitive one:

```json
{
  "primitive": { "blue500": { "$value": "#3B5BFF" } },
  "action":    { "primary": { "$value": "{primitive.blue500}" } }
}
```

Both `AppColors.primitiveBlue500` and `AppColors.actionPrimary` come out as
`Color(0xFF3B5BFF)`. References resolve after every input file is merged, so
the primitive may live in a different file from the token pointing at it —
which is how Tokens Studio splits them. Chains and `/`-separated paths work
too.

A reference that names nothing, or a cycle, is **reported rather than silently
dropped**:

```
Warning: Token "action/primary" references "{primitive.blue600}", which no
token defines. It was skipped.
```

Warnings go to stderr and print even under `--quiet`, because a skipped token
is a token missing from the generated file, not progress noise. The rest of the
tokens still generate; pass `--strict` to make a warning fail the run, which is
what you want in CI. Pass `TokenParser(resolveAliases: false)` to go back to
treating a reference as an ordinary unparseable value.

## Output

```dart
// GENERATED CODE - DO NOT MODIFY BY HAND
import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  // primary
  static const Color primaryMain = Color(0xFF3B5BFF);
  static const Color primaryExtraLight = Color(0xFFE4E9FF);
}

/// The same tokens grouped by category, for lookup by name.
abstract final class AppColorPalette {
  /// Tokens under the `primary` category.
  static const Map<String, Color> primary = {
    'main': Color(0xFF3B5BFF),
    'extraLight': Color(0xFFE4E9FF),
  };
}
```

Member names are `category` + `Token` in lowerCamelCase — `primary`/`extraLight`
becomes `primaryExtraLight`. Names that would collide with a Dart reserved word
get a trailing underscore; names starting with a digit get a `$` prefix. Palette
map keys are strings, so they keep the token name as authored — a `500` token is
`AppColorPalette.gray['500']`.

Because nesting is flattened, two tokens can ask for the same name —
`brand/primary` and `brandPrimary` both want `colorBrandPrimary`. The second
one gets a `2` suffix and a comment in the generated file saying so, since two
members of one name (or two identical keys in a `const` map) would not compile.

The output contains **no timestamp**, so re-running the generator with unchanged
tokens produces no diff.

## ThemeExtension output

Constants are the right answer when one palette serves the whole app. When the
palette has to change — light and dark, or a per-brand theme —
`--emitter theme-extension` generates a
[`ThemeExtension`](https://api.flutter.dev/flutter/material/ThemeExtension-class.html)
instead, so the colours travel with the theme:

```bash
dart run figma_tokens_gen -i tokens -o lib/generated/theme \
  --emitter theme-extension
```

```dart
@immutable
class AppColorsTheme extends ThemeExtension<AppColorsTheme> {
  const AppColorsTheme({required this.primaryMain, ...});

  /// The values exactly as exported from Figma.
  static const AppColorsTheme figma = AppColorsTheme(
    primaryMain: Color(0xFF3B5BFF),
    ...
  );

  final Color primaryMain;

  @override
  AppColorsTheme copyWith({Color? primaryMain, ...}) => ...;

  @override
  AppColorsTheme lerp(ThemeExtension<AppColorsTheme>? other, double t) => ...;
}

/// `context.appColorsTheme`, in place of
/// `Theme.of(context).extension<AppColorsTheme>()!`.
extension AppColorsThemeContext on BuildContext { ... }
```

Register the exported values, override what a dark theme changes, and read
them anywhere:

```dart
MaterialApp(
  theme: ThemeData(extensions: const [AppColorsTheme.figma]),
  darkTheme: ThemeData(
    extensions: [AppColorsTheme.figma.copyWith(surfacePage: Colors.black)],
  ),
);

Container(color: context.appColorsTheme.primaryMain);
```

`copyWith` and `lerp` cover every token, so a theme change animates like the
rest of Material, and the `BuildContext` getter falls back to
`AppColorsTheme.figma` when a theme carries no extension — a widget never
reads a null palette. `--class-name` renames the class and the getter with it;
`--palette-class-name` and `--no-palettes` belong to the `colors` emitter and
are ignored here.

## Spacing, typography and shadow tokens

With `--emitter theme-extension` the extension carries more than colours.
Tokens by `$type` (or `type`) become:

| `$type` | Dart field | Value |
| --- | --- | --- |
| `dimension`, `spacing`, `sizing`, `borderRadius` | `double` | `16`, `"16px"`, `"1rem"` (16px per rem) |
| `typography` | `TextStyle` | `fontFamily`, `fontSize`, `fontWeight` (`700` or `"bold"`), `lineHeight` (`1.5`, `"150%"`, `"24px"`), `letterSpacing` |
| `shadow`, `boxShadow` | `List<BoxShadow>` | one layer or a list: `x`/`offsetX`, `y`/`offsetY`, `blur`, `spread`, `color` |
| `opacity` | `double` | `0.38` or `"38%"`, between 0 and 1; anything else is reported |
| `gradient`, `linearGradient` | `LinearGradient` | a list of stops, or `{"angle": 90, "stops": [...]}`; see [below](#gradient-border-and-motion-tokens) |
| `border`, `stroke` | `BorderSide` | `{"color": "#CCC", "width": "2px", "style": "solid"}` |
| `duration` | `Duration` | `"150ms"`, `"0.5s"` or a bare number of milliseconds |
| `cubicBezier`, `easing` | `Cubic` | `[0.4, 0, 0.2, 1]` |

Aliases work everywhere, including inside a typography or shadow value
(`"fontFamily": "{font.family}"`). `copyWith` takes each, and `lerp` uses
`TextStyle.lerp` and `BoxShadow.lerpList` — a spacing is interpolated as a
number — so a theme change animates all of them. The `colors` emitter still
writes colours only; the other kinds are left out of it.

### Gradient, border and motion tokens

```json
{
  "gradient": {
    "$type": "gradient",
    "hero": { "$value": { "angle": 90, "stops": [
      { "color": "#FF0000", "position": 0 },
      { "color": "{color.white}", "position": "100%" }
    ] } }
  },
  "border": { "$type": "border", "thin": { "$value": { "color": "#CCCCCC", "width": "2px" } } },
  "motion": {
    "fast":     { "$type": "duration",    "$value": "150ms" },
    "standard": { "$type": "cubicBezier", "$value": [0.4, 0, 0.2, 1] }
  }
}
```

```dart
gradientHero: LinearGradient(begin: Alignment(-1.0, 0.0), end: Alignment(1.0, 0.0),
    colors: <Color>[Color(0xFFFF0000), Color(0xFFFFFFFF)], stops: <double>[0.0, 1.0]),
borderThin: BorderSide(color: Color(0xFFCCCCCC), width: 2.0),
motionFast: Duration(milliseconds: 150),
motionStandard: Cubic(0.4, 0.0, 0.2, 1.0),
```

- **Gradients.** `angle` is in degrees (`90` or `"90deg"`, default `180`, top to
  bottom) and sets `begin` and `end`. Each stop has a `color` (an alias works)
  and an optional `position`, `0.5` or `"50%"`; with no positions the stops are
  spread evenly, and positions must be given on all stops or none. Fewer than
  two stops is reported and skipped. `lerp` is `LinearGradient.lerp`.
- **Borders and strokes.** `color` is required; `width` defaults to `1` and
  takes the same forms as a spacing; `style` is `solid`, `dashed`, `dotted` or
  `none`. `none` becomes `BorderStyle.none`; the other three are a solid
  `BorderSide`, since Flutter has no dashed border side. `lerp` is
  `BorderSide.lerp`.
- **Durations.** Negative or unreadable values are reported. `lerp` interpolates
  the microseconds.
- **Easings.** Exactly four numbers, `[x1, y1, x2, y2]`, with both x values in
  0 to 1 (an alias works in a coordinate). `lerp` switches at `t = 0.5`, since
  a curve has nothing to interpolate.

As above, `copyWith` takes each, and the `colors` emitter leaves them out.

## Themes

`--theme name=path` adds a theme. Its files are merged over the `--input`
tokens and the result resolved as a whole, so a theme states only what differs
and an alias in the base follows the override:

```bash
dart run figma_tokens_gen -i tokens/light -o lib/generated/theme \
  --emitter theme-extension --theme dark=tokens/dark
```

The generated class gets one const instance per theme next to `figma` (the
`--input` tokens): `AppColorsTheme.dark`. A token the theme does not define
keeps the default's value. Names are camel-cased (`High Contrast` becomes
`highContrast`).

```dart
MaterialApp(
  theme: ThemeData(extensions: const [AppColorsTheme.figma]),
  darkTheme: ThemeData(extensions: const [AppColorsTheme.dark]),
);
```

Library callers pass `themePaths: {'dark': 'tokens/dark'}` to
`TokenConverter.convert`, or `TokenParser.parseThemes` the decoded documents.

## Invalid and unresolved tokens

Warnings name what was skipped but not how much, or why. `--report` collects
it: a count per kind — unresolved references, alias cycles, invalid values —
and every token behind it, including per theme.

```bash
dart run figma_tokens_gen --report build/token-report.json   # JSON for CI
dart run figma_tokens_gen --report -                         # text, to stdout
```

From code, `TokenReport.of(tokens)` gives `isClean`, `countsByKind`, `toText()`
and `toJson()`; each `TokenSet.issues` entry is a `TokenIssue` with a `kind`,
the `token` and the message.

## More emitters

`--emitter` also takes:

| Value | Writes | Class |
| --- | --- | --- |
| `material` | `app_theme.dart`: a `ColorScheme` and `ThemeData` per theme | `MaterialThemeEmitter` |
| `css` | `tokens.css`: custom properties on `:root`, themes as `[data-theme="name"]` | `CssVariablesEmitter` |
| `json` | `tokens.json`: a manifest of resolved tokens | `JsonManifestEmitter` |

For `material`, a colour named after a `ColorScheme` role (`primary`,
`on-primary`) fills it; Material derives the rest from `primary`. A theme with
`dark` in its name is a dark scheme.

## Constants, SCSS, Markdown and DTCG output

| Value | Writes | Class |
| --- | --- | --- |
| `constants` | `app_tokens.dart`: every token as a `static const` (`AppTokens.space4`), and a class per theme (`AppTokensDark`) | `DartConstantsEmitter` |
| `scss` | `_tokens.scss`: `$color-primary`, themes as `$dark-color-primary` | `ScssEmitter` |
| `markdown` | `tokens.md`: a table per token type, a column per theme | `MarkdownEmitter` |
| `dtcg` | `tokens.tokens.json`: nested W3C design tokens with aliases resolved | `DtcgEmitter` |

`dtcg` converts a legacy or mixed export into one clean shape that this package
reads back. Themes are written under `$extensions.figma_tokens_gen.themes` for
other tools; reading the file back loads the default theme only.

## Swatches

`--swatches` (`DartColorsEmitter(emitSwatches: true)`) adds a `MaterialColor`
for every group of shades named `50`, `100` … `900` that has a `500`:

```dart
static const MaterialColor blueSwatch = MaterialColor(0xFF2196F3, <int, Color>{
  100: Color(0xFFBBDEFB),
  500: Color(0xFF2196F3),
});
```

## CSS and SCSS options

`--prefix ds` (`prefix: 'ds'`) gives `--ds-color-primary`. `--css-dark-media`
(`CssVariablesEmitter(darkMediaQuery: true)`) repeats the dark theme (the one
named `dark`, else the first with `dark` in its name) under
`@media (prefers-color-scheme: dark)`, applied while the page sets no
`data-theme`.

## Filtering types and printing the output

`--type color,dimension` or `--exclude-type shadow` narrows by token type
(`color`, `dimension`, `typography`, `shadow`, `gradient`, `border`,
`duration`, `cubicBezier`, `opacity`); in code,
`tokens.filterTypes(include: {'color'})`. `--stdout` prints the generated file
and writes nothing; in code, `convert(dryRun: true)` and read `result.source`.
`--header-file` replaces the doc comment of the Dart emitters' files.

## Filtering categories

`--include color,space` generates only those categories, `--exclude motion`
leaves some out. Aliases into an excluded category still resolve. In code:
`tokens.filterCategories(include: {'color'})`.

## Config file

Options can live in `figma_tokens_gen.yaml` (or `--config path`), keyed by
their long names. Command-line options win; paths are relative to the working
directory.

```yaml
input: tokens
emitter: theme-extension
exclude: [motion]
theme:
  dark: tokens-dark
contrast: true
```

This is a small subset of YAML: `key: value`, lists, and one level of map.

## Gradients, modifiers and expressions

- `radialGradient` and `sweepGradient` types, or a `"type": "radial"` /
  `"sweep"` (`"conic"`) inside a gradient value, give `RadialGradient` and
  `SweepGradient`. A theme cannot change a gradient's shape.
- `--color-modifiers` (`TokenParser(applyColorModifiers: true)`) applies Tokens
  Studio `lighten`, `darken`, `mix` (`srgb`) and `alpha`; `lighten` and
  `darken` also work in `hsl`. Other spaces are reported and skipped.
- Dimension values may be arithmetic: `"{space.base} * 2 + 1px"`, with
  `+ - * /` and parentheses.

## Contrast and diff

```sh
dart run figma_tokens_gen --contrast --strict          # onX on X, WCAG 4.5:1
dart run figma_tokens_gen --contrast-pair color/text=color/page --min-contrast 7
dart run figma_tokens_gen --diff previous-tokens       # added, removed, changed
```

`--diff` compares the default theme. In code: `checkContrast(tokens)` and
`TokenDiff.between(before, after)`.

For CI, `--diff-format markdown` prints a table to post on a pull request
(`TokenDiff.toMarkdown()`), `json` the same as data (both leave the progress
report out, so the output can be piped), and `--fail-on-removed`
fails the run when a token has disappeared.

## Multiple files

When `--input` is a directory, every `.json` file under it is read in sorted
path order and merged. Categories and nested groups combine; a token declared
twice is taken from the file that sorts last. Sorting is what makes the merge
deterministic across machines and CI.

The merge happens before aliases are resolved, so a reference can cross files
in either direction — a semantic file may point at primitives that sort after
it.

## Library API

Every stage is separately usable when the CLI is not enough — for example to
fetch tokens over HTTP, or to emit a different shape of code:

```dart
import 'package:figma_tokens_gen/figma_tokens_gen.dart';

// Parse without touching the filesystem.
final tokens = const TokenParser().parseJson(jsonString);
print('${tokens.colorCount} colours in ${tokens.categories.length} categories');
for (final warning in tokens.warnings) print(warning);

// Or several documents at once, so aliases can resolve across them.
const parser = TokenParser();
final merged = parser.parseDocuments([
  parser.documentOf(primitivesJson),
  parser.documentOf(semanticJson),
]);

// Emit with your own class names.
final source = const DartColorsEmitter(className: 'BrandColors').emit(tokens);

// Or the same tokens as a ThemeExtension.
final theme = const ThemeExtensionEmitter(className: 'BrandTheme').emit(tokens);

// Or run the whole pipeline.
final result = await TokenConverter().convert(
  inputPath: 'tokens',
  outputPath: 'lib/generated/theme',
);
```

Where `dart:io` is not available — a Flutter web app, a browser playground, a
sandboxed plugin — import `package:figma_tokens_gen/core.dart` instead. It is
the same library without `TokenConverter`, the one part that reads and writes
files:

```dart
import 'package:figma_tokens_gen/core.dart';

final tokens = const TokenParser().parseJson(jsonFromAnHttpCall);
final source = const DartColorsEmitter().emit(tokens);
```

That is what the [live
playground](https://ctrlaltdev.me/figma_tokens_gen/) runs: the real
parser and emitter, compiled to JavaScript.

To generate something the two built-in emitters do not — CSS variables,
Compose tokens, a JSON manifest — implement `TokenEmitter` and pass it to
`TokenConverter`. The parser and CLI need no changes.

## Watch mode

While tokens are still moving, `--watch` regenerates on every change under the
input path and keeps going until you interrupt it:

```bash
dart run figma_tokens_gen -i tokens -o lib/generated/theme --watch
```

One save often reaches the filesystem as several events — editors write
through a temporary file — so a burst is collapsed into a single run, and two
runs never overlap. A run that fails is reported and watching continues, which
is what you want when a file is saved halfway through an edit. Theme
directories are watched too, and a rerun only rereads the files that changed:
`TokenConverter` keeps what it decoded and checks each file's size and
modification time (a file saved in the last two seconds is always reread).
Pass `incremental: false` to turn that off.

```
✗ TokenParseException: Invalid JSON: Unexpected character (in tokens/semantic.json)
```

`--watch` and `--check` are mutually exclusive: `--check` writes nothing, so
there is nothing for a rerun to redo.

## Wiring it into a build

Add it to whatever runs your codegen, next to `build_runner`:

```bash
dart run figma_tokens_gen -i tokens -o lib/generated/theme -q --strict
dart format lib/generated/theme
```

Commit the generated file. Checking it in keeps builds reproducible and makes
token changes visible in review.

In CI, `--check` fails the build when the committed file no longer matches the
tokens, without touching the working tree:

```bash
dart run figma_tokens_gen -i tokens -o lib/generated/theme --check
```

## Development

```bash
dart pub get
dart analyze
dart test
```

The [live playground](https://ctrlaltdev.me/figma_tokens_gen/) is a
Flutter web app in [`demo/`](demo), deployed to GitHub Pages on every push to
`main`. It is a package of its own, excluded from the published archive:

```bash
cd demo && flutter run -d chrome
```

Issues: <https://github.com/CtrlAltDevelop/figma_tokens_gen/issues>

## License

BSD-3-Clause

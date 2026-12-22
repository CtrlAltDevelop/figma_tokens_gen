import 'models/color_token.dart';
import 'models/design_tokens.dart';

/// Narrows a [TokenSet] to some categories.
extension TokenFilter on TokenSet {
  /// A copy holding only the categories named in [include] (all of them when it
  /// is empty) and not named in [exclude], themes included. Names are matched
  /// without regard to case. A colour's category is its top-level group; any
  /// other token's is the first segment of its path (`space` for `space/4`).
  ///
  /// Filtering happens after aliases are resolved, so a kept token may point at
  /// an excluded one. Issues of excluded categories are dropped too.
  TokenSet filterCategories({
    Set<String> include = const {},
    Set<String> exclude = const {},
  }) {
    if (include.isEmpty && exclude.isEmpty) return this;
    final wanted = {for (final name in include) name.toLowerCase()};
    final unwanted = {for (final name in exclude) name.toLowerCase()};
    bool keeps(String path) {
      final category = path.split('/').first.toLowerCase();
      return (wanted.isEmpty || wanted.contains(category)) &&
          !unwanted.contains(category);
    }

    TokenSet apply(TokenSet set) {
      final dropped = {
        for (final issue in set.issues)
          if (issue.kind != TokenIssueKind.rootToken && !keeps(issue.token))
            issue.message,
      };
      return TokenSet(
        [
          for (final c in set.categories)
            if (keeps(c.name)) c,
        ],
        warnings: [
          for (final w in set.warnings)
            if (!dropped.contains(w)) w,
        ],
        issues: [
          for (final i in set.issues)
            if (!dropped.contains(i.message)) i,
        ],
        spacings: [
          for (final t in set.spacings)
            if (keeps(t.name)) t,
        ],
        shadows: [
          for (final t in set.shadows)
            if (keeps(t.name)) t,
        ],
        typographies: [
          for (final t in set.typographies)
            if (keeps(t.name)) t,
        ],
        gradients: [
          for (final t in set.gradients)
            if (keeps(t.name)) t,
        ],
        borders: [
          for (final t in set.borders)
            if (keeps(t.name)) t,
        ],
        durations: [
          for (final t in set.durations)
            if (keeps(t.name)) t,
        ],
        easings: [
          for (final t in set.easings)
            if (keeps(t.name)) t,
        ],
        opacities: [
          for (final t in set.opacities)
            if (keeps(t.name)) t,
        ],
        themes: {
          for (final theme in set.themes.entries) theme.key: apply(theme.value),
        },
      );
    }

    return apply(this);
  }
}

import 'models/color_token.dart';
import 'models/design_tokens.dart';

/// Every token a run skipped, gathered for a person to read or a CI job to
/// parse. Built from [TokenSet.issues] of the default theme and of each theme.
class TokenReport {
  const TokenReport._(this.issues, this.tokenCount);

  /// Collects the issues of [tokens] and its themes. An issue a theme merely
  /// inherits from the default set is listed once, against the default.
  factory TokenReport.of(TokenSet tokens) {
    final issues = [...tokens.issues];
    final seen = {for (final i in issues) '${i.token}\u0000${i.message}'};
    for (final entry in tokens.themes.entries) {
      for (final issue in entry.value.issues) {
        if (seen.add('${issue.token}\u0000${issue.message}')) {
          issues.add(issue.inTheme(entry.key));
        }
      }
    }
    return TokenReport._(issues, tokens.tokenCount);
  }

  final List<TokenIssue> issues;

  /// How many tokens made it into the generated file.
  final int tokenCount;

  bool get isClean => issues.isEmpty;

  Map<TokenIssueKind, int> get countsByKind {
    final counts = <TokenIssueKind, int>{};
    for (final issue in issues) {
      counts[issue.kind] = (counts[issue.kind] ?? 0) + 1;
    }
    return counts;
  }

  static const _titles = {
    TokenIssueKind.unresolvedReference: 'Unresolved references',
    TokenIssueKind.aliasCycle: 'Alias cycles',
    TokenIssueKind.aliasTooDeep: 'Alias chains too deep',
    TokenIssueKind.referenceToGroup: 'References to a group',
    TokenIssueKind.invalidValue: 'Invalid values',
    TokenIssueKind.rootToken: 'Tokens outside a category',
  };

  /// A readable report, one section per kind of problem.
  String toText() {
    if (isClean) return 'No invalid or unresolved tokens ($tokenCount ok).\n';
    final buffer = StringBuffer()
      ..writeln('$tokenCount token(s) generated, ${issues.length} skipped.');
    for (final kind in TokenIssueKind.values) {
      final ofKind = issues.where((i) => i.kind == kind).toList();
      if (ofKind.isEmpty) continue;
      buffer
        ..writeln()
        ..writeln('${_titles[kind]} (${ofKind.length})');
      for (final issue in ofKind) {
        final theme = issue.theme == null ? '' : '[${issue.theme}] ';
        buffer.writeln('  - $theme${issue.token}: ${issue.message}');
      }
    }
    return buffer.toString();
  }

  /// A machine-readable report: `tokens`, a `summary` of counts by kind name,
  /// and every issue.
  Map<String, Object?> toJson() => {
        'tokens': tokenCount,
        'summary': {
          for (final entry in countsByKind.entries) entry.key.name: entry.value,
        },
        'issues': [
          for (final issue in issues)
            {
              'kind': issue.kind.name,
              'token': issue.token,
              if (issue.theme != null) 'theme': issue.theme,
              'message': issue.message,
            },
        ],
      };
}

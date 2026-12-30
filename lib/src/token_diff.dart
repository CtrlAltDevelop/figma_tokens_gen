import 'dart:convert';

import 'flat_tokens.dart';
import 'models/color_token.dart';

/// One token that differs between two sets. [before] is `null` for an added
/// token, [after] for a removed one; values are as [flattenTokens] gives them.
typedef TokenChange = ({
  String name,
  String type,
  Object? before,
  Object? after,
});

/// What changed from one [TokenSet] to another (default themes only).
class TokenDiff {
  const TokenDiff._(this.added, this.removed, this.changed);

  factory TokenDiff.between(TokenSet before, TokenSet after) {
    Map<(String, String), Object> index(TokenSet set) => {
          for (final t in flattenTokens(set)) (t.type, t.name): t.value,
        };
    final old = index(before);
    final now = index(after);
    return TokenDiff._(
      [
        for (final e in now.entries)
          if (!old.containsKey(e.key))
            (name: e.key.$2, type: e.key.$1, before: null, after: e.value),
      ],
      [
        for (final e in old.entries)
          if (!now.containsKey(e.key))
            (name: e.key.$2, type: e.key.$1, before: e.value, after: null),
      ],
      [
        for (final e in now.entries)
          if (old.containsKey(e.key) &&
              jsonEncode(old[e.key]) != jsonEncode(e.value))
            (
              name: e.key.$2,
              type: e.key.$1,
              before: old[e.key],
              after: e.value,
            ),
      ],
    );
  }

  final List<TokenChange> added;
  final List<TokenChange> removed;
  final List<TokenChange> changed;

  bool get isEmpty => added.isEmpty && removed.isEmpty && changed.isEmpty;

  /// One line per token: `+` added, `-` removed, `~` changed.
  String toText() {
    if (isEmpty) return 'No token changes.\n';
    String show(Object? value) => value is String ? value : jsonEncode(value);
    return [
      '${added.length} added, ${removed.length} removed, '
          '${changed.length} changed.',
      for (final c in added) '+ ${c.name} (${c.type}): ${show(c.after)}',
      for (final c in removed) '- ${c.name} (${c.type}): ${show(c.before)}',
      for (final c in changed)
        '~ ${c.name} (${c.type}): ${show(c.before)} -> ${show(c.after)}',
      '',
    ].join('\n');
  }

  /// The changes as a Markdown table, for a pull-request comment.
  String toMarkdown() {
    if (isEmpty) return 'No token changes.\n';
    String cell(Object? value) => value == null
        ? ''
        : (value is String ? value : jsonEncode(value))
            .replaceAll('|', r'\|')
            .replaceAll('<', '&lt;')
            .replaceAll(RegExp(r'[\r\n]+'), ' ');
    String row(String change, TokenChange c) => '| $change | ${cell(c.name)} | '
        '${c.type} | ${cell(c.before)} | ${cell(c.after)} |';
    return [
      '**${added.length} added, ${removed.length} removed, '
          '${changed.length} changed.**',
      '',
      '| Change | Token | Type | Before | After |',
      '| --- | --- | --- | --- | --- |',
      for (final c in added) row('added', c),
      for (final c in removed) row('removed', c),
      for (final c in changed) row('changed', c),
      '',
    ].join('\n');
  }

  Map<String, Object?> toJson() {
    List<Map<String, Object?>> list(List<TokenChange> changes) => [
          for (final c in changes)
            {
              'name': c.name,
              'type': c.type,
              if (c.before case final v?) 'before': v,
              if (c.after case final v?) 'after': v,
            },
        ];
    return {
      'added': list(added),
      'removed': list(removed),
      'changed': list(changed),
    };
  }
}

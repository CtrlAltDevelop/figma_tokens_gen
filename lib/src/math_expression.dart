/// Evaluates the arithmetic a dimension token may hold, such as
/// `{space.base} * 2 + 1px`. Internal to the package.
library;

/// Longer than any real expression; bounds the recursion on a hostile one.
const int _maxLength = 500;

final RegExp _lexeme = RegExp(
  r'\s*(\{[^{}]+\}|(?:\d+\.?\d*|\.\d+)(?:px|rem|em)?|[-+*/()])\s*',
  caseSensitive: false,
);

/// The value of [source] with `+ - * /` and parentheses, or `null` if it is not
/// such an expression or has no finite result. [term] reads a number (with its
/// unit) or a `{reference}`, returning `null` if it cannot.
double? evaluateExpression(String source, double? Function(String) term) {
  final text = source.trim();
  if (text.isEmpty || text.length > _maxLength) return null;
  final lexemes = <String>[];
  var end = 0;
  while (end < text.length) {
    final match = _lexeme.matchAsPrefix(text, end);
    if (match == null) return null;
    lexemes.add(match[1]!);
    end = match.end;
  }

  var at = 0;
  String? peek() => at < lexemes.length ? lexemes[at] : null;
  late double? Function() sum;

  double? factor() {
    final next = peek();
    if (next == null) return null;
    at++;
    if (next == '-') {
      final value = factor();
      return value == null ? null : -value;
    }
    if (next == '(') {
      final value = sum();
      if (peek() != ')') return null;
      at++;
      return value;
    }
    return term(next);
  }

  double? product() {
    var value = factor();
    while (value != null && (peek() == '*' || peek() == '/')) {
      final operator = lexemes[at++];
      final right = factor();
      if (right == null) return null;
      value = operator == '*' ? value * right : value / right;
    }
    return value;
  }

  sum = () {
    var value = product();
    while (value != null && (peek() == '+' || peek() == '-')) {
      final operator = lexemes[at++];
      final right = product();
      if (right == null) return null;
      value = operator == '+' ? value + right : value - right;
    }
    return value;
  };

  final result = sum();
  return at == lexemes.length && result != null && result.isFinite
      ? result
      : null;
}

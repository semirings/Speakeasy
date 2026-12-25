/// Speakeasy D4M extension: associative-array vocabulary.
///
/// Each command compiles to an `Op` (see ast.dart) whose arguments are plain
/// strings and expressions. A host hands those ops to a [D4mSession], which
/// checks the names and writes one Julia statement per op. The session's
/// [D4mSession.script] and [D4mSession.outputSymbol] are what a D4M.jl backend
/// runs. Speakeasy never runs Julia itself.
///
/// The Julia names are the ones in D4M.jl/doc/d4m-name-map.md.
library;

import '../core/core.dart';

/// Adds the D4M commands to [registry]:
///   `add A and B into C`                           -> `C = A + B`
///   `lift A into AA`                               -> `AA = @lift(A)`
///   `unlift AA into A`                             -> `A = @drop(AA)` (the reverse of lift)
///   `multiply A and B into C`                      -> `C = A * B` (matrix product)
///   `multiply the transpose of A and A into E`     -> `E = sqin(A)`
///   `multiply A and the transpose of A into E`     -> `E = sqout(A)`
///   `multiply elementwise A and B into C`          -> `C = A .* B`
///   `subtract B from A into C`                     -> `C = A - B`
///   `put A into B`   or   `B = A`                -> `B = A`
///   `put column "x" of A into V`                   -> `V = A[:, "x,"]`
///   `put row "x" of A into V`                      -> `V = A["x,", :]`
///   `put the sum of A by col into T`               -> `T = sum(A, 1)` (one total per column)
///   `put the sum of A by row into T`               -> `T = sum(A, 2)` (one total per row)
///   `put the words of column "x" of A into W`      -> `W = words2col(A[:, "x,"])`
///                                                     (one `word|w` column per word, value 1)
///   `select from A where row startsWith "x" into B`
///                                                  -> `B = A[StartsWith("x"), :]`
///
/// `select` takes the rows and columns of A that pass a test, one test per axis,
/// joined by `and`: `select from A where row startsWith "clip|" and col is "x" into B`.
/// A test is `is "k"` (that one key), `startsWith "p"` (or `starts with`),
/// `endsWith "s"` (or `ends with`), `contains "t"`, or `between "lo" and "hi"`
/// (inclusive, over the sorted keys). An axis with no test keeps everything.
///
/// `sum` is D4M.jl's: an array whose values are strings is counted as present or
/// absent first, so its sums are counts of entries; numeric arrays are summed.
///
/// `words` is D4M.jl's `words2col`: the rows of A stay the rows, and each lower-cased
/// word of 4 letters or more in the text becomes a column `word|<word>` with value 1.
/// Only a column can be split (`put the words of row "x" ...` is an error).
///
///   `remove stop words from W`                     -> `W = remove_stopwords(W)`
///                                                     (English; W itself changes)
///
/// Taking a column or row out of an array (A itself changes):
///   `subtract|sub|remove column "x" from A`        -> `A = A - A[:, "x,"]`
///   `subtract|sub|remove row "x" from A`           -> `A = A - A["x,", :]`
///   `A - column "x"`   `A - row "x"`   `A - "x"`   (a bare key is a column)
///
/// A column or row may be named `column "x"` / `col "x"` / `row "x"`, or by a
/// colon, as in D4M's own `A(:, "x")` and `A("x", :)`: `:"x"` is a column and
/// `"x":` is a row. The same spellings work after `put ... of A into V`.
///
/// D4M.jl's `A - B` keeps A's entries where B has none, which is how a column
/// or row is taken out.
///
/// `add`, `multiply`, `subtract` and `put` are also base commands (`add 1 to x`,
/// `multiply x by 2`, `subtract 1 from x`, `put x into y`). For `add`, `multiply`
/// and `put` the base form is tried first and these are tried when it is not a
/// parse or leaves words unread; `subtract` tries these first, because
/// `subtract "x" from A` is also a base command that only fails when it runs.
void registerD4m(CommandRegistry registry) {
  registry.addFallback('add', _add);
  registry.addFallback('multiply', _multiply);
  registry.addFallback('subtract', _subtract, first: true);
  registry.addFallback('put', _put);
  registry.add('lift', _lift);
  registry.add('select', _select);
  registry.add('unlift', _unlift);
  registry.add('sub', _removeVerb);
  registry.add('remove', _removeVerb);
  registry.setLead(_minus);
  registry.setCopyOp('d4m_copy');
}

/// `add A and B into C`. Starts on the word after `add`.
Stmt _add(CommandParser p, int line) {
  final String a = p.name();
  p.expect('and');
  final String b = p.name();
  p.expect('into');
  return Op(line, 'd4m_add', <String, Object>{'a': a, 'b': b, 'into': p.name()});
}

/// `subtract B from A into C` (two arrays) or `subtract column "x" from A`
/// (take a column or row out of A). Starts on the word after `subtract`.
Stmt _subtract(CommandParser p, int line) {
  if (_startsSlice(p)) return _removeSlice(p, line);
  final String b = p.name();
  p.expect('from');
  final String a = p.name();
  p.expect('into');
  return Op(line, 'd4m_subtract', <String, Object>{'a': a, 'b': b, 'into': p.name()});
}

/// `sub column "x" from A`, `remove row "x" from A`. Starts on the verb.
Stmt _removeVerb(CommandParser p, int line) {
  final String verb = p.word(); // sub | remove
  if (verb == 'remove' && p.peekWord() == 'stop' && p.peekWord(1) == 'words') {
    p.expect('stop');
    p.expect('words');
    p.expect('from');
    return Op(line, 'd4m_stopwords', <String, Object>{'a': p.name()});
  }
  return _removeSlice(p, line);
}

/// `A - column "x"`, `A - "x"`, `A - :"x"`, `A - "r":`. Starts on the array name.
/// Anything else after the minus is not this form (`A - B`), and the line is
/// read as the base language reads it.
Stmt _minus(CommandParser p, int line) {
  final String a = p.name();
  p.expectSym('-');
  if (!_startsSlice(p)) throw p.error('expected a column or row after "-"');
  final (String, Expr) slice = _readSlice(p);
  return Op(line, 'd4m_remove', <String, Object>{'axis': slice.$1, 'key': slice.$2, 'a': a});
}

/// `<slice> from A`.
Stmt _removeSlice(CommandParser p, int line) {
  final (String, Expr) slice = _readSlice(p);
  p.expect('from');
  return Op(line, 'd4m_remove', <String, Object>{'axis': slice.$1, 'key': slice.$2, 'a': p.name()});
}

/// True when the words ahead name a column or row: a `column`/`col`/`row` word
/// before an expression, a leading colon, or a string literal.
bool _startsSlice(CommandParser p) {
  if (p.isSym(':') || p.peekIsString()) return true;
  final String? w = p.peekWord();
  return (w == 'column' || w == 'col' || w == 'row') && p.peekStartsExpression(1);
}

/// A column or row key: `column|col "x"`, `row "x"`, `:"x"` (a column),
/// `"x":` (a row), or a bare `"x"` (a column). Returns the axis, `col` or
/// `row`, and the key.
(String, Expr) _readSlice(CommandParser p) {
  if (p.acceptSym(':')) return ('col', p.expr());
  if (p.accept('column') || p.accept('col')) return ('col', p.expr());
  if (p.accept('row')) return ('row', p.expr());
  final Expr key = p.expr();
  if (p.acceptSym(':')) return ('row', key);
  return ('col', key);
}

/// `unlift AA into A`: values that were lifted into column keys (`c1|v1`) go
/// back to values. Starts on `unlift`.
Stmt _unlift(CommandParser p, int line) {
  p.word(); // unlift
  final String a = p.name();
  p.expect('into');
  return Op(line, 'd4m_unlift', <String, Object>{'a': a, 'into': p.name()});
}

/// `lift A into AA`. Starts on `lift`.
Stmt _lift(CommandParser p, int line) {
  p.word(); // lift
  final String a = p.name();
  p.expect('into');
  return Op(line, 'd4m_lift', <String, Object>{'a': a, 'into': p.name()});
}

/// `multiply [elementwise] <operand> and <operand> into C`, where an operand
/// is `A` or `the transpose of A`. Starts on the word after `multiply`.
Stmt _multiply(CommandParser p, int line) {
  final bool elementwise = p.accept('elementwise');
  final (String, bool) left = _operand(p);
  p.expect('and');
  final (String, bool) right = _operand(p);
  p.expect('into');
  return Op(line, 'd4m_multiply', <String, Object>{
    'a': left.$1,
    'b': right.$1,
    'transpose_a': left.$2 ? 'yes' : 'no',
    'transpose_b': right.$2 ? 'yes' : 'no',
    'elementwise': elementwise ? 'yes' : 'no',
    'into': p.name(),
  });
}

(String, bool) _operand(CommandParser p) {
  if (p.accept('the')) {
    p.expect('transpose');
    p.expect('of');
    return (p.name(), true);
  }
  return (p.name(), false);
}

/// `put column "x" of A into V`: a column or row copied out of an array. Starts
/// on the word after `put`. The column or row is named as in [_readSlice].
Stmt _put(CommandParser p, int line) {
  if (p.peekWord() == 'the' && p.peekWord(1) == 'sum') return _sum(p, line);
  if (p.peekWord() == 'the' && p.peekWord(1) == 'words') return _words(p, line);
  final (String, Expr) slice = _readSlice(p);
  p.expect('of');
  final String a = p.name();
  p.expect('into');
  return Op(line, 'd4m_pick', <String, Object>{
    'axis': slice.$1,
    'key': slice.$2,
    'a': a,
    'into': p.name(),
  });
}

/// `the sum of A by col into T` (after `put`): one total per column, or per row
/// with `by row`. Starts on `the`.
Stmt _sum(CommandParser p, int line) {
  p.expect('the');
  p.expect('sum');
  p.expect('of');
  final String a = p.name();
  p.expect('by');
  final String axis = _axisWord(p);
  p.expect('into');
  return Op(line, 'd4m_sum', <String, Object>{'a': a, 'axis': axis, 'into': p.name()});
}

/// `the words of column "x" of A into W` (after `put`): the text in a column
/// split into words, one `word|w` column each. Starts on `the`.
Stmt _words(CommandParser p, int line) {
  p.expect('the');
  p.expect('words');
  p.expect('of');
  final (String, Expr) slice = _readSlice(p);
  if (slice.$1 != 'col') throw p.error('the words come from a column: put the words of column "x" of A into W');
  p.expect('of');
  final String a = p.name();
  p.expect('into');
  return Op(line, 'd4m_words', <String, Object>{'key': slice.$2, 'a': a, 'into': p.name()});
}

/// `row`, or `col` / `column`, as `row` or `col`.
String _axisWord(CommandParser p) {
  if (p.accept('row')) return 'row';
  if (p.accept('col') || p.accept('column')) return 'col';
  throw p.error('expected row or col but found ${p.current}');
}

/// `select from A where <test> [and <test>] into B`, one test per axis. Starts
/// on `select`.
Stmt _select(CommandParser p, int line) {
  p.word(); // select
  p.expect('from');
  final Map<String, Object> args = <String, Object>{'a': p.name()};
  p.expect('where');
  do {
    final String axis = _axisWord(p);
    if (args.containsKey('${axis}_mode')) {
      throw p.error('there is already a test on the $axis; give each of row and col at most one');
    }
    _readTest(p, axis, args);
  } while (p.accept('and'));
  p.expect('into');
  args['into'] = p.name();
  return Op(line, 'd4m_select', args);
}

/// One test after `row` or `col`: `is "k"`, `startsWith "p"`, `endsWith "s"`,
/// `contains "t"`, `between "lo" and "hi"`. Puts `<axis>_mode`, `<axis>_a` and
/// (for between) `<axis>_b` into [args]. The operands are read with
/// [CommandParser.operand], so the `and` that joins tests is not taken as part of one.
void _readTest(CommandParser p, String axis, Map<String, Object> args) {
  final String w = p.word();
  String mode;
  switch (w) {
    case 'is':
      mode = 'is';
    case 'startswith':
      mode = 'startswith';
    case 'starts':
      p.expect('with');
      mode = 'startswith';
    case 'endswith':
      mode = 'endswith';
    case 'ends':
      p.expect('with');
      mode = 'endswith';
    case 'contains':
      mode = 'contains';
    case 'between':
      mode = 'between';
    default:
      throw p.error('expected is, startsWith, endsWith, contains or between after $axis but found $w');
  }
  args['${axis}_mode'] = mode;
  args['${axis}_a'] = p.operand();
  if (mode == 'between') {
    p.expect('and');
    args['${axis}_b'] = p.operand();
  }
}

/// Names a script may not give an array: Julia's own words and the names the
/// statements below call.
const Set<String> d4mReservedNames = <String>{
  'baremodule', 'begin', 'break', 'catch', 'const', 'continue', 'do', 'else',
  'elseif', 'end', 'export', 'false', 'finally', 'for', 'function', 'global',
  'if', 'import', 'let', 'local', 'macro', 'module', 'quote', 'return',
  'struct', 'true', 'try', 'using', 'while', 'nothing', 'missing', 'pi', 'im',
  'Inf', 'NaN', 'Main', 'Base', 'Core', 'Assoc', 'D4M', 'sum', 'sqin', 'sqout',
  'StartsWith', 'EndsWith', 'Contains', 'Between', 'words2col', 'remove_stopwords',
  'transpose', 'val2col', 'eval', 'include', 'println', 'print', 'show',
};

/// Collects what a D4M script does: checks each name and writes the Julia
/// statement for it.
///
/// A host makes one per run, giving the node's input names (and the output
/// name, if the node has one), and passes every op the runtime hands to its
/// `Io.operate` to [operate]. When the script has finished, [script] is the
/// Julia to run and [outputSymbol] the variable to read the result from.
class D4mSession {
  D4mSession({required Iterable<String> inputs, this.output}) {
    for (final String name in inputs) {
      _checkName(name, 'an input');
      _known.add(name);
    }
    if (output != null) _checkName(output!, 'the output');
  }

  /// The node's output name, or null to use the last name a script wrote into.
  final String? output;

  final Set<String> _known = <String>{};
  final List<String> _statements = <String>[];
  String? _last;

  /// The Julia statements so far, one per line.
  String get script => _statements.join('\n');

  /// The variable holding the result. A script that never wrote one is an
  /// error when there is no named output; a named output must have been written
  /// or be an input.
  String get outputSymbol {
    final String? name = output ?? _last;
    if (name == null) throw ScriptError('the script produced nothing');
    if (!_known.contains(name)) {
      throw ScriptError('the script never made "$name"; end it with "into $name" or change the output name');
    }
    return _id(name);
  }

  /// Handles one op; returns the Julia statement it became.
  Future<String> operate(Map<String, Object?> op) async {
    final String statement = _statement(op);
    _statements.add(statement);
    return statement;
  }

  String _statement(Map<String, Object?> op) {
    switch (op['op']) {
      case 'd4m_add':
        return _assign(op, (String into) => '${_id(into)} = ${_use(op['a'])} + ${_use(op['b'])}');
      case 'd4m_subtract':
        // `subtract B from A`: A is what is taken from, so Julia's A - B.
        return _assign(op, (String into) => '${_id(into)} = ${_use(op['a'])} - ${_use(op['b'])}');
      case 'd4m_unlift':
        return _assign(op, (String into) => '${_id(into)} = @drop(${_use(op['a'])})');
      case 'd4m_lift':
        return _assign(op, (String into) => '${_id(into)} = @lift(${_use(op['a'])})');
      case 'd4m_multiply':
        return _assign(op, (String into) => '${_id(into)} = ${_product(op)}');
      case 'd4m_pick':
        return _assign(op, (String into) => '${_id(into)} = ${_slice(op)}');
      case 'd4m_sum':
        // D4M.jl: sum(A, 1) sums down the columns, sum(A, 2) across the rows.
        return _assign(op, (String into) =>
            '${_id(into)} = sum(${_use(op['a'])}, ${op['axis'] == 'row' ? 2 : 1})');
      case 'd4m_copy':
        return _assign(op, (String into) => '${_id(into)} = ${_use(op['a'])}');
      case 'd4m_stopwords':
        // D4M.jl: remove_stopwords(W) drops the stop-word columns of W itself.
        final String a = _use(op['a']);
        return _assign(<String, Object?>{'into': op['a']}, (String into) => '${_id(into)} = remove_stopwords($a)');
      case 'd4m_words':
        // D4M.jl: words2col(A[:, "x,"]), the text of the column as `word|w` columns.
        return _assign(op, (String into) =>
            '${_id(into)} = words2col(${_slice(<String, Object?>{...op, 'axis': 'col'})})');
      case 'd4m_select':
        return _assign(op, (String into) =>
            '${_id(into)} = ${_use(op['a'])}[${_selector(op, 'row')}, ${_selector(op, 'col')}]');
      case 'd4m_remove':
        // The array loses the column or row: A = A - A[:, "x,"].
        return _assign(<String, Object?>{...op, 'into': op['a']},
            (String into) => '${_id(into)} = ${_use(op['a'])} - ${_slice(op)}');
      default:
        throw ScriptError('there is no D4M command "${op['op']}"');
    }
  }

  /// `A[:, "x,"]` or `A["x,", :]` for the op's axis, key and array.
  String _slice(Map<String, Object?> op) {
    // D4M keys end with the separator: "x" means the one key x, written "x,".
    final String raw = '${op['key']}';
    final String key = _julia(raw.endsWith(',') ? raw : '$raw,');
    final String a = _use(op['a']);
    return op['axis'] == 'row' ? '$a[$key, :]' : '$a[:, $key]';
  }

  /// The Julia selector for one axis of a `select`: `:` when it has no test.
  String _selector(Map<String, Object?> op, String axis) {
    final Object? mode = op['${axis}_mode'];
    if (mode == null) return ':';
    final String a = '${op['${axis}_a']}';
    if (a.isEmpty) throw ScriptError('the $axis test needs some text');
    switch (mode) {
      case 'is':
        // As in _slice: the key written with D4M's trailing separator.
        return _julia(a.endsWith(',') ? a : '$a,');
      case 'startswith':
        return 'StartsWith(${_julia(a)})';
      case 'endswith':
        return 'EndsWith(${_julia(a)})';
      case 'contains':
        return 'Contains(${_julia(a)})';
      case 'between':
        final String b = '${op['${axis}_b']}';
        if (b.isEmpty) throw ScriptError('the $axis test needs some text');
        return 'Between(${_julia(a)}, ${_julia(b)})';
    }
    throw ScriptError('there is no $axis test "$mode"');
  }

  String _product(Map<String, Object?> op) {
    final String a = _use(op['a']);
    final String b = _use(op['b']);
    final bool ta = op['transpose_a'] == 'yes';
    final bool tb = op['transpose_b'] == 'yes';
    if (op['elementwise'] == 'yes') {
      return '${ta ? 'transpose($a)' : a} .* ${tb ? 'transpose($b)' : b}';
    }
    if (a == b && ta && !tb) return 'sqin($a)';
    if (a == b && !ta && tb) return 'sqout($a)';
    return '${ta ? 'transpose($a)' : a} * ${tb ? 'transpose($b)' : b}';
  }

  /// Checks and records the `into` name, after the statement's own names have
  /// been checked, so `add A and B into A` is fine.
  String _assign(Map<String, Object?> op, String Function(String into) make) {
    final String into = '${op['into']}';
    _checkName(into, 'a result');
    final String statement = make(into);
    _known.add(into);
    _last = into;
    return statement;
  }

  String _use(Object? name) {
    final String n = '$name';
    if (!_known.contains(n)) {
      final String have = _known.isEmpty ? 'there are no arrays yet' : 'the arrays are ${_known.join(', ')}';
      throw ScriptError('there is no array "$n"; $have');
    }
    return _id(n);
  }

  /// The Julia variable for the array called [name]. `in` is a Julia word, so
  /// it is written `_in`, the same name a backend binds the input under.
  static String _id(String name) => name == 'in' ? '_in' : name;

  static void _checkName(String name, String role) {
    if (d4mReservedNames.contains(name)) {
      throw ScriptError('"$name" is a Julia name and cannot name $role');
    }
  }

  /// [text] as a Julia string literal.
  static String _julia(String text) {
    final String body = text
        .replaceAll(r'\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll(r'$', r'\$')
        .replaceAll('\n', r'\n');
    return '"$body"';
  }
}

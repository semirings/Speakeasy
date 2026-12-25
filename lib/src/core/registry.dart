/// The table of commands that extensions add to the base language.
///
/// The base parser knows its own commands. An extension (blender, d4m) adds
/// either
///   * a new command word (`move`, `render`): [add], or
///   * a new form of a base command (`create cube`, `delete object`): [addForm],
///     chosen by the word that follows the base command.
///
/// Each entry is a parse function that reads its arguments through a
/// [CommandParser] and returns a statement (usually an `Op`). Nothing here
/// names an extension: the core never imports `extensions/`.
library;

import 'ast.dart';
import 'parser.dart' show CommandParser;

/// Reads one command. It starts on the command's first word (for a form, on the
/// word after the base command) and returns the statement, leaving the line end
/// to the parser. [line] is the statement's line.
typedef CommandParse = Stmt Function(CommandParser p, int line);

class CommandRegistry {
  CommandRegistry() : _frozen = false;

  CommandRegistry._none() : _frozen = true;

  /// The empty registry a Parser uses when it is given none. It cannot be added to.
  static final CommandRegistry none = CommandRegistry._none();

  final bool _frozen;
  final Map<String, CommandParse> _commands = <String, CommandParse>{};
  final Map<String, CommandParse> _forms = <String, CommandParse>{};
  final Map<String, CommandParse> _fallbacks = <String, CommandParse>{};
  final Set<String> _firstFallbacks = <String>{};
  CommandParse? _lead;

  /// The op that copies something an extension holds, or null.
  String? get copyOp => _copyOp;
  String? _copyOp;

  /// Registers the op for `put A into B` (or `B = A`) when A is not a variable
  /// of the script: the thing named A belongs to the extension. The runtime
  /// sends `{'op': [op], 'a': A, 'into': B}`.
  void setCopyOp(String op) {
    _checkOpen();
    if (_copyOp != null) throw StateError('a copy op is already registered');
    _copyOp = op;
  }

  /// Registers a new command word. It becomes a reserved word: a variable or
  /// handler can no longer be called [word]. A word the base already uses must
  /// go through [addForm].
  void add(String word, CommandParse parse) {
    _checkOpen();
    final String key = word.toLowerCase();
    if (_commands.containsKey(key)) {
      throw StateError('the command "$key" is already registered');
    }
    _commands[key] = parse;
  }

  /// Registers a form of the base command [command], chosen when the word
  /// after it is [word]: `addForm('create', 'cube', ...)` makes `create cube`.
  void addForm(String command, String word, CommandParse parse) {
    _checkOpen();
    final String key = _formKey(command, word);
    if (_forms.containsKey(key)) {
      throw StateError('"$command $word" is already registered');
    }
    _forms[key] = parse;
  }

  /// Registers what the base command [command] tries when its own form does
  /// not parse: `addFallback('set', ...)` lets an extension handle
  /// `set the bbone_segments of ...` when `bbone_segments` is not a base
  /// property. The function starts on the word after the command. One per
  /// command.
  ///
  /// With [first] the fallback is tried before the base form instead of after
  /// it: for a command whose base form would parse the extension's words and
  /// then fail only when it runs (`subtract "ca1" from A` is a fine base
  /// command until it tries to use "ca1" as a number). If the fallback does not
  /// parse, the base form is read as usual.
  void addFallback(String command, CommandParse parse, {bool first = false}) {
    _checkOpen();
    final String key = command.toLowerCase();
    if (_fallbacks.containsKey(key)) {
      throw StateError('"$command" already has a fallback');
    }
    _fallbacks[key] = parse;
    if (first) _firstFallbacks.add(key);
  }

  /// True when the fallback for [command] was registered with `first`.
  bool fallbackFirst(String command) => _firstFallbacks.contains(command.toLowerCase());

  /// Registers how a statement that starts with a plain name may be read before
  /// it is taken as a message to a handler: `A - "ca1"` starts with the name A.
  /// The function starts on that name. It must be a whole line or throw a
  /// ParseError, in which case the line is read as a message after all. One
  /// per registry.
  void setLead(CommandParse parse) {
    _checkOpen();
    if (_lead != null) throw StateError('a lead is already registered');
    _lead = parse;
  }

  /// The lead function, or null.
  CommandParse? get lead => _lead;

  /// The fallback for the base command [command], or null.
  CommandParse? fallback(String command) => _fallbacks[command.toLowerCase()];

  /// The parse function for the command word [lower], or null.
  CommandParse? command(String lower) => _commands[lower];

  /// The parse function for `[command] [word]`, or null.
  CommandParse? form(String command, String word) =>
      _forms[_formKey(command, word)];

  bool hasCommand(String lower) => _commands.containsKey(lower);

  /// The registered command words, sorted.
  List<String> get commandWords => _commands.keys.toList()..sort();

  /// The registered forms as `command word`, sorted.
  List<String> get forms => _forms.keys.toList()..sort();

  void _checkOpen() {
    if (_frozen) throw StateError('CommandRegistry.none cannot be changed; make a CommandRegistry()');
  }

  static String _formKey(String command, String word) =>
      '${command.toLowerCase()} ${word.toLowerCase()}';
}

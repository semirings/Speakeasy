/// Finding Blender's names by what they mean.
///
/// [BlenderVocab] holds every operator, operator argument and property a script
/// can name, with Blender's own one-line descriptions, and searches them by
/// words: "handle type" finds `bbone_handle_type_start`, "add grease pencil"
/// finds `object.grease_pencil_add`. The friendly phrases in
/// `blender_synonyms.dart` are searched too.
///
/// The data is a TSV built from the API association array by
/// `BlenderTools/build_vocab.py`. Pure Dart: no Flutter, no files read here.
library;

import 'blender_synonyms.dart';

/// One enum choice of an argument or property.
class VocabOption {
  const VocabOption(this.id, this.doc);
  final String id;
  final String doc;
}

/// One nameable thing. [kind] is `operator`, `arg` (an operator's argument) or
/// `prop` (a property).
class VocabEntry {
  VocabEntry({
    required this.kind,
    required this.name,
    this.where = '',
    this.type = '',
    this.label = '',
    this.doc = '',
    this.options = const <VocabOption>[],
  });

  final String kind;

  /// `object.grease_pencil_add`, `levels`, `bbone_handle_type_start`.
  final String name;

  /// arg: the operator it belongs to. prop: the structs that have it.
  final String where;

  /// ENUM, INT, FLOAT, BOOLEAN, STRING, ...; empty for operators.
  final String type;

  /// The label Blender shows in its menus (operators only).
  final String label;
  final String doc;
  final List<VocabOption> options;

  /// Friendly phrases for this name from the synonym table.
  List<String> friendly = const <String>[];

  /// What to write in a script: a friendly phrase when there is one.
  String get preferred => friendly.isEmpty ? name : friendly.first;

  @override
  String toString() => '$kind $name';
}

class VocabHit {
  const VocabHit(this.entry, this.score);
  final VocabEntry entry;
  final int score;
}

final RegExp _word = RegExp(r'[a-z0-9]+');

List<String> _tokens(String s) =>
    _word.allMatches(s.toLowerCase()).map((Match m) => m.group(0)!).toList();

class _Row {
  _Row(VocabEntry e)
      : entry = e,
        nameTokens = _tokens(e.name).toSet(),
        labelTokens = _tokens(e.label).toSet(),
        friendlyTokens = <String>{for (final String p in e.friendly) ..._tokens(p)},
        docTokens = _tokens(e.doc).toSet(),
        joined = e.name.toLowerCase().replaceAll('.', '_'),
        phrases = <String>{for (final String p in e.friendly) p};

  final VocabEntry entry;
  final Set<String> nameTokens;
  final Set<String> labelTokens;
  final Set<String> friendlyTokens;
  final Set<String> docTokens;
  final String joined;
  final Set<String> phrases;
}

/// What to offer while a script line is being typed.
///
/// [start] is where in the text the phrase being completed begins; replace
/// `text.substring(start)` (up to the cursor) with one of [options].
class Completion {
  const Completion(this.start, this.options);
  final int start;
  final List<String> options;

  /// [text] with the phrase from [start] to [end] replaced by [option].
  String apply(String text, int end, String option) =>
      text.substring(0, start) + option + text.substring(end);
}

class BlenderVocab {
  BlenderVocab(Iterable<VocabEntry> entries) : entries = List<VocabEntry>.of(entries) {
    final Map<String, List<String>> propPhrases = _invert(blenderPropertySynonyms);
    final Map<String, List<String>> opPhrases = _invert(blenderOperatorSynonyms);
    for (final VocabEntry e in this.entries) {
      if (e.kind == 'prop') e.friendly = propPhrases[e.name] ?? const <String>[];
      if (e.kind == 'operator') e.friendly = opPhrases[e.name] ?? const <String>[];
      _rows.add(_Row(e));
    }
  }

  /// Reads the TSV that `build_vocab.py` writes (header line first).
  factory BlenderVocab.fromTsv(String tsv) {
    final List<VocabEntry> out = <VocabEntry>[];
    final List<String> lines = tsv.split('\n');
    for (int i = 1; i < lines.length; i++) {
      final String line = lines[i];
      if (line.isEmpty) continue;
      final List<String> c = line.split('\t').map(_unescape).toList();
      if (c.length < 7) continue;
      out.add(VocabEntry(
        kind: c[0],
        name: c[1],
        where: c[2],
        type: c[3],
        label: c[4],
        doc: c[5],
        options: _options(c[6]),
      ));
    }
    return BlenderVocab(out);
  }

  final List<VocabEntry> entries;
  final List<_Row> _rows = <_Row>[];

  /// The entry of [kind] called [name] (case-insensitive; an operator's
  /// separators `.`/`_` and spaces are interchangeable), or null. For an
  /// argument [name] is `operator.argument`.
  VocabEntry? lookup(String kind, String name) {
    final String want = _norm(name);
    for (final _Row r in _rows) {
      if (r.entry.kind != kind) continue;
      final String have = kind == 'arg'
          ? _norm('${r.entry.where}.${r.entry.name}')
          : _norm(r.entry.name);
      if (have == want) return r.entry;
    }
    return null;
  }

  /// The best matches for the words in [query], best first. Every word must
  /// match something (a name part, a friendly phrase, a label, or Blender's
  /// description). [kind] limits the search to operators, args or props.
  List<VocabHit> search(String query, {int limit = 25, String? kind}) {
    final List<String> q = _tokens(query);
    if (q.isEmpty) return const <VocabHit>[];
    final String joined = q.join('_');
    final String spaced = q.join(' ');
    final List<VocabHit> hits = <VocabHit>[];
    for (final _Row r in _rows) {
      if (kind != null && r.entry.kind != kind) continue;
      int total = 0;
      bool ok = true;
      for (final String t in q) {
        final int s = _wordScore(r, t);
        if (s == 0) {
          ok = false;
          break;
        }
        total += s;
      }
      if (!ok) continue;
      if (r.joined == joined) {
        total += 100;
      } else if (r.joined.contains(joined)) {
        total += 15;
      }
      if (r.phrases.contains(spaced)) total += 60;
      if (r.entry.kind == 'arg') total -= 3;
      hits.add(VocabHit(r.entry, total));
    }
    hits.sort((VocabHit a, VocabHit b) {
      final int byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final int byLength = a.entry.name.length.compareTo(b.entry.name.length);
      return byLength != 0 ? byLength : a.entry.name.compareTo(b.entry.name);
    });
    return hits.length <= limit ? hits : hits.sublist(0, limit);
  }

  /// Names and friendly phrases that start with [prefix] (spaces and
  /// underscores are interchangeable), for completion as you type.
  List<String> complete(String prefix, {String? kind, int limit = 20}) {
    final String p = _norm(prefix);
    if (p.isEmpty) return const <String>[];
    final Set<String> out = <String>{};
    for (final _Row r in _rows) {
      if (kind != null && r.entry.kind != kind) continue;
      if (r.entry.kind != 'arg' && r.joined.startsWith(p)) out.add(r.entry.name);
      for (final String ph in r.entry.friendly) {
        if (_norm(ph).startsWith(p)) out.add(ph);
      }
    }
    final List<String> sorted = out.toList()
      ..sort((String a, String b) {
        final int byLength = a.length.compareTo(b.length);
        return byLength != 0 ? byLength : a.compareTo(b);
      });
    return sorted.length <= limit ? sorted : sorted.sublist(0, limit);
  }

  // `run operator <phrase>` up to `on` / `with`, and `set [the] <phrase>` up to `of`.
  static final RegExp _operatorLine =
      RegExp(r'^(\s*run\s+operator\s+)((?:(?!\b(?:on|with)\b).)*)$', caseSensitive: false);
  static final RegExp _propertyLine =
      RegExp(r'^(\s*set\s+(?:the\s+)?)((?:(?!\bof\b).)*)$', caseSensitive: false);

  /// Suggestions for the line being typed, given the text before the cursor, or
  /// null when the cursor is not at a place Blender names go. Only the last
  /// line counts. Prefixes of names and phrases come first; if there are none,
  /// the words are searched ("handle type" suggests the handle properties).
  Completion? suggest(String beforeCursor, {int limit = 6}) {
    final int lineStart = beforeCursor.lastIndexOf('\n') + 1;
    final String line = beforeCursor.substring(lineStart);
    String? kind;
    Match? m = _operatorLine.firstMatch(line);
    if (m != null) {
      kind = 'operator';
    } else {
      m = _propertyLine.firstMatch(line);
      if (m != null) kind = 'prop';
    }
    if (m == null || kind == null) return null;
    final String typed = m.group(2)!.trimRight();
    if (typed.trim().isEmpty) return null;
    final int start = lineStart + m.group(1)!.length;

    List<String> options = complete(typed, kind: kind, limit: limit);
    if (options.isEmpty) {
      options = <String>[
        for (final VocabHit h in search(typed, kind: kind, limit: limit)) h.entry.preferred
      ];
    }
    // Nothing to offer once the phrase is already exactly one of the options.
    options = options.where((String o) => _norm(o) != _norm(typed)).toList();
    return options.isEmpty ? null : Completion(start, options);
  }

  static int _wordScore(_Row r, String t) {
    if (r.nameTokens.contains(t)) return 10;
    if (r.friendlyTokens.contains(t)) return 8;
    if (r.labelTokens.contains(t)) return 6;
    if (t.length >= 2) {
      if (r.nameTokens.any((String n) => n.startsWith(t))) return 5;
      if (r.friendlyTokens.any((String n) => n.startsWith(t)) ||
          r.labelTokens.any((String n) => n.startsWith(t))) {
        return 4;
      }
    }
    if (r.docTokens.contains(t)) return 2;
    if (t.length >= 3 && r.docTokens.any((String n) => n.startsWith(t))) return 1;
    return 0;
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

  static Map<String, List<String>> _invert(Map<String, String> table) {
    final Map<String, List<String>> out = <String, List<String>>{};
    table.forEach((String phrase, String name) {
      out.putIfAbsent(name, () => <String>[]).add(phrase);
    });
    return out;
  }

  static String _unescape(String s) =>
      s.contains('\\') ? s.replaceAllMapped(RegExp(r'\\(.)'), (Match m) => m.group(1)!) : s;

  static final RegExp _optionStart = RegExp(r'^([A-Za-z0-9_\-]+)=');

  static List<VocabOption> _options(String s) {
    if (s.isEmpty) return const <VocabOption>[];
    final List<String> ids = <String>[];
    final List<String> docs = <String>[];
    for (final String part in s.split(';')) {
      final Match? m = _optionStart.firstMatch(part);
      if (m != null) {
        ids.add(m.group(1)!);
        docs.add(part.substring(m.end));
      } else if (docs.isNotEmpty) {
        docs[docs.length - 1] = '${docs.last};$part';
      }
    }
    return <VocabOption>[for (int i = 0; i < ids.length; i++) VocabOption(ids[i], docs[i])];
  }
}

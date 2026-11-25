/// Speakeasy Blender extension: Blender API vocabulary.
///
/// Adds commands and Blender noun forms to the base language by registering
/// them (see [registerBlender]); the base parser names none of them. Each
/// command compiles to an `Op` node that the runtime hands to `Io.operate`; the
/// host (Whetstone) turns that into Blender Python.
library;

import '../core/core.dart';
import 'blender_synonyms.dart';

/// The shapes `create <shape>` accepts.
const Set<String> blenderShapes = <String>{
  'cube', 'sphere', 'plane', 'cylinder', 'cone', 'camera', 'light',
};

/// Adds the Blender commands to [registry]:
///   `create <shape> ["name"] [at x, y, z]`
///   `delete object "name"`
///   `move|rotate|scale ["object"] "name" to|by x, y, z | (x, y, z)`  (scale also `by 2`)
///   `render [to "file"]`
///   `select [also] [object] "name"` | `select none`; `make [object] "name" active`
///   `parent [object] "c" to [object] "p" [as <type>] [keeping transform]`; `unparent [object] "c" [keeping transform]`
///   `run operator <module>.<name> [on <kind> "name"] [with <name> <value>, ...]`
///   `set [the] <property> of <kind> "name" [of <kind> "name"] to <value>`
void registerBlender(CommandRegistry registry) {
  for (final String shape in blenderShapes) {
    registry.addForm('create', shape, _createShape);
  }
  registry.addForm('delete', 'object', _deleteObject);
  for (final String word in <String>['move', 'rotate', 'scale']) {
    registry.add(word, _transform);
  }
  registry.add('render', _render);
  registry.addFallback('set', _setProperty);
  registry.add('run', _runOperator);
  registry.add('select', _select);
  registry.add('make', _makeActive);
  registry.add('parent', _parent);
  registry.add('unparent', _unparent);
}

/// `select [also] [object] "Eye"` or `select none`. Replaces the selection, or
/// with `also` adds to it. Compiles to `{op: select, mode: replace|add|none, object}`.
Stmt _select(CommandParser p, int line) {
  p.word(); // select
  if (p.accept('none')) return Op(line, 'select', <String, Object>{'mode': 'none'});
  final bool also = p.accept('also');
  p.accept('object');
  return Op(line, 'select',
      <String, Object>{'mode': also ? 'add' : 'replace', 'object': p.expr()});
}

/// `make [object] "Eye" active`. Compiles to `{op: activate, object}`.
Stmt _makeActive(CommandParser p, int line) {
  p.word(); // make
  p.accept('object');
  final Expr target = p.expr();
  p.expect('active');
  return Op(line, 'activate', <String, Object>{'object': target});
}

/// `parent [object] "Hand" to [object] "Arm" [as <type>] [keeping transform]`
/// where `<type>` is words like `armature`, `automatic weights`, `envelope
/// weights`, `empty groups`, or `bone "Upper"`; the default is a plain object
/// parent. Compiles to `{op: parent, child, parent, type, bone?, keep_transform?}`.
Stmt _parent(CommandParser p, int line) {
  p.word(); // parent
  p.accept('object');
  final Expr child = p.expr();
  p.expect('to');
  p.accept('object');
  final Map<String, Object> a = <String, Object>{'child': child, 'parent': p.expr()};
  final List<String> type = <String>[];
  if (p.accept('as')) {
    while (p.atWord && !p.isWord('keeping')) {
      type.add(p.word());
    }
    if (type.isEmpty) throw p.error('expected a parent type after as, but found ${p.current}');
    if (type.length == 1 && type.first == 'bone' && !p.atEnd && !p.isWord('keeping')) {
      a['bone'] = p.expr();
    }
  }
  a['type'] = type.isEmpty ? 'object' : type.join('_');
  if (p.accept('keeping')) {
    p.expect('transform');
    a['keep_transform'] = const ValueArg(Literal(true));
  }
  return Op(line, 'parent', a);
}

/// `unparent [object] "Hand" [keeping transform]`. Compiles to
/// `{op: unparent, object, keep_transform?}`.
Stmt _unparent(CommandParser p, int line) {
  p.word(); // unparent
  p.accept('object');
  final Map<String, Object> a = <String, Object>{'object': p.expr()};
  if (p.accept('keeping')) {
    p.expect('transform');
    a['keep_transform'] = const ValueArg(Literal(true));
  }
  return Op(line, 'unparent', a);
}

/// `run operator object.modifier_add [on object "Arm"] with type "SUBSURF", levels 2`
/// compiles to `{op: operator, id: "object.modifier_add", on: [...], args: {...}}`.
/// The id may also be written with spaces: `run operator object modifier add`
/// (the first word is the module, the rest join with `_`), or as a friendly
/// phrase from blender_synonyms.dart: `run operator add grease pencil`. `on` makes that
/// thing the active, selected object for the call. Argument names are single
/// words, so the Blender property name is written as is (`use_auto_merge`).
Stmt _runOperator(CommandParser p, int line) {
  p.word(); // run
  p.expect('operator');
  final List<List<String>> parts = <List<String>>[<String>[]];
  while (!p.atEnd && !p.isWord('on') && !p.isWord('with')) {
    if (p.acceptSym('.')) {
      parts.add(<String>[]);
    } else {
      parts.last.add(p.word());
    }
  }
  if (parts.length == 1) {
    final String? known = blenderOperatorSynonyms[parts.first.join(' ')];
    if (known != null) {
      parts
        ..clear()
        ..addAll(known.split('.').map((String x) => <String>[x]));
    }
  }
  if (parts.length == 1 && parts.first.length > 1) {
    final List<String> w = parts.first;
    parts
      ..clear()
      ..add(<String>[w.first])
      ..add(w.sublist(1));
  }
  if (parts.length != 2 || parts.any((List<String> x) => x.isEmpty)) {
    throw p.error('expected an operator like object.modifier_add but found ${p.current}');
  }
  final Map<String, Object> a = <String, Object>{
    'id': parts.map((List<String> x) => x.join('_')).join('.'),
  };
  if (p.accept('on')) {
    final String kind = p.word();
    a['on'] = PathArg(<PathStep>[PathStep(kind, p.expr())]);
  }
  if (p.accept('with')) {
    final List<NamedValue> values = <NamedValue>[];
    do {
      final String name = p.word();
      values.add(NamedValue(name, p.expr()));
    } while (p.acceptSym(','));
    a['args'] = NamedArg(values);
  }
  return Op(line, 'operator', a);
}

/// `set [the] bbone_segments of bone "Upper" of armature "ArmRig" to 8`
/// compiles to `{op: set, property, path: [{kind, name}, ...], value}`: the
/// path runs from the thing itself outward. The property may be written with
/// spaces (`bbone segments`) or underscores. The value keeps its type, and a
/// `(x, y, z)` literal becomes three numbers.
Stmt _setProperty(CommandParser p, int line) {
  p.accept('the');
  final List<String> words = <String>[];
  while (!p.atEnd && !p.isWord('of')) {
    words.add(p.word());
  }
  if (words.isEmpty) throw p.error('expected a property name but found ${p.current}');
  final List<PathStep> path = <PathStep>[];
  while (p.accept('of')) {
    final String kind = p.word();
    // `toolsettings of scene "S"`: a thing there is only one of has no name.
    final bool unnamed = p.isWord('of') || p.isWord('to');
    path.add(PathStep(kind, unnamed ? const Literal('') : p.expr()));
  }
  if (path.isEmpty) throw p.error("expected 'of' but found ${p.current}");
  p.expect('to');
  return Op(line, 'set', <String, Object>{
    'property': blenderPropertyName(words),
    'path': PathArg(path),
    'value': ValueArg(p.expr()),
  });
}

/// `create sphere ["Eye"] [at x, y, z]`, positioned on the shape word.
Stmt _createShape(CommandParser p, int line) {
  final Map<String, Object> a = <String, Object>{'shape': p.word()};
  if (!p.atEnd && !p.isWord('at')) a['name'] = p.expr();
  if (p.accept('at')) a['at'] = p.point();
  return Op(line, 'create', a);
}

/// `delete object "Eye"`, positioned on `object`.
Stmt _deleteObject(CommandParser p, int line) {
  p.word(); // object
  return Op(line, 'delete', <String, Object>{'object': p.expr()});
}

/// `move|rotate|scale ["object"] "Eye" to|by x, y, z` (scale also `by 2`).
Stmt _transform(CommandParser p, int line) {
  final String word = p.word();
  p.accept('object');
  final Map<String, Object> a = <String, Object>{'object': p.expr()};
  if (p.accept('to')) {
    a['mode'] = 'to';
  } else if (p.accept('by')) {
    a['mode'] = 'by';
  } else {
    throw p.error("expected 'to' or 'by' but found ${p.current}");
  }
  final Expr first = p.expr();
  if (p.isSym(',')) {
    p.expectSym(',');
    final Expr y = p.expr();
    p.expectSym(',');
    a['point'] = <Expr>[first, y, p.expr()];
  } else if (first is VectorLit || (first is Variable && word != 'scale')) {
    a['point'] = VectorArg(first);
  } else if (word == 'scale') {
    a['factor'] = first;
  } else {
    throw p.error('expected three numbers like 1, 2, 3 but found ${p.current}');
  }
  return Op(line, word, a);
}

/// `render [to "file"]`.
Stmt _render(CommandParser p, int line) {
  p.word(); // render
  return Op(line, 'render', <String, Object>{if (p.accept('to')) 'to': p.expr()});
}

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
///   `select [also|without] [object] "name"` | `select none`; `make [object] "name" active`
///   `select [also|without] vertices|edges|faces of [object] "name" where all|none|boundary|along "Z"|in box (a) to (b)|index n, n`
///   `parent [object] "c" to [object] "p" [as <type>] [keeping transform]`; `unparent [object] "c" [keeping transform]`
///   `run operator <module>.<name> [on <kind> "name"] [with <name> <value>, ...]`
///   `set [the] <property> of <kind> "name" [of <kind> "name"] to <value> | <kind> "name" | nothing`
///   `enter edit|pose|object|... mode [on <kind> "name"]`
///   `get [the] <property> of <kind> "name" ...` (into `it`); `call routine "name" [on ...] [with a v, ...]`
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
  registry.addFallback('get', _readProperty);
  registry.add('call', _callRoutine);
  registry.add('run', _runOperator);
  registry.add('enter', _enterMode);
  registry.add('select', _select);
  registry.add('make', _makeActive);
  registry.add('draw', _drawStroke);
  registry.add('parent', _parent);
  registry.add('unparent', _unparent);
}

/// `enter edit mode [on object "Rig"]`, `enter pose mode`, `enter object mode`,
/// `enter weight paint mode`... Compiles to `{op: mode, mode: edit, on?}`.
/// With `on`, that object becomes the active one first. Bones are edited in
/// edit mode and posed in pose mode, so scripts say which they mean.
Stmt _enterMode(CommandParser p, int line) {
  p.word(); // enter
  final List<String> words = <String>[];
  while (p.atWord && !p.isWord('mode')) {
    words.add(p.word());
  }
  p.expect('mode');
  if (words.isEmpty) throw p.error('expected a mode like edit before "mode"');
  final Map<String, Object> a = <String, Object>{'mode': words.join('_')};
  if (p.accept('on')) a['on'] = PathArg(<PathStep>[_step(p)]);
  return Op(line, 'mode', a);
}

/// Selecting objects and mesh elements.
///
///   `select [also|without] [object] "Eye"`  and  `select none`
///   `select [also|without] vertices|edges|faces of [object] "Arm" where <rule>`
///
/// Rules: `all`, `none`, `boundary`, `inner boundary` and `outer boundary` (the
/// edges of holes, or of outlines, in a flat mesh such as text; vertices or
/// edges only), `along "Z"` (edges running along an axis),
/// `in box (x, y, z) to (x, y, z)`, `index 4, 5, 6`. Plain `select` replaces the
/// selection, `also` adds to it, `without` takes from it. Compiles to
/// `{op: select, mode, object}` or `{op: select_elements, element, object, rule, ...}`.
/// Element selection needs the mesh in edit mode (`enter edit mode on object ...`).
Stmt _select(CommandParser p, int line) {
  p.word(); // select
  if (p.accept('none')) return Op(line, 'select', <String, Object>{'mode': 'none'});
  final String mode = p.accept('also') ? 'add' : (p.accept('without') ? 'remove' : 'replace');
  final String? next = p.peekWord();
  if (next != null && _elements.contains(next) && p.peekWord(1) == 'of') {
    return _selectElements(p, line, mode);
  }
  p.accept('object');
  return Op(line, 'select', <String, Object>{'mode': mode, 'object': p.expr()});
}

const Set<String> _elements = <String>{'vertices', 'edges', 'faces'};
const Set<String> _plainRules = <String>{'all', 'none', 'boundary'};

Stmt _selectElements(CommandParser p, int line, String mode) {
  final String element = p.word();
  p.expect('of');
  p.accept('object');
  final Map<String, Object> a = <String, Object>{
    'element': element,
    'object': p.expr(),
    'mode': mode,
  };
  p.expect('where');
  if (p.accept('along')) {
    a['rule'] = 'along';
    a['axis'] = p.expr();
  } else if (p.accept('in')) {
    p.expect('box');
    a['rule'] = 'box';
    a['min'] = p.point();
    p.expect('to');
    a['max'] = p.point();
  } else if (p.accept('index')) {
    a['rule'] = 'index';
    final List<Expr> indices = <Expr>[p.expr()];
    while (p.acceptSym(',')) {
      indices.add(p.expr());
    }
    a['indices'] = indices;
  } else if (p.isWord('inner') || p.isWord('outer')) {
    final String which = p.word();
    p.expect('boundary');
    a['rule'] = '${which}_boundary';
  } else {
    final String rule = p.atWord ? p.word() : '';
    if (!_plainRules.contains(rule)) {
      throw p.error('expected a rule (all, none, boundary, inner boundary, outer boundary, '
          "along, in box, index) but found ${rule.isEmpty ? p.current : rule}");
    }
    a['rule'] = rule;
  }
  return Op(line, 'select_elements', a);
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

/// `draw stroke through (0, 0, 1), (0.5, 0.2, 1), (1, 0, 1) on layer "Outline"
/// of object "Face" [with radius 0.02]`: a Grease Pencil stroke through the
/// points (world positions). Compiles to
/// `{op: stroke, points, layer, object, radius?}`.
Stmt _drawStroke(CommandParser p, int line) {
  p.word(); // draw
  p.expect('stroke');
  p.expect('through');
  final List<Expr> points = <Expr>[p.expr()];
  while (p.acceptSym(',')) {
    points.add(p.expr());
  }
  p.expect('on');
  p.expect('layer');
  final Expr layer = p.expr();
  p.expect('of');
  p.accept('object');
  final Map<String, Object> a = <String, Object>{
    'points': PointsArg(points),
    'layer': layer,
    'object': p.expr(),
  };
  if (p.accept('with')) {
    p.expect('radius');
    a['radius'] = ValueArg(p.expr());
  }
  return Op(line, 'stroke', a);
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

/// The kinds of thing a reference value can start with: `to bone "B" of object "R"`.
/// Spaces, underscores and case are ignored (`pose bone` is not one word, so
/// write `posebone` or `pose_bone`).
const Set<String> blenderKinds = <String>{
  'object', 'armature', 'mesh', 'material', 'camera', 'light', 'collection', 'scene',
  'world', 'action', 'curve', 'image', 'texture', 'nodegroup', 'greasepencil',
  'bone', 'editbone', 'posebone', 'modifier', 'constraint', 'vertexgroup',
  'materialslot', 'shapekey',
};

/// One path step: `bone "Upper"`. A thing there is only one of
/// (`toolsettings of scene "S"`, `data of object "R"`) has no name.
PathStep _step(CommandParser p) {
  final String kind = p.word();
  final bool unnamed = p.isWord('of') || p.isWord('to');
  return PathStep(kind, unnamed ? const Literal('') : p.expr());
}

/// True when the value after `to` is a reference: a kind word followed by
/// something that can be a name (`to object "Eye"`, `to bone b`), not an
/// ordinary expression (`to light + 1`).
bool _startsReference(CommandParser p) {
  final String? w = p.peekWord();
  if (w == null || !blenderKinds.contains(w.replaceAll('_', ''))) return false;
  return p.peekStartsExpression(1);
}

/// `set [the] bbone_segments of bone "Upper" of armature "ArmRig" to 8`
/// compiles to `{op: set, property, path: [{kind, name}, ...], value}`: the
/// path runs from the thing itself outward. The property may be written with
/// spaces (`bbone segments`) or underscores. The value keeps its type, and a
/// `(x, y, z)` literal becomes three numbers. A value that names a thing
/// (`to bone "CtrlStart" of object "R"`) becomes `ref: [{kind, name}, ...]`
/// and `to nothing` becomes `clear: true`.
/// `[the] <property words> of <kind> "name" [of <kind> "name" ...]`: the part
/// `set` and `get` share.
({String property, List<PathStep> path}) _propertyPath(CommandParser p) {
  p.accept('the');
  final List<String> words = <String>[];
  while (!p.atEnd && !p.isWord('of')) {
    words.add(p.word());
  }
  if (words.isEmpty) throw p.error('expected a property name but found ${p.current}');
  final List<PathStep> path = <PathStep>[];
  while (p.accept('of')) {
    path.add(_step(p));
  }
  if (path.isEmpty) throw p.error("expected 'of' but found ${p.current}");
  return (property: blenderPropertyName(words), path: path);
}

/// `get the bbone_segments of bone "H" of object "R"`, tried when `get` is not
/// a base expression: puts the value, as text, into `it` and `the result`.
/// Vectors read as "x,y,z", lists as one item per line.
Stmt _readProperty(CommandParser p, int line) {
  final ({String property, List<PathStep> path}) r = _propertyPath(p);
  return Op(line, 'get', <String, Object>{'property': r.property, 'path': PathArg(r.path)},
      intoIt: true);
}

/// `call routine "mesh.count" on object "Text" with element "vertices"`:
/// runs a named algorithm in the backend's routine table. Its value goes into
/// `it` and `the result`. Compiles to `{op: routine, name, on?, args?}`.
Stmt _callRoutine(CommandParser p, int line) {
  p.word(); // call
  p.expect('routine');
  final Map<String, Object> a = <String, Object>{'name': p.expr()};
  if (p.accept('on')) a['on'] = PathArg(<PathStep>[_step(p)]);
  if (p.accept('with')) {
    final List<NamedValue> values = <NamedValue>[];
    do {
      final String name = p.word();
      values.add(NamedValue(name, p.expr()));
    } while (p.acceptSym(','));
    a['args'] = NamedArg(values);
  }
  return Op(line, 'routine', a, intoIt: true);
}

Stmt _setProperty(CommandParser p, int line) {
  final ({String property, List<PathStep> path}) r = _propertyPath(p);
  final String property = r.property;
  final List<PathStep> path = r.path;
  p.expect('to');
  final Map<String, Object> a = <String, Object>{
    'property': property,
    'path': PathArg(path),
  };
  if (p.accept('nothing')) {
    a['clear'] = const ValueArg(Literal(true));
  } else if (_startsReference(p)) {
    final List<PathStep> ref = <PathStep>[_step(p)];
    while (p.accept('of')) {
      ref.add(_step(p));
    }
    a['ref'] = PathArg(ref);
  } else {
    a['value'] = ValueArg(p.expr());
  }
  return Op(line, 'set', a);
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

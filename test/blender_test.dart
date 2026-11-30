import 'package:speakeasy/speakeasy.dart';
import 'package:test/test.dart';

class SceneIo extends Io {
  final List<Map<String, Object?>> ops = <Map<String, Object?>>[];

  @override
  Future<String> operate(Map<String, Object?> op) async {
    ops.add(op);
    return 'ok ${ops.length}';
  }
}

void main() {
  late Runtime rt;
  late SceneIo io;

  setUp(() {
    final BaseHostObject app = BaseHostObject('app', 'Whetstone');
    final BaseHostObject stack = BaseHostObject('stack', 'S');
    app.add(stack);
    stack.add(BaseHostObject('card', 'c'));
    rt = Runtime(app, commands: standardCommands());
    io = SceneIo();
    rt.io = io;
  });

  test('create a shape, with and without name and position', () async {
    await rt.run('create sphere "Eye" at 1, 2, -3\ncreate cube\ncreate light at 0,0,5');
    expect(io.ops, <Map<String, Object?>>[
      <String, Object?>{'op': 'create', 'shape': 'sphere', 'name': 'Eye', 'at': <double>[1, 2, -3]},
      <String, Object?>{'op': 'create', 'shape': 'cube'},
      <String, Object?>{'op': 'create', 'shape': 'light', 'at': <double>[0, 0, 5]},
    ]);
    expect(rt.result, 'ok 3');
  });

  test('create card is still the base command', () async {
    await rt.run('create card "X"');
    expect(io.ops, isEmpty);
    expect(rt.currentCard!.name, 'X');
  });

  test('move, rotate, scale', () async {
    await rt.run('move "Eye" to 1,2,3\nrotate object "Eye" by 0,0,90\nscale "Eye" by 2\nscale "Eye" to 1,1,2');
    expect(io.ops[0], <String, Object?>{'op': 'move', 'object': 'Eye', 'mode': 'to', 'point': <double>[1, 2, 3]});
    expect(io.ops[1], <String, Object?>{'op': 'rotate', 'object': 'Eye', 'mode': 'by', 'point': <double>[0, 0, 90]});
    expect(io.ops[2], <String, Object?>{'op': 'scale', 'object': 'Eye', 'mode': 'by', 'factor': 2.0});
    expect(io.ops[3]['point'], <double>[1, 1, 2]);
  });

  test('expressions work in arguments', () async {
    await rt.run('put 4 into x\nmove "A" by x * 2, 0, x');
    expect(io.ops.single['point'], <double>[8, 0, 4]);
  });

  test('a vector literal works as a position', () async {
    await rt.run('create cube "A" at (1, 2, 3)\nput (0, 0, 90) into r\nrotate "A" by r\nmove "A" to (4, 0, 1)');
    expect(io.ops[0]['at'], <double>[1, 2, 3]);
    expect(io.ops[1], <String, Object?>{'op': 'rotate', 'object': 'A', 'mode': 'by', 'point': <double>[0, 0, 90]});
    expect(io.ops[2]['point'], <double>[4, 0, 1]);
  });

  test('a vector is text: item works on it', () async {
    await rt.run('put (4, 5, 6) into v\nmove "A" by item 2 of v, 0, 0\nmove "A" to v');
    expect(io.ops[0]['point'], <double>[5, 0, 0]);
    expect(io.ops[1]['point'], <double>[4, 5, 6]);
  });

  test('a vector needs exactly three numbers where a point is wanted', () async {
    await expectLater(() => rt.run('move "A" to (1, 2)'), throwsA(isA<ScriptError>()));
    await expectLater(() => rt.run('put 7 into q\nmove "A" to q'), throwsA(isA<ScriptError>()));
    expect(() => Parser.parseStatements('put (1,2,3,4,5) into v'), throwsA(isA<ParseError>()));
  });

  group('set the property of ...', () {
    test('a path from the thing outward, typed value', () async {
      await rt.run('set the bbone_segments of bone "Upper" of armature "ArmRig" to 8');
      expect(io.ops.single, <String, Object?>{
        'op': 'set',
        'property': 'bbone_segments',
        'path': <Map<String, String>>[
          <String, String>{'kind': 'bone', 'name': 'Upper'},
          <String, String>{'kind': 'armature', 'name': 'ArmRig'},
        ],
        'value': 8.0,
      });
    });

    test('text, boolean, vector values; spaces in the property; no "the"', () async {
      await rt.run('set the display type of armature "R" to "BBONE"\n'
          'set use_deform of bone "B" of armature "R" to true\n'
          'set location of object "Eye" to (0, 0, 1.5)');
      expect(io.ops[0]['value'], 'BBONE');
      expect(io.ops[0]['property'], 'display_type');
      expect(io.ops[1]['value'], true);
      expect(io.ops[2]['value'], <double>[0, 0, 1.5]);
      expect(io.ops[2]['path'], <Map<String, String>>[
        <String, String>{'kind': 'object', 'name': 'Eye'}
      ]);
    });

    test('a thing there is only one of needs no name', () async {
      await rt.run('set the display_type of data of object "R" to "BBONE"\n'
          'set the mode of toolsettings of scene "S" to "x"');
      expect(io.ops[0]['path'], <Map<String, String>>[
        <String, String>{'kind': 'data', 'name': ''},
        <String, String>{'kind': 'object', 'name': 'R'},
      ]);
      expect((io.ops[1]['path'] as List).first, <String, String>{'kind': 'toolsettings', 'name': ''});
    });

    test('expressions in names and values', () async {
      await rt.run('put 2 into n\nset segments of bone "B" to n * 4');
      expect(io.ops.single['value'], 8.0);
    });

    test('base set still works and wins for base properties', () async {
      await rt.run('set the name of card 1 to "Z"');
      expect(io.ops, isEmpty);
      expect(rt.currentCard!.name, 'Z');
    });

    test('draw stroke', () async {
      await rt.run('put (0, 0, 1) into a\n'
          'draw stroke through a, (0.5, 0.2, 1), (1, 0, 1) on layer "Outline" of object "Face" with radius 0.02\n'
          'draw stroke through (0, 0, 0) on layer "L" of "Face"');
      expect(io.ops[0], <String, Object?>{
        'op': 'stroke',
        'points': <List<double>>[<double>[0, 0, 1], <double>[0.5, 0.2, 1], <double>[1, 0, 1]],
        'layer': 'Outline',
        'object': 'Face',
        'radius': 0.02,
      });
      expect(io.ops[1]['points'], <List<double>>[<double>[0, 0, 0]]);
      expect(io.ops[1].containsKey('radius'), isFalse);
    });

    test('bad forms are parse errors', () {
      for (final String s in <String>[
        'set the thing to 5',
        'set of object "A" to 5',
        'set size of object "A"',
        'set size of "A" to 5',
      ]) {
        expect(() => Parser.parseStatements(s, registry: standardCommands()),
            throwsA(isA<ParseError>()), reason: s);
      }
    });

    test('without Blender a non-base property is still an error', () {
      expect(() => Parser.parseStatements('set size of object "A" to 5'),
          throwsA(isA<ParseError>()));
    });
  });

  group('selecting mesh elements', () {
    test('every rule', () async {
      await rt.run('select edges of object "Arm" where along "Z"\n'
          'select also vertices of "Text" where boundary\n'
          'select without faces of object "Arm" where in box (-1, -1, 0) to (1, 1, 0.5)\n'
          'select edges of object "Arm" where index 4, 5, 2 + 4\n'
          'select faces of object "Arm" where all\n'
          'select edges of object "Arm" where none');
      expect(io.ops[0], <String, Object?>{
        'op': 'select_elements', 'element': 'edges', 'object': 'Arm', 'mode': 'replace',
        'rule': 'along', 'axis': 'Z'});
      expect(io.ops[1], <String, Object?>{
        'op': 'select_elements', 'element': 'vertices', 'object': 'Text', 'mode': 'add', 'rule': 'boundary'});
      expect(io.ops[2], <String, Object?>{
        'op': 'select_elements', 'element': 'faces', 'object': 'Arm', 'mode': 'remove',
        'rule': 'box', 'min': <double>[-1, -1, 0], 'max': <double>[1, 1, 0.5]});
      expect(io.ops[3]['indices'], <double>[4, 5, 6]);
      expect(io.ops[4]['rule'], 'all');
      expect(io.ops[5]['rule'], 'none');
    });

    test('inner and outer boundary', () async {
      await rt.run('select edges of object "T" where inner boundary\n'
          'select also vertices of object "T" where outer boundary');
      expect(io.ops[0]['rule'], 'inner_boundary');
      expect(io.ops[1]['rule'], 'outer_boundary');
      expect(io.ops[1]['mode'], 'add');
    });

    test('a box can be written as bare numbers or variables', () async {
      await rt.run('put (0, 0, 0) into lo\nselect vertices of object "A" where in box lo to 1, 2, 3');
      expect(io.ops.single['min'], <double>[0, 0, 0]);
      expect(io.ops.single['max'], <double>[1, 2, 3]);
    });

    test('objects can be taken out of the selection too', () async {
      await rt.run('select without object "A"\nselect without "B"');
      expect(io.ops[0], <String, Object?>{'op': 'select', 'mode': 'remove', 'object': 'A'});
      expect(io.ops[1]['mode'], 'remove');
    });

    test('the object forms still work', () async {
      await rt.run('select "A"\nput "E" into edges\nselect also edges\nselect none');
      expect(io.ops[0]['mode'], 'replace');
      expect(io.ops[1], <String, Object?>{'op': 'select', 'mode': 'add', 'object': 'E'},
          reason: 'edges without "of" is just a variable');
      expect(io.ops[2], <String, Object?>{'op': 'select', 'mode': 'none'});
    });

    test('bad forms are parse errors', () {
      for (final String s in <String>[
        'select edges of object "A"',
        'select edges of object "A" where',
        'select edges of object "A" where sideways',
        'select edges of object "A" where inner',
        'select edges of object "A" where outer rim',
        'select edges of object "A" where along',
        'select edges of object "A" where in "x"',
        'select edges of object "A" where in box (0,0,0)',
        'select edges of object "A" where index',
        'select faces of where all',
      ]) {
        expect(() => Parser.parseStatements(s, registry: standardCommands()),
            throwsA(isA<ParseError>()), reason: s);
      }
    });
  });

  group('reading back: get and call routine', () {
    test('get the property of a path: into it and the result', () async {
      await rt.run('get the start handle type of bone "H" of object "R"\nput it into msg');
      expect(io.ops.single, <String, Object?>{
        'op': 'get',
        'property': 'bbone_handle_type_start',
        'path': <Map<String, String>>[
          <String, String>{'kind': 'bone', 'name': 'H'},
          <String, String>{'kind': 'object', 'name': 'R'},
        ],
      });
      expect(rt.result, 'ok 1');
      expect(rt.msg, 'ok 1');
    });

    test('base get is untouched', () async {
      await rt.run('get 2 + 3\nput it into msg');
      expect(io.ops, isEmpty);
      expect(rt.msg, '5');
    });

    test('call routine', () async {
      await rt.run('call routine "mesh.count" on object "Text" with element "vertices", which "selected"\n'
          'call routine "text.resample_rim"\nput it into msg');
      expect(io.ops[0], <String, Object?>{
        'op': 'routine',
        'name': 'mesh.count',
        'on': <Map<String, String>>[<String, String>{'kind': 'object', 'name': 'Text'}],
        'args': <String, Object?>{'element': 'vertices', 'which': 'selected'},
      });
      expect(io.ops[1], <String, Object?>{'op': 'routine', 'name': 'text.resample_rim'});
      expect(rt.msg, 'ok 2');
    });

    test('other commands leave it alone', () async {
      await rt.run('put "mine" into it\ncreate cube\nput it into msg');
      expect(rt.msg, 'mine');
    });

    test('bad forms are parse errors', () {
      for (final String s in <String>[
        'call',
        'call "mesh.count"',
        'call routine',
        'call routine "x" on',
        'call routine "x" with',
        'call routine "x" with a',
        'get the thing of',
        'get the thing of bone',
      ]) {
        expect(() => Parser.parseStatements(s, registry: standardCommands()),
            throwsA(isA<ParseError>()), reason: s);
      }
    });
  });

  group('modes', () {
    test('enter a mode, optionally on an object', () async {
      await rt.run('enter edit mode on object "Rig"\nenter object mode\nenter weight paint mode');
      expect(io.ops[0], <String, Object?>{
        'op': 'mode', 'mode': 'edit',
        'on': <Map<String, String>>[<String, String>{'kind': 'object', 'name': 'Rig'}],
      });
      expect(io.ops[1], <String, Object?>{'op': 'mode', 'mode': 'object'});
      expect(io.ops[2]['mode'], 'weight_paint');
    });

    test('bad forms are parse errors', () {
      for (final String s in <String>[
        'enter',
        'enter mode',
        'enter edit',
        'enter edit mode on',
        'enter edit mode on "Rig"',
      ]) {
        expect(() => Parser.parseStatements(s, registry: standardCommands()),
            throwsA(isA<ParseError>()), reason: s);
      }
    });
  });

  group('references as values', () {
    test('to <kind> "name" [of ...] is a reference, not a value', () async {
      await rt.run('set the start handle of bone "H" of object "R" to bone "C" of object "R"');
      expect(io.ops.single, <String, Object?>{
        'op': 'set',
        'property': 'bbone_custom_handle_start',
        'path': <Map<String, String>>[
          <String, String>{'kind': 'bone', 'name': 'H'},
          <String, String>{'kind': 'object', 'name': 'R'},
        ],
        'ref': <Map<String, String>>[
          <String, String>{'kind': 'bone', 'name': 'C'},
          <String, String>{'kind': 'object', 'name': 'R'},
        ],
      });
    });

    test('the name can be a variable', () async {
      await rt.run('put "Face" into f\nset the source_object of modifier "L" of object "F" to object f');
      expect((io.ops.single['ref'] as List).single, <String, String>{'kind': 'object', 'name': 'Face'});
    });

    test('to nothing clears it', () async {
      await rt.run('set the parent of object "A" to nothing');
      expect(io.ops.single['clear'], true);
      expect(io.ops.single.containsKey('value'), isFalse);
    });

    test('a kind word used as a variable is still a value', () async {
      await rt.run('put 2 into light\nset the scale_x of object "A" to light + 1');
      expect(io.ops.single['value'], 3.0);
      expect(io.ops.single.containsKey('ref'), isFalse);
    });
  });

  group('run operator', () {
    test('id, on, with: typed arguments in order', () async {
      await rt.run('run operator object.modifier_add on object "Arm" with type "SUBSURF", levels 2, use_x true, offset (0, 1, 0)');
      expect(io.ops.single, <String, Object?>{
        'op': 'operator',
        'id': 'object.modifier_add',
        'on': <Map<String, String>>[
          <String, String>{'kind': 'object', 'name': 'Arm'}
        ],
        'args': <String, Object?>{
          'type': 'SUBSURF',
          'levels': 2.0,
          'use_x': true,
          'offset': <double>[0, 1, 0],
        },
      });
    });

    test('no arguments; spaced id; expressions', () async {
      await rt.run('run operator object.select_all\nrun operator armature bone primitive add\n'
          'put 3 into n\nrun operator mesh.subdivide with number_cuts n + 1');
      expect(io.ops[0], <String, Object?>{'op': 'operator', 'id': 'object.select_all'});
      expect(io.ops[1]['id'], 'armature.bone_primitive_add');
      expect((io.ops[2]['args'] as Map)['number_cuts'], 4.0);
    });

    test('bad forms are parse errors', () {
      for (final String s in <String>[
        'run operator',
        'run operator object',
        'run operator a.b.c',
        'run object.select_all',
        'run operator a.b with',
        'run operator a.b with x',
        'run operator a.b on "Arm"',
      ]) {
        expect(() => Parser.parseStatements(s, registry: standardCommands()),
            throwsA(isA<ParseError>()), reason: s);
      }
    });
  });

  group('select, make active, parent', () {
    test('select, also, none; make active', () async {
      await rt.run('select "A"\nselect also object "B"\nselect none\nmake object "B" active\nmake "C" active');
      expect(io.ops[0], <String, Object?>{'op': 'select', 'mode': 'replace', 'object': 'A'});
      expect(io.ops[1], <String, Object?>{'op': 'select', 'mode': 'add', 'object': 'B'});
      expect(io.ops[2], <String, Object?>{'op': 'select', 'mode': 'none'});
      expect(io.ops[3], <String, Object?>{'op': 'activate', 'object': 'B'});
      expect(io.ops[4]['object'], 'C');
    });

    test('parent forms', () async {
      await rt.run('parent "Hand" to "Arm"\n'
          'parent object "Body" to object "Rig" as automatic weights keeping transform\n'
          'parent "Cap" to "Rig" as bone "Upper"\n'
          'unparent "Hand"\nunparent object "Body" keeping transform');
      expect(io.ops[0], <String, Object?>{'op': 'parent', 'child': 'Hand', 'parent': 'Arm', 'type': 'object'});
      expect(io.ops[1], <String, Object?>{
        'op': 'parent', 'child': 'Body', 'parent': 'Rig', 'type': 'automatic_weights', 'keep_transform': true});
      expect(io.ops[2], <String, Object?>{
        'op': 'parent', 'child': 'Cap', 'parent': 'Rig', 'type': 'bone', 'bone': 'Upper'});
      expect(io.ops[3], <String, Object?>{'op': 'unparent', 'object': 'Hand'});
      expect(io.ops[4], <String, Object?>{'op': 'unparent', 'object': 'Body', 'keep_transform': true});
    });

    test('bad forms are parse errors', () {
      for (final String s in <String>[
        'select',
        'select also',
        'make "A"',
        'parent "A"',
        'parent "A" to',
        'parent "A" to "B" as',
        'parent "A" to "B" keeping',
        'unparent',
      ]) {
        expect(() => Parser.parseStatements(s, registry: standardCommands()),
            throwsA(isA<ParseError>()), reason: s);
      }
    });
  });

  group('friendly names', () {
    test('property phrases and the exact name give the same op', () async {
      await rt.run('set the start handle type of bone "H" of object "R" to "ABSOLUTE"\n'
          'set the bbone_handle_type_start of bone "H" of object "R" to "ABSOLUTE"\n'
          'set the bbone handle type start of bone "H" of object "R" to "ABSOLUTE"');
      expect(io.ops[0]['property'], 'bbone_handle_type_start');
      expect(io.ops[1], io.ops[0]);
      expect(io.ops[2], io.ops[0]);
    });

    test('operator phrases and the exact id give the same op', () async {
      await rt.run('run operator add grease pencil with type "EMPTY"\n'
          'run operator object.grease_pencil_add with type "EMPTY"\n'
          'run operator subdivide on object "A" with number_cuts 2');
      expect(io.ops[0]['id'], 'object.grease_pencil_add');
      expect(io.ops[1], io.ops[0]);
      expect(io.ops[2]['id'], 'mesh.subdivide');
    });

    test('words that are not a synonym still join with underscores', () async {
      await rt.run('set the display type of data of object "R" to "BBONE"');
      expect(io.ops.single['property'], 'display_type');
    });

    test('the table is well formed', () {
      for (final String k in <String>[...blenderPropertySynonyms.keys, ...blenderOperatorSynonyms.keys]) {
        expect(k, k.toLowerCase().trim());
        expect(k.contains('  '), isFalse, reason: k);
        expect(k.contains('_') || k.contains('.'), isFalse, reason: '$k is a phrase, not an identifier');
      }
      for (final String id in blenderOperatorSynonyms.values) {
        expect(RegExp(r'^[a-z_]+\.[a-z_]+$').hasMatch(id), isTrue, reason: id);
      }
      for (final String name in blenderPropertySynonyms.values) {
        expect(RegExp(r'^[a-z0-9_]+$').hasMatch(name), isTrue, reason: name);
      }
    });
  });

  test('delete object and render', () async {
    await rt.run('delete object "Eye"\nrender\nrender to "a.png"');
    expect(io.ops[0], <String, Object?>{'op': 'delete', 'object': 'Eye'});
    expect(io.ops[1], <String, Object?>{'op': 'render'});
    expect(io.ops[2], <String, Object?>{'op': 'render', 'to': 'a.png'});
  });

  test('bad forms are parse errors', () {
    for (final String s in <String>[
      'move "A" 1,2,3',
      'move "A" to 1,2',
      'rotate "A" by 5',
      'create sphere at 1,2',
    ]) {
      expect(() => Parser.parseStatements(s, registry: standardCommands()), throwsA(isA<ParseError>()), reason: s);
    }
  });

  test('without a connected application the error is plain', () async {
    rt.io = const Io();
    await expectLater(() => rt.run('create cube'), throwsA(isA<ScriptError>()));
  });
}

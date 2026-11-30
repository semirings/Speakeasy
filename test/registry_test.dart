import 'dart:io';

import 'package:speakeasy/speakeasy.dart';
import 'package:test/test.dart';

void main() {
  group('without a registry only base commands exist', () {
    test('a Blender command is not a command', () {
      expect(() => Parser.parseStatements('move "Eye" to 1,2,3'),
          throwsA(isA<ParseError>()));
      expect(() => Parser.parseStatements('create cube'), throwsA(isA<ParseError>()));
      expect(() => Parser.parseStatements('render'), returnsNormally,
          reason: 'render is then an ordinary handler call');
    });

    test('Blender words may be variable names', () {
      expect(() => Parser.parseStatements('put 1 into scale'), returnsNormally);
    });

    test('the shared empty registry cannot be changed', () {
      expect(() => CommandRegistry.none.add('x', (CommandParser p, int l) => Op(l, 'x', const <String, Object>{})),
          throwsStateError);
    });
  });

  group('with the standard registry', () {
    final CommandRegistry r = standardCommands();

    test('registered words become reserved', () {
      expect(() => Parser.parseStatements('put 1 into scale', registry: r),
          throwsA(isA<ParseError>()));
      expect(() => Parser.parseScript('on move\nend move\n', registry: r),
          throwsA(isA<ParseError>()));
    });

    test('base create still works', () {
      final List<Stmt> s = Parser.parseStatements('create card "X"', registry: r);
      expect(s.single, isA<Create>());
    });

    test('forms and commands are listed', () {
      expect(r.commandWords, <String>[
        'call', 'draw', 'enter', 'make', 'move', 'parent', 'render', 'rotate', 'run', 'scale', 'select', 'unparent',
      ]);
      expect(r.forms, contains('create cube'));
      expect(r.forms, contains('delete object'));
    });

    test('grammar/examples/blender.spk parses', () {
      final File f = File('grammar/examples/blender.spk');
      final Script s = Parser.parseScript(f.readAsStringSync(), registry: r);
      expect(s.handlers.map((Handler h) => h.name).toList(), <String>['makeEye', 'tidy']);
    });
  });

  group('a custom extension', () {
    CommandRegistry make() {
      final CommandRegistry r = CommandRegistry();
      r.add('wiggle', (CommandParser p, int line) {
        p.word();
        return Op(line, 'wiggle', <String, Object>{'target': p.expr()});
      });
      r.addForm('create', 'torus', (CommandParser p, int line) {
        p.word();
        return Op(line, 'create', <String, Object>{'shape': 'torus'});
      });
      return r;
    }

    test('adds a command and a form of a base command', () async {
      final BaseHostObject app = BaseHostObject('app', 'W');
      final BaseHostObject stack = BaseHostObject('stack', 'S');
      app.add(stack);
      stack.add(BaseHostObject('card', 'c'));
      final Runtime rt = Runtime(app, commands: make());
      final List<Map<String, Object?>> got = <Map<String, Object?>>[];
      rt.io = _Recorder(got);
      await rt.run('wiggle "Eye"\ncreate torus');
      expect(got, <Map<String, Object?>>[
        <String, Object?>{'op': 'wiggle', 'target': 'Eye'},
        <String, Object?>{'op': 'create', 'shape': 'torus'},
      ]);
    });

    test('registering twice is an error', () {
      final CommandRegistry r = make();
      expect(() => r.add('WIGGLE', (CommandParser p, int l) => Op(l, 'x', const <String, Object>{})),
          throwsStateError);
      expect(() => r.addForm('create', 'Torus', (CommandParser p, int l) => Op(l, 'x', const <String, Object>{})),
          throwsStateError);
    });

    test('scripts run by the runtime use its registry', () async {
      final BaseHostObject app = BaseHostObject('app', 'W');
      final BaseHostObject stack = BaseHostObject('stack', 'S');
      final BaseHostObject card = BaseHostObject('card', 'c',
          script: 'on mouseUp\n  wiggle "Eye"\nend mouseUp\n');
      app.add(stack);
      stack.add(card);
      final Runtime rt = Runtime(app, commands: make());
      final List<Map<String, Object?>> got = <Map<String, Object?>>[];
      rt.io = _Recorder(got);
      await rt.send('mouseUp', card);
      expect(got.single['op'], 'wiggle');
    });
  });
}

class _Recorder extends Io {
  _Recorder(this.got);
  final List<Map<String, Object?>> got;

  @override
  Future<String> operate(Map<String, Object?> op) async {
    got.add(op);
    return 'ok';
  }
}

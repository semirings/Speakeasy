import 'package:speakeasy/speakeasy.dart';
import 'package:test/test.dart';

/// What DoubleNaught's host does: every op goes to a session.
class D4mIo extends Io {
  D4mIo(this.session);
  final D4mSession session;

  @override
  Future<String> operate(Map<String, Object?> op) => session.operate(op);
}

void main() {
  late Runtime rt;
  late D4mSession session;

  Future<void> run(String script, {List<String> inputs = const <String>['A', 'B'], String? output}) async {
    final BaseHostObject app = BaseHostObject('app', 'DoubleNaught');
    final BaseHostObject stack = BaseHostObject('stack', 'S');
    app.add(stack);
    stack.add(BaseHostObject('card', 'c'));
    rt = Runtime(app, commands: d4mCommands());
    session = D4mSession(inputs: inputs, output: output);
    rt.io = D4mIo(session);
    await rt.run(script);
  }

  test('out = W and put W into out copy an array', () async {
    for (final String copy in <String>['out = W', 'put W into out']) {
      await run('put the words of column "text" of in into W\n$copy',
          inputs: <String>['in'], output: 'out');
      expect(session.script, 'W = words2col(_in[:, "text,"])\nout = W');
      expect(session.outputSymbol, 'out');
    }
  });

  test('a script variable is still copied by the script itself', () async {
    await run('x = 2\ny = x\nadd A and B into C');
    expect(session.script, 'C = A + B');
  });

  test('remove stop words from W', () async {
    await run('put the words of column "text" of in into W\nremove stop words from W',
        inputs: <String>['in'], output: 'W');
    expect(session.script, 'W = words2col(_in[:, "text,"])\nW = remove_stopwords(W)');
    expect(session.outputSymbol, 'W');
  });

  test('add A and B into C', () async {
    await run('add A and B into C');
    expect(session.script, 'C = A + B');
    expect(session.outputSymbol, 'C');
  });

  test('subtract B from A into C is A - B', () async {
    await run('subtract B from A into C');
    expect(session.script, 'C = A - B');
  });

  test('drop a column: pick it, then subtract it from the array', () async {
    await run('put column "ca1" of A into V\nsubtract V from A into out');
    expect(session.script, 'V = A[:, "ca1,"]\nout = A - V');
    expect(session.outputSymbol, 'out');
  });

  test('subtract, sub and remove take a column or row out of A', () async {
    await run('subtract column "c1" from A\nsub col "c2" from A\nremove :"c3" from A\n'
        'subtract row "r1" from A\nremove "r2": from A\nsub "c4" from A', output: 'A');
    expect(session.script.split('\n'), <String>[
      'A = A - A[:, "c1,"]',
      'A = A - A[:, "c2,"]',
      'A = A - A[:, "c3,"]',
      'A = A - A["r1,", :]',
      'A = A - A["r2,", :]',
      'A = A - A[:, "c4,"]',
    ]);
    expect(session.outputSymbol, 'A');
  });

  test('A - "x" takes a column out; so do the other spellings', () async {
    await run('A - "ca1"\nA - column "c2"\nA - col "c3"\nA - :"c4"\nA - row "r1"\nA - "r2":', output: 'A');
    expect(session.script.split('\n'), <String>[
      'A = A - A[:, "ca1,"]',
      'A = A - A[:, "c2,"]',
      'A = A - A[:, "c3,"]',
      'A = A - A[:, "c4,"]',
      'A = A - A["r1,", :]',
      'A = A - A["r2,", :]',
    ]);
  });

  test('the colon forms copy out as well', () async {
    await run('put :"x" of A into V\nput "y": of A into W\nput col "z" of B into X');
    expect(session.script.split('\n'), <String>[
      'V = A[:, "x,"]',
      'W = A["y,", :]',
      'X = B[:, "z,"]',
    ]);
  });

  test('a variable named column still works with the base put', () async {
    await run('put 5 into column\nput column into msg');
    expect(rt.msg, '5');
  });

  test('a column from an array that is not there is an error', () async {
    await expectLater(run('subtract column "x" from Z'), throwsA(isA<ScriptError>()));
    await expectLater(run('Z - "x"'), throwsA(isA<ScriptError>()));
  });

  test('base subtract still works, and a stray word after it is still an error', () async {
    await run('put 10 into x\nsubtract 3 from x\nput x into msg');
    expect(rt.msg, '7');
    await expectLater(run('put 10 into x\nsubtract 3 from x garbage'), throwsA(isA<ParseError>()));
  });

  test('lift A into AA uses the @lift macro', () async {
    await run('lift A into AA');
    expect(session.script, 'AA = @lift(A)');
  });

  test('unlift is the reverse of lift and uses the @drop macro', () async {
    await run('lift A into AA\nunlift AA into A2');
    expect(session.script, 'AA = @lift(A)\nA2 = @drop(AA)');
  });

  test('the transpose of A times A is sqin; the other way is sqout', () async {
    await run('multiply the transpose of A and A into E\nmultiply A and the transpose of A into F');
    expect(session.script, 'E = sqin(A)\nF = sqout(A)');
  });

  test('other products', () async {
    await run('multiply A and B into C\nmultiply elementwise A and B into D\nmultiply the transpose of A and B into E');
    expect(session.script, 'C = A * B\nD = A .* B\nE = transpose(A) * B');
  });

  test('put column and row', () async {
    await run('put column "x" of A into V\nput row "r1" of A into W\nput column "a,b," of B into X');
    expect(session.script, 'V = A[:, "x,"]\nW = A["r1,", :]\nX = B[:, "a,b,"]');
  });

  test('a column key is a Julia string: quotes and dollars are escaped', () async {
    await run(r'put column "a" & quote & "b$c" of A into V');
    expect(session.script.contains(r'\"'), isTrue);
    expect(session.script.contains(r'\$'), isTrue);
  });

  test('a key can be an expression', () async {
    await run('put "pre" & "fix" into k\nput column k of A into V');
    expect(session.script, 'V = A[:, "prefix,"]');
  });

  test('the user\'s whole example, with the last name as the output', () async {
    await run('''
add A and B into C
lift A into AA
multiply the transpose of A and A into E
put column "x" of A into V
multiply E and V into E1
''');
    expect(session.script.split('\n'), <String>[
      'C = A + B',
      'AA = @lift(A)',
      'E = sqin(A)',
      'V = A[:, "x,"]',
      'E1 = E * V',
    ]);
    expect(session.outputSymbol, 'E1');
  });

  test('a named output must exist', () async {
    await run('add A and B into C', output: 'C');
    expect(session.outputSymbol, 'C');
    await run('add A and B into C', output: 'Out');
    expect(() => session.outputSymbol, throwsA(isA<ScriptError>()));
  });

  test('an unknown array is an error that names the arrays there are', () async {
    await expectLater(
      run('add A and Z into C'),
      throwsA(isA<ScriptError>().having((ScriptError e) => e.message, 'message', allOf(contains('"Z"'), contains('A, B')))),
    );
  });

  test('names are case sensitive', () async {
    await expectLater(run('add A and b into C'), throwsA(isA<ScriptError>()));
  });

  test('a result can reuse an earlier name, including an input', () async {
    await run('add A and B into A\nadd A and A into A');
    expect(session.script, 'A = A + B\nA = A + A');
  });

  test('Julia words cannot name an array', () async {
    await expectLater(run('add A and B into sum'), throwsA(isA<ScriptError>()));
    await expectLater(run('add A and B into end'), throwsA(isA<ScriptError>()));
    expect(() => D4mSession(inputs: <String>['Assoc']), throwsA(isA<ScriptError>()));
  });

  test('the base forms of add, multiply and put still work', () async {
    await run('put 2 into x\nadd 3 to x\nmultiply x by 4\nput x into msg\nadd A and B into C');
    expect(rt.msg, '20');
    expect(session.script, 'C = A + B');
  });

  test('a port called in is written _in, as the DN backend binds it', () async {
    await run('add in and B into C\nput column "x" of in into in', inputs: <String>['in', 'B']);
    expect(session.script, 'C = _in + B\n_in = _in[:, "x,"]');
    expect(session.outputSymbol, '_in');
  });

  test('select: rows by prefix', () async {
    await run('select from A where row startsWith "clip|" into B');
    expect(session.script, 'B = A[StartsWith("clip|"), :]');
    expect(session.outputSymbol, 'B');
  });

  test('select: a test on each axis, joined by and', () async {
    await run('select from A where row starts with "clip|" and col endsWith "|x" into B');
    expect(session.script, 'B = A[StartsWith("clip|"), EndsWith("|x")]');
  });

  test('select: is, contains and between', () async {
    await run('select from A where col is "camera" into B\n'
        'select from A where row contains "foo" into C\n'
        'select from A where row between "a" and "m" and col is "x" into D');
    expect(session.script.split('\n'), <String>[
      'B = A[:, "camera,"]',
      'C = A[Contains("foo"), :]',
      'D = A[Between("a", "m"), "x,"]',
    ]);
  });

  test('select: the and that joins tests is not read as part of a value', () async {
    await run('select from A where row is "r1" and col is "c1" into B');
    expect(session.script, 'B = A["r1,", "c1,"]');
  });

  test('select: refuses two tests on one axis, an unknown test, and an unknown array', () async {
    await expectLater(run('select from A where row is "a" and row is "b" into B'), throwsA(isA<ParseError>()));
    await expectLater(run('select from A where row likes "a" into B'), throwsA(isA<ParseError>()));
    await expectLater(run('select from Z where row is "a" into B'), throwsA(isA<ScriptError>()));
    await expectLater(run('select from A where row startsWith "" into B'), throwsA(isA<ScriptError>()));
  });

  test('the sum of A by col or by row', () async {
    await run('put the sum of A by col into T\nput the sum of A by row into U');
    expect(session.script, 'T = sum(A, 1)\nU = sum(A, 2)');
  });

  test('the sum by something other than row or col is an error', () async {
    // (`put the sum of A into T` is left out: the base `put` may read it as a property.)
    await expectLater(run('put the sum of A by shelf into T'), throwsA(isA<ParseError>()));
  });

  test('the words of a column', () async {
    await run('put the words of column "text" of A into W');
    expect(session.script, 'W = words2col(A[:, "text,"])');
    expect(session.outputSymbol, 'W');
  });

  test('the words of a column, with the colon spelling, then a topic', () async {
    await run('put the words of :"text" of A into W\n'
        'multiply the transpose of W and W into C\n'
        'select from C where row is "word|faith" into out');
    expect(
      session.script,
      'W = words2col(A[:, "text,"])\nC = sqin(W)\nout = C["word|faith,", :]',
    );
  });

  test('the words can only come from a column, and from an array that exists', () async {
    await expectLater(run('put the words of row "x" of A into W'), throwsA(isA<ParseError>()));
    await expectLater(run('put the words of column "text" of Z into W'), throwsA(isA<ScriptError>()));
  });

  test('words2col is not a name for an array', () {
    expect(() => D4mSession(inputs: <String>['words2col']), throwsA(isA<ScriptError>()));
  });

  test('the Julia selector names cannot name an array', () {
    for (final String n in <String>['StartsWith', 'EndsWith', 'Contains', 'Between']) {
      expect(() => D4mSession(inputs: <String>[n]), throwsA(isA<ScriptError>()));
    }
  });

  test('no Blender commands here', () async {
    await expectLater(run('create cube'), throwsA(isA<ParseError>()));
  });

  test('standardCommands has no D4M words', () {
    final CommandRegistry r = standardCommands();
    expect(r.hasCommand('lift'), isFalse);
    expect(r.fallback('add'), isNull);
  });

  test('a script that never writes an array has no output', () async {
    await run('put 1 into x');
    expect(() => session.outputSymbol, throwsA(isA<ScriptError>()));
  });
}

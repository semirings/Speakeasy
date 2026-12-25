import 'package:speakeasy/speakeasy.dart';
import 'package:test/test.dart';

/// A background: a host object with a script that sits between a card and its stack.
class Bkgnd extends BaseHostObject {
  Bkgnd(String name, {String script = ''}) : super('background', name, script: script);

  @override
  HostObject? get messageParent => parent == null ? null : (parent as BgApp).stack;
}

/// An app that keeps its backgrounds apart from its stacks, as Whetstone does.
class BgApp extends BaseHostObject {
  BgApp() : super('app', 'Whetstone');

  final Map<String, Bkgnd> backgrounds = <String, Bkgnd>{};
  late BaseHostObject stack;

  @override
  HostObject? find(String ofKind, String key) {
    if (ofKind != 'background') return super.find(ofKind, key);
    for (final Bkgnd b in backgrounds.values) {
      if (b.id == key || b.name.toLowerCase() == key.toLowerCase()) return b;
    }
    return null;
  }
}

class BgCard extends BaseHostObject {
  BgCard(String name, this.bg) : super('card', name);
  String bg;

  @override
  HostObject? get messageParent => (parent?.parent as BgApp?)?.find('background', bg) ?? parent;

  @override
  Object? getProperty(String property) =>
      property.toLowerCase() == 'background' ? bg : super.getProperty(property);

  @override
  void setProperty(String property, Object? value) {
    if (property.toLowerCase() != 'background') return super.setProperty(property, value);
    if ((parent!.parent as BgApp).find('background', '$value') == null) {
      throw ArgumentError('there is no background "$value"');
    }
    bg = '$value';
  }
}

class BgStack extends BaseHostObject {
  BgStack() : super('stack', 'Recipes');

  @override
  HostObject createChild(String kind, String name) {
    final BgCard c = BgCard(name, 'plain');
    add(c);
    return c;
  }
}

void main() {
  late BgApp app;
  late BgStack stack;
  late BgCard a;
  late Runtime rt;

  setUp(() {
    app = BgApp();
    stack = BgStack();
    app.add(stack);
    app.stack = stack;
    for (final String n in <String>['plain', 'fancy']) {
      app.backgrounds[n] = Bkgnd(n)..parent = app;
    }
    a = BgCard('A', 'plain');
    stack.add(a);
    rt = Runtime(app);
  });

  group('message path through a background', () {
    test('a card message reaches its background, then the stack', () async {
      app.backgrounds['plain']!.script = 'on hello\n put "bg" into msg\n pass hello\nend hello\n';
      stack.script = 'on hello\n put msg & "+stack" into msg\nend hello\n';
      await rt.send('hello', a);
      expect(rt.msg, 'bg+stack');
    });

    test('a card handler runs first and pass goes on up', () async {
      app.backgrounds['plain']!.script = 'on hello\n put msg & "+bg" into msg\nend hello\n';
      a.script = 'on hello\n put "card" into msg\n pass hello\nend hello\n';
      await rt.send('hello', a);
      expect(rt.msg, 'card+bg');
    });

    test('another background is not on the path', () async {
      app.backgrounds['fancy']!.script = 'on hello\n put "wrong" into msg\nend hello\n';
      await rt.send('hello', a);
      expect(rt.msg, isNot('wrong'));
    });

    test('a function on the background is found', () async {
      app.backgrounds['plain']!.script = 'function twice x\n return x * 2\nend twice\n';
      a.script = 'on compute\n put twice(4) into msg\nend compute\n';
      await rt.send('compute', a);
      expect(rt.msg, '8');
    });
  });

  group('the background word', () {
    test('the background of a card', () async {
      await rt.run('put the background of card "A" into msg');
      expect(rt.msg, 'plain');
    });

    test('create card with background', () async {
      await rt.run('create card "B" with background "fancy"\nput the background of this card into msg');
      expect(rt.msg, 'fancy');
    });

    test('a new card takes the current card\'s background', () async {
      a.bg = 'fancy';
      rt.currentCard = a;
      await rt.run('create card "C"\nput the background of this card into msg');
      expect(rt.msg, 'fancy');
    });

    test('an unknown background is an error and makes no card', () async {
      final int before = stack.children.length;
      await expectLater(rt.run('create card "D" with background "nope"'),
          throwsA(isA<ScriptError>()));
      expect(stack.children.length, before);
    });

    test('background "x" names an object: script and name', () async {
      await rt.run('set the script of background "fancy" to "on x" & return & "end x"\n'
          'put the name of background "fancy" into msg');
      expect(rt.msg, 'fancy');
      expect(app.backgrounds['fancy']!.script, 'on x\nend x');
    });

    test('an unknown background object is an error', () async {
      await expectLater(rt.run('put the name of background "nope" into msg'),
          throwsA(isA<ScriptError>()));
    });

    test('create button with background is a parse error', () {
      expect(
          () => Parser.parseStatements('create button "x" with background "y"',
              registry: standardCommands()),
          throwsA(isA<ParseError>()));
    });
  });
}

import 'dart:io';

import 'package:speakeasy/speakeasy.dart';
import 'package:test/test.dart';

/// The target scripts in doc/targets are written in the S we want. Lines that
/// end "-- GAP n" need syntax that does not exist yet; every other line must
/// parse with the standard registry.
void main() {
  final CommandRegistry registry = standardCommands();

  void parses(String name, List<String> handlers) {
    test('doc/targets/$name: the lines without a GAP parse', () {
      final File f = File('doc/targets/$name');
      if (!f.existsSync()) {
        markTestSkipped('$name not found');
        return;
      }
      final String source = f
          .readAsLinesSync()
          .where((String l) => !l.contains('-- GAP'))
          .join('\n');
      final Script s = Parser.parseScript(source, registry: registry);
      expect(s.handlers.map((Handler h) => h.name).toList(), handlers);
    });
  }

  parses('hose_limb.spk', <String>['hoseLimb']);
  parses('gp_face.spk', <String>['faceLayer']);
  parses('text_grid.spk', <String>['retopoText']);
}

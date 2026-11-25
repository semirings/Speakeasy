import 'dart:io';

import 'package:speakeasy/speakeasy.dart';
import 'package:test/test.dart';

const String header = 'kind\tname\twhere\ttype\tlabel\tdoc\toptions\n';

BlenderVocab small() => BlenderVocab.fromTsv(header +
    'operator\tobject.grease_pencil_add\t\t\tAdd Grease Pencil\tAdd a Grease Pencil object to the scene\t\n'
        'operator\tgrease_pencil.layer_add\t\t\tAdd Layer\tAdd a new Grease Pencil layer\t\n'
        'operator\tmesh.subdivide\t\t\tSubdivide\tSubdivide selected edges\t\n'
        'arg\ttype\tobject.grease_pencil_add\tENUM\t\tWhat to add\tEMPTY=Blank;STROKE=Simple stroke; with colors\n'
        'prop\tbbone_handle_type_start\tBone,EditBone\tENUM\t\tHow the start handle of the B-Bone is computed\tAUTO=Automatic;ABSOLUTE=Use a bone\n'
        'prop\tbbone_handle_type_end\tBone,EditBone\tENUM\t\tHow the end handle of the B-Bone is computed\t\n'
        'prop\tbbone_segments\tBone,EditBone\tINT\t\tNumber of subdivisions of bone\t\n'
        'prop\tsegments\tBevelModifier\tINT\t\tNumber of segments\t\n');

void main() {
  group('reading', () {
    test('rows, kinds and enum options', () {
      final BlenderVocab v = small();
      expect(v.entries.length, 8);
      final VocabEntry arg = v.lookup('arg', 'object.grease_pencil_add.type')!;
      expect(arg.type, 'ENUM');
      expect(arg.options.map((VocabOption o) => o.id).toList(), <String>['EMPTY', 'STROKE']);
      expect(arg.options.last.doc, 'Simple stroke; with colors', reason: 'a ; inside a description');
    });

    test('lookup ignores case and separators', () {
      final BlenderVocab v = small();
      expect(v.lookup('operator', 'Object Grease Pencil Add')?.name, 'object.grease_pencil_add');
      expect(v.lookup('prop', 'BBONE_SEGMENTS')?.where, 'Bone,EditBone');
      expect(v.lookup('prop', 'nope'), isNull);
    });

    test('friendly phrases are attached from the synonym table', () {
      final BlenderVocab v = small();
      expect(v.lookup('prop', 'bbone_handle_type_start')!.friendly, <String>['start handle type']);
      expect(v.lookup('operator', 'object.grease_pencil_add')!.friendly, <String>['add grease pencil']);
      expect(v.lookup('prop', 'bbone_handle_type_start')!.preferred, 'start handle type');
      expect(v.lookup('prop', 'segments')!.preferred, 'segments');
    });
  });

  group('search', () {
    test('words find names, in any order', () {
      final BlenderVocab v = small();
      expect(v.search('handle type').take(2).map((VocabHit h) => h.entry.name).toSet(),
          <String>{'bbone_handle_type_start', 'bbone_handle_type_end'});
      expect(v.search('grease pencil add').first.entry.name, 'object.grease_pencil_add');
      expect(v.search('pencil grease add').take(2).map((VocabHit h) => h.entry.name).toSet(),
          <String>{'object.grease_pencil_add', 'grease_pencil.layer_add'}, reason: 'order does not matter');
    });

    test('an exact name wins, and so does an exact friendly phrase', () {
      final BlenderVocab v = small();
      expect(v.search('segments').first.entry.name, 'segments');
      expect(v.search('bbone_segments').first.entry.name, 'bbone_segments');
      expect(v.search('start handle type').first.entry.name, 'bbone_handle_type_start');
    });

    test('Blender descriptions are searched too', () {
      final BlenderVocab v = small();
      expect(v.search('selected edges').first.entry.name, 'mesh.subdivide');
    });

    test('every word must match; a miss gives nothing', () {
      final BlenderVocab v = small();
      expect(v.search('handle zebra'), isEmpty);
      expect(v.search(''), isEmpty);
      expect(v.search('   '), isEmpty);
    });

    test('kind and limit', () {
      final BlenderVocab v = small();
      expect(v.search('add', kind: 'operator').every((VocabHit h) => h.entry.kind == 'operator'), isTrue);
      expect(v.search('segments', limit: 1).length, 1);
    });
  });

  group('complete', () {
    test('prefixes of names and phrases; spaces and underscores alike', () {
      final BlenderVocab v = small();
      expect(v.complete('bbone_h'), <String>['bbone_handle_type_end', 'bbone_handle_type_start']);
      expect(v.complete('bbone h'), v.complete('bbone_h'));
      expect(v.complete('start h'), <String>['start handle type']);
      expect(v.complete('zzz'), isEmpty);
      expect(v.complete(''), isEmpty);
    });
  });

  group('suggest', () {
    test('operator after run operator, property after set', () {
      final BlenderVocab v = small();
      final Completion c = v.suggest('run operator add gr')!;
      expect(c.options, <String>['add grease pencil', 'add grease pencil layer']);
      expect(c.start, 'run operator '.length);
      expect(c.apply('run operator add gr', 'run operator add gr'.length, c.options.first),
          'run operator add grease pencil');

      final Completion p = v.suggest('set the bbone_h')!;
      expect(p.options, <String>['bbone_handle_type_end', 'bbone_handle_type_start']);
    });

    test('words are searched when no name starts with them', () {
      final BlenderVocab v = small();
      expect(v.suggest('set the handle type')!.options.toSet(),
          <String>{'start handle type', 'end handle type'});
    });

    test('only the last line, and only at the right place', () {
      final BlenderVocab v = small();
      expect(v.suggest('set the bbone_h of bone "H" '), isNull, reason: 'past the property');
      expect(v.suggest('run operator subdivide with number_cuts 2'), isNull);
      expect(v.suggest('move "A" to 1,2,3'), isNull);
      expect(v.suggest('run operator '), isNull, reason: 'nothing typed yet');
      expect(v.suggest('put 1 into x\nrun operator sub')!.options, <String>['subdivide']);
      expect(v.suggest('put 1 into x\nrun operator sub')!.start, 'put 1 into x\nrun operator '.length);
    });

    test('nothing to offer when it is already complete', () {
      final BlenderVocab v = small();
      expect(v.suggest('set the start handle type'), isNull);
    });
  });

  group('the real vocabulary', () {
    final File f = File('../BlenderTools/artifacts/bpy_5.2.3_vocab.tsv');
    BlenderVocab? real;
    BlenderVocab load() => real ??= BlenderVocab.fromTsv(f.readAsStringSync());

    test('has the names the target scripts use', () {
      if (!f.existsSync()) {
        markTestSkipped('vocabulary file not found');
        return;
      }
      final BlenderVocab v = load();
      expect(v.entries.length, greaterThan(10000));
      for (final String id in blenderOperatorSynonyms.values) {
        expect(v.lookup('operator', id), isNotNull, reason: id);
      }
      for (final String name in blenderPropertySynonyms.values) {
        expect(v.lookup('prop', name), isNotNull, reason: name);
      }
    });

    test('finds things by what they mean', () {
      if (!f.existsSync()) {
        markTestSkipped('vocabulary file not found');
        return;
      }
      final BlenderVocab v = load();
      List<String> top(String q, {String? kind}) =>
          v.search(q, kind: kind, limit: 25).map((VocabHit h) => h.entry.name).toList();
      expect(top('handle type'), containsAll(<String>['bbone_handle_type_start', 'bbone_handle_type_end']));
      expect(top('grease pencil add', kind: 'operator').take(3), contains('object.grease_pencil_add'));
      expect(top('bendy segments').first, 'bbone_segments', reason: 'a friendly phrase');
      expect(top('surface offset', kind: 'prop'), contains('gpencil_surface_offset'));
    });
  });
}

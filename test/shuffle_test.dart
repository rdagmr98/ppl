// Opzioni mescolate: su tutto il DB la risposta giusta resta la stessa e ogni
// lettera rimappata nella spiegazione indica ancora la stessa opzione.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:ppl_quiz/models.dart';

void main() {
  test('shuffled: correct e lettere della spiegazione coerenti', () {
    final j = jsonDecode(File('assets/ppl_quiz.json').readAsStringSync());
    final qs = [
      for (final s in j['subjects'])
        for (final q in s['questions'])
          Question.fromJson(q as Map<String, dynamic>, s['parte'] as int)
    ];
    var moved = 0;
    for (var seed = 0; seed < 3; seed++) {
      final rnd = Random(seed);
      for (final q in qs) {
        final s = q.shuffled(rnd);
        expect(s.options.toSet(), q.options.toSet(), reason: '${q.gid}');
        expect(s.options[s.correct], q.options[q.correct], reason: '${q.gid}');
        if (q.lock) {
          expect(s.options, q.options);
          continue;
        }
        final a = q.explanation ?? '', b = s.explanation ?? '';
        expect(b.length, a.length, reason: '${q.gid}');
        for (var i = 0; i < a.length; i++) {
          if (a[i] == b[i]) continue;
          moved++;
          expect(
              s.options[b.codeUnitAt(i) - 65], q.options[a.codeUnitAt(i) - 65],
              reason: '${q.gid}: ${a.substring(max(0, i - 30), i + 1)}');
        }
      }
    }
    expect(moved, greaterThan(1000)); // la rimappatura lavora davvero
  });
}

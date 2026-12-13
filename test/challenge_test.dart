import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ppl_quiz/challenge.dart';
import 'package:ppl_quiz/models.dart';

void main() {
  test('codice sfida: andata e ritorno, stesse domande, DB diverso rifiutato', () {
    final j = jsonDecode(File('assets/ppl_quiz.json').readAsStringSync());
    final subs = [
      for (final s in j['subjects'] as List)
        Subject.fromJson(s as Map<String, dynamic>)
    ];
    subs.add(Subject(parte: 99, name: 'Calcoli', questions: [
      for (final s in subs)
        for (final q in s.questions)
          if (q.calc) q
    ]));
    final db = QuizDb(source: '', generated: '', subjects: subs);
    final c = Challenge.random({3, 6, 99}, db.total);
    final code = c.code(14);
    final back = Challenge.parse('bla bla PPL-$code', db.total)!;
    expect(back.seed, c.seed);
    expect(back.partes, {3, 6, 99});
    expect(back.score, 14);
    expect(Challenge.parse(code.toLowerCase(), db.total)?.score, 14);
    expect([for (final q in back.questions(db)) q.gid],
        [for (final q in c.questions(db)) q.gid]);
    expect(c.questions(db).length, Challenge.count);
    expect(Challenge.parse(code, db.total + 1), isNull);
    expect(code, matches(RegExp(r'^[2-9A-HJ-NP-Z]{10}$')));
    final typo = code.substring(0, 9) + (code[9] == 'Z' ? 'Y' : 'Z');
    expect(Challenge.parse(typo, db.total), isNull);
    final big = Challenge((1 << 24) - 1, {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 99}, 9);
    expect(Challenge.parse(big.code(20), 9)?.partes.length, 11);
  });
}

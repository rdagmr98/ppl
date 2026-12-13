import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart' show rootBundle;
import 'seen_service.dart';

/// Una singola domanda del quiz.
class Question {
  final int gid; // id globale nel pool ufficiale
  final int n; // numero progressivo dentro la materia
  final String q;
  final List<String> options;
  final int correct; // indice 0-based della risposta corretta
  final int parte; // materia di appartenenza
  final String? fig; // riferimento figura (assets/figures/<fig>.webp), se presente
  final String? explanation; // spiegazione della risposta, se disponibile
  final bool calc; // domanda di calcolo (QDR, RILPO, peso, carburante, TC/CH, deriva, ecc.)
  final bool lock; // opzioni da non mescolare (si citano a vicenda o la spiegazione le cita per posizione)

  const Question({
    required this.gid,
    required this.n,
    required this.q,
    required this.options,
    required this.correct,
    required this.parte,
    this.fig,
    this.explanation,
    this.calc = false,
    this.lock = false,
  });

  factory Question.fromJson(Map<String, dynamic> j, int parte) => Question(
        gid: (j['gid'] as num).toInt(),
        n: (j['n'] as num).toInt(),
        q: j['q'] as String,
        options: (j['options'] as List).map((e) => e.toString()).toList(),
        correct: (j['correct'] as num).toInt(),
        parte: parte,
        fig: j['fig'] as String?,
        explanation: j['explanation'] as String?,
        calc: j['calc'] == true,
        lock: j['lock'] == true,
      );

  // Stessa regex di tool/mark_lock.py, che segna
  // `lock` le domande con riferimenti che questa non sa rimappare.
  static final _letterRef = RegExp(
      r"([Oo]pzion[ei]\s+)([A-D](?:\s*\([^()]*\))?(?:\s*(?:,|e|ed|o|oppure)\s*[A-D](?:\s*\([^()]*\))?)*)(?![\w.])");
  static final _letter = RegExp(r"\([^()]*\)|\b[A-D]\b");

  /// Copia con le opzioni in ordine casuale: `correct` e le lettere citate
  /// nella spiegazione ("opzione B", "opzioni A (250°) e C") seguono la
  /// permutazione. Le domande `lock` restano come sono.
  Question shuffled(Random rnd) {
    if (lock || options.length < 2) return this;
    final order = List.generate(options.length, (i) => i)..shuffle(rnd);
    final pos = List.filled(order.length, 0); // pos[vecchio] = nuovo
    for (var i = 0; i < order.length; i++) {
      pos[order[i]] = i;
    }
    String letter(Match m) {
      final i = m[0]!.codeUnitAt(0) - 65;
      return m[0]!.length == 1 && i < pos.length
          ? String.fromCharCode(65 + pos[i])
          : m[0]!;
    }

    return Question(
      gid: gid,
      n: n,
      q: q,
      options: [for (final i in order) options[i]],
      correct: pos[correct],
      parte: parte,
      fig: fig,
      explanation: explanation?.replaceAllMapped(
          _letterRef, (m) => m[1]! + m[2]!.replaceAllMapped(_letter, letter)),
      calc: calc,
      lock: lock,
    );
  }
}

/// Una materia (PARTE) con le sue domande.
class Subject {
  final int parte;
  final String name;
  final List<Question> questions;

  const Subject({
    required this.parte,
    required this.name,
    required this.questions,
  });

  factory Subject.fromJson(Map<String, dynamic> j) {
    final parte = (j['parte'] as num).toInt();
    final qs = (j['questions'] as List)
        .map((e) => Question.fromJson(e as Map<String, dynamic>, parte))
        .toList();
    return Subject(parte: parte, name: j['name'] as String, questions: qs);
  }
}

/// L'intero database del quiz, caricato una sola volta dall'asset JSON.
class QuizDb {
  final String source;
  final String generated;
  final List<Subject> subjects;

  const QuizDb({
    required this.source,
    required this.generated,
    required this.subjects,
  });

  // Esclude la 99 Calcoli, che ripete domande delle altre materie: contata,
  // la copertura database non arrivava mai al 100%.
  int get total => subjects
      .where((s) => s.parte != 99)
      .fold(0, (sum, s) => sum + s.questions.length);

  Subject? byParte(int parte) {
    for (final s in subjects) {
      if (s.parte == parte) return s;
    }
    return null;
  }

  static Future<QuizDb> load() async {
    final raw = await rootBundle.loadString('assets/ppl_quiz.json');
    final j = json.decode(raw) as Map<String, dynamic>;
    final subs = (j['subjects'] as List)
        .map((e) => Subject.fromJson(e as Map<String, dynamic>))
        .toList()
      ..sort((a, b) => a.parte.compareTo(b.parte));
    final calcQuestions = [
      for (final s in subs)
        for (final q in s.questions)
          if (q.calc) q,
    ];
    if (calcQuestions.isNotEmpty) {
      subs.add(Subject(parte: 99, name: 'Calcoli', questions: calcQuestions));
    }
    SeenService.prune({for (final s in subs) for (final q in s.questions) q.gid});
    return QuizDb(
      source: (j['source'] ?? '') as String,
      generated: (j['generated'] ?? '') as String,
      subjects: subs,
    );
  }
}

/// Distribuzione ufficiale ENAC/EASA dell'esame teorico PPL(A).
/// PARTE -> numero di quesiti, da verbale d'esame ENAC del 30/09/2026.
/// Totale = 120 per le 9 materie, +20 con la fonia inglese (PARTE 10, opzionale).
const Map<int, int> examDistribution = {
  1: 12, // Regolamentazione
  2: 12, // Nozioni generali aeromobili
  3: 12, // Prestazioni di volo e pianificazione
  4: 12, // Prestazioni e limitazioni umane
  5: 16, // Meteorologia
  6: 16, // Navigazione
  7: 12, // Procedure operative
  8: 12, // Principi del volo
  9: 16, // Comunicazioni (italiano)
  10: 20, // Comunicazioni in inglese (opzionale)
};

/// Tempo per quesito del timer d'esame opzionale.
// ponytail: il verbale ENAC non riporta il tempo, 90 s a quesito (120 = 3 h)
// e' una stima: cambiare qui se si trova il valore ufficiale.
const int secondsPerQuestion = 90;

/// Soglia di superamento per materia (75%).
const double passThreshold = 0.75;

/// Nomi delle materie per numero di PARTE.
const Map<int, String> subjectNames = {
  1: 'Regolamentazione Aeronautica',
  2: 'Nozioni generali sugli Aeromobili',
  3: 'Prestazioni di volo e pianificazione',
  4: 'Prestazioni e limitazioni umane',
  5: 'Meteorologia',
  6: 'Navigazione',
  7: 'Procedure operative',
  8: 'Principi del volo',
  9: 'Comunicazioni (italiano)',
  10: 'Comunicazioni in inglese',
  99: 'Calcoli',
};

import 'dart:math';
import 'models.dart';

/// Sfida un amico: il codice porta seme, materie e punteggio di chi sfida.
/// Con lo stesso seme l'amico risponde alle stesse domande (opzioni mescolate
/// a parte). Niente server: il codice viaggia nel messaggio condiviso.
class Challenge {
  static const count = 20;
  static const _bits = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 99];

  final int seed; // < 2^24
  final Set<int> partes;
  final int dbTotal; // vedi code()
  final int? score; // punteggio dell'avversario, null se la sfida la lanci tu

  Challenge(this.seed, this.partes, this.dbTotal, [this.score]);

  Challenge.random(Set<int> partes, int dbTotal)
    : this(Random().nextInt(1 << 24), partes, dbTotal);

  List<Question> questions(QuizDb db) {
    // Map per gid: Calcoli (99) ripete quesiti di altre materie.
    final pool = {
      for (final p in _bits)
        if (partes.contains(p))
          for (final q in db.byParte(p)?.questions ?? const <Question>[])
            q.gid: q,
    }.values.toList()..shuffle(Random(seed));
    return pool.take(count).toList();
  }

  // Senza 0/O e 1/I: il codice si può anche dettare o ricopiare a mano.
  static const _abc = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  /// 10 caratteri: 9 di dati (seme, materie, punteggio) + 1 di controllo.
  /// Il controllo include il numero di quesiti del DB, così un'app con un DB
  /// diverso (che darebbe domande diverse) rifiuta il codice invece di
  /// falsare la sfida. Solo + * ~/ %: sul web i bit a bit troncano a 32 bit.
  String code(int myScore) {
    var v = 0;
    for (var i = _bits.length - 1; i >= 0; i--) {
      v = v * 2 + (partes.contains(_bits[i]) ? 1 : 0);
    }
    v = (seed * 2048 + v) * 64 + myScore;
    final data = [for (var i = 0; i < 9; i++, v ~/= 32) _abc[v % 32]].join();
    return data + _check(data, dbTotal);
  }

  /// Accetta anche il messaggio intero incollato. null se non valido.
  static Challenge? parse(String text, int dbTotal) {
    final m = RegExp(
      '(?:PPL-|^\\s*)([$_abc]{10})\\b',
    ).firstMatch(text.toUpperCase());
    if (m == null) return null;
    final data = m[1]!.substring(0, 9);
    if (m[1]![9] != _check(data, dbTotal)) return null;
    var v = 0;
    for (var i = 8; i >= 0; i--) {
      v = v * 32 + _abc.indexOf(data[i]);
    }
    final score = v % 64;
    v ~/= 64;
    final partes = {
      for (var i = 0, mask = v % 2048; i < _bits.length; i++, mask ~/= 2)
        if (mask.isOdd) _bits[i],
    };
    if (partes.isEmpty || score > count || v ~/ 2048 >= 1 << 24) return null;
    return Challenge(v ~/ 2048, partes, dbTotal, score);
  }

  static String _check(String data, int dbTotal) =>
      _abc[data.codeUnits.fold<int>(dbTotal, (s, c) => (s * 31 + c) % 1000003) %
          32];

  /// Testo da incollare su WhatsApp & co.
  String message(int myScore, int total) {
    final names = [
      for (final p in _bits)
        if (partes.contains(p)) subjectNames[p] ?? 'P$p',
    ].join(', ');
    final vs = score == null
        ? ''
        : myScore > score!
        ? ' e ho battuto il tuo $score'
        : myScore < score!
        ? ' contro il tuo $score: hai vinto tu'
        : ' come te: pareggio';
    return 'PPL Quiz, sfida su $names: ho fatto $myScore/$total$vs. '
        'Prova a battermi sulle stesse domande: Sfida un amico > '
        'Ho un codice > PPL-${code(myScore)}';
  }
}

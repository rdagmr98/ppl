import 'dart:async';
import 'dart:math';
import 'challenge.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models.dart';
import 'builder.dart';
import 'results_screen.dart';
import 'stats_service.dart';
import 'settings_service.dart';
import 'seen_service.dart';
import 'ads_service.dart';

class QuizScreen extends StatefulWidget {
  final List<Question> questions;
  final String title;
  final bool isExam;
  final bool isErrorReview;
  final Duration? timeLimit; // timer d'esame: allo scadere la prova si chiude
  final Challenge? challenge;
  const QuizScreen({
    super.key,
    required this.questions,
    required this.title,
    this.isExam = false,
    this.isErrorReview = false,
    this.timeLimit,
    this.challenge,
  });

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static const _correctColor = Color(0xFF2E7D32);
  static const _correctBorder = Color(0xFF69F0AE);
  static const _wrongColor = Color(0xFFB71C1C);
  static const _wrongBorder = Color(0xFFFF5252);

  int _index = 0;
  int? _selected;
  bool _locked = false;
  bool _advancing = false;
  int _correctCount = 0;
  final List<AnsweredQuestion> _answers = [];
  Timer? _timer; // avanzamento automatico dopo la risposta
  Timer? _clock; // conto alla rovescia del timer d'esame
  late int _remaining = widget.timeLimit?.inSeconds ?? 0;
  // Gid gia' sbagliati PRIMA di questo tentativo: solo questi contano per il
  // tracciamento "ritentata" a fine quiz, cosi' un errore appena commesso in
  // questo stesso tentativo non si marca da solo come "gia' ritentato".
  late final Set<int> _preExistingWrong = _qs
      .map((q) => q.gid)
      .where(SeenService.hasWrong)
      .toSet();

  // Opzioni in ordine casuale a ogni quiz: niente risposte imparate a memoria
  // per posizione. Le domande `lock` restano nell'ordine originale.
  late final List<Question> _qs = [
    for (final q in widget.questions) q.shuffled(_rnd)
  ];
  static final _rnd = Random();

  Question get _q => _qs[_index];

  @override
  void initState() {
    super.initState();
    if (widget.timeLimit != null) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() => _remaining--);
        if (_remaining <= 0) _timeUp();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  /// Tempo scaduto: come all'esame, le domande non risposte contano sbagliate.
  void _timeUp() {
    _clock?.cancel();
    if (_advancing) return; // la prova si sta gia' chiudendo
    _advancing = true;
    _timer?.cancel();
    // chiude eventuali dialog "Uscire?" o zoom figura sopra il quiz
    Navigator.of(context).popUntil((r) => r == ModalRoute.of(context));
    if (_locked) _answers.add(AnsweredQuestion(_q, _selected!));
    for (var i = _answers.length; i < _qs.length; i++) {
      _answers.add(AnsweredQuestion(_qs[i], -1));
    }
    _finish('${widget.title} · tempo scaduto');
  }

  void _finish(String title) {
    _clock?.cancel();
    StatsService.record(
      QuizAttempt.fromAnswers(_answers, title, widget.isExam,
          isErrorReview: widget.isErrorReview),
    );
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => ResultsScreen(
          answers: _answers,
          title: title,
          isExam: widget.isExam,
          challenge: widget.challenge,
        ),
      ),
    );
  }

  /// Se in base alla modalita' selezionata (sempre / solo se sbagliata /
  /// flash) e alla presenza di una spiegazione, la domanda corrente deve
  /// mostrarla e fermarsi in attesa di un tap dell'utente.
  bool _showExplanationFor(bool correct) {
    if (_q.explanation == null) return false;
    switch (SettingsService.mode.value) {
      case ExplanationMode.always:
        return true;
      case ExplanationMode.wrongOnly:
        return !correct;
      case ExplanationMode.flash:
        return false;
    }
  }

  void _onTap(int i) {
    if (_locked) return;
    final correct = i == _q.correct;
    final gid = _q.gid;
    setState(() {
      _selected = i;
      _locked = true;
      if (correct) {
        _correctCount++;
      } else {
        SeenService.markWrong(gid);
      }
    });
    // Persistito subito (non a fine quiz): cosi' anche una sessione
    // interrotta a meta' fa avanzare copertura e ripasso errori.
    SeenService.markSeen([gid]);
    if (_preExistingWrong.contains(gid)) {
      if (correct) {
        SeenService.markWrongSeen(gid);
      } else {
        SeenService.markRetried(gid);
      }
    }
    if (correct) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.heavyImpact();
    }
    if (!_showExplanationFor(correct)) {
      // flash, o nessuna spiegazione da mostrare: avanza da solo
      _timer = Timer(const Duration(milliseconds: 480), _next);
    }
    // altrimenti resta sulla domanda: l'utente legge e tocca per continuare
  }

  void _next() {
    if (_advancing) return;
    _advancing = true;
    _timer?.cancel();
    _answers.add(AnsweredQuestion(_q, _selected ?? -1));
    if (_index >= _qs.length - 1) {
      _finish(widget.title);
      return;
    }
    setState(() {
      _index++;
      _selected = null;
      _locked = false;
      _advancing = false;
    });
  }

  Future<void> _confirmQuit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Uscire dalla prova?'),
        content: const Text('I progressi di questa sessione andranno persi.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Esci'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop();
  }

  void _openFigureZoom(BuildContext context, String fig) =>
      openFigureZoom(context, fig);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = _qs.length;
    final showExplanation =
        _locked && _showExplanationFor(_selected == _q.correct);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: _confirmQuit,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              Text('Domanda ${_index + 1} di $total',
                  style: TextStyle(
                      fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
          actions: [
            if (widget.timeLimit != null)
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Row(
                    children: [
                      Icon(Icons.timer_outlined,
                          size: 18,
                          color: _remaining < 60 ? _wrongBorder : null),
                      const SizedBox(width: 4),
                      Text(
                        // "0:24:00" -> "24:00", "2:59:59" resta com'e'
                        Duration(seconds: _remaining)
                            .toString()
                            .split('.')
                            .first
                            .replaceFirst(RegExp(r'^0:'), ''),
                        style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: _remaining < 60 ? _wrongBorder : null),
                      ),
                    ],
                  ),
                ),
              ),
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle,
                        color: Color(0xFF69F0AE), size: 18),
                    const SizedBox(width: 4),
                    Text('$_correctCount',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                  ],
                ),
              ),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (_index + (_locked ? 1 : 0)) / total,
              minHeight: 4,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        body: GestureDetector(
          // con la spiegazione visibile: tocca ovunque per continuare
          onTap: showExplanation ? _next : null,
          behavior: HitTestBehavior.opaque,
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _q.q.split('\n\n').first,
                          style: const TextStyle(
                            fontSize: 21,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        // Bollettini METAR/TAF/SIGMET: dopo la riga vuota, a carattere fisso.
                        if (_q.q.contains('\n\n')) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _q.q.substring(_q.q.indexOf('\n\n') + 2),
                              style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12.5,
                                  height: 1.4),
                            ),
                          ),
                        ],
                        if (_q.fig != null) ...[
                          const SizedBox(height: 16),
                          GestureDetector(
                            onTap: () => _openFigureZoom(context, _q.fig!),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: double.infinity,
                                color: Colors.white,
                                padding: const EdgeInsets.all(8),
                                child: Image.asset('assets/figures/${_q.fig}.webp'),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        for (int i = 0; i < _q.options.length; i++)
                          _OptionCard(
                            letter: String.fromCharCode(65 + i),
                            text: _q.options[i],
                            state: _stateFor(i),
                            onTap: () => _onTap(i),
                          ),
                        PplNativeAd(
                          adUnitId: AdIds.nativeAnswer,
                          reloadKey: _q.gid,
                        ),
                        if (showExplanation && _q.explanation != null) ...[
                          const SizedBox(height: 4),
                          _ExplanationBox(text: _q.explanation!),
                          PplNativeAd(
                            adUnitId: AdIds.nativeAnswer,
                            reloadKey: '${_q.gid}-exp',
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                _bottomBar(showExplanation, theme),
                const Padding(
                  padding: EdgeInsets.only(top: 4, bottom: 6),
                  child: Center(child: PplBannerAd()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  _OptState _stateFor(int i) {
    if (!_locked) return _OptState.idle;
    if (i == _q.correct) return _OptState.correct;
    if (i == _selected) return _OptState.wrong;
    return _OptState.muted;
  }

  Widget _bottomBar(bool showExplanation, ThemeData theme) {
    if (!showExplanation) {
      // spazio neutro per stabilità layout
      return const SizedBox(height: 64);
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.primary,
            ),
            onPressed: _next,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('CONTINUA',
                style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
          ),
        ),
      ),
    );
  }
}

/// Apre lo zoom a schermo intero di una figura (usata anche fuori da questo
/// file, es. dal database browser di sola consultazione).
void openFigureZoom(BuildContext context, String fig) {
  Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (_, __, ___) => _FigureZoomView(fig: fig),
    ),
  );
}

/// Vista a schermo intero per zoomare la figura (pinch/doppio tap), tap
/// fuori dall'immagine o sulla X per chiudere.
class _FigureZoomView extends StatelessWidget {
  final String fig;
  const _FigureZoomView({required this.fig});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Stack(
            children: [
              Center(
                child: InteractiveViewer(
                  minScale: 1,
                  maxScale: 6,
                  child: GestureDetector(
                    onTap: () {}, // assorbe il tap per non chiudere sull'immagine
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(8),
                      child: Image.asset('assets/figures/$fig.webp'),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 30),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExplanationBox extends StatelessWidget {
  final String text;
  const _ExplanationBox({required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline, size: 20, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.35,
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _OptState { idle, correct, wrong, muted }

class _OptionCard extends StatelessWidget {
  final String letter;
  final String text;
  final _OptState state;
  final VoidCallback onTap;
  const _OptionCard({
    required this.letter,
    required this.text,
    required this.state,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Color bg;
    Color border;
    Color fg = theme.colorScheme.onSurface;
    IconData? icon;
    Color? iconColor;

    switch (state) {
      case _OptState.idle:
        bg = theme.colorScheme.surfaceContainerHigh;
        border = theme.colorScheme.outlineVariant;
        break;
      case _OptState.correct:
        bg = _QuizScreenState._correctColor;
        border = _QuizScreenState._correctBorder;
        fg = Colors.white;
        icon = Icons.check_circle;
        iconColor = Colors.white;
        break;
      case _OptState.wrong:
        bg = _QuizScreenState._wrongColor;
        border = _QuizScreenState._wrongBorder;
        fg = Colors.white;
        icon = Icons.cancel;
        iconColor = Colors.white;
        break;
      case _OptState.muted:
        bg = theme.colorScheme.surfaceContainer;
        border = Colors.transparent;
        fg = theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5);
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: state == _OptState.idle ? onTap : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: border, width: 1.5),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: state == _OptState.idle
                        ? theme.colorScheme.primaryContainer
                        : Colors.white24,
                  ),
                  child: Text(
                    letter,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: state == _OptState.idle
                          ? theme.colorScheme.onPrimaryContainer
                          : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(fontSize: 16, height: 1.25, color: fg),
                  ),
                ),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Icon(icon, color: iconColor),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

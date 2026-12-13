import 'dart:math' show min;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'models.dart';
import 'builder.dart';
import 'quiz_screen.dart';
import 'stats_screen.dart';
import 'stats_service.dart';
import 'settings_service.dart';
import 'seen_service.dart';
import 'database_browser_screen.dart';
import 'bignami_screen.dart';
import 'ads_service.dart';
import 'challenge.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SettingsService.load();
  await SeenService.load();
  if (!kIsWeb) {
    await MobileAds.instance.initialize();
    // ponytail: ID vuoto finché non lo estraiamo da logcat sul telefono reale
    // (AdMob lo stampa la prima volta che carica un annuncio non-test).
    // Con l'ID inserito qui, gli annunci su questo device diventano test ads:
    // toccarli non genera click reali e non rischia il ban per invalid traffic.
    await MobileAds.instance.updateRequestConfiguration(
      RequestConfiguration(testDeviceIds: AdIds.testDeviceIds),
    );
  }
  runApp(const PplApp());
}

class PplApp extends StatelessWidget {
  const PplApp({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF1E88E5),
      brightness: Brightness.dark,
    );
    return MaterialApp(
      title: 'Quiz PPL',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: const Color(0xFF0E1116),
        appBarTheme: const AppBarTheme(centerTitle: false),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<QuizDb> _dbFuture;
  List<QuizAttempt> _attempts = const [];

  @override
  void initState() {
    super.initState();
    _dbFuture = QuizDb.load();
  }

  // A ogni ritorno sulla home (fine quiz, chiusura sheet) ricarica lo storico:
  // aggiorna il sottotitolo Statistiche e, col setState, il conteggio errori.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.isCurrentOf(context) ?? true) {
      StatsService.loadAll().then((a) {
        if (mounted) setState(() => _attempts = a);
      });
    }
  }

  void _startChallenge(QuizDb db, Challenge c) => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => QuizScreen(
              questions: c.questions(db), title: 'Sfida', challenge: c),
        ),
      );

  Future<void> _enterCode(QuizDb db) async {
    final ctrl = TextEditingController();
    String? error;
    final c = await showDialog<Challenge>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          void ok() {
            final c = Challenge.parse(ctrl.text, db.total);
            if (c != null) return Navigator.pop(ctx, c);
            setD(() => error = 'Codice non valido o versioni diverse: '
                'aggiornate entrambi l\'app');
          }

          return AlertDialog(
            title: const Text('Codice della sfida'),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                  hintText: 'PPL-… o il messaggio intero', errorText: error),
              onSubmitted: (_) => ok(),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Annulla')),
              FilledButton(onPressed: ok, child: const Text('Gioca')),
            ],
          );
        },
      ),
    );
    if (c != null && mounted) {
      Navigator.pop(context); // foglio materie
      _startChallenge(db, c);
    }
  }

  void _start(List<Question> questions, String title, {bool isExam = false}) {
    if (questions.isEmpty) return;
    final timed = isExam && SettingsService.examTimer.value;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
          questions: questions,
          title: title,
          isExam: isExam,
          timeLimit: timed
              ? Duration(seconds: questions.length * secondsPerQuestion)
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FutureBuilder<QuizDb>(
        future: _dbFuture,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Errore caricamento: ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _buildHome(context, snap.data!);
        },
      ),
    );
  }

  Widget _buildHome(BuildContext context, QuizDb db) {
    final theme = Theme.of(context);
    // Un colore per sezione (rosso solo per gli errori).
    const practiceColor = Color(0xFF1E88E5);
    const studyColor = Color(0xFF26A69A);
    final practice = [
      _ModeCard(
        icon: Icons.bolt,
        color: practiceColor,
        title: 'Allenamento rapido',
        subtitle: '30 quesiti',
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => _SubjectPickSheet(
            title: 'Allenamento rapido',
            subtitle: '30 quesiti misti dalle materie scelte',
            prefsKey: 'quick',
            partes: [...examDistribution.keys, 99], // 99 = solo calcoli
            initial: {for (var p = 1; p <= 9; p++) p}, // fonia EN esclusa
            itemSubtitle: (p) =>
                '${db.byParte(p)?.questions.length ?? 0} domande',
            total: (sel) => min(
                30,
                sel.fold<int>(0,
                    (sum, p) => sum + (db.byParte(p)?.questions.length ?? 0))),
            onStart: (partes) {
              Navigator.pop(context);
              _start(buildMixed(db, 30, partes), 'Allenamento rapido');
            },
          ),
        ),
      ),
      _ModeCard(
        icon: Icons.flight_takeoff,
        color: practiceColor,
        title: 'Esame completo',
        subtitle: '120 quesiti (+20 fonia EN)',
        onTap: () => showModalBottomSheet(
          context: context,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => _QuickTrainingSheet(
            title: 'Esame completo',
            onStart: (includeEnglish) {
              Navigator.pop(context);
              _start(buildExam(db, withEnglish: includeEnglish),
                  includeEnglish ? 'Esame + inglese' : 'Esame completo',
                  isExam: true);
            },
          ),
        ),
      ),
      _ModeCard(
        icon: Icons.fact_check,
        color: practiceColor,
        title: 'Esame per materie',
        subtitle: 'Solo le materie da ripetere',
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => _SubjectPickSheet(
            title: 'Esame per materie',
            subtitle:
                'Quesiti come all\'esame ENAC, promosso con il 75% per materia',
            prefsKey: 'exam',
            initial: const {},
            itemSubtitle: (p) => '${examDistribution[p]} quesiti',
            total: (sel) =>
                sel.fold<int>(0, (sum, p) => sum + examDistribution[p]!),
            onStart: (partes) {
              Navigator.pop(context);
              _start(buildExam(db, partes: partes), 'Esame per materie',
                  isExam: true);
            },
          ),
        ),
      ),
      _ErrorsCard(onTap: () => showErrorPicker(context, db)),
      _ModeCard(
        icon: Icons.people_alt,
        color: practiceColor,
        title: 'Sfida un amico',
        subtitle: 'Stesse domande, chi vince?',
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => _SubjectPickSheet(
            title: 'Sfida un amico',
            subtitle: '${Challenge.count} quesiti dalle materie scelte; a fine '
                'prova condividi il codice e l\'amico risponde alle stesse domande',
            prefsKey: 'challenge',
            partes: [...examDistribution.keys, 99],
            initial: {for (var p = 1; p <= 9; p++) p},
            itemSubtitle: (p) =>
                '${db.byParte(p)?.questions.length ?? 0} domande',
            total: (_) => Challenge.count,
            extra: OutlinedButton.icon(
              onPressed: () => _enterCode(db),
              icon: const Icon(Icons.vpn_key_outlined),
              label: const Text('Ho un codice'),
            ),
            onStart: (partes) {
              Navigator.pop(context);
              _startChallenge(db, Challenge.random({...partes}, db.total));
            },
          ),
        ),
      ),
    ];
    final study = [
      _ModeCard(
        icon: Icons.menu_book,
        color: studyColor,
        title: 'Studio per materia',
        subtitle: 'Scegli materia',
        onTap: () => _openSubjects(db),
      ),
      _ModeCard(
        icon: Icons.travel_explore,
        color: studyColor,
        title: 'Database per materia',
        subtitle: 'Domande e spiegazioni',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DatabaseSubjectPickerScreen(db: db),
          ),
        ),
      ),
      _ModeCard(
        icon: Icons.explore,
        color: studyColor,
        title: 'Bignami PPL(A)',
        subtitle: 'Formule e regole',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => BignamiScreen(db: db)),
        ),
      ),
      _ModeCard(
        icon: Icons.query_stats,
        color: studyColor,
        title: 'Statistiche',
        subtitle: readinessSubtitle(_attempts, db.total),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StatsScreen(db: db),
          ),
        ),
      ),
    ];
    // Card ad altezza fissa (non aspect ratio): la home sta in uno schermo e
    // il testo non sfora sui telefoni stretti. Con un numero dispari di card
    // la prima va grande in cima, le altre restano in griglia 2x2.
    List<Widget> section(String title, List<Widget> cards) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 8),
              child: Text(
                title.toUpperCase(),
                style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2),
              ),
            ),
          ),
          if (cards.length.isOdd)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              sliver: SliverToBoxAdapter(
                  child: SizedBox(height: 140, child: cards.first)),
            ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                mainAxisExtent: 120,
              ),
              delegate: SliverChildListDelegate(
                  cards.length.isOdd ? cards.sublist(1) : cards),
            ),
          ),
        ];
    return CustomScrollView(
      slivers: [
        SliverAppBar.large(
          backgroundColor: theme.colorScheme.surface,
          toolbarHeight: 84,
          flexibleSpace: const FlexibleSpaceBar(
            background: _HeaderArt(),
          ),
        ),
        ...section('Esercitati', practice),
        ...section('Studia', study),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
        const SliverToBoxAdapter(
          child: PplNativeAd(adUnitId: AdIds.nativeFooter),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: const Center(child: PplBannerAd()),
          ),
        ),
      ],
    );
  }

  void _openSubjects(QuizDb db) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SubjectPickerScreen(
          db: db,
          onStart: (questions, title) {
            Navigator.of(context).pop();
            _start(questions, title);
          },
        ),
      ),
    );
  }

}


/// Sheet "Ripasso errori", aperto dalla home e dalle statistiche.
Future<void> showErrorPicker(BuildContext context, QuizDb db) =>
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ErrorPickerSheet(db: db),
    );

/// Card per il ripasso degli errori: apre un bottom sheet con tre opzioni.
class _ErrorsCard extends StatelessWidget {
  final VoidCallback onTap;
  const _ErrorsCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _ModeCard(
      icon: Icons.error_outline,
      color: const Color(0xFFD32F2F),
      title: 'Ripassa errori',
      subtitle: '${SeenService.wrongCount} domande sbagliate',
      onTap: onTap,
    );
  }
}

/// Sheet di scelta prima di "Esame completo": permette di includere o
/// escludere le domande di fonia EN (parte 10).
class _QuickTrainingSheet extends StatefulWidget {
  final String title;
  final void Function(bool includeEnglish) onStart;
  const _QuickTrainingSheet({required this.title, required this.onStart});

  @override
  State<_QuickTrainingSheet> createState() => _QuickTrainingSheetState();
}

class _QuickTrainingSheetState extends State<_QuickTrainingSheet> {
  bool _includeEnglish = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Includi fonia EN'),
              subtitle: const Text('Domande di radiotelefonia in inglese'),
              value: _includeEnglish,
              onChanged: (v) => setState(() => _includeEnglish = v),
            ),
            const _ExamTimerSwitch(),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => widget.onStart(_includeEnglish),
                child: const Text('Inizia'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Switch "Tempo come all'esame", condiviso dagli sheet d'esame e persistito.
class _ExamTimerSwitch extends StatelessWidget {
  const _ExamTimerSwitch();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SettingsService.examTimer,
      builder: (context, on, _) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        secondary: const Icon(Icons.timer_outlined),
        title: const Text('Tempo come all\'esame'),
        subtitle: Text('${secondsPerQuestion / 60} min a quesito, '
                'allo scadere la prova si chiude'
            .replaceFirst('.', ',')),
        value: on,
        onChanged: SettingsService.setExamTimer,
      ),
    );
  }
}

/// Scelta materie (esame per materie, allenamento rapido) con
/// "Ricorda selezione": la scelta resta salvata per [prefsKey] e la prossima
/// volta lo sheet si apre gia' compilato.
class _SubjectPickSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final String prefsKey;
  final Set<int> initial; // selezione di default se non ce n'e' una ricordata
  final String Function(int parte) itemSubtitle;
  final int Function(Set<int> partes) total;
  final void Function(Set<int> partes) onStart;
  final List<int>? partes; // materie elencate, default le 10 d'esame
  final Widget? extra; // bottone in più accanto a Inizia
  const _SubjectPickSheet({
    required this.title,
    required this.subtitle,
    required this.prefsKey,
    required this.initial,
    required this.itemSubtitle,
    required this.total,
    required this.onStart,
    this.partes,
    this.extra,
  });

  @override
  State<_SubjectPickSheet> createState() => _SubjectPickSheetState();
}

class _SubjectPickSheetState extends State<_SubjectPickSheet> {
  late final Set<int> _selected = {
    ...(SettingsService.rememberedPartes(widget.prefsKey) ?? widget.initial)
  };
  late bool _remember =
      SettingsService.rememberedPartes(widget.prefsKey) != null;

  // Salvata a ogni modifica: chiudere lo sheet senza iniziare non la perde.
  void _update(VoidCallback change) {
    setState(change);
    SettingsService.rememberPartes(
        widget.prefsKey, _remember ? _selected : null);
  }

  @override
  Widget build(BuildContext context) {
    final partes = [...(widget.partes ?? examDistribution.keys)]..sort();
    final all = _selected.length == partes.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(widget.title,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: () => _update(() => all
                      ? _selected.clear()
                      : _selected.addAll(partes)),
                  child: Text(all ? 'Nessuna' : 'Tutte'),
                ),
              ],
            ),
            Text(widget.subtitle,
                style: TextStyle(
                    fontSize: 12.5,
                    color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final p in partes)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(subjectNames[p] ?? 'Parte $p'),
                      subtitle: Text(widget.itemSubtitle(p)),
                      value: _selected.contains(p),
                      onChanged: (v) => _update(() =>
                          v == true ? _selected.add(p) : _selected.remove(p)),
                    ),
                ],
              ),
            ),
            const Divider(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              secondary: const Icon(Icons.bookmark_outline),
              title: const Text('Ricorda selezione'),
              subtitle: const Text('Riproponi queste materie la prossima volta'),
              value: _remember,
              onChanged: (v) => _update(() => _remember = v),
            ),
            if (widget.prefsKey == 'exam') const _ExamTimerSwitch(),
            const SizedBox(height: 8),
            if (widget.extra != null) ...[
              SizedBox(width: double.infinity, child: widget.extra),
              const SizedBox(height: 8),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed:
                    _selected.isEmpty ? null : () => widget.onStart(_selected),
                child: Text(_selected.isEmpty
                    ? 'Scegli almeno una materia'
                    : 'Inizia (${widget.total(_selected)} quesiti)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorPickerSheet extends StatelessWidget {
  final QuizDb db;
  const _ErrorPickerSheet({required this.db});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final neverRetried = SeenService.wrongNeverRetriedCount;
    final bySubject = <_SubjectEntry>[];
    for (final s in db.subjects) {
      int count = 0;
      for (final q in s.questions) {
        if (SeenService.hasWrong(q.gid)) count++;
      }
      if (count > 0) bySubject.add(_SubjectEntry(s, count));
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ripasso errori',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 20),
            // Mai rifatte
            _buildTile(
              context, theme,
              icon: Icons.replay,
              color: const Color(0xFFFF8F00),
              title: 'Solo mai rifatte',
              subtitle: '$neverRetried domande',
              onTap: neverRetried == 0
                  ? null
                  : () => _startNeverRetried(context),
            ),
            const SizedBox(height: 12),
            // Per materie
            _buildTile(
              context, theme,
              icon: Icons.category,
              color: const Color(0xFF7E57C2),
              title: 'Per materie',
              subtitle: '${bySubject.length} materie',
              onTap: bySubject.isEmpty
                  ? null
                  : () => _showBySubject(context, bySubject),
            ),
            const SizedBox(height: 12),
            // Random
            _buildTile(
              context, theme,
              icon: Icons.shuffle,
              color: const Color(0xFFD32F2F),
              title: 'Random',
              subtitle: '${SeenService.wrongCount} domande',
              onTap: SeenService.wrongCount == 0
                  ? null
                  : () => _startRandom(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTile(BuildContext context, ThemeData theme,
      {required IconData icon,
      required Color color,
      required String title,
      required String subtitle,
      VoidCallback? onTap}) {
    final enabled = onTap != null;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.4,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(subtitle,
                        style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
            ]),
          ),
        ),
      ),
    );
  }

  void _startNeverRetried(BuildContext context) {
    Navigator.pop(context);
    final questions = buildErrorsUnseen(db);
    if (questions.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
            questions: questions,
            title: 'Errori: mai rifatte',
            isErrorReview: true),
      ),
    );
  }

  void _showBySubject(BuildContext context, List<_SubjectEntry> entries) {
    Navigator.pop(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ErrorSubjectSheet(entries: entries),
    );
  }

  void _startRandom(BuildContext context) {
    Navigator.pop(context);
    final questions = buildErrors(db);
    if (questions.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
            questions: questions,
            title: 'Errori: random',
            isErrorReview: true),
      ),
    );
  }
}

class _SubjectEntry {
  final Subject subject;
  final int count;
  const _SubjectEntry(this.subject, this.count);
}

/// Bottom sheet per scegliere materia nel ripasso errori.
class _ErrorSubjectSheet extends StatelessWidget {
  final List<_SubjectEntry> entries;
  const _ErrorSubjectSheet({required this.entries});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Scegli materia',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildSubjectTile(context, e),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubjectTile(BuildContext context, _SubjectEntry e) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _choose(context, e),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text('${e.subject.parte}',
                  style: TextStyle(fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onPrimaryContainer, fontSize: 12)),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(e.subject.name, style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('${e.count}', style: TextStyle(color: theme.colorScheme.onSurfaceVariant, fontWeight: FontWeight.bold)),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }

  void _choose(BuildContext context, _SubjectEntry e) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ErrorSubjectCountSheet(subject: e.subject, wrongCount: e.count),
    );
  }
}

/// Bottom sheet per scegliere il numero di domande in una materia dal ripasso errori.
class _ErrorSubjectCountSheet extends StatelessWidget {
  final Subject subject;
  final int wrongCount;
  const _ErrorSubjectCountSheet({required this.subject, required this.wrongCount});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subject.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('$wrongCount domande sbagliate',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in [10, 20, 40].where((x) => x < wrongCount))
                  FilledButton.tonal(
                    onPressed: () => _start(context, c),
                    child: Text('$c domande'),
                  ),
                FilledButton(
                  onPressed: () => _start(context, null),
                  child: Text('Tutte ($wrongCount)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _start(BuildContext context, int? limit) {
    Navigator.pop(context); // count sheet
    Navigator.pop(context); // subject sheet
    final questions = buildErrorsBySubject(subject, limit: limit);
    if (questions.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => QuizScreen(
            questions: questions, title: 'Errori: ${subject.name}', isErrorReview: true),
      ),
    );
  }
}

/// Selettore a 3 posizioni (header della home, sotto il titolo) per decidere
/// quando mostrare la spiegazione durante il quiz: sempre, solo se sbagliata,
/// oppure mai ("flash", avanza subito anche su errore).
class _ExplanationModeSelector extends StatelessWidget {
  const _ExplanationModeSelector();

  static const _icons = {
    ExplanationMode.always: Icons.menu_book,
    ExplanationMode.wrongOnly: Icons.error_outline,
    ExplanationMode.flash: Icons.bolt,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<ExplanationMode>(
      valueListenable: SettingsService.mode,
      builder: (context, mode, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(25),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final m in ExplanationMode.values)
                    _segment(context, theme, m, mode),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              mode.description,
              maxLines: 1,
              style: theme.textTheme.labelSmall
                  ?.copyWith(color: Colors.white70),
            ),
          ],
        );
      },
    );
  }

  Widget _segment(BuildContext context, ThemeData theme, ExplanationMode m,
      ExplanationMode current) {
    final selected = m == current;
    return Tooltip(
      message: m.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(21),
        onTap: () => SettingsService.setMode(m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 42,
          height: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Icon(_icons[m], size: 22,
              color: selected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _HeaderArt extends StatelessWidget {
  const _HeaderArt();
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E1116), Color(0xFF13294B)],
        ),
      ),
      child: Stack(
        children: [
          Align(
            alignment: const Alignment(0.7, -0.5),
            child: Opacity(
              opacity: 0.55,
              child: Image.asset(
                'assets/icon/icon_foreground.png',
                width: 130,
                height: 130,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Quiz PPL(A)',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _ExplanationModeSelector()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ModeCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          // Icona più piccola nelle card basse della griglia (120).
          child: LayoutBuilder(builder: (context, c) {
            final big = c.maxHeight >= 130;
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: big ? 64 : 48,
                  height: big ? 64 : 48,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(big ? 18 : 14),
                  ),
                  child: Icon(icon, color: color, size: big ? 48 : 34),
                ),
                const SizedBox(height: 8),
                // Una riga sola, rimpicciolita se serve: niente ellissi né
                // overflow nelle card ad altezza fissa.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

class SubjectPickerScreen extends StatelessWidget {
  final QuizDb db;
  final void Function(List<Question> questions, String title) onStart;
  const SubjectPickerScreen({
    super.key,
    required this.db,
    required this.onStart,
  });

  void _choose(BuildContext context, Subject s) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final examCount = examDistribution[s.parte];
        final counts = [10, 20, 40].where((c) => c < s.questions.length).toList();
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Text('${s.questions.length} domande disponibili',
                    style: TextStyle(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final c in counts)
                      FilledButton.tonal(
                        onPressed: () =>
                            onStart(buildStudy(s, limit: c), s.name),
                        child: Text(
                            c == examCount ? '$c domande (esame)' : '$c domande'),
                      ),
                    if (examCount != null &&
                        examCount < s.questions.length &&
                        !counts.contains(examCount))
                      FilledButton.tonal(
                        onPressed: () =>
                            onStart(buildStudy(s, limit: examCount), s.name),
                        child: Text('$examCount domande (esame)'),
                      ),
                    FilledButton(
                      onPressed: () => onStart(buildStudy(s), s.name),
                      child: Text('Tutte (${s.questions.length})'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Studio per materia')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: db.subjects.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (context, i) {
          final s = db.subjects[i];
          return Material(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _choose(context, s),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text('${s.parte}',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: theme.colorScheme.onPrimaryContainer)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(s.name,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                    Text('${s.questions.length}',
                        style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.bold)),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right,
                        color: theme.colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

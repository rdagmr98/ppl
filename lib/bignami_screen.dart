import 'dart:math';
import 'package:flutter/material.dart';
import 'ads_service.dart';
import 'builder.dart';
import 'models.dart';
import 'quiz_screen.dart';

/// Bignami PPL(A): promemoria di formule/regole ricorrenti, una scheda per
/// materia ufficiale, argomenti richiudibili, calcolatori "Prova tu" sulle
/// formule e accesso diretto a 10 domande della materia. Nativo Flutter,
/// sempre disponibile offline.
class BignamiScreen extends StatelessWidget {
  final QuizDb db;
  final int? initialParte; // apre la scheda di questa materia (da Statistiche)
  const BignamiScreen({super.key, required this.db, this.initialParte});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _sections.length,
      initialIndex:
          max(0, _sections.indexWhere((s) => s.partes.contains(initialParte))),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bignami PPL(A)'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final s in _sections) Tab(text: s.label)],
          ),
        ),
        body: TabBarView(
          children: [
            for (final s in _sections) _SectionView(section: s, db: db),
          ],
        ),
      ),
    );
  }
}

class _Section {
  final String label; // etichetta corta della tab
  final List<int> partes; // materie ufficiali coperte
  final List<_Topic> topics;
  const _Section(this.label, this.partes, this.topics);
}

class _Topic {
  final String title;
  final List<Widget> children;
  const _Topic(this.title, this.children);
}

class _SectionView extends StatelessWidget {
  final _Section section;
  final QuizDb db;
  const _SectionView({required this.section, required this.db});

  void _drill(BuildContext context, Subject s) {
    final questions = buildStudy(s, limit: 10);
    if (questions.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => QuizScreen(questions: questions, title: s.name),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subjects = [for (final p in section.partes) ?db.byParte(p)];
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Text(
            [
              for (final p in section.partes)
                p == 99
                    ? 'I quesiti di calcolo di tutte le materie, passo passo'
                    : 'P$p ${subjectNames[p]}'
            ].join(' · '),
            style: TextStyle(
                fontSize: 12.5, color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        for (final t in section.topics) _TopicCard(topic: t),
        const SizedBox(height: 8),
        for (final s in subjects)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () => _drill(context, s),
                icon: const Icon(Icons.quiz_outlined),
                label: Text('Allenati: 10 domande di ${s.name}'),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(
            'Estratto dai pattern ricorrenti nelle domande ufficiali ENAC/EASA PPL(A): promemoria, non unica fonte di studio.',
            style: TextStyle(
                fontSize: 10.5, color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        const PplNativeAd(adUnitId: AdIds.nativeFooter),
        const SizedBox(height: 8),
        const Center(child: PplBannerAd()),
      ],
    );
  }
}

class _TopicCard extends StatelessWidget {
  final _Topic topic;
  const _TopicCard({required this.topic});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasCalc = topic.children.any((w) => w is _Calc);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: theme.colorScheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        // niente linee di divisione di ExpansionTile sopra/sotto
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: Row(children: [
            Expanded(
              child: Text(topic.title,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            ),
            if (hasCalc)
              Icon(Icons.calculate_outlined, size: 18, color: theme.colorScheme.primary),
          ]),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: topic.children,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Contenuti
// ---------------------------------------------------------------------------

final _livelliSemicircolari = _Topic('Livelli semicircolari VFR', [
  const _P('Sopra i 3000ft AGL/AMSL, in base alla rotta MAGNETICA:'),
  const _Bullet('000°–179° → migliaia dispari + 500ft: FL35, 55, 75, 95…'),
  const _Bullet('180°–359° → migliaia pari + 500ft: FL45, 65, 85, 105…'),
  const _Mnemo(
      'tutti i livelli VFR finiscono per 5; con rotta vera e declinazione, prima ricava la rotta magnetica.'),
  _Calc(
    labels: const ['Rotta magnetica (°)'],
    initial: const [30],
    compute: (v) {
      final t = v[0] % 360;
      return t < 180
          ? 'Serie dispari: FL35, 55, 75, 95, 115…'
          : 'Serie pari: FL45, 65, 85, 105, 125…';
    },
  ),
]);

final _sections = <_Section>[
  _Section('Regolamentazione', const [1], [
    const _Topic('Spazi aerei', [
      _P('A = solo IFR, controllato, separazione totale → G = non controllato, nessuna autorizzazione richiesta. B/C/D/E scalano nel mezzo il livello di controllo e i requisiti di contatto radio.'),
    ]),
    const _Topic('Precedenze', [
      _P("In convergenza dà precedenza chi ha l'altro aeromobile alla propria destra."),
      _P('Per categoria ha precedenza il meno manovrabile: pallone > aliante > dirigibile > aeroplano/elicottero.'),
    ]),
    const _Topic('Minimi VMC', [
      _VmcTable(),
      _Mnemo(
          '*5 km scende a 1500 m se IAS ≤ 140kt (dove previsto dall\'autorità): l\'unica eccezione alla regola dei 5 km.'),
    ]),
    const _Topic('Limiti di velocità', [
      _Formula(
          'Sotto FL100 (10.000ft): IAS max 250kt\nClasse C/D, entro 4NM dall\'ARP, sotto 2500ft AGL: IAS max 200kt'),
    ]),
    _livelliSemicircolari,
  ]),
  _Section('Aeromobili', const [2], [
    const _Topic('Catena delle velocità', [
      _Formula(
          'IAS → (errore strumentale/di posizione) → CAS\nCAS → (comprimibilità, alta quota/velocità) → EAS\nEAS → (densità dell\'aria) → TAS'),
      _Mnemo('salendo di quota, a parità di IAS la TAS è sempre maggiore (aria meno densa).'),
    ]),
    const _Topic('Altimetro: QNH, QFE, 1013', [
      _Bullet('QNH → indica la quota sul livello del mare'),
      _Bullet('QFE → indica l\'altezza sul campo (0 in pista)'),
      _Bullet('1013 (standard) → indica il livello di volo (FL)'),
    ]),
    const _Topic('Errori della bussola magnetica', [
      _P('In virata (solo su prue N/S, emisfero nord):'),
      _Bullet('Verso Nord la bussola resta indietro: esci dalla virata prima che indichi N'),
      _Bullet('Verso Sud la bussola anticipa: esci dalla virata dopo che ha superato S'),
      _Mnemo('UNOS: Undershoot North, Overshoot South.'),
      _P('In accelerazione/decelerazione (solo su prue E/O, volo livellato):'),
      _Bullet('Accelerando la bussola vira apparentemente verso Nord'),
      _Bullet('Decelerando la bussola vira apparentemente verso Sud'),
      _Mnemo('ANDS: Accelerate North, Decelerate South.'),
    ]),
    const _Topic('Precessione giroscopica', [
      _P('Una forza applicata a una massa rotante (girobussola, orizzonte artificiale) si manifesta 90° più avanti nel senso di rotazione, non nel punto di applicazione.'),
    ]),
    const _Topic('Velocità limite e archi dell\'anemometro', [
      _Bullet('Vs0/Vs1 stallo (configurazione di atterraggio/pulita)'),
      _Bullet('Vfe max con flap · Va manovra (sotto: comandi a fondo corsa sicuri)'),
      _Bullet('Vno max normale (inizio arco giallo) · Vne mai da superare'),
      _Mnemo('arco bianco = flap estraibili, verde = normale operativo, giallo = solo aria calma, linea rossa = Vne.'),
    ]),
  ]),
  _Section('Prestazioni', const [3], [
    const _Topic('Pesi', [
      _Bullet('Peso a vuoto (a secco): struttura + motore + equipaggiamento fisso, senza fluidi consumabili'),
      _Bullet('Peso base a vuoto (BEW): a vuoto + olio + liquidi non scaricabili'),
      _Bullet('Peso a vuoto equipaggiato: BEW + dotazioni standard (estintore, kit…)'),
      _Bullet('Peso operativo a vuoto (OEW): + equipaggio e bagagli, senza pax/carico/carburante'),
      _Bullet('Peso a zero carburante (ZFW): tutto il carico ma senza carburante'),
      _Bullet('MTOW/MLW: peso massimo al decollo / all\'atterraggio (MLW può essere < MTOW)'),
      _Formula(
          'Carico utile = MTOW − peso a vuoto equipaggiato\nZFW = OEW + carico pagante\nPeso al decollo = ZFW + carburante'),
      _Mnemo('"a secco" è sempre il numero più basso; il carburante è l\'ultimo addendo di ogni catena di pesi.'),
    ]),
    _Topic('Centraggio', [
      const _Formula('Momento = Peso × Braccio\nCG = Σ Momenti / Σ Pesi'),
      _Calc(
        labels: const [
          'Peso a vuoto (kg)', 'Braccio (m)',
          'Equipaggio (kg)', 'Braccio (m)',
          'Carburante (kg)', 'Braccio (m)',
        ],
        initial: const [700, 1.0, 160, 0.9, 70, 1.2],
        compute: (v) {
          final w = v[0] + v[2] + v[4];
          final m = v[0] * v[1] + v[2] * v[3] + v[4] * v[5];
          return '1) momenti: ${_f(v[0])}×${_f(v[1])} = ${_f(v[0] * v[1])} · ${_f(v[2])}×${_f(v[3])} = ${_f(v[2] * v[3])} · ${_f(v[4])}×${_f(v[5])} = ${_f(v[4] * v[5])}\n'
              '2) peso totale ${_f(w)} kg · momento totale ${_f(m)} kg·m\n'
              '3) CG = ${_f(m)} / ${_f(w)} = ${_f(m / w, 3)} m\n'
              'CG ${_f(m / w, 3)} m';
        },
      ),
    ]),
    _Topic('Corsa di decollo e quota densità', [
      const _P('Allungano la corsa di decollo/atterraggio:'),
      const _Bullet('quota densità alta (caldo, umido, alta quota)'),
      const _Bullet('pista in salita, bagnata, erba/sterrata'),
      const _Bullet('vento in coda, peso elevato'),
      const _Mnemo('"caldo, umido, alto, pesante, in coda" = pista più lunga, sempre.'),
      const _Formula('Quota densità ≈ Quota pressione + 120 × (OAT − T ISA)'),
      _Calc(
        labels: const ['Quota pressione (ft)', 'OAT (°C)'],
        initial: const [3000, 25],
        compute: (v) {
          final isa = 15 - 2 * v[0] / 1000;
          final qd = v[0] + 120 * (v[1] - isa);
          return '1) T ISA = 15 − 2 × ${_f(v[0])} / 1000 = ${_f(isa)} °C\n'
              '2) scarto = ${_f(v[1])} − ${_f(isa)} = ${_f(v[1] - isa)} °C\n'
              '3) ${_f(v[0])} + 120 × ${_f(v[1] - isa)} = ${_f(qd, 0)} ft\n'
              'Quota densità ≈ ${_f(qd, 0)} ft';
        },
      ),
    ]),
  ]),
  _Section('Fattori umani', const [4], [
    const _Topic('Ipossia e tempo di coscienza utile', [
      _P('Il TUC in ipossia acuta crolla con la quota:'),
      _Bullet('18.000ft ≈ 20-30 min'),
      _Bullet('25.000ft ≈ 3-5 min'),
      _Bullet('35.000ft+ ≈ 30-60 s'),
    ]),
    const _Topic('Illusioni vestibolari', [
      _Bullet('Somatogravica: accelerazione → falsa sensazione di cabrata'),
      _Bullet('Coriolis: movimento della testa in virata prolungata → vertigine'),
      _Bullet('Falso orizzonte: pendio o nubi inclinate scambiati per orizzonte'),
      _Mnemo('in dubbio: fidati sempre degli strumenti, mai delle sensazioni.'),
    ]),
  ]),
  _Section('Meteorologia', const [5], [
    _Topic('Atmosfera standard (ISA)', [
      const _Formula(
          'Livello del mare: 15°C · 1013,25 hPa\nGradiente termico: −2°C ogni 1000ft\nPressione: −1 hPa ogni ~27-30ft (bassa quota)'),
      _Calc(
        labels: const ['Quota (ft)'],
        initial: const [5000],
        compute: (v) => '1) 15 − 2 × ${_f(v[0])} / 1000 = ${_f(15 - 2 * v[0] / 1000)}\n'
            'T ISA ${_f(15 - 2 * v[0] / 1000)} °C',
      ),
    ]),
    const _Topic('Nubi per famiglia', [
      _Bullet('Alte (CI, CC, CS): 6000-12000m, cristalli di ghiaccio'),
      _Bullet('Medie (AC, AS): 2000-6000m, prefisso "alto-"'),
      _Bullet('Basse (ST, SC, NS): suolo-2000m, NS = precipitazione continua'),
      _Bullet('Sviluppo verticale (CU, CB): base bassa, sommità fino alla tropopausa; CB = turbolenza, grandine, wind shear'),
      _Mnemo('"cirro-" = sempre quota alta; "nembo-" = sempre nube da precipitazione.'),
    ]),
    const _Topic('Precipitazioni', [
      _Bullet('ST → pioviggine leggera e continua'),
      _Bullet('NS/AS spessi → pioggia/neve continua su area estesa'),
      _Bullet('CU/CB → rovesci intensi, localizzati e intermittenti'),
      _Bullet('CB maturo → possibile grandine e virga'),
      _Mnemo('nube stratificata = precipitazione continua; sviluppo verticale = rovescio intenso e breve.'),
    ]),
    const _Topic('Fronti', [
      _Bullet('Freddo: triangoli verso l\'avanzamento; avanza veloce, temporali e rovesci brevi'),
      _Bullet('Caldo: semicerchi verso l\'avanzamento; pendenza dolce, nubi stratificate e pioggia continua anche ore prima'),
      _Bullet('Occluso: triangoli e semicerchi alternati sullo stesso lato; il freddo ha raggiunto il caldo'),
      _Bullet('Stazionario: triangoli e semicerchi su lati opposti; il fronte non avanza'),
      _Mnemo('il simbolo sta dalla parte verso cui il fronte si muove; freddo = spigoloso e veloce, caldo = arrotondato e lento.'),
    ]),
    const _Topic('Vento sulle carte', [
      _Bullet('la freccia "vola con il vento": punta verso dove il vento soffia, i segni stanno sulla coda'),
      _Bullet('barba corta 5kt · barba lunga 10kt · triangolo pieno 50kt, si sommano'),
      _Example('due barbe lunghe + una corta = 25kt'),
      _Mnemo('in METAR e fraseologia il vento è invece sempre indicato con la direzione di provenienza.'),
    ]),
    _Topic('Base delle nubi', [
      const _Formula('base nubi (ft) ≈ (T − Td) × 400'),
      _Calc(
        labels: const ['T (°C)', 'Td (°C)'],
        initial: const [22, 14],
        compute: (v) => '1) (${_f(v[0])} − ${_f(v[1])}) × 400 = ${_f((v[0] - v[1]) * 400, 0)}\n'
            'Base nubi ≈ ${_f((v[0] - v[1]) * 400, 0)} ft',
      ),
      const _Mnemo('più T−Td si avvicina a 0, più sono probabili nebbia e nubi basse.'),
    ]),
    const _Topic('METAR essenziale', [
      _Example('LIRF 121030Z 24012G22KT 210V270 9999 FEW030 SCT090 22/14 Q1015'),
      _Bullet('vento: direzione° velocità KT [G raffica]'),
      _Bullet('visibilità in metri (9999 = ≥10 km)'),
      _Bullet('nubi: FEW < SCT < BKN < OVC, altezza in centinaia di ft (030 = 3000ft)'),
      _Bullet('T/Td in °C, QNH in hPa dopo Q'),
    ]),
  ]),
  _Section('Navigazione', const [6], [
    const _Topic('Declinazione, deviazione e WCA', [
      _Bullet('Declinazione: angolo tra Nord vero e Nord magnetico, dipende dal luogo (è sulla carta)'),
      _Bullet('Deviazione: errore della bussola di bordo, dipende dalla prua (cartellino di deviazione)'),
      _Bullet('WCA: correzione verso il lato da cui soffia il vento'),
      _Mnemo('da vero a magnetico: declinazione Est si sottrae, Ovest si somma ("East is least, West is best"). I calcoli passo passo sono nella scheda Calcoli.'),
    ]),
    _livelliSemicircolari,
  ]),
  _Section('Calcoli', const [99], [
    _Topic('Tempo, distanza e velocità al suolo', [
      const _P('Il calcolo più frequente: GS e minuti danno la distanza, distanza e GS danno i minuti. Il vento in prua si toglie alla TAS, quello in coda si aggiunge.'),
      const _Formula('GS = TAS − vento in prua (+ in coda)\ndistanza (NM) = GS × minuti / 60\nminuti = distanza / GS × 60'),
      _Calc(
        labels: const ['TAS (kt)', 'Vento in prua (kt)', 'Distanza (NM)'],
        initial: const [120, 20, 50],
        compute: (v) {
          final gs = v[0] - v[1];
          if (gs <= 0) return 'Con questo vento non si avanza';
          final min = v[2] / gs * 60;
          return '1) GS = ${_f(v[0])} ${_minus(v[1])} = ${_f(gs)} kt\n'
              '2) minuti = ${_f(v[2])} / ${_f(gs)} × 60 = ${_f(min)}\n'
              'Tempo ${_hm(min / 60)}';
        },
      ),
      const _P('Vento in coda: scrivilo negativo (−15 = 15 kt in coda).'),
      const _Example('Quiz: GS 150 kt per 12 min → 150 × 12 / 60 = 30 NM'),
      const _Example('Quiz: 45 NM in 25 min senza vento → TAS = 45 / 25 × 60 = 108 kt; con 18 kt in prua GS 90 kt → 45 / 90 × 60 = 30 min'),
      const _Mnemo('GS / 60 = miglia al minuto: a 120 kt fai 2 NM al minuto, a 90 kt 1,5.'),
    ]),
    _Topic('Carburante e autonomia', [
      const _P('Consumo orario × ore di volo = carburante consumato. Il residuo diviso il consumo orario dà le ore che restano; per la GS, le miglia.'),
      const _Formula('ore = minuti / 60 (oppure distanza / GS)\nconsumato = consumo orario × ore\nautonomia (h) = residuo / consumo orario\nautonomia (NM) = autonomia (h) × GS'),
      _Calc(
        labels: const ['GS (kt)', 'Minuti volati', 'Consumo orario', 'A bordo'],
        initial: const [100, 60, 30, 100],
        compute: (v) {
          final used = v[2] * v[1] / 60;
          final left = v[3] - used;
          final steps = '1) consumato = ${_f(v[2])} × ${_f(v[1])} / 60 = ${_f(used)}\n'
              '2) residuo = ${_f(v[3])} − ${_f(used)} = ${_f(left)}\n';
          if (left < 0) return '${steps}Carburante insufficiente';
          final h = left / v[2];
          return '${steps}3) autonomia = ${_f(left)} / ${_f(v[2])} = ${_hm(h)}\n'
              'Autonomia residua ${_hm(h)} ≈ ${_f(h * v[0], 0)} NM';
        },
      ),
      const _P('Litri o galloni: basta usare la stessa unità per consumo e carburante a bordo.'),
      const _Example('Quiz: 200 NM a GS 133 kt con 12 US gal/h → 200 / 133 = 1,5 h → 18 gal × 3,785 = 68 l'),
      const _Example('Quiz: 32 l/h per 45 min → 32 × 45 / 60 = 24 l'),
      const _Mnemo('galloni e litri: converti solo alla fine, moltiplicando i galloni US per 3,785.'),
    ]),
    _Topic('QDM, QDR e rilevamento polare', [
      const _Bullet('QDM: prua magnetica da tenere per andare alla stazione'),
      const _Bullet('QDR: radiale su cui ti trovi, cioè la direzione dalla stazione verso di te'),
      const _Bullet("RILPO: angolo tra il muso e la stazione, letto sull'ADF in senso orario"),
      const _Formula('QDM = MH + RILPO (oltre 360, togli 360)\nQDR = QDM ± 180'),
      _Calc(
        labels: const ['Prua magnetica MH (°)', 'RILPO (°)'],
        initial: const [90, 45],
        compute: (v) {
          final qdm = v[0] + v[1];
          return '1) QDM = ${_hdg(v[0])} + ${_hdg(v[1])} = ${_hdg(qdm)}°\n'
              '2) QDR = ${_hdg(qdm)} ± 180 = ${_hdg(qdm + 180)}°\n'
              'QDM ${_hdg(qdm)}° · QDR ${_hdg(qdm + 180)}°';
        },
      ),
      const _Example('Quiz: MH 030°, RILPO 030° → QDM 060°, QDR 240°'),
      const _Example('VOR: OBS su 120° con TO e CDI centrato → sei sulla radiale 120 + 180 = 300°'),
      const _Mnemo("QDM e QDR differiscono sempre di 180°: trovato uno, hai l'altro."),
    ]),
    _Topic('Intercettare un QDM o un QDR', [
      const _P("Il gonio (o il VOR) dà la posizione attuale e il quiz chiede la prua per portarsi su un altro QDM o QDR, con l'angolo standard di 30°."),
      const _Bullet("In allontanamento (QDR): prua = QDR desiderato + 30° se è maggiore dell'attuale, − 30° se è minore"),
      const _Bullet('In avvicinamento (QDM): prua = QDM attuale − 30° se il desiderato è maggiore, + 30° se è minore'),
      _Calc(
        labels: const ['Attuale (°)', 'Desiderato (°)'],
        initial: const [145, 160],
        compute: (v) {
          final d = (v[1] - v[0] + 540) % 360 - 180; // + = desiderato in senso orario
          if (d == 0) return 'Sei già sul QDM/QDR desiderato';
          final s = d > 0 ? 1 : -1;
          final qdr = _hdg(v[1] + 30 * s), qdm = _hdg(v[0] - 30 * s);
          return '1) desiderato − attuale = ${d > 0 ? '+' : '−'}${_f(d.abs())}° (${d > 0 ? 'maggiore' : 'minore'})\n'
              '2) se sono QDR: ${_hdg(v[1])} ${s > 0 ? '+' : '−'} 30 = $qdr°\n'
              '3) se sono QDM: ${_hdg(v[0])} ${s > 0 ? '−' : '+'} 30 = $qdm°\n'
              'Prua QDR $qdr° · prua QDM $qdm°';
        },
      ),
      const _Example('Quiz: QDR 145°, vuole il QDR 160° → 160 + 30 = 190°'),
      const _Example('Quiz: QDM 300°, vuole il QDM 310° → 300 − 30 = 270°'),
    ]),
    _Topic('Da rotta vera a prua bussola', [
      const _Formula('TH = TC + WCA (vento da destra +, da sinistra −)\nMH = TH − declinazione Est (+ Ovest)\nCH = MH − deviazione Est (+ Ovest)'),
      _Calc(
        labels: const ['Rotta vera TC (°)', 'WCA (°, + a destra)', 'Declinazione (°, + Est)', 'Deviazione (°, + Est)'],
        initial: const [100, 5, 2, -1],
        compute: (v) {
          final th = v[0] + v[1], mh = th - v[2], ch = mh - v[3];
          return '1) TH = ${_hdg(v[0])} ${_plus(v[1])} = ${_hdg(th)}°\n'
              '2) MH = ${_hdg(th)} ${_minus(v[2])} = ${_hdg(mh)}°\n'
              '3) CH = ${_hdg(mh)} ${_minus(v[3])} = ${_hdg(ch)}°\n'
              'Prua bussola ${_hdg(ch)}°';
        },
      ),
      const _P('Declinazione o deviazione Ovest: scrivila negativa (5° W = −5).'),
      const _Example('Quiz: TH 270°, declinazione 5° W → MH = 270 + 5 = 275°'),
      const _Example('Quiz: MH 360°, deviazione 2° E → CH = 360 − 2 = 358°'),
      const _Mnemo('East is least, West is best: andando verso la bussola, Est si toglie e Ovest si aggiunge.'),
    ]),
    _Topic('Triangolo del vento', [
      const _Formula('angolo = direzione del vento − rotta\ntraverso = vento × sin(angolo) · in prua = vento × cos(angolo)\nWCA ≈ 60 × traverso / TAS → TH = TC + WCA\nGS ≈ TAS − vento in prua'),
      _Calc(
        labels: const ['Rotta vera TC (°)', 'TAS (kt)', 'Vento da (°)', 'Vento (kt)'],
        initial: const [90, 100, 120, 20],
        compute: (v) {
          final ang = (v[2] - v[0] + 540) % 360 - 180; // + = vento da destra
          final a = ang * pi / 180;
          final cross = v[3] * sin(a), head = v[3] * cos(a);
          final wca = 60 * cross / v[1];
          if (wca.abs() > 60) return 'Vento troppo forte per tenere la rotta';
          final gs = v[1] * cos(wca * pi / 180) - head;
          return '1) angolo = ${_hdg(v[2])} − ${_hdg(v[0])} = ${_f(ang.abs(), 0)}° ${ang >= 0 ? 'da destra' : 'da sinistra'}\n'
              '2) traverso ${_f(cross.abs())} kt · ${head >= 0 ? 'in prua' : 'in coda'} ${_f(head.abs())} kt\n'
              '3) WCA ≈ 60 × ${_f(cross.abs())} / ${_f(v[1])} = ${_f(wca.abs())}° → TH = ${_hdg(v[0] + wca)}°\n'
              'TH ${_hdg(v[0] + wca)}° · GS ${_f(gs, 0)} kt';
        },
      ),
      const _Example('angolo 0° = vento in prua · 90° = al traverso · 180° = in coda'),
      const _Mnemo('vento al traverso: tutto deriva, poco effetto sulla GS; vento in prua o in coda: tutto sulla GS, niente deriva.'),
    ]),
    _Topic('Latitudine e distanze sul meridiano', [
      const _Formula('1° di latitudine = 60 NM · 1′ = 1 NM\ndistanza (NM) = differenza di latitudine in primi'),
      _Calc(
        labels: const ['Partenza (°)', 'Partenza (′)', 'Arrivo (°)', 'Arrivo (′)', 'GS (kt)'],
        initial: const [45, 30, 43, 50, 100],
        compute: (v) {
          final nm = ((v[0] * 60 + v[1]) - (v[2] * 60 + v[3])).abs();
          return '1) differenza = ${nm ~/ 60}°${_f(nm % 60)}′ = ${_f(nm)}′\n'
              '2) distanza = ${_f(nm)} NM\n'
              '3) tempo = ${_f(nm)} / ${_f(v[4])} × 60 = ${_f(nm / v[4] * 60)} min\n'
              '${_f(nm)} NM · ${_hm(nm / v[4])}';
        },
      ),
      const _Example('Quiz: da 45°00′N, TC 180° a 100 kt per 36 min → 60 NM = 1° → 44°00′N'),
    ]),
    _Topic('Scala della carta', [
      const _Formula('1 cm sulla carta = denominatore / 100.000 km\n1:500.000 → 1 cm = 5 km\nNM = km / 1,852'),
      _Calc(
        labels: const ['Scala 1 :', 'cm misurati'],
        initial: const [500000, 4],
        compute: (v) {
          final k = v[0] / 100000, km = k * v[1];
          return '1) 1 cm = ${_f(v[0], 0)} / 100000 = ${_f(k)} km\n'
              '2) ${_f(v[1])} cm × ${_f(k)} = ${_f(km)} km\n'
              '${_f(km)} km = ${_f(km / 1.852)} NM';
        },
      ),
    ]),
    _Topic("Regola dell'1 in 60", [
      const _Formula('angolo(°) = fuori rotta (NM) / distanza percorsa (NM) × 60'),
      _Calc(
        labels: const ['Fuori rotta (NM)', 'Distanza percorsa (NM)'],
        initial: const [3, 30],
        compute: (v) => '1) ${_f(v[0])} / ${_f(v[1])} × 60 = ${_f(v[0] / v[1] * 60)}\n'
            'Errore angolare ${_f(v[0] / v[1] * 60)}°',
      ),
      const _Mnemo('a 60 NM dalla partenza ogni NM di scarto vale 1° di errore.'),
    ]),
    _Topic('Tempo alla stazione (VOR/NDB)', [
      const _P('Accosta di 90° rispetto alla radiale e cronometra quanto impiega a variare:'),
      const _Formula('tempo alla stazione (min) = T × 60 / D\nT = minuti trascorsi, D = variazione di radiale (°)'),
      _Calc(
        labels: const ['T trascorso (min)', 'Variazione (°)'],
        initial: const [4, 10],
        compute: (v) => '1) ${_f(v[0])} × 60 / ${_f(v[1])} = ${_f(v[0] * 60 / v[1])}\n'
            'Tempo alla stazione ${_f(v[0] * 60 / v[1])} min',
      ),
    ]),
    const _Topic('Conversioni', [
      _Formula('1 NM = 1,852 km · 1 kt = 1,852 km/h\n1 ft = 0,3048 m · 1 m = 3,28 ft\n1 lb = 0,454 kg · 1 kg = 2,2 lb\n1 US gal = 3,785 l\nAVGAS: 1 l ≈ 0,72 kg'),
      _Mnemo('nei quiz di peso e centraggio 1 lb si arrotonda a 0,45 kg.'),
    ]),
  ]),
  _Section('Procedure', const [7], [
    const _Topic('Circuito di traffico', [
      _P('Virate a sinistra salvo indicazione contraria, quote tipiche AGL:'),
      _Bullet('decollo → salita in asse fino a ~500ft → virata di crosswind'),
      _Bullet('sottovento a quota di circuito (spesso 1000ft) → base → finale'),
      _P('Chiamate radio: sottovento → base → finale → "pista libera" dopo l\'atterraggio.'),
      _Mnemo('chi è in finale o più basso in atterraggio ha precedenza su chi decolla o è a terra.'),
    ]),
    const _Topic('Riattaccata', [
      _P('Motore avanti, assetto di salita, flap ridotti per gradi, richiudere il circuito senza tagliare la strada a chi è in finale.'),
    ]),
  ]),
  _Section('Principi del volo', const [8], [
    const _Topic('Stallo', [
      _P("Distacco del flusso oltre l'angolo d'attacco critico: dipende dall'angolo, non dalla velocità, e può avvenire a qualsiasi IAS (virata stretta, manovra brusca)."),
    ]),
    _Topic('Fattore di carico in virata', [
      const _Formula('n = 1 / cos(bank)\nVs in virata = Vs livellato × √n\ncarico sulle strutture = peso × n'),
      _Calc(
        labels: const ['Bank (°)', 'Vs livellato (kt)', 'Peso (kg)'],
        initial: const [60, 50, 1000],
        compute: (v) {
          if (v[0].abs() >= 90) return 'Bank deve essere < 90°';
          final n = 1 / cos(v[0] * pi / 180);
          return '1) n = 1 / cos ${_f(v[0])}° = ${_f(n, 2)} g\n'
              '2) Vs = ${_f(v[1])} × √${_f(n, 2)} = ${_f(v[1] * sqrt(n), 0)} kt\n'
              '3) carico = ${_f(v[2])} × ${_f(n, 2)} = ${_f(v[2] * n, 0)} kg\n'
              'n = ${_f(n, 2)} g · Vs in virata ${_f(v[1] * sqrt(n), 0)} kt';
        },
      ),
      const _Example('Quiz: 2000 kg con fattore di carico 3 → 2000 × 3 = 6000 kg'),
    ]),
    const _Topic('Le 4 forze', [
      _P('Portanza ↕ peso, spinta ↔ resistenza: in volo livellato stabilizzato sono in equilibrio.'),
    ]),
  ]),
  _Section('Comunicazioni', const [9, 10], [
    const _Topic('Numeri in fraseologia inglese', [
      _Example('tree = 3 · fower = 4 · fife = 5 · niner = 9 · decimal = punto'),
    ]),
    const _Topic('Readback', [
      _P('Ripeti sempre il valore numerico ricevuto (frequenza, livello, QNH, transponder) seguito dal nominativo: "wilco" non basta se il dato è un numero.'),
      _Mnemo('se la torre dà un numero, nella risposta quel numero deve ricomparire.'),
    ]),
  ]),
];

/// Numero in formato italiano, senza zeri decimali inutili.
String _f(num x, [int d = 1]) {
  var s = x.toStringAsFixed(d);
  if (s.contains('.')) s = s.replaceFirst(RegExp(r'\.?0+$'), '');
  return s.replaceAll('.', ',');
}

String _plus(num x) => x < 0 ? '− ${_f(-x)}' : '+ ${_f(x)}';
String _minus(num x) => x < 0 ? '+ ${_f(-x)}' : '− ${_f(x)}';

/// Prua a 3 cifre, 001-360 (0 si dice 360).
String _hdg(num x) {
  final d = x.round() % 360;
  return (d == 0 ? 360 : d).toString().padLeft(3, '0');
}

String _hm(double h) {
  final m = (h * 60).round();
  return m < 60 ? '$m min' : '${m ~/ 60} h ${m % 60} min';
}

// ---------------------------------------------------------------------------
// Widget di contenuto
// ---------------------------------------------------------------------------

/// Calcolatore "Prova tu": campi numerici con etichetta sopra, risultato
/// ricalcolato a ogni tasto.
class _Calc extends StatefulWidget {
  final List<String> labels;
  final List<double> initial;
  final String Function(List<double> v) compute;
  const _Calc({required this.labels, required this.initial, required this.compute});

  @override
  State<_Calc> createState() => _CalcState();
}

class _CalcState extends State<_Calc> {
  late final _ctrl = [for (final x in widget.initial) TextEditingController(text: _f(x, 3))];

  @override
  void dispose() {
    for (final c in _ctrl) {
      c.dispose();
    }
    super.dispose();
  }

  String get _result {
    final v = [for (final c in _ctrl) double.tryParse(c.text.trim().replaceAll(',', '.'))];
    if (v.contains(null)) return '—';
    final r = widget.compute(v.cast<double>());
    return r.contains('NaN') || r.contains('Infinity') ? '—' : r;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6, bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.calculate_outlined, size: 16, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Text('Prova tu',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold, color: theme.colorScheme.primary)),
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              for (var i = 0; i < _ctrl.length; i++)
                SizedBox(
                  width: 128,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.labels[i],
                          style: TextStyle(
                              fontSize: 11, color: theme.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 3),
                      TextField(
                        controller: _ctrl[i],
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        style: const TextStyle(fontSize: 14),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          // compute() restituisce i passaggi, uno per riga; l'ultima è il risultato
          for (final step in _result.split('\n').reversed.skip(1).toList().reversed)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Text(step,
                  style: TextStyle(
                      fontSize: 12.5, height: 1.3, color: theme.colorScheme.onSurfaceVariant)),
            ),
          Text(_result.split('\n').last,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, height: 1.3)),
        ],
      ),
    );
  }
}

class _P extends StatelessWidget {
  final String text;
  const _P(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 13, height: 1.32)),
      );
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4, left: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('•  ', style: TextStyle(fontSize: 13)),
            Expanded(
              child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.3)),
            ),
          ],
        ),
      );
}

class _Formula extends StatelessWidget {
  final String text;
  const _Formula(this.text);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
        border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 3)),
      ),
      child: Text(text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.45)),
    );
  }
}

class _Example extends StatelessWidget {
  final String text;
  const _Example(this.text);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text,
          style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              color: theme.colorScheme.onSurfaceVariant)),
    );
  }
}

class _Mnemo extends StatelessWidget {
  final String text;
  const _Mnemo(this.text);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 2, bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFFFB300).withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline, size: 15, color: Color(0xFFFFB300)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: theme.colorScheme.onSurface)),
          ),
        ],
      ),
    );
  }
}

class _VmcTable extends StatelessWidget {
  const _VmcTable();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headStyle = TextStyle(
        fontSize: 10.5, fontWeight: FontWeight.bold, color: theme.colorScheme.secondary);
    const cellStyle = TextStyle(fontSize: 11.5, height: 1.3);
    Widget cell(String s, TextStyle style, {int flex = 1}) => Expanded(
          flex: flex,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
            child: Text(s, style: style),
          ),
        );
    Widget row(String a, String b, String c, {bool head = false}) => Container(
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(color: theme.colorScheme.outlineVariant, width: 0.6)),
          ),
          child: Row(
            children: [
              cell(a, head ? headStyle : cellStyle, flex: 3),
              cell(b, head ? headStyle : cellStyle, flex: 2),
              cell(c, head ? headStyle : cellStyle, flex: 3),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          row('Dove', 'Visibilità', 'Da nubi', head: true),
          row('<3000ft AMSL o <1000ft AGL', '5 km*', 'fuori nubi, suolo in vista'),
          row('≥3000ft, sotto FL100', '5 km', '1500m orizz. / 300m (1000ft) vert.'),
          row('a/sopra FL100', '8 km', '1500m orizz. / 300m (1000ft) vert.'),
        ],
      ),
    );
  }
}

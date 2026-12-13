import 'package:flutter/material.dart';

import '../calc.dart';
import '../format.dart';
import '../loan.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/edit_sheet.dart' show CalcKeys;

String _day(DateTime d) => dateLong(isoDate(d));
String _dayShort(DateTime d) => dateShort(isoDate(d));
String _pct(double v) => '${v.toStringAsFixed(v == v.roundToDouble() ? 0 : 2).replaceAll('.', ',')} %';

/// Label of the interest + insurance split (combined when the interest rate is unknown).
String _costLabel(Loan l) => l.rate > 0 ? 'Intérêts + assurance' : 'Intérêts et frais';

/// One credit in the Crédits tab.
class LoanCard extends StatelessWidget {
  const LoanCard({super.key, required this.store, required this.loan, required this.now});

  final BudgetStore store;
  final Loan loan;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final s = loanSchedule(loan);
    final st = s.at(now);
    final start = loan.capital;
    final progress = start > 0 ? ((start - st.remaining) / start).clamp(0.0, 1.0) : 0.0;
    final next = st.next;
    Widget kv(String k, String v) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(k, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            Text(v, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ],
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(loan.label, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    st.finished
                        ? (st.end == null ? 'Paramètres à compléter' : 'Remboursé le ${_day(st.end!)}')
                        : 'Prochaine échéance le ${_day(next!.date)}',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                ]),
              ),
              TextButton(onPressed: () => openLoanForm(context, store, loan), child: const Text('Modifier')),
            ]),
            const SizedBox(height: 8),
            Text('Capital restant dû', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Text(money(st.remaining), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.5)),
              const SizedBox(width: 10),
              if (st.finished && st.end != null) const Pill('Remboursé', tone: Tone.good),
            ]),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Meter(
                value: progress,
                left: Caption('Remboursé', money(start - st.remaining), after: ' · ${(progress * 100).round()} %'),
                right: st.end == null ? null : Caption('Fin', _dayShort(st.end!)),
              ),
            ),
            if (next != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                child: Text.rich(TextSpan(children: [
                  TextSpan(
                      text: 'Échéance du ${_dayShort(next.date)} : ${money(next.payment)}\n',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  TextSpan(
                    text: loan.rate > 0
                        ? 'capital ${money(next.capital)} · intérêts ${money(next.interest)} · assurance ${money(next.insurance)}'
                        : 'capital ${money(next.capital)} · intérêts et frais ${money(next.insurance)}',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ])),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(spacing: 22, runSpacing: 8, children: [
              kv('Mensualité', money(loan.payment)),
              kv('Échéances restantes', '${st.left.length}'),
              kv('${_costLabel(loan)} restants', money(st.leftInterest + st.leftInsurance)),
              kv('Reste à payer', money(st.leftTotal)),
            ]),
            if (s.warning != null) ...[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text('⚠ ${s.warning}', style: TextStyle(color: Palette(context).fg(Tone.warn), fontSize: 13)),
              ),
            ],
            if (s.rows.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => LoanTableScreen(loan: loan, now: now))),
                  icon: const Icon(Icons.table_view_outlined),
                  label: const Text('Tableau d’amortissement'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> openLoanForm(BuildContext context, BudgetStore store, Loan? loan) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => LoanFormScreen(store: store, loan: loan)));

/// The parameters of a credit, as read on the bank's amortization table.
class LoanFormScreen extends StatefulWidget {
  const LoanFormScreen({super.key, required this.store, this.loan});

  final BudgetStore store;
  final Loan? loan;

  @override
  State<LoanFormScreen> createState() => _LoanFormScreenState();
}

class _LoanFormScreenState extends State<LoanFormScreen> {
  late final Loan? l = widget.loan;
  late final _label = TextEditingController(text: l?.label ?? '');
  late final _capital = TextEditingController(text: l == null ? '' : amountText(l!.capital, null));
  late final _count = TextEditingController(text: l == null || l!.count == 0 ? '' : '${l!.count}');
  late final _payment = TextEditingController(text: l == null ? '' : amountText(l!.payment, null));
  late final _rate = TextEditingController(text: l == null || l!.rate == 0 ? '' : amountText(l!.rate, null));
  late final _ins = TextEditingController(text: l?.insuranceRate == null ? '' : amountText(l!.insuranceRate, null));
  late String _date = l?.firstDate ?? '';
  late bool _advanced = l?.insuranceRate != null;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_capital, _count, _payment, _rate, _ins]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_label, _capital, _count, _payment, _rate, _ins]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _val(TextEditingController c) => evalAmount(c.text).value;

  /// The loan as currently typed (null when a required number is missing).
  Loan? _draft() {
    final cap = _val(_capital), pay = _val(_payment), n = int.tryParse(_count.text.trim());
    if (cap == null || pay == null || n == null || _date.isEmpty) return null;
    return Loan(
      label: _label.text.trim().isEmpty ? 'Crédit' : _label.text.trim(),
      capital: cap,
      firstDate: _date,
      count: n,
      payment: pay,
      rate: _val(_rate) ?? 0,
      insuranceRate: _advanced ? _val(_ins) : null,
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parseDate(_date) ?? now,
      firstDate: DateTime(now.year - 30),
      lastDate: DateTime(now.year + 40),
      helpText: 'Date de la prochaine échéance',
    );
    if (picked != null) setState(() => _date = isoDate(picked));
  }

  void _save() {
    for (final c in [_capital, _payment, _rate, _ins]) {
      final r = evalAmount(c.text);
      if (r.error != null) return setState(() => _error = r.error);
    }
    final d = _draft();
    if (d == null) {
      return setState(() => _error =
          'Remplis le capital restant dû, la date de la prochaine échéance, le nombre d’échéances et la mensualité.');
    }
    if (d.count <= 0 || d.capital <= 0 || d.payment <= 0) {
      return setState(() => _error = 'Le capital, la mensualité et le nombre d’échéances doivent être supérieurs à 0.');
    }
    widget.store.update((data) {
      final target = l;
      if (target == null) {
        data.loans.add(d);
      } else {
        target
          ..label = d.label
          ..capital = d.capital
          ..firstDate = d.firstDate
          ..count = d.count
          ..payment = d.payment
          ..rate = d.rate
          ..insuranceRate = d.insuranceRate;
      }
    });
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmAction(context,
        title: 'Supprimer le crédit', message: 'Supprimer « ${l!.label} » et son tableau ?', okLabel: 'Supprimer', danger: true);
    if (!ok || !mounted) return;
    widget.store.update((data) => data.loans.remove(l));
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 16);
    final draft = _draft();
    final s = draft == null ? null : loanSchedule(draft);
    TextField money0(TextEditingController c, String label, String help) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, helperText: help, helperMaxLines: 3),
        );
    return Scaffold(
      appBar: AppBar(title: Text(l == null ? 'Nouveau crédit' : 'Modifier le crédit')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'Recopie les chiffres de ton tableau d’amortissement (envoyé par la banque), à la ligne de la prochaine échéance. '
            'L’app calcule ensuite chaque mois le capital restant, les intérêts et l’assurance.',
            style: TextStyle(color: cs.onSurfaceVariant, height: 1.4),
          ),
          gap,
          TextField(
            controller: _label,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Nom du crédit', hintText: 'Prêt auto, travaux…'),
          ),
          gap,
          money0(_capital, 'Capital restant dû (€)', 'Colonne « capital dû avant l’échéance » de la prochaine échéance.'),
          const SizedBox(height: 6),
          CalcKeys(controller: _capital),
          gap,
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(4),
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Date de la prochaine échéance',
                helperText: 'Les échéances suivantes tombent le même jour chaque mois.',
                suffixIcon: Icon(Icons.calendar_today_outlined),
              ),
              child: Text(_date.isEmpty ? 'Choisir une date' : dateLong(_date)),
            ),
          ),
          gap,
          TextField(
            controller: _count,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Nombre d’échéances restantes',
              helperText: 'En comptant la prochaine (nombre de lignes du tableau à partir de celle-ci).',
              helperMaxLines: 2,
            ),
          ),
          gap,
          money0(_payment, 'Mensualité, assurance comprise (€)', 'Colonne « échéance assurance comprise ».'),
          gap,
          money0(_rate, 'Taux d’intérêt annuel (%)',
              'Taux nominal (taux débiteur), par exemple 4,75. Laisse vide si tu ne le connais pas : intérêts et assurance seront regroupés.'),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _advanced,
            onChanged: (v) => setState(() => _advanced = v),
            contentPadding: EdgeInsets.zero,
            title: const Text('Je connais le taux d’assurance'),
            subtitle: const Text('Sinon, l’app le déduit de la mensualité.'),
          ),
          if (_advanced) money0(_ins, 'Taux d’assurance annuel (%)', 'En % du capital restant dû, par an.'),
          gap,
          if (s != null && s.rows.isNotEmpty)
            Card(
              margin: EdgeInsets.zero,
              color: cs.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: cs.onPrimaryContainer, height: 1.4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Contrôle : compare avec ton tableau', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('1re échéance (${_dayShort(s.rows.first.date)}) : capital ${money(s.rows.first.capital)}'
                        '${draft!.rate > 0 ? ' · intérêts ${money(s.rows.first.interest)} · assurance ${money(s.rows.first.insurance)}' : ' · intérêts et frais ${money(s.rows.first.insurance)}'}'),
                    Text('Dernière échéance : ${_day(s.rows.last.date)} (${money(s.rows.last.payment)})'),
                    Text('Total : capital ${money(s.totalCapital)} · '
                        '${draft.rate > 0 ? 'intérêts ${money(s.totalInterest)} · assurance ${money(s.totalInsurance)}' : 'intérêts et frais ${money(s.totalInsurance)}'}'),
                    if (!_advanced && draft.rate > 0) Text('Taux d’assurance déduit : ${_pct(s.insuranceRate)} par an'),
                    if (s.warning != null) Text('⚠ ${s.warning}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ]),
                ),
              ),
            ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: TextStyle(color: cs.error))),
          const SizedBox(height: 20),
          Row(children: [
            if (l != null) TextButton(onPressed: _delete, style: TextButton.styleFrom(foregroundColor: cs.error), child: const Text('Supprimer')),
            const Spacer(),
            FilledButton(onPressed: _save, child: const Text('Enregistrer')),
          ]),
        ],
      ),
    );
  }
}

/// Full amortization table, like the bank's.
class LoanTableScreen extends StatelessWidget {
  const LoanTableScreen({super.key, required this.loan, required this.now});

  final Loan loan;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final s = loanSchedule(loan);
    final st = s.at(now);
    final withRate = loan.rate > 0;
    final head = TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: cs.onSurfaceVariant);
    Widget cell(String t, {TextStyle? style, bool right = true}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Text(t, textAlign: right ? TextAlign.right : TextAlign.left, style: style),
        );
    final cols = ['Échéance', 'Capital dû', 'Capital', if (withRate) 'Intérêts', withRate ? 'Assurance' : 'Intérêts et frais', 'Mensualité'];
    final rows = <TableRow>[
      TableRow(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant))),
        children: [for (final c in cols) cell(c, style: head, right: c != 'Échéance')],
      ),
    ];
    for (var k = 0; k < s.rows.length; k++) {
      final r = s.rows[k];
      final paid = k < st.paidCount;
      final isNext = k == st.paidCount;
      final style = TextStyle(
        color: paid ? cs.onSurfaceVariant : cs.onSurface,
        fontWeight: isNext ? FontWeight.w700 : FontWeight.w400,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      rows.add(TableRow(
        decoration: BoxDecoration(color: isNext ? cs.primaryContainer : (k.isOdd ? cs.surfaceContainerHighest.withValues(alpha: .5) : null)),
        children: [
          cell('${paid ? '✓ ' : ''}${_dayShort(r.date)}', style: style, right: false),
          cell(money(r.capitalBefore), style: style),
          cell(money(r.capital), style: style),
          if (withRate) cell(money(r.interest), style: style),
          cell(money(r.insurance), style: style),
          cell(money(r.payment), style: style),
        ],
      ));
    }
    final bold = const TextStyle(fontWeight: FontWeight.w700);
    rows.add(TableRow(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.outline))),
      children: [
        cell('Total', style: bold, right: false),
        cell(''),
        cell(money(s.totalCapital), style: bold),
        if (withRate) cell(money(s.totalInterest), style: bold),
        cell(money(s.totalInsurance), style: bold),
        cell(money(s.totalPaid), style: bold),
      ],
    ));
    return Scaffold(
      appBar: AppBar(title: Text(loan.label)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              st.finished
                  ? 'Crédit remboursé.'
                  : 'Capital restant dû : ${money(st.remaining)} · ${st.left.length} échéance${st.left.length > 1 ? 's' : ''} restante${st.left.length > 1 ? 's' : ''}. '
                      'Les échéances passées sont cochées ✓, la prochaine est en couleur.',
              style: TextStyle(color: cs.onSurfaceVariant, height: 1.4),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Table(defaultColumnWidth: const IntrinsicColumnWidth(), children: rows),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text('Fais glisser le tableau vers la gauche pour voir toutes les colonnes.',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

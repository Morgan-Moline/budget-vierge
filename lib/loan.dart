import 'dart:math';

import 'models.dart' show newId;

double? _num(Object? v) => v is num ? v.toDouble() : null;

/// A credit, described with the numbers found on the bank's amortization table.
class Loan {
  Loan({
    String? id,
    this.label = 'Crédit',
    this.capital = 0,
    this.firstDate = '',
    this.count = 0,
    this.payment = 0,
    this.rate = 0,
    this.insuranceRate,
  }) : id = id ?? newId();

  final String id;
  String label;

  /// Capital still owed just before the payment of [firstDate] (« capital dû avant l'échéance »).
  double capital;

  /// Date of the next payment, "YYYY-MM-DD". Following payments fall on the same day each month.
  String firstDate;

  /// Number of payments left, the one of [firstDate] included.
  int count;

  /// Monthly payment, insurance included.
  double payment;

  /// Annual nominal interest rate, in % (e.g. 4.75).
  double rate;

  /// Annual insurance rate on the remaining capital, in %. Null: deduced from the payment.
  double? insuranceRate;

  factory Loan.fromJson(Map<String, dynamic> j) => Loan(
        id: j['id'] as String?,
        label: (j['label'] as String?) ?? 'Crédit',
        capital: _num(j['capital']) ?? 0,
        firstDate: (j['firstDate'] as String?) ?? '',
        count: (j['count'] as num?)?.toInt() ?? 0,
        payment: _num(j['payment']) ?? 0,
        rate: _num(j['rate']) ?? 0,
        insuranceRate: _num(j['insuranceRate']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'capital': capital,
        'firstDate': firstDate,
        'count': count,
        'payment': payment,
        'rate': rate,
        if (insuranceRate != null) 'insuranceRate': insuranceRate,
      };
}

/// One line of the amortization table.
class LoanRow {
  const LoanRow(this.date, this.capitalBefore, this.capital, this.interest, this.insurance);

  final DateTime date;
  final double capitalBefore;
  final double capital;
  final double interest;
  final double insurance;

  double get payment => _cents(capital + interest + insurance);
  double get capitalAfter => _cents(capitalBefore - capital);
}

double _cents(double v) => (v * 100).round() / 100;

/// Rounds a positive amount expressed in cents to the nearest cent (half up), as banks do.
int _roundCents(double cents) => (cents + 0.5 + 1e-7).floor();

DateTime? _parseDay(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(s);
  if (m == null) return null;
  return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
}

/// Same day [k] months later (clamped to the end of shorter months).
DateTime addMonths(DateTime d, int k) {
  final first = DateTime(d.year, d.month + k, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, min(d.day, last));
}

/// Monthly rate (interest + insurance) that makes [payment] repay [capital] in [count] months.
double solveMonthlyRate(double capital, double payment, int count) {
  if (capital <= 0 || payment <= 0 || count <= 0 || payment * count <= capital) return 0;
  double pay(double m) => capital * m / (1 - pow(1 + m, -count));
  var lo = 1e-12, hi = 1.0;
  for (var i = 0; i < 200; i++) {
    final mid = (lo + hi) / 2;
    if (pay(mid) < payment) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return (lo + hi) / 2;
}

/// Where a loan stands on a given day.
class LoanStatus {
  const LoanStatus({
    required this.remaining,
    required this.paidCount,
    required this.next,
    required this.left,
    required this.end,
  });

  /// Capital still owed today.
  final double remaining;

  /// Payments already made (date reached) in the table.
  final int paidCount;

  /// Next payment, null when the loan is repaid.
  final LoanRow? next;

  /// Payments not made yet.
  final List<LoanRow> left;

  /// Date of the last payment.
  final DateTime? end;

  bool get finished => next == null;
  double get leftInterest => _cents(left.fold(0.0, (a, r) => a + r.interest));
  double get leftInsurance => _cents(left.fold(0.0, (a, r) => a + r.insurance));
  double get leftTotal => _cents(left.fold(0.0, (a, r) => a + r.payment));
}

class LoanSchedule {
  LoanSchedule(this.loan, this.rows, this.insuranceRate, this.warning);

  final Loan loan;
  final List<LoanRow> rows;

  /// Annual insurance rate used, in % (given or deduced).
  final double insuranceRate;

  /// Message when the numbers entered do not add up.
  final String? warning;

  double get totalCapital => _cents(rows.fold(0.0, (a, r) => a + r.capital));
  double get totalInterest => _cents(rows.fold(0.0, (a, r) => a + r.interest));
  double get totalInsurance => _cents(rows.fold(0.0, (a, r) => a + r.insurance));
  double get totalPaid => _cents(rows.fold(0.0, (a, r) => a + r.payment));

  /// A payment counts as made from its own date on.
  LoanStatus at(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final left = rows.where((r) => r.date.isAfter(today)).toList();
    return LoanStatus(
      remaining: rows.isEmpty ? loan.capital : (left.isEmpty ? 0 : left.first.capitalBefore),
      paidCount: rows.length - left.length,
      next: left.isEmpty ? null : left.first,
      left: left,
      end: rows.isEmpty ? null : rows.last.date,
    );
  }
}

/// Builds the amortization table: each month, interest and insurance are a share of the
/// remaining capital (rounded to the cent), the capital repaid is the rest of the payment,
/// and the last payment settles what is left.
LoanSchedule loanSchedule(Loan l) {
  final start = _parseDay(l.firstDate);
  if (start == null || l.capital <= 0 || l.payment <= 0 || l.count <= 0) {
    return LoanSchedule(l, const [], l.insuranceRate ?? 0, null);
  }
  String? warning;
  if (l.payment * l.count < l.capital - 0.005) {
    warning = 'La mensualité × le nombre d’échéances ne couvre pas le capital : vérifie les chiffres.';
  }
  var ins = l.insuranceRate ?? 0;
  if (l.insuranceRate == null) {
    final total = solveMonthlyRate(l.capital, l.payment, l.count) * 1200;
    ins = total - l.rate;
    if (ins < -0.01) {
      warning ??= 'Le taux d’intérêt est trop élevé pour cette mensualité : vérifie le taux ou la mensualité.';
    }
    if (ins < 0) ins = 0;
  }
  final payC = (l.payment * 100).round();
  var capC = (l.capital * 100).round();
  final rows = <LoanRow>[];
  for (var k = 0; k < l.count && capC > 0; k++) {
    final i = _roundCents(capC * l.rate / 1200);
    final a = _roundCents(capC * ins / 1200);
    var c = k == l.count - 1 ? capC : payC - i - a;
    if (c < 0) {
      c = 0;
      warning ??= 'La mensualité ne couvre pas les intérêts et l’assurance : vérifie les chiffres.';
    }
    if (c > capC) c = capC;
    rows.add(LoanRow(addMonths(start, k), capC / 100, c / 100, i / 100, a / 100));
    capC -= c;
  }
  return LoanSchedule(l, rows, ins, warning);
}

/// Converts the old « Reste emprunt » (amount at a start date, monthly payment, no rates)
/// into a [Loan] seen from [now]: remaining capital today, next payment on the next
/// monthly anniversary of the start date.
Loan? legacyLoan(String date, double montant, double mensualite, DateTime now) {
  final start = _parseDay(date);
  if (start == null || montant <= 0 || mensualite <= 0) return null;
  final today = DateTime(now.year, now.month, now.day);
  var k = 1;
  while (!addMonths(start, k).isAfter(today)) {
    k++;
  }
  final reste = max(0.0, montant - mensualite * (k - 1));
  if (reste <= 0) return null;
  return Loan(
    label: 'Prêt',
    capital: _cents(reste),
    firstDate: _iso(addMonths(start, k)),
    count: (reste / mensualite).ceil(),
    payment: mensualite,
  );
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

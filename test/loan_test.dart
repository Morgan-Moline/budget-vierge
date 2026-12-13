import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mon_budget/loan.dart';
import 'package:mon_budget/models.dart';

/// Tableau d'amortissement de la banque (décembre 2026) :
/// capital dû avant l'échéance, capital, intérêts, assurance.
const banque = [
  [776.01, 62.46, 3.07, 1.81],
  [713.55, 62.86, 2.82, 1.66],
  [650.69, 63.25, 2.58, 1.51],
  [587.44, 63.64, 2.33, 1.37],
  [523.80, 64.05, 2.07, 1.22],
  [459.75, 64.45, 1.82, 1.07],
  [395.30, 64.86, 1.56, 0.92],
  [330.44, 65.26, 1.31, 0.77],
  [265.18, 65.67, 1.05, 0.62],
  [199.51, 66.09, 0.79, 0.46],
  [133.42, 66.50, 0.53, 0.31],
  [66.92, 66.92, 0.26, 0.16],
];

final pret = Loan(label: 'Prêt', capital: 776.01, firstDate: '2027-01-13', count: 12, payment: 67.34, rate: 4.75);

void main() {
  test('le tableau calculé est identique à celui de la banque, au centime', () {
    final s = loanSchedule(pret);
    expect(s.rows.length, 12);
    for (var k = 0; k < 12; k++) {
      final r = s.rows[k];
      expect([r.capitalBefore, r.capital, r.interest, r.insurance], banque[k], reason: 'ligne ${k + 1}');
      expect(r.payment, 67.34);
      expect(r.date, DateTime(2027, k + 1, 13));
    }
    expect(s.totalCapital, 776.01);
    expect(s.totalInterest, 20.19);
    expect(s.totalInsurance, 11.88);
    expect(s.totalPaid, 808.08);
    expect(s.warning, isNull);
  });

  test('le capital restant baisse à chaque échéance', () {
    final s = loanSchedule(pret);
    expect(s.at(DateTime(2026, 12, 13)).remaining, 776.01);
    expect(s.at(DateTime(2026, 12, 13)).left.length, 12);
    expect(s.at(DateTime(2027, 1, 12)).remaining, 776.01);
    expect(s.at(DateTime(2027, 1, 13)).remaining, 713.55); // prélevée le jour même
    expect(s.at(DateTime(2027, 6, 20)).remaining, 395.30);
    expect(s.at(DateTime(2027, 6, 20)).next!.date, DateTime(2027, 7, 13));
    final fin = s.at(DateTime(2027, 12, 13));
    expect(fin.remaining, 0);
    expect(fin.finished, isTrue);
    expect(s.at(DateTime(2026, 12, 13)).leftInterest + s.at(DateTime(2026, 12, 13)).leftInsurance, closeTo(32.07, 1e-9));
  });

  test('l’ancien « Reste emprunt » devient un crédit, vu depuis aujourd’hui', () {
    final l = legacyLoan('2026-05-25', 1202.45, 67.34, DateTime(2026, 12, 13))!;
    expect(l.firstDate, '2026-12-25'); // prochain 25 du mois
    expect(l.capital, 798.41); // 1202,45 − 6 mensualités déjà passées
    expect(l.count, 12);
    expect(BudgetData.fromJson({}).loans, isEmpty);
    final d = BudgetData(loans: [pret]);
    final again = BudgetData.fromJson(jsonDecode(jsonEncode(d.toJson())) as Map<String, dynamic>);
    expect(again.loans.single.capital, 776.01);
    expect(again.toJson().containsKey('pret'), isFalse);
  });

  test('des chiffres incohérents donnent un avertissement', () {
    final s = loanSchedule(Loan(capital: 1000, firstDate: '2027-01-13', count: 12, payment: 50));
    expect(s.warning, isNotNull);
    final t = loanSchedule(Loan(capital: 776.01, firstDate: '2027-01-13', count: 12, payment: 67.34, rate: 12));
    expect(t.warning, isNotNull);
  });

  test('sans taux d’intérêt, intérêts et frais sont regroupés et le capital est bien remboursé', () {
    final s = loanSchedule(Loan(capital: 776.01, firstDate: '2027-01-13', count: 12, payment: 67.34));
    expect(s.rows.length, 12);
    expect(s.totalCapital, 776.01);
    expect(s.rows.every((r) => r.interest == 0), isTrue);
    expect(s.totalInsurance, closeTo(32.07, 0.02));
  });
}

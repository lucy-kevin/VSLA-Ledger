import 'package:vsla_ledger/core/ledger/ledger_rule_broken.dart';
import 'package:vsla_ledger/core/ledger/loan_status.dart';
import 'package:vsla_ledger/core/models/balance.dart';
import 'package:vsla_ledger/core/models/entry_type.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';

/// Adds up a member's (or a whole group's) entries into the figures the
/// screens show.
///
/// This is the only place balances are worked out. They are never stored, so
/// they can never drift out of step with the records, and loan charges (see
/// [loanStatuses]) are always counted the same way here as in the forms.
///
/// An entry counts unless it is a correction, or a correction cancels it.
///
/// [shareLimit] is the most shares one member may buy at one meeting. Null
/// means the group has no limit.
Balance computeBalance(
  List<LedgerEntry> entries, {
  DateTime? today,
  int? shareLimit = defaultMaxSharesPerMeeting,
}) {
  final counting = entriesThatCount(entries);

  int total(EntryType type) => counting
      .where((entry) => entry.type == type)
      .fold(0, (sum, entry) => sum + entry.amountUgx);

  int settlements(SettlementOutcome outcome) => counting
      .where(
        (entry) =>
            entry.type == EntryType.overpaymentSettled &&
            entry.outcome == outcome,
      )
      .fold(0, (sum, entry) => sum + entry.amountUgx);

  final loans = loanStatuses(entries, today: today);
  final loanIds = {for (final status in loans) status.loan.id};

  return Balance(
    // An overpayment moved into savings counts as savings.
    savingsUgx:
        total(EntryType.contribution) +
        settlements(SettlementOutcome.carryToSavings),
    sharesCount: counting
        .where((entry) => entry.type == EntryType.contribution)
        .fold(0, (sum, entry) => sum + (entry.shares ?? 0)),
    loansOutstandingUgx: loans.fold(0, (sum, s) => sum + s.owedUgx),
    chargesOwedUgx: loans.fold(0, (sum, s) => sum + s.chargesOwedUgx),
    socialFundUgx: total(EntryType.socialFund),
    finesUgx: total(EntryType.fine),
    // Possible when two offline phones disagree: one cancels a loan while
    // the other records a repayment on it. The money was paid, so say so
    // instead of hiding it.
    repaymentsWithoutLoanUgx: counting
        .where(
          (entry) =>
              entry.type == EntryType.repayment &&
              !loanIds.contains(entry.loanId),
        )
        .fold(0, (sum, entry) => sum + entry.amountUgx),
    overpaidUgx: loans.fold(0, (sum, s) => sum + s.overpaidUgx),
    creditUgx: settlements(SettlementOutcome.keepAsCredit),
    refundedUgx: settlements(SettlementOutcome.refund),
    sharesOverLimit: shareLimit == null
        ? 0
        : _sharesOverLimit(counting, shareLimit),
  );
}

/// How many shares, over all members and meetings, go beyond [limit]. Each
/// member is counted separately for each meeting day.
int _sharesOverLimit(List<LedgerEntry> counting, int limit) {
  final boughtPerMeeting = <(String, DateTime), int>{};
  for (final entry in counting) {
    if (entry.type != EntryType.contribution || entry.shares == null) continue;
    final key = (entry.memberId, entry.meetingDay);
    boughtPerMeeting[key] = (boughtPerMeeting[key] ?? 0) + entry.shares!;
  }
  return [
    for (final bought in boughtPerMeeting.values)
      if (bought > limit) bought - limit,
  ].fold(0, (sum, extra) => sum + extra);
}

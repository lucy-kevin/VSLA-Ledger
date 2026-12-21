import 'package:freezed_annotation/freezed_annotation.dart';

part 'balance.freezed.dart';

/// Money totals for a member or a whole group, worked out from the ledger.
///
/// Balances are never stored. They are always added up from the entries
/// (see `computeBalance`), so they can never drift out of step with the
/// records.
@freezed
class Balance with _$Balance {
  const factory Balance({
    /// Total savings, in whole Uganda shillings.
    required int savingsUgx,

    /// Everything still owed on loans: money lent that is not paid back, plus
    /// service charges that are not paid yet.
    required int loansOutstandingUgx,

    /// How many shares were bought (groups that save in shares).
    @Default(0) int sharesCount,

    /// The part of [loansOutstandingUgx] that is service charge.
    @Default(0) int chargesOwedUgx,

    /// Paid into the social fund. Not part of the savings.
    @Default(0) int socialFundUgx,

    /// Fines paid. Not part of the savings.
    @Default(0) int finesUgx,

    /// Repayments whose loan has been cancelled (see `computeBalance`). Above
    /// zero means the history needs a look.
    @Default(0) int repaymentsWithoutLoanUgx,

    /// Paid on loans beyond what was owed. The treasurer decides what to do.
    @Default(0) int overpaidUgx,

    /// Shares bought at one meeting above the group's limit, added up.
    @Default(0) int sharesOverLimit,

    /// Overpayments the member keeps as credit (the treasurer chose this).
    @Default(0) int creditUgx,

    /// Overpayments given back to the member (recorded only, not paid here).
    @Default(0) int refundedUgx,
  }) = _Balance;
}

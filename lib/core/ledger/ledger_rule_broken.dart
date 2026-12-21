/// The reasons the app refuses to record an entry.
///
/// Each one maps to a message in the ARB files, so screens can explain the
/// problem to the treasurer in their own language.
enum LedgerRule {
  /// Amounts must be at least 1 shilling.
  amountMustBePositive,

  /// The entry to correct, or the loan to repay, does not exist.
  entryNotFound,

  /// A repayment must point at a loan entry for the same member.
  notALoanOfThisMember,

  /// A cancelled loan cannot be repaid.
  loanIsCancelled,

  /// A repayment cannot be more than what is still owed on the loan.
  repaymentMoreThanOwed,

  /// The entry has already been cancelled.
  alreadyCancelled,

  /// A correction cannot itself be cancelled. Record the right entry again
  /// instead.
  cannotCancelACorrection,

  /// A loan with repayments cannot be cancelled. Cancel the repayments first.
  loanHasRepayments,

  /// The meeting day is after today.
  meetingDateInFuture,

  /// The meeting day is before the day the group was made.
  meetingDateBeforeGroup,

  /// A repayment cannot be dated before the loan it pays back.
  repaymentBeforeLoan,

  /// The group saves in shares, so the number of shares is needed.
  sharesRequired,

  /// The group has no share price, so savings are an amount, not shares.
  groupHasNoShares,

  /// More shares than the group allows at one meeting.
  tooManyShares,

  /// Nothing has been overpaid on this loan, so there is nothing to settle.
  nothingOverpaid,

  /// The amount is more than what is still overpaid on this loan.
  settleMoreThanOverpaid,
}

/// The share limit that new groups start with. Each group can choose its own
/// (or no limit) when it is made.
const defaultMaxSharesPerMeeting = 5;

/// Thrown when a write would break one of the [LedgerRule]s. Nothing is
/// saved when this is thrown.
class LedgerRuleBroken implements Exception {
  const LedgerRuleBroken(this.rule);

  final LedgerRule rule;

  @override
  String toString() => 'LedgerRuleBroken: ${rule.name}';
}

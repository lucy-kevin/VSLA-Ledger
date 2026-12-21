/// What kind of money event a ledger entry records.
///
/// The names are stored in the database and sent to the server, so renaming
/// a value is a schema change, not a refactor.
enum EntryType {
  /// A member saved money with the group.
  contribution,

  /// The group lent money to a member.
  loan,

  /// A member paid back part or all of a loan.
  repayment,

  /// Fixes a mistake in an earlier entry. The earlier entry is never edited.
  correction,

  /// A member paid into the group's social fund (help for members in need).
  /// Kept apart from savings: it is not part of the share-out.
  socialFund,

  /// A member paid a fine (for example for coming late to a meeting).
  fine,

  /// The treasurer settled money a member paid beyond what was owed on a
  /// loan. What happened to it is in the entry's outcome.
  overpaymentSettled,
}

/// What the treasurer decided to do with an overpayment. Only the record
/// changes: the app never pays anyone.
enum SettlementOutcome {
  /// The money was given back to the member (recorded, not paid by the app).
  refund,

  /// The member keeps it as credit.
  keepAsCredit,

  /// It was moved into the member's savings.
  carryToSavings,
}

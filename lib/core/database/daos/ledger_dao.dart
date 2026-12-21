import 'package:drift/drift.dart';
import 'package:vsla_ledger/core/database/app_database.dart';
import 'package:vsla_ledger/core/database/tables.dart';
import 'package:vsla_ledger/core/ledger/balance_calculator.dart';
import 'package:vsla_ledger/core/ledger/ledger_rule_broken.dart';
import 'package:vsla_ledger/core/models/balance.dart';
import 'package:vsla_ledger/core/models/entry_line.dart';
import 'package:vsla_ledger/core/models/entry_type.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';

part 'ledger_dao.g.dart';

/// Reads and appends ledger entries.
///
/// There is deliberately no update or delete method here. Mistakes are fixed
/// by appending a correction entry that cancels the wrong one.
@DriftAccessor(tables: [LedgerEntries, Outbox, Groups])
class LedgerDao extends DatabaseAccessor<AppDatabase> with _$LedgerDaoMixin {
  LedgerDao(super.attachedDatabase);

  /// An entry that arrives twice (from the server or another phone) is
  /// stored once.
  ///
  /// This is not INSERT OR IGNORE on purpose: that also silently skips rows
  /// that break a rule, such as an amount of zero, and the entry would be
  /// lost without any error. Here only a duplicate id is skipped.
  Future<void> insertEntry(LedgerEntry entry) => into(ledgerEntries).insert(
    entry.toInsertable(),
    onConflict: DoNothing(target: [ledgerEntries.id]),
  );

  Future<LedgerEntry?> getEntry(String id) => (select(
    ledgerEntries,
  )..where((e) => e.id.equals(id))).getSingleOrNull();

  /// Whether any correction points at this entry.
  Future<bool> isCancelled(String entryId) async {
    final correction =
        await (select(ledgerEntries)
              ..where(
                (e) =>
                    e.type.equalsValue(EntryType.correction) &
                    e.correctsEntryId.equals(entryId),
              )
              ..limit(1))
            .getSingleOrNull();
    return correction != null;
  }

  /// All of a member's entries, including corrections.
  Future<List<LedgerEntry>> getEntriesForMember(String memberId) => (select(
    ledgerEntries,
  )..where((e) => e.memberId.equals(memberId))).get();

  /// Every entry for a member, newest first, including corrections and the
  /// entries they cancel, so the history reads like the paper ledger.
  Stream<List<LedgerEntry>> watchEntriesForMember(String memberId) =>
      (select(ledgerEntries)
            ..where((e) => e.memberId.equals(memberId))
            ..orderBy([(e) => OrderingTerm.desc(e.createdAt)]))
          .watch();

  /// A member's history for the screen: each entry, whether it has been
  /// cancelled, and whether it is still waiting to sync.
  ///
  /// One query watches both the ledger and the outbox, so a line flips from
  /// "Saved on phone" to "Synced" on its own when the sync finishes.
  Stream<List<EntryLine>> watchHistoryForMember(String memberId) {
    final corrections = alias(ledgerEntries, 'corrections');
    final isCancelled = existsQuery(
      select(corrections)..where(
        (c) =>
            c.type.equalsValue(EntryType.correction) &
            c.correctsEntryId.equalsExp(ledgerEntries.id),
      ),
    );
    final isWaitingToSync = existsQuery(
      select(outbox)..where((o) => o.entityId.equalsExp(ledgerEntries.id)),
    );

    final query =
        select(ledgerEntries).addColumns([isCancelled, isWaitingToSync])
          ..where(ledgerEntries.memberId.equals(memberId))
          ..orderBy([OrderingTerm.desc(ledgerEntries.createdAt)]);

    return query.watch().map(
      (rows) => [
        for (final row in rows)
          EntryLine(
            entry: row.readTable(ledgerEntries),
            isCancelled: row.read(isCancelled)!,
            isWaitingToSync: row.read(isWaitingToSync)!,
          ),
      ],
    );
  }

  /// A group's entries, including corrections.
  Stream<List<LedgerEntry>> watchEntriesForGroup(String groupId) =>
      (select(ledgerEntries)..where((e) => e.groupId.equals(groupId))).watch();

  /// The member's totals. Worked out in Dart from the entries (see
  /// [computeBalance]), so the screens and the forms share one set of rules.
  /// The member's totals. Worked out in Dart from the entries (see
  /// [computeBalance]), with the group's own share limit.
  Stream<Balance> watchMemberBalance(String memberId) =>
      (select(
        ledgerEntries,
      )..where((e) => e.memberId.equals(memberId))).watch().asyncMap((
        entries,
      ) async {
        final groupId = entries.isEmpty ? null : entries.first.groupId;
        return computeBalance(
          entries,
          shareLimit: await _shareLimitOf(groupId),
        );
      });

  Stream<Balance> watchGroupBalance(String groupId) =>
      watchEntriesForGroup(groupId).asyncMap(
        (entries) async => computeBalance(
          entries,
          shareLimit: await _shareLimitOf(groupId),
        ),
      );

  /// The group's share limit, or the default when the group is not on this
  /// phone yet. Null means the group has no limit.
  Future<int?> _shareLimitOf(String? groupId) async {
    if (groupId == null) return defaultMaxSharesPerMeeting;
    final group = await (select(
      groups,
    )..where((g) => g.id.equals(groupId))).getSingleOrNull();
    return group == null
        ? defaultMaxSharesPerMeeting
        : group.maxSharesPerMeeting;
  }
}

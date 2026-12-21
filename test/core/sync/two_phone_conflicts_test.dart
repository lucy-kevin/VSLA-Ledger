import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vsla_ledger/core/database/app_database.dart';
import 'package:vsla_ledger/core/groups/group_repository.dart';
import 'package:vsla_ledger/core/ledger/balance_calculator.dart';
import 'package:vsla_ledger/core/ledger/ledger_repository.dart';
import 'package:vsla_ledger/core/models/group.dart';
import 'package:vsla_ledger/core/models/member.dart';
import 'package:vsla_ledger/core/sync/sync_service.dart';
import 'package:vsla_ledger/remote/fake_remote.dart';

import '../../helpers/test_database.dart';

/// Two treasurers, offline, record conflicting things; then both sync.
/// Each case checks what the phones show after they sync. Conflicts are
/// flagged for the treasurer; nothing paid is deleted or hidden.
void main() {
  late FakeLedgerRemote server;
  late AppDatabase a;
  late AppDatabase b;
  late LedgerRepository ledgerA;
  late LedgerRepository ledgerB;
  late SyncService syncA;
  late SyncService syncB;
  late Group group;
  late Member sarah;
  var n = 0;

  setUp(() async {
    server = FakeLedgerRemote();
    a = newTestDatabase();
    b = newTestDatabase();
    ledgerA = LedgerRepository(
      db: a,
      deviceId: 'phone-a',
      newId: () => 'a-${n++}',
    );
    ledgerB = LedgerRepository(
      db: b,
      deviceId: 'phone-b',
      newId: () => 'b-${n++}',
    );
    syncA = SyncService(db: a, remote: server);
    syncB = SyncService(db: b, remote: server);

    // Made 90 days ago, on phone A, and synced to the server.
    final people = GroupRepository(
      db: a,
      now: () => DateTime.now().subtract(const Duration(days: 90)),
    );
    group = await people.createGroup('Tukolere Wamu', monthlyChargePercent: 10);
    sarah = await people.addMember(groupId: group.id, name: 'Sarah');
    await syncA.run();
    // Phone B joins the group the way joining by code does.
    await b.groupDao.insertGroup(group);
    await syncB.run();
  });

  tearDown(() async {
    await a.close();
    await b.close();
  });

  test(
    'two phones repay the same loan: both repayments are accepted',
    () async {
      final loan = await ledgerA.issueLoan(
        groupId: group.id,
        memberId: sarah.id,
        amountUgx: 100000,
      );
      await syncA.run();
      await syncB.run();

      // Both are offline. Each sees 100,000 owed and takes 60,000.
      server.offline = true;
      await ledgerA.recordRepayment(
        groupId: group.id,
        memberId: sarah.id,
        loanId: loan.id,
        amountUgx: 60000,
      );
      await ledgerB.recordRepayment(
        groupId: group.id,
        memberId: sarah.id,
        loanId: loan.id,
        amountUgx: 60000,
      );
      server.offline = false;
      await syncA.run();
      await syncB.run();
      await syncA.run();

      final onA = computeBalance(
        await a.ledgerDao.getEntriesForMember(sarah.id),
      );
      final onB = computeBalance(
        await b.ledgerDao.getEntriesForMember(sarah.id),
      );
      final repaid = (await a.ledgerDao.getEntriesForMember(sarah.id))
          .where((e) => e.type.name == 'repayment')
          .fold(0, (sum, e) => sum + e.amountUgx);
      debugPrint(
        'REPAY x2: loan 100,000, repaid $repaid, '
        'phone A owes ${onA.loansOutstandingUgx}, '
        'phone B owes ${onB.loansOutstandingUgx}.',
      );
      // Both phones agree, and the extra 20,000 is flagged for the treasurer.
      expect(onA.loansOutstandingUgx, onB.loansOutstandingUgx);
      expect(onA.overpaidUgx, 20000);
      expect(onB.overpaidUgx, 20000);
    },
  );

  test('one phone cancels a loan, the other repays it', () async {
    final loan = await ledgerA.issueLoan(
      groupId: group.id,
      memberId: sarah.id,
      amountUgx: 100000,
    );
    await syncA.run();
    await syncB.run();

    server.offline = true;
    await ledgerA.cancelEntry(loan.id);
    await ledgerB.recordRepayment(
      groupId: group.id,
      memberId: sarah.id,
      loanId: loan.id,
      amountUgx: 30000,
    );
    server.offline = false;
    await syncA.run();
    await syncB.run();
    await syncA.run();

    final onA = computeBalance(
      await a.ledgerDao.getEntriesForMember(sarah.id),
    );
    debugPrint(
      'CANCEL + REPAY: owes ${onA.loansOutstandingUgx}, '
      'repayment with no loan ${onA.repaymentsWithoutLoanUgx}.',
    );
    expect(onA.repaymentsWithoutLoanUgx, 30000);
  });

  test('both phones cancel the same entry', () async {
    final entry = await ledgerA.recordContribution(
      groupId: group.id,
      memberId: sarah.id,
      amountUgx: 5000,
    );
    await syncA.run();
    await syncB.run();

    server.offline = true;
    await ledgerA.cancelEntry(entry.id);
    await ledgerB.cancelEntry(entry.id);
    server.offline = false;
    await syncA.run();
    await syncB.run();
    await syncA.run();

    final onA = computeBalance(
      await a.ledgerDao.getEntriesForMember(sarah.id),
    );
    debugPrint('CANCEL x2: savings ${onA.savingsUgx}.');
    expect(onA.savingsUgx, 0);
  });

  test('both phones buy 5 shares at the same meeting', () async {
    final shareGroup = await GroupRepository(db: a).createGroup(
      'Shares group',
      sharePriceUgx: 2000,
    );
    final shareMember = await GroupRepository(db: a).addMember(
      groupId: shareGroup.id,
      name: 'Peter',
    );
    await syncA.run();
    await b.groupDao.insertGroup(shareGroup);
    await syncB.run();

    server.offline = true;
    await ledgerA.recordContribution(
      groupId: shareGroup.id,
      memberId: shareMember.id,
      shares: 5,
    );
    await ledgerB.recordContribution(
      groupId: shareGroup.id,
      memberId: shareMember.id,
      shares: 5,
    );
    server.offline = false;
    await syncA.run();
    await syncB.run();
    await syncA.run();

    final onA = computeBalance(
      await a.ledgerDao.getEntriesForMember(shareMember.id),
    );
    debugPrint(
      'SHARES x2: ${onA.sharesCount} shares at one meeting (limit 5).',
    );
    expect(onA.sharesCount, 10);
    // Five shares over the limit of 5, flagged for the treasurer.
    expect(onA.sharesOverLimit, 5);
  });
}

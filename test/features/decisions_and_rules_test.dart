import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vsla_ledger/core/groups/group_repository.dart';
import 'package:vsla_ledger/core/ledger/ledger_repository.dart';
import 'package:vsla_ledger/core/models/entry_type.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';

import '../helpers/test_app.dart';

/// The treasurer's needs-a-decision list and the group's rules screen.
void main() {
  late TestApp app;

  setUp(() => app = TestApp());

  Future<void> tapText(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        300,
        scrollable: find.byType(Scrollable).first,
      );
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pump();
    await tester.tap(find.text(text).last);
    await app.settle(tester);
  }

  /// A group with Sarah, made 90 days ago. Share price optional.
  Future<void> seedGroup(WidgetTester tester, {int? sharePrice}) async {
    await tester.runAsync(() async {
      final people = GroupRepository(
        db: app.db,
        now: () => DateTime.now().subtract(const Duration(days: 90)),
      );
      final group = await people.createGroup(
        'Tukolere Wamu',
        monthlyChargePercent: 10,
        sharePriceUgx: sharePrice,
      );
      await people.addMember(groupId: group.id, name: 'Sarah');
    });
  }

  testWidgets('an overpaid loan is listed for the treasurer', (tester) async {
    await seedGroup(tester);
    await tester.runAsync(() async {
      final group = (await app.db.groupDao.getAllGroups()).single;
      final sarah =
          (await app.db.memberDao.watchMembersOfGroup(group.id).first).single;
      final ledger = LedgerRepository(db: app.db, deviceId: 'phone-a');
      final loan = await ledger.issueLoan(
        groupId: group.id,
        memberId: sarah.id,
        amountUgx: 100000,
      );
      await ledger.recordRepayment(
        groupId: group.id,
        memberId: sarah.id,
        loanId: loan.id,
        amountUgx: 60000,
      );
      // The second 60,000 came from another phone while both were offline,
      // so it is written straight in, the way a sync would bring it.
      await app.db.ledgerDao.insertEntry(
        LedgerEntry(
          id: 'from-phone-b',
          groupId: group.id,
          memberId: sarah.id,
          type: EntryType.repayment,
          amountUgx: 60000,
          createdAt: DateTime.now(),
          deviceId: 'phone-b',
          loanId: loan.id,
        ),
      );
    });

    await app.start(tester);
    await tapText(tester, 'Tukolere Wamu');

    expect(find.text('Needs a decision'), findsOneWidget);
    expect(
      find.textContaining('Sarah paid UGX 20,000 more than was owed'),
      findsOneWidget,
    );
    await app.stop(tester);
  });

  testWidgets('with nothing to settle, the list says so', (tester) async {
    await seedGroup(tester);
    await app.start(tester);
    await tapText(tester, 'Tukolere Wamu');

    expect(find.text('Nothing needs a decision.'), findsOneWidget);
    await app.stop(tester);
  });

  testWidgets('the rules screen shows what the group was made with', (
    tester,
  ) async {
    await seedGroup(tester);
    await app.start(tester);
    await tapText(tester, 'Tukolere Wamu');
    await tester.tap(find.byTooltip('Group rules'));
    await app.settle(tester);

    expect(
      find.text('10% each month on what is not yet paid back'),
      findsOneWidget,
    );
    expect(find.text('Any amount'), findsOneWidget);
    // No share price, so no share limit line.
    expect(find.text('Most shares at one meeting'), findsNothing);
    await app.stop(tester);
  });

  testWidgets('a share group shows its price and the share limit', (
    tester,
  ) async {
    await seedGroup(tester, sharePrice: 2000);
    await app.start(tester);
    await tapText(tester, 'Tukolere Wamu');
    await tester.tap(find.byTooltip('Group rules'));
    await app.settle(tester);

    expect(find.text('Shares at UGX 2,000 each'), findsOneWidget);
    expect(find.text('5 shares'), findsOneWidget);
    await app.stop(tester);
  });

  testWidgets('the treasurer settles an overpayment from the list', (
    tester,
  ) async {
    await seedGroup(tester);
    await tester.runAsync(() async {
      final group = (await app.db.groupDao.getAllGroups()).single;
      final sarah =
          (await app.db.memberDao.watchMembersOfGroup(group.id).first).single;
      final ledger = LedgerRepository(db: app.db, deviceId: 'phone-a');
      final loan = await ledger.issueLoan(
        groupId: group.id,
        memberId: sarah.id,
        amountUgx: 100000,
      );
      await ledger.recordRepayment(
        groupId: group.id,
        memberId: sarah.id,
        loanId: loan.id,
        amountUgx: 100000,
      );
      await app.db.ledgerDao.insertEntry(
        LedgerEntry(
          id: 'from-phone-b',
          groupId: group.id,
          memberId: sarah.id,
          type: EntryType.repayment,
          amountUgx: 20000,
          createdAt: DateTime.now(),
          deviceId: 'phone-b',
          loanId: loan.id,
        ),
      );
    });
    await app.start(tester);
    await tapText(tester, 'Tukolere Wamu');

    await tapText(tester, 'Decide');
    await tapText(tester, 'Give it back');
    expect(
      find.text(
        'This only records that the money was given back. '
        'The app does not pay anyone.',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Record decision');

    expect(find.text('Nothing needs a decision.'), findsOneWidget);
    await app.stop(tester);
  });
}

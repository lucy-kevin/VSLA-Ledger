import 'package:flutter_test/flutter_test.dart';
import 'package:vsla_ledger/core/database/app_database.dart';
import 'package:vsla_ledger/core/groups/group_repository.dart';
import 'package:vsla_ledger/core/ledger/ledger_repository.dart';
import 'package:vsla_ledger/core/ledger/ledger_rule_broken.dart';
import 'package:vsla_ledger/core/models/balance.dart';
import 'package:vsla_ledger/core/models/entry_type.dart';
import 'package:vsla_ledger/core/models/group.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';

import '../../helpers/test_database.dart';

Matcher breaks(LedgerRule rule) => throwsA(
  isA<LedgerRuleBroken>().having((error) => error.rule, 'rule', rule),
);

void main() {
  late AppDatabase db;
  late LedgerRepository ledger;
  late GroupRepository people;
  var nextId = 0;

  setUp(() {
    db = newTestDatabase();
    nextId = 0;
    ledger = LedgerRepository(
      db: db,
      deviceId: 'phone-a',
      now: () => DateTime.utc(2026, 10, 19, 12),
      newId: () => 'entry-${nextId++}',
    );
    people = GroupRepository(
      db: db,
      now: () => DateTime.utc(2026, 8, 1, 9),
    );
  });
  tearDown(() => db.close());

  Future<Group> groupWith({int? sharePrice, int? limit = 5}) =>
      people.createGroup(
        'Tukolere Wamu',
        sharePriceUgx: sharePrice,
        maxSharesPerMeeting: limit,
      );

  Future<String> addSarah(Group group) async =>
      (await people.addMember(groupId: group.id, name: 'Sarah')).id;

  Future<Balance> balanceOf(String memberId) =>
      db.ledgerDao.watchMemberBalance(memberId).first;

  group('each group has its own share limit', () {
    test('a group with no limit accepts 12 shares', () async {
      final group = await groupWith(sharePrice: 2000, limit: null);
      final sarah = await addSarah(group);

      final entry = await ledger.recordContribution(
        groupId: group.id,
        memberId: sarah,
        shares: 12,
      );

      expect(entry.shares, 12);
      expect((await balanceOf(sarah)).sharesOverLimit, 0);
    });

    test('a group with a limit of 10 refuses 11', () async {
      final group = await groupWith(sharePrice: 2000, limit: 10);
      final sarah = await addSarah(group);

      await expectLater(
        ledger.recordContribution(
          groupId: group.id,
          memberId: sarah,
          shares: 11,
        ),
        breaks(LedgerRule.tooManyShares),
      );
      await ledger.recordContribution(
        groupId: group.id,
        memberId: sarah,
        shares: 10,
      );
    });

    test('the default limit is 5, as before', () async {
      final group = await groupWith(sharePrice: 2000);
      final sarah = await addSarah(group);

      await expectLater(
        ledger.recordContribution(
          groupId: group.id,
          memberId: sarah,
          shares: 6,
        ),
        breaks(LedgerRule.tooManyShares),
      );
    });

    test('a limit below 1 is refused when the group is made', () async {
      await expectLater(
        groupWith(sharePrice: 2000, limit: 0),
        throwsArgumentError,
      );
    });

    test('the balance flags shares over the group limit only', () async {
      final group = await groupWith(sharePrice: 2000, limit: 10);
      final sarah = await addSarah(group);
      await ledger.recordContribution(
        groupId: group.id,
        memberId: sarah,
        shares: 10,
      );

      expect((await balanceOf(sarah)).sharesOverLimit, 0);
    });
  });

  group('settling an overpayment', () {
    Future<(Group, String, LedgerEntry)> loanPaidOver() async {
      final group = await groupWith();
      final sarah = await addSarah(group);
      final loan = await ledger.issueLoan(
        groupId: group.id,
        memberId: sarah,
        amountUgx: 100000,
      );
      await ledger.recordRepayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 100000,
      );
      // A second 20,000 from another phone, written straight in.
      await db.ledgerDao.insertEntry(
        LedgerEntry(
          id: 'from-phone-b',
          groupId: group.id,
          memberId: sarah,
          type: EntryType.repayment,
          amountUgx: 20000,
          createdAt: DateTime.utc(2026, 10, 19, 12),
          deviceId: 'phone-b',
          loanId: loan.id,
        ),
      );
      return (group, sarah, loan);
    }

    test('money paid over is shown until it is settled', () async {
      final (_, sarah, _) = await loanPaidOver();

      expect((await balanceOf(sarah)).overpaidUgx, 20000);
    });

    test('keeping it as credit clears the warning and shows credit', () async {
      final (group, sarah, loan) = await loanPaidOver();

      await ledger.settleOverpayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 20000,
        outcome: SettlementOutcome.keepAsCredit,
      );

      final balance = await balanceOf(sarah);
      expect(balance.overpaidUgx, 0);
      expect(balance.creditUgx, 20000);
      expect(balance.savingsUgx, 0);
    });

    test('moving it to savings counts as savings', () async {
      final (group, sarah, loan) = await loanPaidOver();

      await ledger.settleOverpayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 20000,
        outcome: SettlementOutcome.carryToSavings,
      );

      final balance = await balanceOf(sarah);
      expect(balance.overpaidUgx, 0);
      expect(balance.savingsUgx, 20000);
    });

    test('a refund is recorded and does not count as savings', () async {
      final (group, sarah, loan) = await loanPaidOver();

      await ledger.settleOverpayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 20000,
        outcome: SettlementOutcome.refund,
      );

      final balance = await balanceOf(sarah);
      expect(balance.overpaidUgx, 0);
      expect(balance.refundedUgx, 20000);
      expect(balance.savingsUgx, 0);
    });

    test('part can be settled, and the rest stays flagged', () async {
      final (group, sarah, loan) = await loanPaidOver();

      await ledger.settleOverpayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 5000,
        outcome: SettlementOutcome.refund,
      );

      expect((await balanceOf(sarah)).overpaidUgx, 15000);
    });

    test('more than the overpayment is refused', () async {
      final (group, sarah, loan) = await loanPaidOver();

      await expectLater(
        ledger.settleOverpayment(
          groupId: group.id,
          memberId: sarah,
          loanId: loan.id,
          amountUgx: 20001,
          outcome: SettlementOutcome.refund,
        ),
        breaks(LedgerRule.settleMoreThanOverpaid),
      );
    });

    test('a loan with nothing paid over cannot be settled', () async {
      final group = await groupWith();
      final sarah = await addSarah(group);
      final loan = await ledger.issueLoan(
        groupId: group.id,
        memberId: sarah,
        amountUgx: 100000,
      );

      await expectLater(
        ledger.settleOverpayment(
          groupId: group.id,
          memberId: sarah,
          loanId: loan.id,
          amountUgx: 1000,
          outcome: SettlementOutcome.refund,
        ),
        breaks(LedgerRule.nothingOverpaid),
      );
    });

    test('a decision that was a mistake can be cancelled', () async {
      final (group, sarah, loan) = await loanPaidOver();
      final decision = await ledger.settleOverpayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 20000,
        outcome: SettlementOutcome.keepAsCredit,
      );

      await ledger.cancelEntry(decision.id);

      final balance = await balanceOf(sarah);
      expect(balance.overpaidUgx, 20000);
      expect(balance.creditUgx, 0);
    });

    test('the decision is queued for sync with its outcome', () async {
      final (group, sarah, loan) = await loanPaidOver();

      final decision = await ledger.settleOverpayment(
        groupId: group.id,
        memberId: sarah,
        loanId: loan.id,
        amountUgx: 20000,
        outcome: SettlementOutcome.refund,
      );

      expect(
        (await db.ledgerDao.getEntry(decision.id))!.outcome,
        SettlementOutcome.refund,
      );
      expect(await db.outboxDao.nextBatch(limit: 50), isNotEmpty);
    });
  });
}

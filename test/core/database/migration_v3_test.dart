import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vsla_ledger/core/database/app_database.dart';
import 'package:vsla_ledger/core/models/entry_type.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';

import '../../drift/app_database/generated/schema.dart';

/// Version 3 adds a share limit to each group, and the outcome of an
/// overpayment. Groups made before it had a limit of 5, and keep it.
void main() {
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test(
    'a version 2 database keeps its groups and gets the limit of 5',
    () async {
      final oldPhone = await verifier.schemaAt(2);
      oldPhone.rawDatabase
        ..execute('''
        CREATE TRIGGER ledger_entries_no_update
        BEFORE UPDATE ON ledger_entries
        BEGIN SELECT RAISE(ABORT, 'append-only'); END;
      ''')
        ..execute('''
        CREATE TRIGGER ledger_entries_no_delete
        BEFORE DELETE ON ledger_entries
        BEGIN SELECT RAISE(ABORT, 'append-only'); END;
      ''')
        ..execute('''
        INSERT INTO groups (id, name, join_code, created_at, updated_at,
                            monthly_charge_percent, share_price_ugx)
        VALUES ('g1', 'Tukolere Wamu', 'TKW482',
                '2026-10-01T09:00:00.000Z', '2026-10-01T09:00:00.000Z',
                10, 2000)
      ''');

      final db = AppDatabase(oldPhone.newConnection());
      await verifier.migrateAndValidate(db, 3);

      final group = (await db.groupDao.getAllGroups()).single;
      expect(group.name, 'Tukolere Wamu');
      expect(group.monthlyChargePercent, 10);
      expect(group.sharePriceUgx, 2000);
      expect(group.maxSharesPerMeeting, 5);

      await db.close();
    },
  );

  test('a settled overpayment is stored with its outcome', () async {
    final oldPhone = await verifier.schemaAt(2);
    final db = AppDatabase(oldPhone.newConnection());
    await verifier.migrateAndValidate(db, 3);

    await db.ledgerDao.insertEntry(
      LedgerEntry(
        id: 'settle-1',
        groupId: 'g1',
        memberId: 'm1',
        type: EntryType.overpaymentSettled,
        amountUgx: 20000,
        createdAt: DateTime.utc(2026, 10, 23),
        deviceId: 'phone-a',
        loanId: 'loan-1',
        outcome: SettlementOutcome.refund,
      ),
    );

    final stored = (await db.ledgerDao.getEntriesForMember('m1')).single;
    expect(stored.outcome, SettlementOutcome.refund);
    expect(stored.type, EntryType.overpaymentSettled);

    await db.close();
  });

  test('after upgrading, the ledger still refuses UPDATE and DELETE', () async {
    final oldPhone = await verifier.schemaAt(2);
    oldPhone.rawDatabase
      ..execute('''
        CREATE TRIGGER ledger_entries_no_update
        BEFORE UPDATE ON ledger_entries
        BEGIN SELECT RAISE(ABORT, 'append-only'); END;
      ''')
      ..execute('''
        CREATE TRIGGER ledger_entries_no_delete
        BEFORE DELETE ON ledger_entries
        BEGIN SELECT RAISE(ABORT, 'append-only'); END;
      ''')
      ..execute('''
        INSERT INTO ledger_entries
          (id, group_id, member_id, type, amount_ugx, created_at, device_id)
        VALUES ('e1', 'g1', 'm1', 'contribution', 5000,
                '2026-10-08T09:00:00.000Z', 'phone-a')
      ''');
    final db = AppDatabase(oldPhone.newConnection());
    await verifier.migrateAndValidate(db, 3);

    await expectLater(
      db.customStatement('UPDATE ledger_entries SET amount_ugx = 1'),
      throwsA(anything),
    );
    await expectLater(
      db.customStatement('DELETE FROM ledger_entries'),
      throwsA(anything),
    );

    await db.close();
  });
}

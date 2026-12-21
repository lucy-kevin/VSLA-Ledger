import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vsla_ledger/core/ledger/balance_calculator.dart';
import 'package:vsla_ledger/core/ledger/loan_status.dart';
import 'package:vsla_ledger/core/models/group.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';
import 'package:vsla_ledger/core/models/member.dart';
import 'package:vsla_ledger/features/groups/settle_overpayment_sheet.dart';
import 'package:vsla_ledger/l10n/app_localizations.dart';

/// The treasurer's to-do list: every member whose records need a decision.
///
/// An overpayment has a button that opens the settle sheet. Shares above the
/// limit are only listed: they are settled with the member outside the app.
class NeedsDecisionCard extends StatelessWidget {
  const NeedsDecisionCard({
    required this.group,
    required this.members,
    required this.entries,
    super.key,
  });

  final Group group;
  final List<Member> members;
  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    final rows = <Widget>[];
    for (final member in members) {
      final memberEntries = [
        for (final entry in entries)
          if (entry.memberId == member.id) entry,
      ];
      final balance = computeBalance(
        memberEntries,
        shareLimit: group.maxSharesPerMeeting,
      );
      for (final status in loanStatuses(memberEntries)) {
        if (status.overpaidUgx == 0) continue;
        rows.add(
          _Row(
            text: l10n.needsDecisionOverpaid(member.name, status.overpaidUgx),
            action: TextButton(
              onPressed: () => unawaited(_settle(context, member, status)),
              child: Text(l10n.needsDecisionDecide),
            ),
          ),
        );
      }
      if (balance.sharesOverLimit > 0) {
        rows.add(
          _Row(
            text: l10n.needsDecisionShares(
              member.name,
              balance.sharesOverLimit,
            ),
          ),
        );
      }
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.needsDecisionTitle,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              Text(
                l10n.needsDecisionNone,
                style: TextStyle(color: scheme.onSurfaceVariant),
              )
            else
              ...rows,
          ],
        ),
      ),
    );
  }

  Future<void> _settle(
    BuildContext context,
    Member member,
    LoanStatus status,
  ) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SettleOverpaymentSheet(
        groupId: group.id,
        member: member,
        status: status,
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.text, this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Icon(
            Icons.warning_amber,
            color: Theme.of(context).colorScheme.error,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
          ?action,
        ],
      ),
    );
  }
}

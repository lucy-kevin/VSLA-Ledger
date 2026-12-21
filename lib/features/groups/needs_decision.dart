import 'package:flutter/material.dart';
import 'package:vsla_ledger/core/ledger/balance_calculator.dart';
import 'package:vsla_ledger/core/models/ledger_entry.dart';
import 'package:vsla_ledger/core/models/member.dart';
import 'package:vsla_ledger/l10n/app_localizations.dart';

/// The treasurer's to-do list: every member whose records need a decision.
///
/// Nothing here changes money. It only points at what the balances already
/// flagged (an overpayment, or more shares than the limit), so the treasurer
/// can settle each one with the member.
class NeedsDecisionCard extends StatelessWidget {
  const NeedsDecisionCard({
    required this.members,
    required this.entries,
    super.key,
  });

  final List<Member> members;
  final List<LedgerEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;

    final lines = <String>[];
    for (final member in members) {
      final balance = computeBalance([
        for (final entry in entries)
          if (entry.memberId == member.id) entry,
      ]);
      if (balance.overpaidUgx > 0) {
        lines.add(
          l10n.needsDecisionOverpaid(member.name, balance.overpaidUgx),
        );
      }
      if (balance.sharesOverLimit > 0) {
        lines.add(
          l10n.needsDecisionShares(member.name, balance.sharesOverLimit),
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
            if (lines.isEmpty)
              Text(
                l10n.needsDecisionNone,
                style: TextStyle(color: scheme.onSurfaceVariant),
              )
            else
              for (final line in lines)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber, color: scheme.error, size: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(line)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

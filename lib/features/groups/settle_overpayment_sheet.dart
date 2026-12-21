import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vsla_ledger/app/save_guard.dart';
import 'package:vsla_ledger/core/ledger/loan_status.dart';
import 'package:vsla_ledger/core/models/entry_type.dart';
import 'package:vsla_ledger/core/models/member.dart';
import 'package:vsla_ledger/core/providers.dart';
import 'package:vsla_ledger/l10n/app_localizations.dart';

/// The treasurer records what happened to an overpayment, after talking to
/// the member. Refund, keep as credit, or move to savings. The app records
/// the choice; it never pays anyone.
class SettleOverpaymentSheet extends ConsumerStatefulWidget {
  const SettleOverpaymentSheet({
    required this.groupId,
    required this.member,
    required this.status,
    super.key,
  });

  final String groupId;
  final Member member;
  final LoanStatus status;

  @override
  ConsumerState<SettleOverpaymentSheet> createState() =>
      _SettleOverpaymentSheetState();
}

class _SettleOverpaymentSheetState
    extends ConsumerState<SettleOverpaymentSheet> {
  late final _amount = TextEditingController(
    text: '${widget.status.overpaidUgx}',
  );
  SettlementOutcome _outcome = SettlementOutcome.keepAsCredit;
  String? _problem;
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _problem = null;
    });
    final amount = int.tryParse(_amount.text) ?? 0;

    final problem = await saveOrMessage(
      context,
      () => ref
          .read(ledgerRepositoryProvider)
          .settleOverpayment(
            groupId: widget.groupId,
            memberId: widget.member.id,
            loanId: widget.status.loan.id,
            amountUgx: amount,
            outcome: _outcome,
          ),
    );

    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _problem = problem;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final overpaid = widget.status.overpaidUgx;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.settleOverpaymentTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text('${widget.member.name} · ${l10n.amountUgx(overpaid)}'),
            const SizedBox(height: 12),
            Text(l10n.settleOverpaymentQuestion(overpaid)),
            const SizedBox(height: 12),
            SegmentedButton<SettlementOutcome>(
              segments: [
                ButtonSegment(
                  value: SettlementOutcome.refund,
                  icon: const Icon(Icons.undo),
                  label: Text(l10n.settleRefundChoice),
                ),
                ButtonSegment(
                  value: SettlementOutcome.keepAsCredit,
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  label: Text(l10n.settleKeepChoice),
                ),
                ButtonSegment(
                  value: SettlementOutcome.carryToSavings,
                  icon: const Icon(Icons.savings_outlined),
                  label: Text(l10n.settleSavingsChoice),
                ),
              ],
              selected: {_outcome},
              onSelectionChanged: (chosen) =>
                  setState(() => _outcome = chosen.single),
            ),
            if (_outcome == SettlementOutcome.refund)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l10n.settleRefundNote,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: l10n.settleAmountLabel,
                helperText: l10n.amountUgx(int.tryParse(_amount.text) ?? 0),
              ),
              onChanged: (_) => setState(() => _problem = null),
            ),
            if (_problem != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _problem!,
                  style: TextStyle(color: scheme.error),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(l10n.settleSaveButton),
            ),
          ],
        ),
      ),
    );
  }
}

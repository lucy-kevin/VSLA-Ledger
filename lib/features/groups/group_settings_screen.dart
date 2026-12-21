import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vsla_ledger/app/async_value_view.dart';
import 'package:vsla_ledger/app/widgets.dart';
import 'package:vsla_ledger/core/ledger/ledger_rule_broken.dart';
import 'package:vsla_ledger/core/models/group.dart';
import 'package:vsla_ledger/core/providers.dart';
import 'package:vsla_ledger/l10n/app_localizations.dart';

/// The rules a group was made with. Read-only on purpose: groups sync as
/// insert-or-ignore, so a rule changed on one phone would not reach the
/// others. Editing comes after that sync work.
class GroupSettingsScreen extends ConsumerWidget {
  const GroupSettingsScreen({required this.groupId, super.key});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    return AsyncValueView(
      value: ref.watch(groupProvider(groupId)),
      builder: (group) => Scaffold(
        appBar: AppBar(title: Text(l10n.settingsTitle)),
        body: group == null
            ? Center(child: Text(l10n.loadError))
            : _Rules(group: group),
      ),
    );
  }
}

class _Rules extends StatelessWidget {
  const _Rules({required this.group});

  final Group group;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final price = group.sharePriceUgx;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.settingsIntro,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        SectionHeader(l10n.settingsLoansSection),
        _RuleTile(
          icon: Icons.percent,
          label: l10n.settingsChargeLabel,
          value: group.monthlyChargePercent == 0
              ? l10n.settingsNoCharge
              : l10n.settingsChargeValue(group.monthlyChargePercent),
        ),
        SectionHeader(l10n.settingsSavingsSection),
        _RuleTile(
          icon: Icons.savings_outlined,
          label: l10n.settingsSaveHowLabel,
          value: price == null
              ? l10n.settingsSaveAmounts
              : l10n.settingsSaveShares(price),
        ),
        if (price != null)
          _RuleTile(
            icon: Icons.format_list_numbered,
            label: l10n.settingsShareLimitLabel,
            // Fixed for every group until a per-group limit is added.
            value: l10n.settingsShareLimitValue(maxSharesPerMeeting),
          ),
        SectionHeader(l10n.settingsGroupSection),
        _RuleTile(
          icon: Icons.key,
          label: l10n.settingsJoinCodeLabel,
          value: group.joinCode,
        ),
      ],
    );
  }
}

class _RuleTile extends StatelessWidget {
  const _RuleTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        minVerticalPadding: 14,
        leading: Icon(icon),
        title: Text(label),
        subtitle: Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

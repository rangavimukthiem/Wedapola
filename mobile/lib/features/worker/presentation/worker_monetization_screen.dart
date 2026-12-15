import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_error.dart';
import '../../../core/utils/date_format.dart';
import '../data/monetization_models.dart';
import '../providers/monetization_provider.dart';

class WorkerMonetizationScreen extends ConsumerWidget {
  const WorkerMonetizationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(workerWalletProvider);
    final plansAsync = ref.watch(monetizationPlansProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Credits, Boosts & Plans'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.read(workerWalletProvider.notifier).refresh();
              ref.invalidate(monetizationPlansProvider);
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: walletAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatApiError(
                    error,
                    fallback: 'Could not load worker billing details.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () =>
                      ref.read(workerWalletProvider.notifier).refresh(),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (wallet) => plansAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatApiError(
                      error,
                      fallback: 'Could not load worker plans.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => ref.invalidate(monetizationPlansProvider),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
          data: (plans) {
            final creditPlans = plans
                .where((p) => p.type == MonetizationPlanType.creditBundle)
                .toList();
            final boostPlans = plans
                .where((p) => p.type == MonetizationPlanType.visibilityBoost)
                .toList();
            final subscriptionPlans = plans
                .where((p) => p.type == MonetizationPlanType.subscription)
                .toList();

            return DefaultTabController(
              length: 3,
              child: RefreshIndicator(
                onRefresh: () async {
                  await ref.read(workerWalletProvider.notifier).refresh();
                  ref.invalidate(monetizationPlansProvider);
                },
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        children: [
                          _WalletSummaryCard(wallet: wallet),
                          if (!wallet.isVerified) ...[
                            const SizedBox(height: 10),
                            Card(
                              color: const Color(0xFFFFF8E1),
                              child: ListTile(
                                leading: const Icon(
                                  Icons.verified_user_outlined,
                                  color: Color(0xFFE65100),
                                ),
                                title: const Text(
                                  'KYC Approval Required',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text(
                                  'Complete KYC verification first to unlock ${wallet.starterCreditsAllowance} free starter quote credits, search boosts, and monthly plans.',
                                ),
                                trailing: TextButton(
                                  onPressed: () => context.push('/worker-kyc'),
                                  child: const Text('Verify'),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const TabBar(
                      tabs: [
                        Tab(text: 'Credit Bundles'),
                        Tab(text: 'Search Boosts'),
                        Tab(text: 'Monthly Plans'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _PlansTabList(
                            wallet: wallet,
                            plans: creditPlans,
                            emptyText: 'No credit bundles configured.',
                            headerNote: wallet.starterCreditsGranted
                                ? 'Starter bonus claimed! Top up quote credits anytime — unused credits never expire.'
                                : 'New KYC-approved workers automatically receive ${wallet.starterCreditsAllowance} free starter quote credits.',
                          ),
                          _PlansTabList(
                            wallet: wallet,
                            plans: boostPlans,
                            emptyText: 'No visibility boosts configured.',
                            headerNote:
                                'Available only to KYC-verified workers (BASIC_VERIFIED, TRUSTED, PRO). Boosts place you higher within matching local searches without overriding location relevance.',
                          ),
                          _PlansTabList(
                            wallet: wallet,
                            plans: subscriptionPlans,
                            emptyText: 'No monthly plans configured.',
                            headerNote:
                                'Best for active technicians: fixed monthly fee with larger quote allowances and instant Priority Job Alerts before standard workers.',
                          ),
                        ],
                      ),
                    ),
                    if (wallet.transactions.isNotEmpty)
                      ExpansionTile(
                        title: const Text(
                          'Recent billing & credit activity',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 200),
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              itemCount: wallet.transactions.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final tx = wallet.transactions[index];
                                final deltaText = tx.creditsDelta > 0
                                    ? '+${tx.creditsDelta} cr'
                                    : tx.creditsDelta < 0
                                    ? '${tx.creditsDelta} cr'
                                    : tx.amountLkr > 0
                                    ? 'LKR ${tx.amountLkr.toStringAsFixed(0)}'
                                    : 'Plan';
                                return ListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    tx.planName ??
                                        tx.transactionType.replaceAll('_', ' '),
                                  ),
                                  subtitle: Text(
                                    '${tx.notes ?? tx.status}${tx.createdAt == null ? '' : ' • ${_formatDateString(tx.createdAt!)}'}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        deltaText,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        tx.status,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _WalletSummaryCard extends StatelessWidget {
  const _WalletSummaryCard({required this.wallet});

  final WorkerWallet wallet;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Card(
      color: primary.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bolt_rounded, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    wallet.quoteAllowanceSummary,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Chip(
                  label: Text(
                    wallet.isVerified ? wallet.verificationStatus : 'KYC PENDING',
                    style: const TextStyle(fontSize: 11),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _StatusBadge(
                  icon: Icons.confirmation_number_outlined,
                  label: 'Wallet: ${wallet.quoteCredits} credits',
                  active: wallet.quoteCredits > 0,
                ),
                _StatusBadge(
                  icon: Icons.trending_up_rounded,
                  label: wallet.isFeatured && wallet.featuredUntil != null
                      ? 'Featured until ${_formatDateString(wallet.featuredUntil!)}'
                      : 'Search Boost: Off',
                  active: wallet.isFeatured,
                ),
                _StatusBadge(
                  icon: Icons.notifications_active_outlined,
                  label: wallet.hasPriorityAlerts
                      ? 'Priority Alerts: Active'
                      : 'Priority Alerts: Off',
                  active: wallet.hasPriorityAlerts,
                ),
                if (wallet.hasActiveSubscription)
                  _StatusBadge(
                    icon: Icons.workspace_premium_outlined,
                    label:
                        '${wallet.subscriptionPlanName ?? 'Monthly Plan'}${wallet.subscriptionExpiresAt == null ? '' : ' (${_formatDateString(wallet.subscriptionExpiresAt!)})'}',
                    active: true,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.icon,
    required this.label,
    required this.active,
  });

  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.green.shade700 : Colors.black54;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: active ? Colors.green.withValues(alpha: 0.12) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? Colors.green.shade300 : Colors.black12,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlansTabList extends ConsumerWidget {
  const _PlansTabList({
    required this.wallet,
    required this.plans,
    required this.emptyText,
    required this.headerNote,
  });

  final WorkerWallet wallet;
  final List<MonetizationPlan> plans;
  final String emptyText;
  final String headerNote;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            headerNote,
            style: const TextStyle(fontSize: 13, color: Colors.black87),
          ),
        ),
        if (plans.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: Center(child: Text(emptyText)),
          )
        else
          ...plans.map(
            (plan) => Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                plan.nameEn,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              if (plan.nameSi.isNotEmpty)
                                Text(
                                  plan.nameSi,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          'LKR ${plan.priceLkr.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(plan.descriptionEn),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (plan.creditsAmount > 0)
                          Chip(
                            label: Text('${plan.creditsAmount} Quote Credits'),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (plan.boostDays > 0)
                          Chip(
                            label: Text('${plan.boostDays}-Day Top Search Boost'),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (plan.type == MonetizationPlanType.subscription)
                          Chip(
                            label: Text(
                              plan.monthlyQuoteLimit == null
                                  ? 'Unlimited Quotes / ${plan.subscriptionDays}d'
                                  : '${plan.monthlyQuoteLimit} Quotes / ${plan.subscriptionDays}d',
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (plan.priorityAlerts)
                          const Chip(
                            label: Text('⚡ Priority Job Alerts'),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: wallet.isVerified
                            ? () => _openPurchaseDialog(context, ref, plan)
                            : null,
                        child: Text(
                          wallet.isVerified
                              ? 'Select Package • LKR ${plan.priceLkr.toStringAsFixed(0)}'
                              : 'Requires KYC Approval',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openPurchaseDialog(
    BuildContext context,
    WidgetRef ref,
    MonetizationPlan plan,
  ) async {
    final result = await showDialog<PurchasePlanResult>(
      context: context,
      builder: (_) => _PurchasePlanDialog(plan: plan),
    );
    if (!context.mounted || result == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isPendingApproval
              ? '${plan.nameEn} order submitted for bank transfer verification.'
              : '${plan.nameEn} is now active!',
        ),
      ),
    );
  }
}

String _formatDateString(String raw) {
  final parsed = DateTime.tryParse(raw);
  return parsed == null ? raw : formatDisplayDate(parsed);
}

class _PurchasePlanDialog extends ConsumerStatefulWidget {
  const _PurchasePlanDialog({required this.plan});

  final MonetizationPlan plan;

  @override
  ConsumerState<_PurchasePlanDialog> createState() =>
      _PurchasePlanDialogState();
}

class _PurchasePlanDialogState extends ConsumerState<_PurchasePlanDialog> {
  String _paymentMethod = 'LANKA_QR';
  final _referenceCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _referenceCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_paymentMethod == 'BANK_TRANSFER' &&
        _referenceCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Enter your bank transfer reference number.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(workerWalletProvider.notifier)
          .purchasePlan(
            planCode: widget.plan.code,
            paymentMethod: _paymentMethod,
            paymentReference: _referenceCtrl.text,
          );
      if (mounted) Navigator.of(context).pop(result);
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = formatApiError(
            error,
            fallback: 'Could not complete plan purchase.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.plan.nameEn),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Amount: LKR ${widget.plan.priceLkr.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _paymentMethod,
              decoration: const InputDecoration(labelText: 'Payment method'),
              items: const [
                DropdownMenuItem(
                  value: 'LANKA_QR',
                  child: Text('LankaQR (Instant activation)'),
                ),
                DropdownMenuItem(
                  value: 'CARD',
                  child: Text('Debit / Credit Card (Instant)'),
                ),
                DropdownMenuItem(
                  value: 'BANK_TRANSFER',
                  child: Text('Bank Transfer (Admin verified)'),
                ),
              ],
              onChanged: _submitting
                  ? null
                  : (value) {
                      if (value != null) {
                        setState(() => _paymentMethod = value);
                      }
                    },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _referenceCtrl,
              enabled: !_submitting,
              decoration: InputDecoration(
                labelText: _paymentMethod == 'BANK_TRANSFER'
                    ? 'Transfer reference *'
                    : 'Payment note / reference (optional)',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Processing...' : 'Confirm & Pay'),
        ),
      ],
    );
  }
}

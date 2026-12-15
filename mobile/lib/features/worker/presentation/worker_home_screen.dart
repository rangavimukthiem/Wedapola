import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/ads/ad_banner_slot.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/location/location_service.dart';
import '../../../core/notifications/notifications_sheet.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../../core/utils/auto_refresh.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/widgets/account_tab.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../jobs/data/job_models.dart';
import '../../jobs/providers/active_job_provider.dart';
import '../providers/monetization_provider.dart';

class WorkerHomeScreen extends ConsumerStatefulWidget {
  const WorkerHomeScreen({super.key});

  @override
  ConsumerState<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends ConsumerState<WorkerHomeScreen> {
  bool _loadingNearbyJobs = true;
  String? _nearbyJobsError;
  int _selectedTabIndex = 0;
  late final AutoRefreshController _autoRefresh;

  @override
  void initState() {
    super.initState();
    _autoRefresh = AutoRefreshController(
      interval: const Duration(seconds: 20),
      shouldRefresh: () =>
          mounted &&
          _selectedTabIndex != 2 &&
          ref.read(authStateProvider) is AuthAuthenticated,
      onRefresh: () async {
        if (_selectedTabIndex == 0) {
          await _refreshKycStatus();
          ref.invalidate(workerWalletProvider);
          if (!_loadingNearbyJobs) {
            await _refreshNearbyJobs(silent: true);
          }
        } else if (_selectedTabIndex == 1) {
          ref.invalidate(workerJobsProvider);
          await ref
              .read(activeJobProvider.notifier)
              .refreshActiveJobFromServer();
        }
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref
            .read(pushNotificationServiceProvider)
            .initializeForAuthenticatedUser();
        _refreshKycStatus();
        _refreshNearbyJobs();
        _autoRefresh.start();
      }
    });
  }

  @override
  void dispose() {
    _autoRefresh.dispose();
    super.dispose();
  }

  Future<void> _refreshNearbyJobs({bool silent = false}) async {
    if (mounted && !silent) {
      setState(() {
        _loadingNearbyJobs = true;
        _nearbyJobsError = null;
      });
    }

    try {
      if (ref.read(authStateProvider) is! AuthAuthenticated) {
        throw const LocationAccessException(
          'Sign in to find available jobs near you.',
        );
      }
      final position = await LocationService.getCurrentPosition();
      await ref
          .read(workerLeadsProvider.notifier)
          .loadNearbyJobs(
            latitude: position.latitude,
            longitude: position.longitude,
          );
      if (mounted) {
        setState(() {
          _loadingNearbyJobs = false;
          _nearbyJobsError = null;
        });
      }
    } catch (error) {
      if (mounted && (!silent || ref.read(workerLeadsProvider).isEmpty)) {
        setState(() {
          _loadingNearbyJobs = false;
          _nearbyJobsError = formatApiError(
            error,
            fallback: 'Could not load nearby jobs.',
          );
        });
      }
    }
  }

  Future<void> _refreshKycStatus() async {
    try {
      final response = await ref.read(dioProvider).get('/kyc/status');
      final status = response.data is Map
          ? response.data['verification_status']?.toString()
          : null;
      final isAvailable = response.data is Map
          ? response.data['is_available']
          : null;
      if (mounted && status != null) {
        await ref.read(appModeProvider.notifier).setWorkerKycStatus(status);
      }
      if (mounted && isAvailable != null) {
        await ref
            .read(appModeProvider.notifier)
            .setWorkerAvailabilityFromServer(
              isAvailable == true ||
                  isAvailable == 1 ||
                  isAvailable.toString() == '1',
            );
      }
    } catch (error) {
      debugPrint('Could not refresh worker KYC status: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(appModeProvider);
    final leads = ref.watch(workerLeadsProvider);
    final workerWallet = ref.watch(workerWalletProvider).asData?.value;
    final kycApproved = const {
      'BASIC_VERIFIED',
      'TRUSTED',
      'PRO',
    }.contains(mode.workerKycStatus);

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Wedapola Worker',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
            ),
            Text(
              'Find jobs and track your work',
              style: TextStyle(fontSize: 11, color: Color(0xFF687A75)),
            ),
          ],
        ),
        actions: [
          const NotificationsBellButton(),
          IconButton(
            tooltip: 'Home',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.home_rounded),
          ),
        ],
      ),
      body: _selectedTabIndex == 0
          ? RefreshIndicator(
              onRefresh: _refreshNearbyJobs,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
              children: [
                // Availability & KYC Card
                Card(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          title: const Text(
                            'Available for Jobs',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            mode.workerAvailable
                                ? 'Receiving nearby FCM & WhatsApp leads'
                                : 'Paused — hidden from search',
                          ),
                          value: mode.workerAvailable,
                          onChanged: (v) async {
                            try {
                              await ref
                                  .read(appModeProvider.notifier)
                                  .toggleWorkerAvailability(v);
                            } catch (error) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Could not update availability: ${formatApiError(error, fallback: 'Please try again.')}',
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                        const Divider(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.verified_user_rounded,
                                  color: Colors.green,
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'KYC: ${mode.workerKycStatus}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            TextButton(
                              onPressed: () => context.push('/worker-kyc'),
                              child: const Text('Upgrade KYC →'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _WorkerMonetizationBanner(kycApproved: kycApproved),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Nearby Job Radar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh nearby jobs',
                      onPressed: _loadingNearbyJobs ? null : _refreshNearbyJobs,
                      icon: const Icon(Icons.my_location_rounded),
                    ),
                  ],
                ),
                if (_loadingNearbyJobs)
                  const Center(child: CircularProgressIndicator())
                else if (_nearbyJobsError != null)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.location_off_outlined),
                      title: const Text('Nearby jobs unavailable'),
                      subtitle: Text(_nearbyJobsError!),
                      trailing: IconButton(
                        tooltip: 'Retry',
                        onPressed: _refreshNearbyJobs,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ),
                  )
                else if (leads.isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.search_off_rounded),
                      title: Text('No open jobs within 50 km'),
                    ),
                  )
                else
                  ...leads.map(
                    (lead) => Card(
                      color: Colors.white,
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  lead.categoryName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                _JobDistanceBadge(distanceKm: lead.distanceKm),
                              ],
                            ),
                            Text(
                              lead.areaName,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                            if (lead.startDate != null && lead.endDate != null)
                              Text(
                                'Available: ${formatIsoDate(lead.startDate!)} – ${formatIsoDate(lead.endDate!)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                            const SizedBox(height: 8),
                            Text(
                              lead.description,
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              children: [
                                if (lead.urgency == 'HIGH' ||
                                    lead.urgency == 'EMERGENCY')
                                  Chip(
                                    backgroundColor: const Color(0xFFFFF3E0),
                                    label: Text(
                                      lead.urgency == 'EMERGENCY'
                                          ? '🚨 Emergency'
                                          : '⚡ Urgent',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFFE65100),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                if (lead.nearHazard)
                                  const Chip(
                                    backgroundColor: Color(0xFFFFEBEE),
                                    label: Text(
                                      '⚠️ Hazard Flag',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.red,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                Chip(
                                  label: Text(
                                    lead.equipmentProvided
                                        ? '🧰 Tools on site'
                                        : 'Bring own tools',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(double.infinity, 42),
                                backgroundColor: lead.quoteSubmitted
                                    ? Colors.green
                                    : null,
                              ),
                              onPressed: !kycApproved || lead.quoteSubmitted
                                  ? null
                                  : () => _openQuoteDialog(context, lead),
                              child: Text(
                                !kycApproved
                                    ? 'Complete KYC to send quotation'
                                    : lead.quoteSubmitted
                                    ? '✓ Quote Sent'
                                    : 'Send Quotation',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
          : _selectedTabIndex == 1
          ? _buildWorkerActiveJobTab(ref.watch(activeJobProvider))
          : const AccountTab(),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_selectedTabIndex == 0 &&
              workerWallet != null &&
              !workerWallet.hasActiveSubscription)
            const AdBannerSlot(),
          NavigationBar(
            selectedIndex: _selectedTabIndex,
            onDestinationSelected: (index) {
              setState(() => _selectedTabIndex = index);
              if (index == 1) ref.invalidate(workerJobsProvider);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.radar_outlined),
                selectedIcon: Icon(Icons.radar_rounded),
                label: 'Job radar',
              ),
              NavigationDestination(
                icon: Icon(Icons.work_outline_rounded),
                selectedIcon: Icon(Icons.work_rounded),
                label: 'My jobs',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Account',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkerActiveJobTab(ActiveJob? activeJob) {
    final jobsAsync = ref.watch(workerJobsProvider);
    return jobsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not load your jobs.'),
            TextButton.icon(
              onPressed: () => ref.invalidate(workerJobsProvider),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
      data: (jobs) {
        final activeJobs = jobs
            .where((job) => !job.isCompleted && !job.isCancelledOrDisputed)
            .toList();
        final completedJobs = jobs.where((job) => job.isCompleted).toList();
        final closedJobs = jobs
            .where((job) => job.isCancelledOrDisputed)
            .toList();
        final currentActiveJob =
            activeJob != null && activeJobs.any((job) => job.id == activeJob.id)
            ? activeJob
            : null;
        final otherActiveJobs = activeJobs
            .where((job) => job.id != currentActiveJob?.id)
            .toList();

        return DefaultTabController(
          length: 3,
          child: Column(
            children: [
              Material(
                color: Theme.of(context).colorScheme.surface,
                child: TabBar(
                  tabs: [
                    Tab(text: 'Active (${activeJobs.length})'),
                    Tab(text: 'Completed (${completedJobs.length})'),
                    Tab(text: 'Cancelled (${closedJobs.length})'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _workerJobsList(
                      children: [
                        if (currentActiveJob != null)
                          Card(
                            color: Theme.of(
                              context,
                            ).colorScheme.primaryContainer,
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: Icon(
                                Icons.work_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              title: Text(
                                'Active Job #${currentActiveJob.id} • ${currentActiveJob.status.label}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '${currentActiveJob.categoryName} • ${currentActiveJob.locationLabel}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => context.push('/active-job'),
                            ),
                          ),
                        if (activeJobs.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text('Accepted jobs will appear here.'),
                            ),
                          )
                        else
                          ...otherActiveJobs.map(
                            (job) => _workerJobCard(job, active: true),
                          ),
                      ],
                    ),
                    _workerJobsList(
                      children: [
                        if (completedJobs.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text('Completed jobs will appear here.'),
                            ),
                          )
                        else
                          ...completedJobs.map(
                            (job) => _workerJobCard(job, active: false),
                          ),
                      ],
                    ),
                    _workerJobsList(
                      children: [
                        if (closedJobs.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text(
                                'Cancelled or disputed jobs will appear here.',
                              ),
                            ),
                          )
                        else
                          ...closedJobs.map(
                            (job) => _workerJobCard(
                              job,
                              active: false,
                              cancelled: true,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _workerJobsList({required List<Widget> children}) => RefreshIndicator(
    onRefresh: () async => ref.invalidate(workerJobsProvider),
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Refresh jobs',
              onPressed: () => ref.invalidate(workerJobsProvider),
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        ...children,
      ],
    ),
  );
  Widget _workerJobCard(
    WorkerJobRecord job, {
    required bool active,
    bool cancelled = false,
  }) {
    final status = job.status.replaceAll('_', ' ').toLowerCase();
    final dateLabel = job.createdAt == null
        ? ''
        : formatDisplayDate(job.createdAt!);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: cancelled
              ? const Color(0xFFFFEBEE)
              : active
              ? Theme.of(context).colorScheme.primaryContainer
              : const Color(0xFFE8F5E9),
          child: Icon(
            cancelled
                ? Icons.cancel_outlined
                : active
                ? Icons.work_outline_rounded
                : Icons.task_alt_rounded,
            color: cancelled ? Theme.of(context).colorScheme.error : null,
          ),
        ),
        title: Text('${job.categoryName} • Job #${job.id}'),
        subtitle: Text(
          '${job.locationLabel.isEmpty ? job.customerName : job.locationLabel} • $status${dateLabel.isEmpty ? '' : ' • $dateLabel'}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text('LKR ${job.agreedTotal.toStringAsFixed(0)}'),
        onTap: !job.isCancelledOrDisputed
            ? () {
                ref.read(activeJobProvider.notifier).loadWorkerJob(job);
                context.push('/active-job');
              }
            : null,
      ),
    );
  }

  Future<void> _openQuoteDialog(BuildContext context, OpenJobLead lead) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _QuoteDialog(lead: lead),
    );
    if (!mounted || sent != true) return;

    ref.read(workerLeadsProvider.notifier).markQuoteSubmitted(lead.requestId);
    ref.invalidate(workerWalletProvider);
    ScaffoldMessenger.of(this.context).showSnackBar(
      const SnackBar(content: Text('Quotation sent successfully.')),
    );
  }
}

class _WorkerMonetizationBanner extends ConsumerWidget {
  const _WorkerMonetizationBanner({required this.kycApproved});

  final bool kycApproved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(workerWalletProvider);
    final wallet = walletAsync.asData?.value;
    final primary = Theme.of(context).colorScheme.primary;

    final subtitle = wallet == null
        ? (kycApproved
              ? 'Manage quote credits, featured placement & monthly plans'
              : 'Complete KYC for 5 free starter quote credits')
        : [
            wallet.quoteAllowanceSummary,
            if (wallet.isFeatured) 'Featured Boost On',
            if (wallet.hasPriorityAlerts) 'Priority Alerts',
          ].join(' • ');

    return Card(
      color: primary.withValues(alpha: 0.06),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: Icon(Icons.bolt_rounded, color: primary),
        title: const Text(
          'Credits, Boosts & Plans',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: TextButton(
          onPressed: () => context.push('/worker-plans'),
          child: Text(
            wallet != null && !wallet.canSubmitQuote && kycApproved
                ? 'Top up'
                : 'Manage →',
          ),
        ),
        onTap: () => context.push('/worker-plans'),
      ),
    );
  }
}

class _JobDistanceBadge extends StatelessWidget {
  const _JobDistanceBadge({required this.distanceKm});

  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final distanceLabel = distanceKm == null
        ? 'Distance unavailable'
        : '${distanceKm!.toStringAsFixed(1)} km away';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF4FF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.near_me_rounded, size: 14, color: Color(0xFF1769AA)),
          const SizedBox(width: 4),
          Text(
            distanceLabel,
            style: const TextStyle(
              color: Color(0xFF1769AA),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteDialog extends ConsumerStatefulWidget {
  const _QuoteDialog({required this.lead});

  final OpenJobLead lead;

  @override
  ConsumerState<_QuoteDialog> createState() => _QuoteDialogState();
}

class _QuoteDialogState extends ConsumerState<_QuoteDialog> {
  final _priceCtrl = TextEditingController(text: '2500');
  final _materialCtrl = TextEditingController(text: '0');
  final _etaCtrl = TextEditingController(text: '30 mins');
  final _noteCtrl = TextEditingController();
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _priceCtrl.dispose();
    _materialCtrl.dispose();
    _etaCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final laborCost = double.tryParse(_priceCtrl.text.trim());
    final materialCost = double.tryParse(_materialCtrl.text.trim());
    if (laborCost == null ||
        !laborCost.isFinite ||
        laborCost <= 0 ||
        materialCost == null ||
        !materialCost.isFinite ||
        materialCost < 0 ||
        _etaCtrl.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Enter a valid labor price, materials price, and ETA.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final details = [
        'Arrival ETA: ${_etaCtrl.text.trim()}',
        if (_noteCtrl.text.trim().isNotEmpty) _noteCtrl.text.trim(),
      ].join('\n');
      await ref
          .read(workerLeadsProvider.notifier)
          .submitQuote(
            requestId: widget.lead.requestId,
            laborCost: laborCost,
            materialCost: materialCost,
            description: details,
          );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = formatApiError(
            error,
            fallback: 'Could not send quote.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Send quotation for #${widget.lead.requestId}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _priceCtrl,
              enabled: !_submitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Labor estimate (LKR)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _materialCtrl,
              enabled: !_submitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Materials estimate (LKR)',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _etaCtrl,
              enabled: !_submitting,
              decoration: const InputDecoration(labelText: 'Arrival ETA'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _noteCtrl,
              enabled: !_submitting,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Message (optional)',
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              if (_errorMessage!.toLowerCase().contains('credit')) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop(false);
                      context.push('/worker-plans');
                    },
                    icon: const Icon(Icons.bolt_rounded, size: 16),
                    label: const Text('Get Credits & Plans'),
                  ),
                ),
              ],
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
          style: ElevatedButton.styleFrom(minimumSize: const Size(100, 40)),
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Sending...' : 'Send Quotation'),
        ),
      ],
    );
  }
}

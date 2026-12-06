import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/location/location_service.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../../core/widgets/account_tab.dart';
import '../../../core/widgets/role_switch_action.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../jobs/data/job_models.dart';
import '../../jobs/providers/active_job_provider.dart';

final pushNotificationServiceProvider = Provider<PushNotificationService>((
  ref,
) {
  final service = PushNotificationService(ref.watch(dioProvider));
  ref.onDispose(() => service.dispose());
  return service;
});

class WorkerHomeScreen extends ConsumerStatefulWidget {
  const WorkerHomeScreen({super.key});

  @override
  ConsumerState<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends ConsumerState<WorkerHomeScreen> {
  bool _loadingNearbyJobs = true;
  String? _nearbyJobsError;
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(pushNotificationServiceProvider).initializeForWorker();
        _refreshKycStatus();
        _refreshNearbyJobs();
      }
    });
  }

  Future<void> _refreshNearbyJobs() async {
    if (mounted) {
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
        setState(() => _loadingNearbyJobs = false);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingNearbyJobs = false;
          _nearbyJobsError = _errorMessage(error);
        });
      }
    }
  }

  String _errorMessage(Object error) {
    if (error is DioException) {
      final responseData = error.response?.data;
      if (responseData is Map && responseData['error'] is String) {
        return responseData['error'] as String;
      }
      if (error.response == null) {
        return 'Cannot reach the Wedapola API. Check your connection.';
      }
    }
    return error.toString().replaceFirst('Exception: ', '');
  }

  String _formatLeadDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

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
    final activeJob = ref.watch(activeJobProvider);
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
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
            ),
            Text(
              'Job Radar & Active Jobs',
              style: TextStyle(fontSize: 11, color: Color(0xFF687A75)),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => showRoleSwitchAction(context, ref),
            icon: const Icon(Icons.search_rounded),
            label: const Text('Find a service', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
      body: _selectedTabIndex == 0
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Availability & KYC Card
                Card(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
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
                                      'Could not update availability: ${_errorMessage(error)}',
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
                if (activeJob != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: ListTile(
                      leading: Icon(
                        Icons.work_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(
                        'Active Job #${activeJob.id} • ${activeJob.status.label}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${activeJob.categoryName} • ${activeJob.locationLabel}',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/active-job'),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                const Text(
                  'Nearby Job Radar',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _loadingNearbyJobs ? null : _refreshNearbyJobs,
                    icon: const Icon(Icons.my_location_rounded, size: 18),
                    label: const Text('Refresh nearby jobs'),
                  ),
                ),
                const SizedBox(height: 10),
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
                                if (lead.distanceKm != null)
                                  Chip(
                                    label: Text(
                                      '${lead.distanceKm!.toStringAsFixed(1)} km',
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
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
                                'Available: ${_formatLeadDate(lead.startDate!)} – ${_formatLeadDate(lead.endDate!)}',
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
                                    ? 'Complete KYC to request quote'
                                    : lead.quoteSubmitted
                                    ? '✓ Quote Sent'
                                    : 'Request Quote',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            )
          : _selectedTabIndex == 1
          ? _buildWorkerActiveJobTab(activeJob)
          : const AccountTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedTabIndex = index);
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
            label: 'My job',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Account',
          ),
        ],
      ),
    );
  }

  Widget _buildWorkerActiveJobTab(ActiveJob? activeJob) {
    if (activeJob == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.work_history_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'No active job',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'New opportunities appear in your job radar.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => setState(() => _selectedTabIndex = 0),
                icon: const Icon(Icons.radar_rounded),
                label: const Text('View job radar'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Your active job', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: Icon(
              Icons.work_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(
              'Job #${activeJob.id} • ${activeJob.status.label}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${activeJob.categoryName} • ${activeJob.locationLabel}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/active-job'),
          ),
        ),
      ],
    );
  }

  Future<void> _openQuoteDialog(BuildContext context, OpenJobLead lead) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _QuoteDialog(lead: lead),
    );
    if (!mounted || sent != true) return;

    ref.read(workerLeadsProvider.notifier).markQuoteSubmitted(lead.requestId);
    ScaffoldMessenger.of(
      this.context,
    ).showSnackBar(const SnackBar(content: Text('Quote sent successfully.')));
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
          _errorMessage =
              error is DioException &&
                  error.response?.data is Map &&
                  error.response?.data['error'] is String
              ? error.response!.data['error'] as String
              : 'Could not send quote: $error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Request quote for #${widget.lead.requestId}'),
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
          child: Text(_submitting ? 'Sending...' : 'Send Quote'),
        ),
      ],
    );
  }
}

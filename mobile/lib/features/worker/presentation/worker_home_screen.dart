import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/location/location_service.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../../core/widgets/account_avatar_button.dart';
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

  Future<void> _refreshKycStatus() async {
    try {
      final response = await ref.read(dioProvider).get('/kyc/status');
      final status = response.data is Map
          ? response.data['verification_status']?.toString()
          : null;
      if (mounted && status != null) {
        await ref.read(appModeProvider.notifier).setWorkerKycStatus(status);
      }
    } catch (error) {
      debugPrint('Could not refresh worker KYC status: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = ref.watch(appModeProvider);
    final authState = ref.watch(authStateProvider);
    final leads = ref.watch(workerLeadsProvider);
    final activeJob = ref.watch(activeJobProvider);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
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
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (authState is AuthAuthenticated) const AccountAvatarButton(),
          TextButton.icon(
            onPressed: () => ref.read(appModeProvider.notifier).toggleRole(),
            icon: const Icon(Icons.swap_horiz_rounded, color: Colors.white),
            label: const Text(
              'Client Mode',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => ref.read(authStateProvider.notifier).logout(),
          ),
        ],
      ),
      body: ListView(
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
                    onChanged: (v) => ref
                        .read(appModeProvider.notifier)
                        .toggleWorkerAvailability(v),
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
                            style: const TextStyle(fontWeight: FontWeight.w600),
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
              color: const Color(0xFFE3F2FD),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.work_rounded,
                  color: Color(0xFF0066FF),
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
                        onPressed: lead.quoteSubmitted
                            ? null
                            : () => _openQuoteDialog(context, ref, lead),
                        child: Text(
                          lead.quoteSubmitted
                              ? '✓ Quote Sent'
                              : 'Send Price Quote + ETA',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _openQuoteDialog(BuildContext context, WidgetRef ref, OpenJobLead lead) {
    final priceCtrl = TextEditingController(text: '2500');
    final etaCtrl = TextEditingController(text: '30 mins');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Quote for #${lead.requestId}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Estimate (LKR)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: etaCtrl,
              decoration: const InputDecoration(labelText: 'Arrival ETA'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 40)),
            onPressed: () {
              ref.read(workerLeadsProvider.notifier).markQuoted(lead.requestId);
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Quote LKR ${priceCtrl.text} sent!')),
              );
            },
            child: const Text('Send Quote'),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../core/utils/auto_refresh.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../worker/presentation/worker_home_screen.dart';

class HomeHubScreen extends ConsumerWidget {
  const HomeHubScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Wedapola', style: TextStyle(fontWeight: FontWeight.bold)), actions: [IconButton(tooltip: 'Sign out', onPressed: () => ref.read(authStateProvider.notifier).logout(), icon: const Icon(Icons.logout_rounded))]),
      body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
        Text('What would you like to do?', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        Text('Choose a path. You can switch any time.', style: TextStyle(color: colors.onSurfaceVariant)),
        const SizedBox(height: 22),
        _ActionCard(icon: Icons.handyman_rounded, eyebrow: 'NEED A HAND?', title: 'Find workers\nnear you', description: 'Browse trusted local professionals and request a quote.', color: colors.primary, onTap: () async {
          await ref.read(appModeProvider.notifier).setRole(AppRole.client);
          if (context.mounted) context.push('/find-workers');
        }),
        const SizedBox(height: 14),
        _ActionCard(icon: Icons.work_rounded, eyebrow: 'READY TO WORK?', title: 'Find a job\nnear you', description: 'See nearby requests and quote for work that suits you.', color: const Color(0xFFE18B22), onTap: () async {
          await ref.read(appModeProvider.notifier).setRole(AppRole.worker);
          if (context.mounted) context.push('/find-jobs');
        }),
        const SizedBox(height: 20),
        Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(16)), child: const Row(children: [Icon(Icons.shield_outlined), SizedBox(width: 12), Expanded(child: Text('Worker job access requires an approved identity profile. We’ll guide you through verification if it’s not complete.'))])),
      ])),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.icon, required this.eyebrow, required this.title, required this.description, required this.color, required this.onTap});
  final IconData icon; final String eyebrow; final String title; final String description; final Color color; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: color, borderRadius: BorderRadius.circular(24), child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(24), child: Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Text(eyebrow, style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 11, letterSpacing: 1)), Icon(icon, color: Colors.white, size: 30)]),
    const SizedBox(height: 16), Text(title, style: const TextStyle(color: Colors.white, fontSize: 28, height: 1.05, fontWeight: FontWeight.w800)),
    const SizedBox(height: 10), Text(description, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4)),
    const SizedBox(height: 14), const Row(children: [Text('Continue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)), SizedBox(width: 8), Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white)]),
  ]))));
}

class FindJobsGate extends ConsumerStatefulWidget {
  const FindJobsGate({super.key});
  @override
  ConsumerState<FindJobsGate> createState() => _FindJobsGateState();
}

class _FindJobsGateState extends ConsumerState<FindJobsGate> {
  bool _loading = true;
  bool _approved = false;
  bool _underReview = false;
  @override
  void initState() { super.initState(); _checkStatus(); }
  Future<void> _checkStatus() async {
    try {
      final response = await ref.read(dioProvider).get('/kyc/status');
      final status = response.data is Map ? response.data['verification_status']?.toString() : null;
      _approved = const {'BASIC_VERIFIED', 'TRUSTED', 'PRO'}.contains(status);
      _underReview = status == 'PENDING' && response.data is Map && response.data['kyc_submitted_at'] != null;
      if (status != null) await ref.read(appModeProvider.notifier).setWorkerKycStatus(status);
    } catch (_) { _approved = false; }
    if (!mounted) return;
    setState(() => _loading = false);
  }
  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_approved) return const WorkerHomeScreen();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_underReview) {
        context.go('/verification-pending');
      } else {
        context.go('/worker-kyc');
      }
    });
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class VerificationPendingScreen extends ConsumerStatefulWidget {
  const VerificationPendingScreen({super.key});

  @override
  ConsumerState<VerificationPendingScreen> createState() =>
      _VerificationPendingScreenState();
}

class _VerificationPendingScreenState
    extends ConsumerState<VerificationPendingScreen> {
  late final AutoRefreshController _autoRefresh;

  @override
  void initState() {
    super.initState();
    _autoRefresh = AutoRefreshController(
      interval: const Duration(seconds: 15),
      shouldRefresh: () => mounted,
      onRefresh: _checkKycStatus,
    )..start();
  }

  @override
  void dispose() {
    _autoRefresh.dispose();
    super.dispose();
  }

  Future<void> _checkKycStatus() async {
    try {
      final response = await ref.read(dioProvider).get('/kyc/status');
      final status = response.data is Map
          ? response.data['verification_status']?.toString()
          : null;
      if (!mounted || status == null) return;
      await ref.read(appModeProvider.notifier).setWorkerKycStatus(status);
      if (!mounted) return;
      if (const {'BASIC_VERIFIED', 'TRUSTED', 'PRO'}.contains(status)) {
        context.go('/find-jobs');
      } else if (status == 'REJECTED') {
        context.go('/worker-kyc');
      }
    } catch (_) {
      // Keep showing the pending screen while offline.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Verification in progress'),
      actions: [
        IconButton(
          tooltip: 'Check status',
          onPressed: _checkKycStatus,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.hourglass_top_rounded,
              size: 64,
              color: Color(0xFFE18B22),
            ),
            const SizedBox(height: 18),
            Text(
              'Your details are under review',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            const Text(
              'We’ll unlock nearby job requests once your identity is approved. You can return to the home screen while we review your submission.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => context.go('/'),
              child: const Text('Back to home'),
            ),
          ],
        ),
      ),
    ),
  );
}

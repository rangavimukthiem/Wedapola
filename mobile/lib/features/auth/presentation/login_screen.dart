import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);
    if (auth is AuthInitial) {
      return const Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF0D5146), Color(0xFF16806A), Color(0xFFF2A541)],
              stops: [0, .68, 1],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.handyman_rounded, size: 58, color: Colors.white),
                SizedBox(height: 12),
                Text(
                  'Wedapola',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 24),
                SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final busy = auth is AuthLoading;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF0D5146), Color(0xFF16806A), Color(0xFFF2A541)],
          stops: [0, .68, 1],
        )),
        child: SafeArea(child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: ConstrainedBox(constraints: BoxConstraints(minHeight: constraints.maxHeight - 48), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [Container(width: 46, height: 46, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.handyman_rounded, color: Colors.white, size: 28)), const SizedBox(width: 12), const Text('Wedapola', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.bold))]),
              Padding(padding: const EdgeInsets.symmetric(vertical: 40), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .16), borderRadius: BorderRadius.circular(30)), child: const Text('YOUR NEIGHBOURHOOD, SORTED', style: TextStyle(color: Colors.white, letterSpacing: 1.2, fontSize: 10, fontWeight: FontWeight.bold))),
                const SizedBox(height: 20),
                const Text('Good help is\ncloser than you think.', style: TextStyle(color: Colors.white, fontSize: 38, height: 1.08, fontWeight: FontWeight.w800)),
                const SizedBox(height: 14),
                Text('Find trusted people for the work you need, or discover your next job nearby.', style: TextStyle(color: Colors.white.withValues(alpha: .9), fontSize: 16, height: 1.45)),
                const SizedBox(height: 28),
                const _WelcomePerk(icon: Icons.verified_user_outlined, title: 'Trusted local professionals', subtitle: 'Profiles reviewed for peace of mind'),
                const SizedBox(height: 12),
                const _WelcomePerk(icon: Icons.near_me_outlined, title: 'Work and services nearby', subtitle: 'Useful matches based on your location'),
              ])),
              Card(color: Colors.white, child: Padding(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Get started', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 5),
                const Text('Sign in or create your account with Google.'),
                if (auth is AuthError) ...[const SizedBox(height: 10), Text(auth.message, style: TextStyle(color: colors.error))],
                const SizedBox(height: 16),
                FilledButton.icon(onPressed: busy ? null : () => ref.read(authStateProvider.notifier).loginWithGoogle(), icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.g_mobiledata_rounded, size: 28), label: Text(busy ? 'Connecting…' : 'Continue with Google'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: colors.primary)),
                const SizedBox(height: 8),
                Text('By continuing, you agree to use Wedapola respectfully.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
              ]))),
            ],
          )),
        ))),
      ),
    );
  }
}

class _WelcomePerk extends StatelessWidget {
  const _WelcomePerk({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Row(children: [CircleAvatar(backgroundColor: Colors.white.withValues(alpha: .16), child: Icon(icon, color: Colors.white)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)), Text(subtitle, style: TextStyle(color: Colors.white.withValues(alpha: .82), fontSize: 12))]))]);
}

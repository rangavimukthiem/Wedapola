import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/providers/app_mode_provider.dart';

Future<void> showRoleSwitchAction(BuildContext context, WidgetRef ref) async {
  final currentRole = ref.read(appModeProvider).role;
  final enteringWorker = currentRole == AppRole.client;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(enteringWorker ? 'Offer your services' : 'Find a service'),
      content: Text(
        enteringWorker
            ? 'Switch to worker mode to set your availability, complete your profile, and respond to nearby job requests.'
            : 'Switch to customer mode to find workers, post a job, and manage your service requests.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Stay here'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(enteringWorker ? 'Continue as worker' : 'Continue as customer'),
        ),
      ],
    ),
  );
  if (confirmed == true) {
    await ref.read(appModeProvider.notifier).setRole(
      enteringWorker ? AppRole.worker : AppRole.client,
    );
    if (context.mounted) {
      context.go(enteringWorker ? '/find-jobs' : '/find-workers');
    }
  }
}

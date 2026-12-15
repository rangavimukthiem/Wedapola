import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../network/api_client.dart';
import '../network/api_error.dart';
import '../../features/auth/providers/app_mode_provider.dart';
import '../../features/auth/providers/auth_provider.dart';
import 'account_avatar_button.dart';
import 'role_switch_action.dart';
import '../profile/user_profile_provider.dart';

class AccountTab extends ConsumerWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final mode = ref.watch(appModeProvider);
    final isSignedIn = authState is AuthAuthenticated;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _SectionHeading(title: 'Your account'),
        const _AccountProfileCard(),
        const SizedBox(height: 24),
        const _SectionHeading(title: 'Preferences'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.work_outline_rounded),
                title: Text(
                  mode.role == AppRole.client ? 'Offer your services' : 'Find a service',
                ),
                subtitle: Text(
                  'Currently using Wedapola as a ${mode.role == AppRole.client ? 'customer' : 'worker'}',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showRoleSwitchAction(context, ref),
              ),
              const Divider(height: 1, indent: 56),
              if (isSignedIn) ...[
                ListTile(
                  leading: const Icon(Icons.bolt_rounded),
                  title: const Text('Credits, Boosts & Plans'),
                  subtitle: const Text(
                    'Quote bundles, featured search boosts, and monthly plans',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/worker-plans'),
                ),
                const Divider(height: 1, indent: 56),
              ],
              ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: const Text('Language'),
                trailing: DropdownButton<AppLanguage>(
                  value: mode.language,
                  underline: const SizedBox.shrink(),
                  onChanged: (language) {
                    if (language != null) {
                      ref.read(appModeProvider.notifier).setLanguage(language);
                    }
                  },
                  items: AppLanguage.values
                      .map(
                        (language) => DropdownMenuItem(
                          value: language,
                          child: Text(language.label),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _SectionHeading(title: 'More'),
        Card(
          child: ListTile(
            leading: Icon(
              isSignedIn ? Icons.logout_rounded : Icons.login_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(isSignedIn ? 'Sign out' : 'Sign in'),
            onTap: () => ref.read(authStateProvider.notifier).logout(),
          ),
        ),
      ],
    );
  }
}

class _AccountProfileCard extends ConsumerStatefulWidget {
  const _AccountProfileCard();

  @override
  ConsumerState<_AccountProfileCard> createState() =>
      _AccountProfileCardState();
}

class _AccountProfileCardState extends ConsumerState<_AccountProfileCard> {
  bool _saving = false;

  Future<void> _editName(String currentName) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameNameDialog(initialName: currentName),
    );
    if (name == null || !mounted) return;
    if (name.isEmpty) {
      _showMessage('Name cannot be empty.');
      return;
    }

    setState(() => _saving = true);
    try {
      await ref
          .read(dioProvider)
          .put('/users/me/profile', data: {'name': name});
      if (mounted) {
        ref.invalidate(userProfileProvider);
        _showMessage('Name updated.');
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          formatApiError(error, fallback: 'Could not update your name.'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    if (authState is! AuthAuthenticated) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.person_outline_rounded),
          title: const Text('Guest account'),
          subtitle: const Text('Sign in to view your account details.'),
        ),
      );
    }
    final profileAsync = ref.watch(userProfileProvider);

    return Card(
      child: profileAsync.when(
        loading: () => const ListTile(
          leading: CircleAvatar(child: Icon(Icons.person_outline_rounded)),
          title: Text('Loading profile...'),
        ),
        error: (error, _) => ListTile(
          leading: const Icon(Icons.person_outline_rounded),
          title: const Text('Could not load your account details.'),
          trailing: IconButton(
            tooltip: 'Retry',
            onPressed: () => ref.invalidate(userProfileProvider),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ),
        data: (profile) => Column(
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: AccountAvatarButton(key: ValueKey(profile.email)),
              title: Text(profile.name.isNotEmpty ? profile.name : 'Your name'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.email.isNotEmpty
                        ? profile.email
                        : 'Email address unavailable',
                  ),
                  if (profile.phone.isNotEmpty)
                    Text(
                      profile.phone,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              trailing: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : IconButton(
                      tooltip: 'Edit name',
                      onPressed: () => _editName(profile.name),
                      icon: const Icon(Icons.edit_outlined),
                    ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: _RatingMetricTile(
                      label: 'Customer rating',
                      rating: profile.customerRating,
                      totalReviews: profile.customerTotalReviews,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _RatingMetricTile(
                      label: 'Worker rating',
                      rating: profile.workerRating,
                      totalReviews: profile.workerTotalReviews,
                      completedJobs: profile.workerCompletedJobs,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RatingMetricTile extends StatelessWidget {
  const _RatingMetricTile({
    required this.label,
    required this.rating,
    required this.totalReviews,
    this.completedJobs,
  });

  final String label;
  final double? rating;
  final int totalReviews;
  final int? completedJobs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasRating = rating != null && (totalReviews > 0 || rating! > 0);
    final ratingText = hasRating ? rating!.toStringAsFixed(1) : '—';
    final detailText = totalReviews > 0
        ? '$totalReviews ${totalReviews == 1 ? 'review' : 'reviews'}'
              '${completedJobs != null && completedJobs! > 0 ? ' • $completedJobs jobs' : ''}'
        : completedJobs != null && completedJobs! > 0
        ? '$completedJobs jobs'
        : 'No reviews yet';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
              const SizedBox(width: 4),
              Text(
                ratingText,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            detailText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _RenameNameDialog extends StatefulWidget {
  const _RenameNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameNameDialog> createState() => _RenameNameDialogState();
}

class _RenameNameDialogState extends State<_RenameNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Update your name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        maxLength: 255,
        decoration: const InputDecoration(labelText: 'Name'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

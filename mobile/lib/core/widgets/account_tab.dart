import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/app_mode_provider.dart';
import '../../features/auth/providers/auth_provider.dart';
import 'account_avatar_button.dart';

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
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: isSignedIn
                ? const AccountAvatarButton()
                : CircleAvatar(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    child: Icon(
                      Icons.person_outline_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
            title: Text(isSignedIn ? 'Wedapola account' : 'Guest account'),
            subtitle: Text(
              isSignedIn
                  ? 'Your account is signed in'
                  : 'Sign in to access your account',
            ),
            trailing: isSignedIn
                ? null
                : const Icon(Icons.chevron_right_rounded),
            onTap: isSignedIn
                ? null
                : () => ref.read(authStateProvider.notifier).logout(),
          ),
        ),
        const SizedBox(height: 24),
        const _SectionHeading(title: 'Preferences'),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.work_outline_rounded),
                title: const Text('App mode'),
                subtitle: Text(
                  mode.role == AppRole.client ? 'Customer' : 'Worker',
                ),
                trailing: const Icon(Icons.swap_horiz_rounded),
                onTap: () => ref.read(appModeProvider.notifier).toggleRole(),
              ),
              const Divider(height: 1, indent: 56),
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

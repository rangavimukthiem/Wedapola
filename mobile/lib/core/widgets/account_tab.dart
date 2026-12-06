import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../../features/auth/providers/app_mode_provider.dart';
import '../../features/auth/providers/auth_provider.dart';
import 'account_avatar_button.dart';
import 'role_switch_action.dart';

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
  String? _name;
  String? _email;
  String? _error;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final response = await ref.read(dioProvider).get('/users/me');
      final data = response.data;
      final profile = data is Map ? data['profile'] : null;
      if (data is! Map || profile is! Map) {
        throw const FormatException(
          'The account profile response was invalid.',
        );
      }
      if (!mounted) return;
      setState(() {
        _name = profile['name']?.toString();
        _email = data['email']?.toString();
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error =
            error is DioException &&
                error.response?.data is Map &&
                error.response?.data['error'] is String
            ? error.response!.data['error'] as String
            : 'Could not load your account details.';
        _loading = false;
      });
    }
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _name ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update your name'),
        content: TextField(
          controller: controller,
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
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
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
        setState(() {
          _name = name;
          _error = null;
        });
        _showMessage('Name updated.');
      }
    } on DioException catch (error) {
      if (mounted) {
        final data = error.response?.data;
        _showMessage(
          data is Map && data['error'] is String
              ? data['error'] as String
              : 'Could not update your name.',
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
    ref.listen(authStateProvider, (previous, next) {
      if (next is AuthAuthenticated && previous is! AuthAuthenticated) {
        _loadProfile();
      }
    });
    if (authState is! AuthAuthenticated) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.person_outline_rounded),
          title: const Text('Guest account'),
          subtitle: const Text('Sign in to view your account details.'),
        ),
      );
    }

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: AccountAvatarButton(key: ValueKey(_email)),
        title: Text(
          _loading
              ? 'Loading profile...'
              : _name?.isNotEmpty == true
              ? _name!
              : 'Your name',
        ),
        subtitle: Text(_error ?? _email ?? 'Email address unavailable'),
        trailing: _saving
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : IconButton(
                tooltip: 'Edit name',
                onPressed: _loading ? null : _editName,
                icon: const Icon(Icons.edit_outlined),
              ),
      ),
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

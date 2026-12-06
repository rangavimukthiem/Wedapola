import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/location/location_service.dart';
import '../../../core/network/api_client.dart';
import '../providers/auth_provider.dart';

class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _avatar;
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
      final profile = data is Map ? data['customerProfile'] ?? data['profile'] : null;
      if (profile is Map) {
        _name.text = profile['name']?.toString() ?? '';
        _phone.text = profile['phone']?.toString() ?? '';
        _avatar = profile['avatar_url']?.toString() ?? profile['avatarUrl']?.toString();
      }
    } catch (_) {
      _error = 'Could not load your Google profile. Please try again.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    if (name.isEmpty || !RegExp(r'^[+0-9()\-\s]{7,20}$').hasMatch(phone)) {
      setState(() => _error = 'Enter your name and a valid phone number.');
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final position = await LocationService.getCurrentPosition();
      await ref.read(dioProvider).put('/users/me/onboarding', data: {
        'name': name,
        'phone': phone,
        'latitude': position.latitude,
        'longitude': position.longitude,
      });
      ref.read(authStateProvider.notifier).finishProfileSetup();
    } catch (error) {
      final message = error is DioException &&
              error.response?.data is Map &&
              error.response?.data['error'] is String
          ? error.response!.data['error'] as String
          : error.toString().replaceFirst('Exception: ', '');
      if (mounted) setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() { _name.dispose(); _phone.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFFE5F4F0), Color(0xFFF7F8F5), Color(0xFFFFF1DB)],
        )),
        child: SafeArea(child: Center(child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Card(
            elevation: 0, child: Padding(padding: const EdgeInsets.all(24), child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Center(child: CircleAvatar(radius: 38, backgroundColor: colors.primaryContainer,
                    backgroundImage: _avatar?.isNotEmpty == true ? NetworkImage(_avatar!) : null,
                    child: _avatar?.isNotEmpty == true ? null : Icon(Icons.person, size: 38, color: colors.primary))),
                  const SizedBox(height: 20),
                  Text('Let’s set up your account', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('We’ll use your details to connect you with trusted services nearby.'),
                  const SizedBox(height: 22),
                  TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Your name', prefixIcon: Icon(Icons.person_outline))),
                  const SizedBox(height: 12),
                  TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Mobile number', prefixIcon: Icon(Icons.phone_outlined))),
                  const SizedBox(height: 12),
                  Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: colors.secondaryContainer.withValues(alpha: .55), borderRadius: BorderRadius.circular(12)), child: const Row(children: [Icon(Icons.location_on_outlined), SizedBox(width: 10), Expanded(child: Text('Your device location helps find nearby workers and jobs. We’ll ask for access when you continue.'))])),
                  if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: TextStyle(color: colors.error))],
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving your details…' : 'Continue')),
                ]),
          )),
        )))),
      ),
    );
  }
}

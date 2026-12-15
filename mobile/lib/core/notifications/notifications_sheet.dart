import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../network/api_client.dart';
import '../network/api_error.dart';
import '../utils/auto_refresh.dart';
import '../utils/date_format.dart';

class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final bool isRead;
  final DateTime? createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.isRead,
    this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final read = json['is_read'];
    return AppNotification(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      type: json['type']?.toString() ?? 'INFO',
      title: json['title']?.toString() ?? 'Notification',
      body: json['body']?.toString() ?? '',
      isRead: read == true || read == 1 || read?.toString() == '1',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

final notificationsProvider = FutureProvider<List<AppNotification>>(
  (ref) async {
    final response = await ref.read(dioProvider).get('/kyc/notifications');
    if (response.data is! List) {
      throw const FormatException('Invalid notifications response.');
    }
    return (response.data as List)
        .whereType<Map>()
        .map((item) => AppNotification.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  },
  retry: (_, _) => null,
);

class NotificationsBellButton extends ConsumerStatefulWidget {
  const NotificationsBellButton({super.key});

  @override
  ConsumerState<NotificationsBellButton> createState() =>
      _NotificationsBellButtonState();
}

class _NotificationsBellButtonState
    extends ConsumerState<NotificationsBellButton> {
  late final AutoRefreshController _autoRefresh;

  @override
  void initState() {
    super.initState();
    _autoRefresh = AutoRefreshController(
      interval: const Duration(seconds: 20),
      shouldRefresh: () =>
          mounted && ref.read(authStateProvider) is AuthAuthenticated,
      onRefresh: () async {
        ref.invalidate(notificationsProvider);
      },
    )..start();
  }

  @override
  void dispose() {
    _autoRefresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(authStateProvider) is AuthAuthenticated;
    if (!isAuthenticated) return const SizedBox.shrink();

    final notificationsAsync = ref.watch(notificationsProvider);
    final unreadCount = notificationsAsync.maybeWhen(
      data: (items) => items.where((item) => !item.isRead).length,
      orElse: () => 0,
    );

    return IconButton(
      tooltip: 'Notifications',
      onPressed: () {
        ref.invalidate(notificationsProvider);
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => const _NotificationsSheet(),
        );
      },
      icon: Badge.count(
        count: unreadCount,
        isLabelVisible: unreadCount > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class _NotificationsSheet extends ConsumerStatefulWidget {
  const _NotificationsSheet();

  @override
  ConsumerState<_NotificationsSheet> createState() =>
      _NotificationsSheetState();
}

class _NotificationsSheetState extends ConsumerState<_NotificationsSheet> {
  bool _markingAll = false;

  Future<void> _markAsRead(AppNotification item) async {
    if (item.isRead) return;
    try {
      await ref.read(dioProvider).patch('/kyc/notifications/${item.id}/read');
      ref.invalidate(notificationsProvider);
    } catch (_) {
      // Ignore transient mark-read failures.
    }
  }

  Future<void> _markAllAsRead() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await ref.read(dioProvider).patch('/kyc/notifications/read-all');
      ref.invalidate(notificationsProvider);
    } catch (_) {
      // Ignore transient mark-all-read failures.
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  IconData _iconForType(String type, bool isRead) {
    if (type == 'NEW_JOB_LEAD') return Icons.radar_rounded;
    if (type == 'QUOTE_RECEIVED' || type == 'QUOTE_ACCEPTED') {
      return Icons.request_quote_outlined;
    }
    if (type.startsWith('JOB_')) return Icons.engineering_outlined;
    return isRead
        ? Icons.notifications_none_rounded
        : Icons.notifications_active_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final notificationsAsync = ref.watch(notificationsProvider);
    final hasUnread = notificationsAsync.maybeWhen(
      data: (items) => items.any((item) => !item.isRead),
      orElse: () => false,
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.9,
      builder: (context, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Notifications',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (hasUnread)
                  TextButton(
                    onPressed: _markingAll ? null : _markAllAsRead,
                    child: Text(_markingAll ? 'Marking...' : 'Mark all read'),
                  ),
                IconButton(
                  tooltip: 'Refresh notifications',
                  onPressed: () => ref.invalidate(notificationsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: notificationsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        formatApiError(
                          error,
                          fallback: 'Could not load notifications.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => ref.invalidate(notificationsProvider),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 48,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 8),
                          Text('No notifications yet.'),
                        ],
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  controller: scrollController,
                  padding: const EdgeInsets.all(12),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Card(
                      color: item.isRead
                          ? null
                          : Theme.of(
                              context,
                            ).colorScheme.primaryContainer.withValues(alpha: 0.35),
                      child: ListTile(
                        leading: Icon(
                          _iconForType(item.type, item.isRead),
                          color: item.isRead
                              ? Colors.grey
                              : Theme.of(context).colorScheme.primary,
                        ),
                        title: Text(
                          item.title,
                          style: TextStyle(
                            fontWeight: item.isRead
                                ? FontWeight.w500
                                : FontWeight.bold,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.body),
                            if (item.createdAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  formatDisplayDate(item.createdAt!),
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                        onTap: () => _markAsRead(item),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

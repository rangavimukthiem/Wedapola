import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/widgets/account_tab.dart';
import '../../../core/widgets/role_switch_action.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../../jobs/data/job_models.dart';
import '../../jobs/providers/active_job_provider.dart';
import '../data/home_repository.dart';
import '../providers/home_provider.dart';

class CustomerHomeScreen extends ConsumerStatefulWidget {
  const CustomerHomeScreen({super.key});

  @override
  ConsumerState<CustomerHomeScreen> createState() => _CustomerHomeScreenState();
}

class _CustomerHomeScreenState extends ConsumerState<CustomerHomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedTabIndex = 0;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(categoriesProvider);
    final techniciansAsync = ref.watch(availableTechniciansProvider);
    final selectedCat = ref.watch(selectedCategoryProvider);
    final activeJob = ref.watch(activeJobProvider);
    final customerRequestsAsync = _selectedTabIndex == 1
        ? ref.watch(customerRequestsProvider)
        : null;
    final mode = ref.watch(appModeProvider);

    return Scaffold(
      floatingActionButton: _selectedTabIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/post-job'),
              icon: const Icon(Icons.add_task_rounded),
              label: const Text('Post Job'),
            )
          : null,
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Wedapola',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
            ),
            Text(
              'වැඩකට කෙනෙක් • කෙනෙකුට වැඩක්',
              style: TextStyle(fontSize: 11, color: Color(0xFF687A75)),
            ),
          ],
        ),
        centerTitle: false,
        actions: [
          PopupMenuButton<AppLanguage>(
            tooltip: 'Language',
            icon: const Icon(Icons.translate_rounded),
            initialValue: mode.language,
            onSelected: (lang) =>
                ref.read(appModeProvider.notifier).setLanguage(lang),
            itemBuilder: (_) => AppLanguage.values
                .map((l) => PopupMenuItem(value: l, child: Text(l.label)))
                .toList(),
          ),
          TextButton.icon(
            onPressed: () => showRoleSwitchAction(context, ref),
            icon: const Icon(Icons.handyman_outlined),
            label: const Text('Offer services', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
      body: _selectedTabIndex == 0
          ? RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(categoriesProvider);
                ref.invalidate(availableTechniciansProvider);
              },
              child: CustomScrollView(
                slivers: [
                  if (activeJob != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Card(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: ListTile(
                            leading: Icon(
                              Icons.engineering_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            title: Text(
                              'Active Job #${activeJob.id} • ${activeJob.status.label}',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            subtitle: Text(activeJob.categoryName),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => context.push('/active-job'),
                          ),
                        ),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                      color: Colors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: _searchController,
                            style: const TextStyle(fontSize: 13),
                            decoration: InputDecoration(
                              hintText:
                                  'Search plumber, electrician, AC repair...',
                              prefixIcon: const Icon(Icons.search_rounded),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded),
                                      onPressed: () {
                                        _searchController.clear();
                                        ref
                                            .read(searchQueryProvider.notifier)
                                            .setQuery('');
                                        setState(() {});
                                      },
                                    )
                                  : null,
                              hintStyle: const TextStyle(fontSize: 13),
                              prefixIconConstraints: const BoxConstraints(
                                minWidth: 42,
                                minHeight: 42,
                              ),
                              suffixIconConstraints: const BoxConstraints(
                                minWidth: 40,
                                minHeight: 40,
                              ),
                              contentPadding: const EdgeInsets.symmetric(vertical: 9),
                              filled: true,
                              fillColor: const Color(0xFFF1F5F9),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onChanged: (val) => setState(() {}),
                            onSubmitted: (val) {
                              ref
                                  .read(searchQueryProvider.notifier)
                                  .setQuery(val);
                            },
                          ),
                          const SizedBox(height: 8),
                          categoriesAsync.when(
                            data: (cats) => DropdownButtonFormField<int?>(
                              initialValue: selectedCat,
                              isExpanded: true,
                              style: const TextStyle(fontSize: 13),
                              iconSize: 20,
                              decoration: const InputDecoration(
                                labelText: 'Service category',
                                prefixIcon: Icon(Icons.category_outlined),
                                labelStyle: TextStyle(fontSize: 13),
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                prefixIconConstraints: BoxConstraints(
                                  minWidth: 40,
                                  minHeight: 40,
                                ),
                                border: OutlineInputBorder(),
                              ),
                              items: [
                                const DropdownMenuItem<int?>(
                                  value: null,
                                  child: Text('All services'),
                                ),
                                ...cats.map(
                                  (category) => DropdownMenuItem<int?>(
                                    value: category.id,
                                    child: Text(
                                      category.nameEn,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              onChanged: (categoryId) => ref
                                  .read(selectedCategoryProvider.notifier)
                                  .select(categoryId),
                            ),
                            loading: () => const LinearProgressIndicator(),
                            error: (error, _) => Text(
                              'Could not load service categories: $error',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                    sliver: techniciansAsync.when(
                      data: (workers) {
                        if (workers.isEmpty) {
                          return const SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.engineering_outlined,
                                    size: 56,
                                    color: Colors.grey,
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    'No available workers found',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Try clearing your search or selecting another category.',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return SliverList.separated(
                          itemCount: workers.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) => _WorkerCard(
                            worker: workers[index],
                            onInquire: () => _openInquirySheet(
                              context,
                              workers[index],
                              selectedCat,
                            ),
                          ),
                        );
                      },
                      loading: () => const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      error: (err, _) => SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Text('Error loading workers: $err'),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : _selectedTabIndex == 1
          ? _buildCustomerJobsTab(customerRequestsAsync!)
          : const AccountTab(),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTabIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedTabIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'Explore',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'My jobs',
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

  Widget _buildCustomerJobsTab(
    AsyncValue<List<CustomerRequest>> requestsAsync,
  ) {
    return requestsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load your jobs.'),
              const SizedBox(height: 8),
              Text(
                error.toString(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(customerRequestsProvider),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (requests) => RefreshIndicator(
        onRefresh: () async => ref.invalidate(customerRequestsProvider),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Your jobs (${requests.length})',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                IconButton(
                  tooltip: 'Refresh jobs',
                  onPressed: () => ref.invalidate(customerRequestsProvider),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            if (requests.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  'No job requests yet. Post a job to connect with nearby workers.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ...requests.map(
                (request) => _CustomerRequestCard(request: request),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => context.push('/post-job'),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Post another job'),
            ),
          ],
        ),
      ),
    );
  }

  void _openInquirySheet(
    BuildContext context,
    TechnicianItem worker,
    int? categoryId,
  ) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool submitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Request Quote from ${worker.name}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Your Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number (+94...)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Describe the job',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: submitting
                    ? null
                    : () async {
                        if (nameCtrl.text.trim().isEmpty ||
                            phoneCtrl.text.trim().isEmpty ||
                            descCtrl.text.trim().isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please fill in all fields'),
                            ),
                          );
                          return;
                        }
                        setModalState(() => submitting = true);
                        try {
                          await ref
                              .read(homeRepositoryProvider)
                              .submitInquiry(
                                customerName: nameCtrl.text.trim(),
                                customerPhone: phoneCtrl.text.trim(),
                                description: descCtrl.text.trim(),
                                technicianId: worker.id,
                                categoryId: categoryId,
                              );
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Inquiry sent! The worker will contact you shortly.',
                                ),
                              ),
                            );
                          }
                        } catch (e) {
                          setModalState(() => submitting = false);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to send inquiry: $e'),
                              ),
                            );
                          }
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Send Request'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerRequestCard extends ConsumerStatefulWidget {
  const _CustomerRequestCard({required this.request});

  final CustomerRequest request;

  @override
  ConsumerState<_CustomerRequestCard> createState() =>
      _CustomerRequestCardState();
}

class _CustomerRequestCardState extends ConsumerState<_CustomerRequestCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ExpansionTile(
        onExpansionChanged: (expanded) => setState(() => _expanded = expanded),
        leading: const Icon(Icons.assignment_outlined),
        title: Text(
          '${request.categoryName} • Job #${request.id}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${request.statusLabel}${request.locationLabel.isEmpty ? '' : ' • ${request.locationLabel}'}'
          '${request.startDate == null || request.endDate == null ? '' : ' • ${_formatRequestDate(request.startDate!)} – ${_formatRequestDate(request.endDate!)}'}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(request.description),
                ),
                if (_expanded) ...[
                  const SizedBox(height: 12),
                  _RequestQuotes(requestId: request.id),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _formatRequestDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

class _RequestQuotes extends ConsumerWidget {
  const _RequestQuotes({required this.requestId});

  final int requestId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quotesAsync = ref.watch(requestQuotesProvider(requestId));
    return quotesAsync.when(
      loading: () => const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(),
        ),
      ),
      error: (error, _) => Row(
        children: [
          const Expanded(child: Text('Could not load quotes for this job.')),
          IconButton(
            tooltip: 'Retry loading quotes',
            onPressed: () => ref.invalidate(requestQuotesProvider(requestId)),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      data: (quotes) => quotes.isEmpty
          ? const Text('No quotes received yet.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Quotes (${quotes.length})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                ...quotes.map(
                  (quote) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.engineering_outlined),
                    title: Text(
                      '${quote.technicianName} • LKR ${quote.total.toStringAsFixed(0)}',
                    ),
                    subtitle: Text(
                      '${quote.kycBadge} • ETA: ${quote.etaText}'
                      '${quote.notes.isEmpty ? '' : '\n${quote.notes}'}',
                    ),
                    isThreeLine: quote.notes.isNotEmpty,
                  ),
                ),
              ],
            ),
    );
  }
}

Widget _workerInitial(Color primaryColor, String name) {
  return Text(
    name.isNotEmpty ? name[0].toUpperCase() : 'W',
    style: TextStyle(
      fontWeight: FontWeight.bold,
      fontSize: 18,
      color: primaryColor,
    ),
  );
}

class _WorkerCard extends StatelessWidget {
  final TechnicianItem worker;
  final VoidCallback onInquire;

  const _WorkerCard({required this.worker, required this.onInquire});

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final badgeColor = worker.verificationStatus == 'PRO'
        ? Colors.green
        : worker.verificationStatus == 'TRUSTED'
        ? primaryColor
        : Colors.orange;
    final badgeLabel = worker.verificationStatus == 'PRO'
        ? 'PRO VERIFIED'
        : worker.verificationStatus == 'TRUSTED'
        ? 'TRUSTED'
        : 'VERIFIED';

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: primaryColor.withValues(alpha: 0.12),
                  child:
                      worker.avatarUrl != null &&
                          worker.avatarUrl!.trim().isNotEmpty
                      ? ClipOval(
                          child: Image.network(
                            worker.avatarUrl!,
                          width: 40,
                          height: 40,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                _workerInitial(primaryColor, worker.name),
                          ),
                        )
                      : _workerInitial(primaryColor, worker.name),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        worker.name,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              badgeLabel,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: badgeColor,
                              ),
                            ),
                          ),
                          if (worker.distance != null)
                            Text(
                              '${worker.distance!.toStringAsFixed(1)} km away',
                              style: const TextStyle(
                        fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: Colors.amber,
                          size: 18,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          worker.rating.toStringAsFixed(1),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    Text(
                      '${worker.completedJobsCount} jobs',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (worker.bio.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                worker.bio,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.black87, fontSize: 12),
              ),
            ],
            if (worker.categoryNames.isNotEmpty) ...[
              const SizedBox(height: 7),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: worker.categoryNames
                    .map(
                      (c) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          c,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
              const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: worker.phone));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Copied ${worker.phone} to clipboard'),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      textStyle: const TextStyle(fontSize: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: const Icon(Icons.phone_outlined, size: 16),
                    label: Text(
                      worker.phone.isNotEmpty ? worker.phone : 'Contact',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      textStyle: const TextStyle(fontSize: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: onInquire,
                    icon: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 16,
                    ),
                    label: const Text('Request Quote'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

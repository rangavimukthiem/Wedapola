import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_error.dart';
import '../../../core/notifications/notifications_sheet.dart';
import '../../../core/utils/auto_refresh.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/widgets/account_tab.dart';
import '../../../core/widgets/role_switch_action.dart';
import '../../../core/profile/user_profile_provider.dart';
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
  Timer? _searchDebounce;
  late final AutoRefreshController _autoRefresh;
  String? _selectedCategoryText;
  TextEditingController? _searchFieldController;
  int _selectedTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _autoRefresh = AutoRefreshController(
      interval: const Duration(seconds: 25),
      shouldRefresh: () => mounted && _selectedTabIndex != 2,
      onRefresh: _refreshActiveTab,
    )..start();
  }

  Future<void> _refreshActiveTab() async {
    if (!mounted) return;
    if (_selectedTabIndex == 0) {
      if (ref.read(categoriesProvider).hasError) {
        ref.invalidate(categoriesProvider);
      }
      ref.invalidate(availableTechniciansProvider);
      if (ref.read(activeJobProvider) != null) {
        await ref.read(activeJobProvider.notifier).refreshActiveJobFromServer();
      }
    } else if (_selectedTabIndex == 1) {
      ref.invalidate(customerRequestsProvider);
      final hasBooked =
          ref.read(customerRequestsProvider).asData?.value.any(
            (r) => r.status != 'REQUESTED' && r.status != 'QUOTED',
          ) ??
          false;
      if (hasBooked) {
        ref.invalidate(customerJobsProvider);
      }
    }
  }

  @override
  void dispose() {
    _autoRefresh.dispose();
    _searchDebounce?.cancel();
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
          const NotificationsBellButton(),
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
                          categoriesAsync.when(
                            data: (categories) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Autocomplete<ServiceCategory>(
                                  initialValue: TextEditingValue(
                                    text: _selectedCategoryText ?? '',
                                  ),
                                  displayStringForOption: (category) =>
                                      category.nameEn,
                                  optionsBuilder: (value) {
                                    final query = value.text
                                        .trim()
                                        .toLowerCase();
                                    if (query.isEmpty) return const [];
                                    return categories.where(
                                      (category) =>
                                          category.nameEn
                                              .toLowerCase()
                                              .contains(query) ||
                                          category.nameSi
                                              .toLowerCase()
                                              .contains(query) ||
                                          category.groupNameEn
                                              .toLowerCase()
                                              .contains(query),
                                    );
                                  },
                                  onSelected: (category) {
                                    _searchDebounce?.cancel();
                                    _selectedCategoryText = category.nameEn;
                                    ref
                                        .read(selectedCategoryProvider.notifier)
                                        .select(category.id);
                                    ref
                                        .read(searchQueryProvider.notifier)
                                        .setQuery('');
                                  },
                                  fieldViewBuilder: (
                                    context,
                                    controller,
                                    focusNode,
                                    onFieldSubmitted,
                                  ) {
                                    _searchFieldController = controller;
                                    return TextField(
                                      controller: controller,
                                      focusNode: focusNode,
                                      style: const TextStyle(fontSize: 13),
                                      decoration: InputDecoration(
                                        hintText:
                                            'Search services or categories...',
                                        prefixIcon: const Icon(
                                          Icons.search_rounded,
                                        ),
                                        suffixIcon: controller.text.isNotEmpty
                                            ? IconButton(
                                                tooltip:
                                                    'Clear search and category',
                                                icon: const Icon(
                                                  Icons.clear_rounded,
                                                ),
                                                onPressed: () {
                                                  controller.clear();
                                                  _selectedCategoryText = null;
                                                  ref
                                                      .read(
                                                        selectedCategoryProvider
                                                            .notifier,
                                                      )
                                                      .select(null);
                                                  ref
                                                      .read(
                                                        searchQueryProvider
                                                            .notifier,
                                                      )
                                                      .setQuery('');
                                                  setState(() {});
                                                },
                                              )
                                            : null,
                                        hintStyle: const TextStyle(
                                          fontSize: 13,
                                        ),
                                        prefixIconConstraints:
                                            const BoxConstraints(
                                              minWidth: 42,
                                              minHeight: 42,
                                            ),
                                        suffixIconConstraints:
                                            const BoxConstraints(
                                              minWidth: 40,
                                              minHeight: 40,
                                            ),
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 9,
                                            ),
                                        filled: true,
                                        fillColor: const Color(0xFFF1F5F9),
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                      onChanged: (value) {
                                        final isSelectedCategory =
                                            value == _selectedCategoryText;
                                        if (!isSelectedCategory &&
                                            selectedCat != null) {
                                          _selectedCategoryText = null;
                                          ref
                                              .read(
                                                selectedCategoryProvider
                                                    .notifier,
                                              )
                                              .select(null);
                                        }
                                        _searchDebounce?.cancel();
                                        if (isSelectedCategory) {
                                          ref
                                              .read(
                                                searchQueryProvider.notifier,
                                              )
                                              .setQuery('');
                                        } else {
                                          _searchDebounce = Timer(
                                            const Duration(milliseconds: 300),
                                            () => ref
                                                .read(
                                                  searchQueryProvider.notifier,
                                                )
                                                .setQuery(value),
                                          );
                                        }
                                        setState(() {});
                                      },
                                      onSubmitted: (_) => onFieldSubmitted(),
                                    );
                                  },
                                  optionsViewBuilder:
                                      (context, onSelected, options) {
                                        final matches = options.toList();
                                        return Align(
                                          alignment: Alignment.topLeft,
                                          child: Material(
                                            color: Colors.white,
                                            elevation: 8,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                maxHeight: 280,
                                                maxWidth: 500,
                                              ),
                                              child: ListView.builder(
                                                padding: EdgeInsets.zero,
                                                shrinkWrap: true,
                                                itemCount: matches.length,
                                                itemBuilder: (context, index) {
                                                  final category =
                                                      matches[index];
                                                  return ListTile(
                                                    dense: true,
                                                    leading: const Icon(
                                                      Icons.category_outlined,
                                                      color: Color(0xFF52615C),
                                                    ),
                                                    title: Text(
                                                      category.nameEn,
                                                      style: const TextStyle(
                                                        color: Color(
                                                          0xFF17211E,
                                                        ),
                                                      ),
                                                    ),
                                                    subtitle:
                                                        category
                                                            .groupNameEn
                                                            .isEmpty
                                                        ? null
                                                        : Text(
                                                            category
                                                                .groupNameEn,
                                                            style:
                                                                const TextStyle(
                                                                  color: Color(
                                                                    0xFF687A75,
                                                                  ),
                                                                ),
                                                          ),
                                                    onTap: () =>
                                                        onSelected(category),
                                                  );
                                                },
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                ),
                                if (categories.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 36,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: categories.length + 1,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(width: 6),
                                      itemBuilder: (context, index) {
                                        if (index == 0) {
                                          return ChoiceChip(
                                            label: const Text('All services'),
                                            selected: selectedCat == null,
                                            visualDensity:
                                                VisualDensity.compact,
                                            onSelected: (_) {
                                              _searchDebounce?.cancel();
                                              _selectedCategoryText = null;
                                              _searchFieldController?.clear();
                                              ref
                                                  .read(
                                                    selectedCategoryProvider
                                                        .notifier,
                                                  )
                                                  .select(null);
                                              ref
                                                  .read(
                                                    searchQueryProvider
                                                        .notifier,
                                                  )
                                                  .setQuery('');
                                              setState(() {});
                                            },
                                          );
                                        }
                                        final category = categories[index - 1];
                                        final isSelected =
                                            selectedCat == category.id;
                                        return ChoiceChip(
                                          label: Text(category.nameEn),
                                          selected: isSelected,
                                          visualDensity: VisualDensity.compact,
                                          onSelected: (_) {
                                            _searchDebounce?.cancel();
                                            if (isSelected) {
                                              _selectedCategoryText = null;
                                              _searchFieldController?.clear();
                                              ref
                                                  .read(
                                                    selectedCategoryProvider
                                                        .notifier,
                                                  )
                                                  .select(null);
                                            } else {
                                              _selectedCategoryText =
                                                  category.nameEn;
                                              _searchFieldController?.text =
                                                  category.nameEn;
                                              ref
                                                  .read(
                                                    selectedCategoryProvider
                                                        .notifier,
                                                  )
                                                  .select(category.id);
                                              ref
                                                  .read(
                                                    searchQueryProvider
                                                        .notifier,
                                                  )
                                                  .setQuery('');
                                            }
                                            setState(() {});
                                          },
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            loading: () => const LinearProgressIndicator(),
                            error: (_, _) => Row(
                              children: [
                                const Expanded(
                                  child: Text('Could not load service categories.'),
                                ),
                                IconButton(
                                  tooltip: 'Retry categories',
                                  onPressed: () => ref.invalidate(categoriesProvider),
                                  icon: const Icon(Icons.refresh_rounded),
                                ),
                              ],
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
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) => _WorkerCard(
                            worker: workers[index],
                            onTapDetails: () => _openWorkerDetailsSheet(
                              context,
                              workers[index],
                              selectedCat,
                            ),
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
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.cloud_off_rounded,
                                  size: 48,
                                  color: Colors.grey,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  formatApiError(
                                    err,
                                    fallback: 'Could not load nearby workers.',
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => ref.invalidate(
                                    availableTechniciansProvider,
                                  ),
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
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
    final hasBookedRequests =
        requestsAsync.asData?.value.any(
          (r) => r.status != 'REQUESTED' && r.status != 'QUOTED',
        ) ??
        false;
    final bookedJobs = hasBookedRequests
        ? (ref.watch(customerJobsProvider).asData?.value ??
              const <CustomerJobRecord>[])
        : const <CustomerJobRecord>[];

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
                formatApiError(error, fallback: 'Could not load your jobs.'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () {
                  ref.invalidate(customerRequestsProvider);
                  ref.invalidate(customerJobsProvider);
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (requests) {
        final bookedRequestIds = bookedJobs.map((j) => j.requestId).toSet();
        final unbookedRequests = requests
            .where((r) => !bookedRequestIds.contains(r.id))
            .toList();

        final activeJobs = bookedJobs.where((j) => j.isActive).toList();
        final completedJobs = bookedJobs.where((j) => j.isCompleted).toList();
        final cancelledJobs = bookedJobs
            .where((j) => j.isCancelledOrDisputed)
            .toList();

        final activeRequests = unbookedRequests
            .where((r) => r.isActive)
            .toList();
        final completedRequests = unbookedRequests
            .where((r) => r.isCompleted)
            .toList();
        final cancelledRequests = unbookedRequests
            .where((r) => r.isCancelledOrDisputed)
            .toList();

        final activeCount = activeJobs.length + activeRequests.length;
        final completedCount =
            completedJobs.length + completedRequests.length;
        final cancelledCount =
            cancelledJobs.length + cancelledRequests.length;

        return DefaultTabController(
          length: 3,
          child: Column(
            children: [
              Material(
                color: Theme.of(context).colorScheme.surface,
                child: TabBar(
                  tabs: [
                    Tab(text: 'Active ($activeCount)'),
                    Tab(text: 'Completed ($completedCount)'),
                    Tab(text: 'Cancelled ($cancelledCount)'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _customerJobsList(
                      children: [
                        ...activeJobs.map(
                          (job) => _customerJobCard(job, requests),
                        ),
                        ...activeRequests.map(
                          (request) => _CustomerRequestCard(request: request),
                        ),
                        if (activeCount == 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 28),
                            child: Text(
                              'No active job requests yet. Post a job to connect with nearby workers.',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/post-job'),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Post another job'),
                        ),
                      ],
                    ),
                    _customerJobsList(
                      children: [
                        if (completedCount == 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 28),
                            child: Text(
                              'Completed jobs will appear here.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        else ...[
                          ...completedJobs.map(
                            (job) => _customerJobCard(job, requests),
                          ),
                          ...completedRequests.map(
                            (request) =>
                                _CustomerRequestCard(request: request),
                          ),
                        ],
                      ],
                    ),
                    _customerJobsList(
                      children: [
                        if (cancelledCount == 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 28),
                            child: Text(
                              'Cancelled or expired jobs will appear here.',
                              textAlign: TextAlign.center,
                            ),
                          )
                        else ...[
                          ...cancelledJobs.map(
                            (job) => _customerJobCard(
                              job,
                              requests,
                              cancelled: true,
                            ),
                          ),
                          ...cancelledRequests.map(
                            (request) =>
                                _CustomerRequestCard(request: request),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _customerJobsList({required List<Widget> children}) => RefreshIndicator(
    onRefresh: () async {
      ref.invalidate(customerRequestsProvider);
      ref.invalidate(customerJobsProvider);
    },
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Refresh jobs',
              onPressed: () {
                ref.invalidate(customerRequestsProvider);
                ref.invalidate(customerJobsProvider);
              },
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        ...children,
      ],
    ),
  );

  Widget _customerJobCard(
    CustomerJobRecord job,
    List<CustomerRequest> requests, {
    bool cancelled = false,
  }) {
    CustomerRequest? matchingRequest;
    for (final req in requests) {
      if (req.id == job.requestId) {
        matchingRequest = req;
        break;
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: cancelled
              ? const Color(0xFFFFEBEE)
              : job.isCompleted
              ? const Color(0xFFE8F5E9)
              : Theme.of(context).colorScheme.primaryContainer,
          child: Icon(
            cancelled
                ? Icons.cancel_outlined
                : job.isCompleted
                ? Icons.task_alt_rounded
                : Icons.engineering_rounded,
            color: cancelled
                ? Theme.of(context).colorScheme.error
                : job.isCompleted
                ? Colors.green
                : Theme.of(context).colorScheme.primary,
          ),
        ),
        title: Text(
          '${matchingRequest?.categoryName ?? 'Service job'} • Job #${job.id}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text('${job.workerName} • ${job.jobStatus.label}'),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'LKR ${job.agreedTotal.toStringAsFixed(0)}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (!cancelled) const Icon(Icons.chevron_right_rounded, size: 18),
          ],
        ),
        onTap: cancelled
            ? null
            : () async {
                await ref
                    .read(activeJobProvider.notifier)
                    .loadCustomerJob(job, matchingRequest: matchingRequest);
                if (mounted) context.push('/active-job');
              },
      ),
    );
  }

  Future<void> _openWorkerDetailsSheet(
    BuildContext context,
    TechnicianItem worker,
    int? categoryId,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  child: Text(
                    worker.name.isNotEmpty
                        ? worker.name[0].toUpperCase()
                        : 'W',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        worker.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${worker.verificationStatus} • ★ ${worker.rating.toStringAsFixed(1)} (${worker.totalReviews} reviews) • ${worker.completedJobsCount} jobs',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (worker.distance != null)
                        Text(
                          '${worker.distance!.toStringAsFixed(1)} km away',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (worker.bio.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(worker.bio),
            ],
            if (worker.categoryNames.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: worker.categoryNames
                    .map((c) => Chip(label: Text(c)))
                    .toList(),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetContext);
                  _openInquirySheet(context, worker, categoryId);
                },
                icon: const Icon(Icons.chat_bubble_outline_rounded),
                label: const Text('Get a quotation'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openInquirySheet(
    BuildContext context,
    TechnicianItem worker,
    int? categoryId,
  ) async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _InquirySheet(worker: worker, categoryId: categoryId),
    );
    if (sent == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Quotation request sent successfully.')),
      );
    }
  }
}

class _InquirySheet extends ConsumerStatefulWidget {
  const _InquirySheet({required this.worker, required this.categoryId});
  final TechnicianItem worker;
  final int? categoryId;

  @override
  ConsumerState<_InquirySheet> createState() => _InquirySheetState();
}

class _InquirySheetState extends ConsumerState<_InquirySheet> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  bool _submitting = false;
  bool _loadingProfile = true;

  @override
  void initState() {
    super.initState();
    _prefillFromAccount();
  }

  Future<void> _prefillFromAccount() async {
    try {
      final profile = await ref.read(userProfileProvider.future);
      if (!mounted) return;
      if (_nameCtrl.text.isEmpty) _nameCtrl.text = profile.name;
      if (_phoneCtrl.text.isEmpty) _phoneCtrl.text = profile.phone;
    } catch (_) {
      // The fields remain editable so the request can still be completed.
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _descriptionCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nameCtrl.text.trim().isEmpty ||
        _phoneCtrl.text.trim().isEmpty ||
        _descriptionCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      await ref.read(homeRepositoryProvider).submitInquiry(
        customerName: _nameCtrl.text.trim(),
        customerPhone: _phoneCtrl.text.trim(),
        description: _descriptionCtrl.text.trim(),
        technicianId: widget.worker.id,
        categoryId: widget.categoryId,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not send quote request: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Request a quote from ${widget.worker.name}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            if (_loadingProfile) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              enabled: !_submitting,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Your name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _phoneCtrl,
              enabled: !_submitting,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone number'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _descriptionCtrl,
              enabled: !_submitting,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Describe the work'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                child: Text(_submitting ? 'Sending...' : 'Send quote request'),
              ),
            ),
          ],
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
          '${request.startDate == null || request.endDate == null ? '' : ' • ${formatIsoDate(request.startDate!)} – ${formatIsoDate(request.endDate!)}'}',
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
                if (request.canAcceptQuotes) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () async {
                        await ref
                            .read(activeJobProvider.notifier)
                            .loadCustomerRequest(request);
                        if (context.mounted) context.push('/active-job');
                      },
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: const Text('Open quotes screen'),
                    ),
                  ),
                ],
                if (_expanded) ...[
                  const SizedBox(height: 8),
                  _RequestQuotes(request: request),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RequestQuotes extends ConsumerWidget {
  const _RequestQuotes({required this.request});

  final CustomerRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quotesAsync = ref.watch(requestQuotesProvider(request.id));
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
            onPressed: () =>
                ref.invalidate(requestQuotesProvider(request.id)),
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
                    trailing: request.canAcceptQuotes
                        ? TextButton(
                            onPressed: () async {
                              final notifier = ref.read(
                                activeJobProvider.notifier,
                              );
                              await notifier.loadCustomerRequest(request);
                              try {
                                await notifier.acceptQuote(quote);
                                if (context.mounted) {
                                  context.push('/active-job');
                                }
                              } catch (error) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        formatApiError(
                                          error,
                                          fallback: 'Could not accept quote.',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: const Text('Accept'),
                          )
                        : null,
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
  final VoidCallback onTapDetails;

  const _WorkerCard({
    required this.worker,
    required this.onInquire,
    required this.onTapDetails,
  });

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
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapDetails,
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
                          if (worker.isFeatured)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF3E0),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFFFB74D),
                                ),
                              ),
                              child: const Text(
                                'FEATURED',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFE65100),
                                ),
                              ),
                            ),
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
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  textStyle: const TextStyle(fontSize: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: onInquire,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: const Text('Get a quotation'),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

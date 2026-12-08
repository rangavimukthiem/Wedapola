import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/widgets/role_switch_action.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../data/job_models.dart';
import '../providers/active_job_provider.dart';

class ActiveJobScreen extends ConsumerStatefulWidget {
  const ActiveJobScreen({super.key});

  @override
  ConsumerState<ActiveJobScreen> createState() => _ActiveJobScreenState();
}

class _ActiveJobScreenState extends ConsumerState<ActiveJobScreen> {
  final _pinCtrl = TextEditingController();
  int _selectedStars = 5;
  int? _acceptingQuoteId;
  bool _updatingJob = false;
  final Set<String> _selectedTags = {'⏱️ On Time • වේලාවට පැමිණියා'};
  Timer? _quoteRefreshTimer;

  static const List<String> _bilingualChips = [
    '⏱️ On Time • වේලාවට පැමිණියා',
    '💰 Fair Price • සාධාරණ මිල',
    '🧹 Neat Work • පිරිසිදු වැඩ',
    '🙏 Polite • විනීතයි',
    '🧰 Proper Tools • නිවැරදි උපකරණ',
  ];

  @override
  void initState() {
    super.initState();
    _quoteRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      final job = ref.read(activeJobProvider);
      if (job == null) return;
      if (job.status == JobStatus.openForQuotes &&
          ref.read(appModeProvider).role == AppRole.client) {
        ref.invalidate(requestQuotesProvider(job.id));
      } else if (job.status.index >= JobStatus.accepted.index &&
          job.status != JobStatus.completed &&
          job.status != JobStatus.reviewed) {
        ref.read(activeJobProvider.notifier).refreshActiveJobFromServer();
      }
    });
  }

  @override
  void dispose() {
    _quoteRefreshTimer?.cancel();
    _pinCtrl.dispose();
    super.dispose();
  }

  String _quotesLoadError(Object error) {
    if (error is DioException) {
      final responseData = error.response?.data;
      if (responseData is Map && responseData['error'] is String) {
        return responseData['error'] as String;
      }
      if (error.response == null) {
        return 'Cannot reach the Wedapola API. Check your connection.';
      }
      return 'Could not load quotes (HTTP ${error.response?.statusCode}).';
    }
    return 'Could not load quotes: $error';
  }

  Future<void> _acceptQuote(QuoteItem quote) async {
    setState(() => _acceptingQuoteId = quote.id);
    try {
      await ref.read(activeJobProvider.notifier).acceptQuote(quote);
    } catch (error) {
      if (mounted) {
        final message =
            error is DioException &&
                error.response?.data is Map &&
                error.response?.data['error'] is String
            ? error.response!.data['error'] as String
            : error.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not accept quote: $message')),
        );
      }
    } finally {
      if (mounted) setState(() => _acceptingQuoteId = null);
    }
  }

  Future<void> _runJobAction(Future<void> Function() action) async {
    if (_updatingJob) return;
    setState(() => _updatingJob = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        final responseData = error is DioException ? error.response?.data : null;
        final message = responseData is Map && responseData['error'] is String
            ? responseData['error'] as String
            : error.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update job: $message')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingJob = false);
    }
  }

  Future<void> _verifyStartPin(ActiveJobNotifier notifier) async {
    if (_updatingJob) return;
    setState(() => _updatingJob = true);
    try {
      final valid = await notifier.verifyPinAndStart(_pinCtrl.text);
      if (!valid && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That PIN did not match. Ask the client to check it.')),
        );
      }
    } catch (error) {
      if (mounted) {
        final responseData = error is DioException ? error.response?.data : null;
        final message = responseData is Map && responseData['error'] is String
            ? responseData['error'] as String
            : error.toString().replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start job: $message')),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingJob = false);
    }
  }

  Future<void> _openWhatsApp(String phone, String contactName) async {
    var number = phone.replaceAll(RegExp(r'\D'), '');
    if (number.startsWith('00')) number = number.substring(2);
    if (number.startsWith('0')) number = '94${number.substring(1)}';
    final uri = Uri.https('wa.me', '/$number', {
      'text': 'Hi $contactName, I am contacting you about our Wedapola job.',
    });
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open WhatsApp: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = ref.watch(activeJobProvider);
    final mode = ref.watch(appModeProvider);
    final isWorker = mode.role == AppRole.worker;

    if (job == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Active Job')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.assignment_outlined,
                size: 64,
                color: Colors.grey,
              ),
              const SizedBox(height: 12),
              const Text(
                'No active job right now',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(200, 44),
                ),
                onPressed: () => context.go('/'),
                child: const Text('Back to Home'),
              ),
            ],
          ),
        ),
      );
    }

    final quotesAsync = !isWorker && job.status == JobStatus.openForQuotes
        ? ref.watch(requestQuotesProvider(job.id))
        : null;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: Text('Job #${job.id} • ${isWorker ? "Worker" : "Client"}'),
        actions: [
          IconButton(
            tooltip: 'Back to home',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.home_rounded),
          ),
          TextButton.icon(
            onPressed: () => showRoleSwitchAction(context, ref),
            icon: const Icon(Icons.swap_horiz_rounded, color: Colors.white),
            label: Text(
              isWorker ? 'Find a service' : 'Offer services',
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildStatusHeader(job, isWorker),
          const SizedBox(height: 14),
          _buildDetailsCard(job, isWorker),
          const SizedBox(height: 14),
          _buildStageBody(context, job, isWorker, quotesAsync),
        ],
      ),
    );
  }

  Widget _buildStatusHeader(ActiveJob job, bool isWorker) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0066FF), Color(0xFF0284C7)],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.bolt_rounded, color: Colors.white, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.status.label.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  job.categoryName,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              isWorker ? 'Live job' : 'Live updates',
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard(ActiveJob job, bool isWorker) {
    final contactName = isWorker
        ? job.clientName
        : (job.workerName ?? 'Awaiting Worker');
    final contactPhone = isWorker ? job.clientPhone : (job.workerPhone ?? '');

    return Card(
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              job.description,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Chip(
                  avatar: const Icon(Icons.location_on_outlined, size: 16),
                  label: Text(job.locationLabel),
                ),
                if (job.equipmentProvided)
                  const Chip(label: Text('🧰 Equipment Provided')),
                if (job.nearHazard)
                  const Chip(
                    backgroundColor: Color(0xFFFFEBEE),
                    label: Text(
                      '⚠️ Near Power/Roof Hazard',
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
              ],
            ),
            if (job.status.index >= JobStatus.accepted.index &&
                contactPhone.isNotEmpty) ...[
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          contactName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          contactPhone,
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Copy Phone / Call',
                    icon: const Icon(Icons.call_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: contactPhone));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Copied $contactPhone')),
                      );
                    },
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                    ),
                    tooltip: 'Open WhatsApp chat',
                    icon: const Icon(Icons.chat_rounded, color: Colors.white),
                    onPressed: () => _openWhatsApp(contactPhone, contactName),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStageBody(
    BuildContext context,
    ActiveJob job,
    bool isWorker,
    AsyncValue<List<QuoteItem>>? quotesAsync,
  ) {
    final notifier = ref.read(activeJobProvider.notifier);

    switch (job.status) {
      case JobStatus.openForQuotes:
        if (isWorker) {
          if (job.quotes.isEmpty) {
            return const Card(
              color: Colors.white,
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Waiting for quotes on this service request.'),
              ),
            );
          }
          return Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text(
                    'Your quote is with the customer. You will see an update when they choose a worker.',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Incoming Quotes',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  tooltip: 'Refresh quotes',
                  onPressed: () =>
                      ref.invalidate(requestQuotesProvider(job.id)),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            const SizedBox(height: 10),
            quotesAsync!.when(
              data: (quotes) => quotes.isEmpty
                  ? const Card(
                      color: Colors.white,
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'Your request is posted. Worker quotes will appear here.',
                        ),
                      ),
                    )
                  : Column(
                      children: quotes
                          .map(
                            (q) => Card(
                              color: Colors.white,
                              margin: const EdgeInsets.only(bottom: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          q.technicianName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        Text(
                                          'LKR ${q.total.toStringAsFixed(0)}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Color(0xFF0066FF),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '★ ${q.rating} • ${q.kycBadge} • ETA: ${q.etaText}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.black54,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      q.notes,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                    const SizedBox(height: 10),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        minimumSize: const Size(
                                          double.infinity,
                                          42,
                                        ),
                                      ),
                                      onPressed: _acceptingQuoteId == null
                                          ? () => _acceptQuote(q)
                                          : null,
                                      child: Text(
                                        _acceptingQuoteId == q.id
                                            ? 'Accepting...'
                                            : 'Accept Quote',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
              loading: () => const Card(
                color: Colors.white,
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (error, _) => Card(
                color: Colors.white,
                child: ListTile(
                  title: const Text('Could not load quotes'),
                  subtitle: Text(_quotesLoadError(error)),
                  trailing: IconButton(
                    tooltip: 'Retry',
                    onPressed: () =>
                        ref.invalidate(requestQuotesProvider(job.id)),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ),
              ),
            ),
          ],
        );

      case JobStatus.accepted:
      case JobStatus.onTheWay:
      case JobStatus.arrived:
        if (!isWorker) {
          return Card(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text(
                    'Share this 4-Digit Start PIN when worker arrives',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE3F2FD),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      job.startPin,
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 8,
                        color: Color(0xFF0066FF),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (job.status == JobStatus.accepted)
                  ElevatedButton.icon(
                    onPressed: _updatingJob
                        ? null
                        : () => _runJobAction(notifier.markOnTheWay),
                    icon: const Icon(Icons.directions_run_rounded),
                    label: const Text('Tap "On My Way"'),
                  ),
                if (job.status == JobStatus.onTheWay)
                  ElevatedButton.icon(
                    onPressed: _updatingJob
                        ? null
                        : () => _runJobAction(notifier.markArrived),
                    icon: const Icon(Icons.place_rounded),
                    label: const Text('Tap "Arrived at Site"'),
                  ),
                if (job.status == JobStatus.arrived) ...[
                  const Text(
                    'Enter Client 4-Digit Start PIN',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _pinCtrl,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      hintText: '4-digit PIN (e.g. from Client screen)',
                    ),
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _updatingJob ? null : () => _verifyStartPin(notifier),
                    child: Text(_updatingJob ? 'Checking PIN...' : 'Verify PIN & Start Work'),
                  ),
                ],
              ],
            ),
          ),
        );

      case JobStatus.inProgress:
        return Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.timer_rounded, color: Colors.green),
                    const SizedBox(width: 8),
                    Text(
                      'Work In Progress (Started ${job.startedAt != null ? "${job.startedAt!.hour}:${job.startedAt!.minute.toString().padLeft(2, "0")}" : "now"})',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Agreed Base Quote: LKR ${job.baseQuoteTotal.toStringAsFixed(0)}',
                ),
                Text(
                  'Approved Extras: LKR ${job.approvedExtraCost.toStringAsFixed(0)}',
                ),
                if (job.pendingExtraCost > 0 && !isWorker) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Extra Material Request: LKR ${job.pendingExtraCost.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          job.pendingExtraReason ?? 'Additional parts needed',
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () =>
                                    notifier.approveExtraCost(false),
                                child: const Text('Decline'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                ),
                                onPressed: () =>
                                    notifier.approveExtraCost(true),
                                child: const Text('Approve Extra'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                if (isWorker) ...[
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => notifier.requestExtraCost(
                      850,
                      'Replacement capacitor / wiring fuse',
                    ),
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Request Extra Parts Cost (+LKR 850)'),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: _updatingJob
                        ? null
                        : () => _runJobAction(notifier.markAfterPhotoAndComplete),
                    icon: const Icon(Icons.task_alt_rounded),
                    label: const Text(
                      'Mark work completed',
                    ),
                  ),
                ],
              ],
            ),
          ),
        );

      case JobStatus.pendingPayment:
        return Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Final Bill Summary',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Total Payable: LKR ${job.finalBillTotal.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0066FF),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () => notifier.confirmPayment(),
                  icon: const Icon(Icons.payments_rounded),
                  label: Text(
                    isWorker
                        ? 'Confirm Cash / LankaQR Received'
                        : 'Pay Cash or LankaQR & Confirm',
                  ),
                ),
              ],
            ),
          ),
        );

      case JobStatus.completed:
      case JobStatus.reviewed:
        return Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isWorker
                      ? 'Rate Client (2-Way Feedback)'
                      : '15-Second Rating & Behavior Tags',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (i) => IconButton(
                      icon: Icon(
                        i < _selectedStars
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: Colors.amber,
                        size: 36,
                      ),
                      onPressed: () => setState(() => _selectedStars = i + 1),
                    ),
                  ),
                ),
                if (!isWorker) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _bilingualChips.map((chip) {
                      final active = _selectedTags.contains(chip);
                      return FilterChip(
                        label: Text(chip, style: const TextStyle(fontSize: 12)),
                        selected: active,
                        onSelected: (v) => setState(() {
                          if (v) {
                            _selectedTags.add(chip);
                          } else {
                            _selectedTags.remove(chip);
                          }
                        }),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () async {
                    await notifier.submitReview(isClient: !isWorker);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Thank you! Review saved.'),
                        ),
                      );
                    }
                  },
                  child: const Text('Submit Rating'),
                ),
                if (job.status == JobStatus.reviewed) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await notifier.clearJob();
                      if (context.mounted) context.go('/');
                    },
                    icon: const Icon(Icons.replay_rounded),
                    label: const Text('Done • Rebook / Back to Home'),
                  ),
                ],
              ],
            ),
          ),
        );
    }
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/ads/contact_interstitial.dart';
import '../../../core/network/api_error.dart';
import '../../../core/utils/auto_refresh.dart';
import '../../auth/providers/app_mode_provider.dart';
import '../../worker/providers/monetization_provider.dart';
import '../data/job_models.dart';
import '../providers/active_job_provider.dart';

class ActiveJobScreen extends ConsumerStatefulWidget {
  const ActiveJobScreen({super.key});

  @override
  ConsumerState<ActiveJobScreen> createState() => _ActiveJobScreenState();
}

class _ActiveJobScreenState extends ConsumerState<ActiveJobScreen> {
  final _pinCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  final _imagePicker = ImagePicker();
  int _selectedStars = 5;
  int? _acceptingQuoteId;
  bool _updatingJob = false;
  bool _revealingContact = false;
  final Set<String> _revealedContacts = {};
  String? _uploadingPhotoType;
  final Set<String> _selectedTags = {'⏱️ On Time • වේලාවට පැමිණියා'};
  late final AutoRefreshController _autoRefresh;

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
    _autoRefresh = AutoRefreshController(
      interval: const Duration(seconds: 15),
      shouldRefresh: () => mounted && ref.read(activeJobProvider) != null,
      onRefresh: () async {
        final job = ref.read(activeJobProvider);
        if (job == null) return;
        if (job.status == JobStatus.openForQuotes &&
            ref.read(appModeProvider).role == AppRole.client) {
          ref.invalidate(requestQuotesProvider(job.id));
        } else if (job.status.index >= JobStatus.accepted.index &&
            job.status != JobStatus.reviewed) {
          await ref.read(activeJobProvider.notifier).refreshActiveJobFromServer();
        }
      },
    )..start();
  }

  @override
  void dispose() {
    _autoRefresh.dispose();
    _pinCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _acceptQuote(QuoteItem quote) async {
    setState(() => _acceptingQuoteId = quote.id);
    try {
      await ref.read(activeJobProvider.notifier).acceptQuote(quote);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not accept quote: ${formatApiError(error, fallback: 'Please try again.')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _acceptingQuoteId = null);
    }
  }

  Future<void> _revealContact(ActiveJob job, bool isWorker) async {
    final key = '${job.id}:${isWorker ? 'worker' : 'client'}';
    if (_revealingContact || _revealedContacts.contains(key)) return;
    setState(() => _revealingContact = true);
    try {
      final hasWorkerSubscription =
          isWorker &&
          (ref.read(workerWalletProvider).asData?.value.hasActiveSubscription ??
              false);
      if (!hasWorkerSubscription) await showContactInterstitial();
      if (mounted) setState(() => _revealedContacts.add(key));
    } finally {
      if (mounted) setState(() => _revealingContact = false);
    }
  }

  Future<void> _runJobAction(
    Future<void> Function() action, {
    String errorPrefix = 'Could not update job',
  }) async {
    if (_updatingJob) return;
    setState(() => _updatingJob = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$errorPrefix: ${formatApiError(error, fallback: 'Please try again.')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updatingJob = false);
    }
  }

  Future<void> _captureJobPhoto(
    ActiveJobNotifier notifier,
    String photoType,
  ) async {
    if (_uploadingPhotoType != null) return;
    XFile? image;
    try {
      image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
        maxHeight: 1600,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open camera: $error')),
        );
      }
      return;
    }
    if (image == null || !mounted) return;

    setState(() => _uploadingPhotoType = photoType);
    try {
      await notifier.uploadJobPhoto(image: image, photoType: photoType);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${photoType == 'before' ? 'Before' : 'After'} photo uploaded.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not upload photo: ${formatApiError(error, fallback: 'Please try again.')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingPhotoType = null);
    }
  }

  Future<void> _verifyStartPin(ActiveJobNotifier notifier) async {
    final pin = _pinCtrl.text.trim();
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter the 4-digit start PIN from the client.')),
      );
      return;
    }
    if (_updatingJob) return;
    setState(() => _updatingJob = true);
    try {
      final valid = await notifier.verifyPinAndStart(pin);
      if (!valid && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('That PIN did not match. Ask the client to check it.'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not start job: ${formatApiError(error, fallback: 'Please try again.')}',
            ),
          ),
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
      appBar: AppBar(
        title: Text('Job #${job.id} • ${isWorker ? "Worker" : "Client"}'),
        actions: [
          IconButton(
            tooltip: 'Refresh job',
            onPressed: () {
              if (job.status == JobStatus.openForQuotes && !isWorker) {
                ref.invalidate(requestQuotesProvider(job.id));
              } else {
                ref.read(activeJobProvider.notifier).refreshActiveJobFromServer();
              }
            },
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Back to home',
            onPressed: () => context.go('/'),
            icon: const Icon(Icons.home_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (job.status == JobStatus.openForQuotes && !isWorker) {
            ref.invalidate(requestQuotesProvider(job.id));
          } else {
            await ref
                .read(activeJobProvider.notifier)
                .refreshActiveJobFromServer();
          }
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            _buildStatusHeader(context, job, isWorker),
            const SizedBox(height: 14),
            _buildDetailsCard(
              job,
              isWorker,
              contactRevealed: _revealedContacts.contains(
                '${job.id}:${isWorker ? 'worker' : 'client'}',
              ),
              revealingContact: _revealingContact,
              onRevealContact: () => _revealContact(job, isWorker),
            ),
            const SizedBox(height: 14),
            _buildStageBody(context, job, isWorker, quotesAsync),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusHeader(
    BuildContext context,
    ActiveJob job,
    bool isWorker,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    final progress = (job.status.index + 1) / JobStatus.values.length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colorScheme.primary,
            Color.lerp(colorScheme.primary, const Color(0xFF0E4D41), 0.5)!,
          ],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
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
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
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
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 5,
              backgroundColor: Colors.white24,
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard(
    ActiveJob job,
    bool isWorker, {
    required bool contactRevealed,
    required bool revealingContact,
    required Future<void> Function() onRevealContact,
  }) {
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
                contactPhone.isNotEmpty && !contactRevealed) ...[
              const Divider(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: revealingContact ? null : onRevealContact,
                  icon: revealingContact
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.contact_phone_rounded),
                  label: Text(
                    revealingContact ? 'Loading ad...' : 'View contact details',
                  ),
                ),
              ),
            ],
            if (job.status.index >= JobStatus.accepted.index &&
                contactPhone.isNotEmpty && contactRevealed) ...[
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
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.primary,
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
                  subtitle: Text(
                    formatApiError(
                      error,
                      fallback: 'Could not load quotes.',
                    ),
                  ),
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
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      job.startPin,
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 8,
                        color: Theme.of(context).colorScheme.primary,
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
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _uploadingPhotoType != null || _updatingJob
                              ? null
                              : () => _captureJobPhoto(notifier, 'before'),
                          icon: Icon(
                            job.beforePhotoUploaded
                                ? Icons.check_circle_rounded
                                : Icons.camera_alt_outlined,
                          ),
                          label: Text(
                            _uploadingPhotoType == 'before'
                                ? 'Uploading...'
                                : job.beforePhotoUploaded
                                ? 'Before photo ✓'
                                : 'Before photo',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _uploadingPhotoType != null || _updatingJob
                              ? null
                              : () => _captureJobPhoto(notifier, 'after'),
                          icon: Icon(
                            job.afterPhotoUploaded
                                ? Icons.check_circle_rounded
                                : Icons.add_a_photo_outlined,
                          ),
                          label: Text(
                            _uploadingPhotoType == 'after'
                                ? 'Uploading...'
                                : job.afterPhotoUploaded
                                ? 'After photo ✓'
                                : 'After photo',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: _updatingJob || _uploadingPhotoType != null
                        ? null
                        : () => _runJobAction(notifier.markAfterPhotoAndComplete),
                    icon: const Icon(Icons.task_alt_rounded),
                    label: Text(
                      _updatingJob ? 'Completing...' : 'Mark work completed',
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
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 14),
                if (isWorker)
                  const Text(
                    'Work marked completed. Waiting for the customer to confirm completion and payment.',
                  )
                else
                  ElevatedButton.icon(
                    onPressed: _updatingJob
                        ? null
                        : () => _runJobAction(notifier.confirmPayment),
                    icon: const Icon(Icons.payments_rounded),
                    label: Text(
                      _updatingJob
                          ? 'Confirming...'
                          : 'Pay Cash or LankaQR & Confirm',
                    ),
                  ),
              ],
            ),
          ),
        );

      case JobStatus.completed:
      case JobStatus.reviewed:
        final alreadyReviewed =
            (isWorker && job.workerReviewed) ||
            (!isWorker && job.clientReviewed);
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
                      : 'Rate Worker & Behavior Tags',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                if (alreadyReviewed) ...[
                  const Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: Colors.green),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Thank you! Your review has been submitted.',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ] else ...[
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
                        onPressed: _updatingJob
                            ? null
                            : () => setState(() => _selectedStars = i + 1),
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
                          onSelected: _updatingJob
                              ? null
                              : (v) => setState(() {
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
                  const SizedBox(height: 12),
                  TextField(
                    controller: _commentCtrl,
                    enabled: !_updatingJob,
                    maxLines: 2,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Comment (optional)',
                      hintText: 'Share brief feedback about the job...',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _updatingJob
                        ? null
                        : () => _runJobAction(
                            () async {
                              final result = await notifier.submitReview(
                                isClient: !isWorker,
                                rating: _selectedStars,
                                behaviorTags: isWorker
                                    ? const []
                                    : _selectedTags.toList(),
                                comment: _commentCtrl.text,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      result.quarantined
                                          ? 'Thank you! Low ratings are held briefly for admin review.'
                                          : 'Thank you! Review published.',
                                    ),
                                  ),
                                );
                              }
                            },
                            errorPrefix: 'Could not submit review',
                          ),
                    child: Text(
                      _updatingJob ? 'Submitting...' : 'Submit Rating',
                    ),
                  ),
                ],
                if (job.status == JobStatus.reviewed || alreadyReviewed) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await notifier.clearJob();
                      if (context.mounted) context.go('/');
                    },
                    icon: const Icon(Icons.replay_rounded),
                    label: const Text('Done • Back to Home'),
                  ),
                ],
              ],
            ),
          ),
        );
    }
  }
}

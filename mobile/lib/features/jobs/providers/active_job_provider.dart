import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/auth/account_scope.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error.dart';
import '../../../core/utils/date_format.dart';
import '../data/job_models.dart';

final activeJobProvider = NotifierProvider<ActiveJobNotifier, ActiveJob?>(
  ActiveJobNotifier.new,
);
final workerLeadsProvider =
    NotifierProvider<WorkerLeadsNotifier, List<OpenJobLead>>(
      WorkerLeadsNotifier.new,
    );
final customerRequestsProvider = FutureProvider<List<CustomerRequest>>((
  ref,
) async {
  final response = await ref.read(dioProvider).get('/requests');
  if (response.data is! List) {
    throw const FormatException(
      'The server returned an invalid customer requests list.',
    );
  }
  return (response.data as List)
      .map((item) => CustomerRequest.fromJson(Map<String, dynamic>.from(item)))
      .toList();
});

final customerJobsProvider = FutureProvider<List<CustomerJobRecord>>((
  ref,
) async {
  final response = await ref.read(dioProvider).get('/jobs');
  if (response.data is! List) {
    throw const FormatException('The server returned an invalid jobs list.');
  }
  return (response.data as List)
      .map(
        (item) => CustomerJobRecord.fromJson(Map<String, dynamic>.from(item)),
      )
      .toList();
});

final requestQuotesProvider = FutureProvider.family<List<QuoteItem>, int>((
  ref,
  requestId,
) async {
  final response = await ref
      .read(dioProvider)
      .get('/requests/$requestId/quotes');
  if (response.data is! List) {
    throw const FormatException('The server returned an invalid quotes list.');
  }
  return (response.data as List)
      .map((item) => QuoteItem.fromJson(Map<String, dynamic>.from(item)))
      .toList();
});

final workerJobsProvider = FutureProvider<List<WorkerJobRecord>>((ref) async {
  final response = await ref.read(dioProvider).get('/jobs');
  if (response.data is! List) {
    throw const FormatException('The server returned an invalid jobs list.');
  }
  return (response.data as List)
      .map((item) => WorkerJobRecord.fromJson(Map<String, dynamic>.from(item)))
      .toList();
});

class ActiveJobNotifier extends Notifier<ActiveJob?> {
  static const _cacheKey = 'wedapola_cached_active_job';
  Future<SharedPreferences>? _prefsFuture;
  bool _loadedWorkerJobRecord = false;

  Future<SharedPreferences> get _prefs =>
      _prefsFuture ??= SharedPreferences.getInstance();

  Future<String> get _scope =>
      currentAccountScope(ref.read(secureStorageProvider));

  @override
  ActiveJob? build() {
    _restoreFromCache();
    return null;
  }

  Future<void> _restoreFromCache() async {
    try {
      final prefs = await _prefs;
      final scope = await _scope;
      final raw = prefs.getString('${_cacheKey}_$scope');
      if (raw != null && raw.isNotEmpty) {
        state = ActiveJob.fromJson(jsonDecode(raw));
        final cached = state!;
        if (cached.status.index >= JobStatus.accepted.index &&
            !RegExp(r'^\d{4}$').hasMatch(cached.startPin)) {
          await _recoverAcceptedJob(cached);
        }
      }
    } catch (_) {}
  }

  Future<void> _recoverAcceptedJob(ActiveJob cached) async {
    try {
      final response = await ref.read(dioProvider).get('/jobs');
      if (response.data is! List) return;
      final rows = (response.data as List).whereType<Map>();
      Map? matchingJob;
      for (final row in rows) {
        if ('${row['request_id']}' == '${cached.id}') {
          matchingJob = row;
          break;
        }
      }
      if (matchingJob != null &&
          RegExp(r'^\d{4}$').hasMatch('${matchingJob['start_pin'] ?? ''}')) {
        final recovered = cached.copyWith(
          id: int.tryParse('${matchingJob['id']}') ?? cached.id,
          startPin: matchingJob['start_pin'].toString(),
          workerName: matchingJob['technician_name']?.toString(),
          workerPhone: matchingJob['technician_phone']?.toString(),
          baseQuoteTotal:
              double.tryParse('${matchingJob['agreed_total'] ?? 0}') ??
              cached.baseQuoteTotal,
        );
        state = recovered;
        await _saveToCache(recovered);
        return;
      }

      // Old local-only acceptance had no server job or PIN. Reopen the request
      // so the customer can accept the quote through the server-backed flow.
      final reopened = cached.copyWith(
        status: JobStatus.openForQuotes,
        startPin: '',
        workerName: null,
        workerPhone: null,
        workerKycBadge: null,
        workerRating: null,
        clearWorkerDetails: true,
        baseQuoteTotal: 0,
      );
      state = reopened;
      await _saveToCache(reopened);
    } catch (_) {
      // Keep the cached state if the server cannot be reached during restore.
    }
  }

  Future<void> _saveToCache(ActiveJob? job) async {
    try {
      final prefs = await _prefs;
      final scope = await _scope;
      if (job == null) {
        await prefs.remove('${_cacheKey}_$scope');
      } else {
        await prefs.setString('${_cacheKey}_$scope', jsonEncode(job.toJson()));
      }
    } catch (_) {}
  }

  void loadWorkerJob(WorkerJobRecord record) {
    _loadedWorkerJobRecord = true;
    state = record.toActiveJob();
  }

  Future<void> loadCustomerRequest(CustomerRequest request) async {
    _loadedWorkerJobRecord = false;
    final job = request.toActiveJob();
    state = job;
    await _saveToCache(job);
  }

  Future<void> loadCustomerJob(
    CustomerJobRecord record, {
    CustomerRequest? matchingRequest,
  }) async {
    _loadedWorkerJobRecord = false;
    final job = record.toActiveJob(request: matchingRequest);
    state = job;
    await _saveToCache(job);
  }

  Future<void> refreshActiveJobFromServer() async {
    final current = state;
    if (current == null || current.status == JobStatus.openForQuotes) return;
    try {
      final response = await ref.read(dioProvider).get('/jobs');
      if (response.data is! List) return;
      final rows = (response.data as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      Map<String, dynamic>? row;
      for (final candidate in rows) {
        if ('${candidate['id']}' == '${current.id}') {
          row = candidate;
          break;
        }
      }
      if (row == null) {
        for (final candidate in rows) {
          if ('${candidate['request_id']}' == '${current.id}') {
            row = candidate;
            break;
          }
        }
      }
      if (row == null || state?.id != current.id) return;

      final mappedStatus = jobStatusFromServer(
        row['status']?.toString(),
        fallback: current.status,
      );
      final updated = current.copyWith(
        status: mappedStatus,
        startPin: row['start_pin']?.toString(),
        workerName: row['technician_name']?.toString(),
        workerPhone: row['technician_phone']?.toString(),
        baseQuoteTotal: double.tryParse('${row['agreed_total'] ?? ''}'),
        startedAt: DateTime.tryParse(row['started_time']?.toString() ?? ''),
        afterPhotoUploaded:
            row['after_photo_uploaded'] == true ||
            row['after_photo_uploaded'] == 1 ||
            row['after_photo_uploaded']?.toString() == '1' ||
            (row['after_photo_key'] != null &&
                row['after_photo_key'].toString().isNotEmpty),
        clientReviewed: row['client_reviewed'] == null
            ? current.clientReviewed
            : (row['client_reviewed'] == true ||
                  row['client_reviewed'] == 1 ||
                  row['client_reviewed']?.toString() == '1'),
        workerReviewed: row['worker_reviewed'] == null
            ? current.workerReviewed
            : (row['worker_reviewed'] == true ||
                  row['worker_reviewed'] == 1 ||
                  row['worker_reviewed']?.toString() == '1'),
      );
      state = updated;
      if (!_loadedWorkerJobRecord) await _saveToCache(updated);
    } catch (_) {
      // Keep showing the last known job state while offline.
    }
  }

  Future<void> _updateServerStatus(
    String status, {
    String? startPin,
  }) async {
    final job = state;
    if (job == null) throw StateError('There is no active job to update.');
    await ref.read(dioProvider).patch(
      '/jobs/${job.id}/status',
      data: {
        'status': status,
        if (startPin != null) 'startPin': startPin.trim(),
      },
    );
    final updatedStatus = jobStatusFromServer(status, fallback: job.status);
    final updated = job.copyWith(
      status: updatedStatus,
      startedAt: status == 'IN_PROGRESS' ? DateTime.now() : null,
    );
    state = updated;
    if (!_loadedWorkerJobRecord) await _saveToCache(updated);
    ref.invalidate(workerJobsProvider);
    ref.invalidate(customerJobsProvider);
    ref.invalidate(customerRequestsProvider);
  }

  Future<void> postJobRequest({
    required int categoryId,
    required String categoryName,
    required String description,
    required bool equipmentProvided,
    required bool nearHazard,
    required String locationLabel,
    required double latitude,
    required double longitude,
    required DateTime startDate,
    required DateTime endDate,
    String urgency = 'MEDIUM',
  }) async {
    late final Response<dynamic> response;
    try {
      response = await ref
          .read(dioProvider)
          .post(
            '/requests',
            data: {
              'categoryId': categoryId,
              'description': description,
              'locationLabel': locationLabel,
              'latitude': latitude,
              'longitude': longitude,
              'startDate': formatIsoDate(startDate),
              'endDate': formatIsoDate(endDate),
              'urgency': urgency,
              'equipmentProvided': equipmentProvided,
              'nearHazard': nearHazard,
            },
          );
    } on DioException catch (error) {
      throw Exception(
        formatApiError(error, fallback: 'Could not post this job.'),
      );
    }

    final responseData = response.data;
    final requestId = responseData is Map
        ? int.tryParse('${responseData['id']}')
        : null;
    if (requestId == null || requestId < 1) {
      throw const FormatException(
        'The server did not return a job request ID.',
      );
    }

    final job = ActiveJob(
      id: requestId,
      categoryName: categoryName,
      description: description,
      status: JobStatus.openForQuotes,
      equipmentProvided: equipmentProvided,
      nearHazard: nearHazard,
      startPin: '',
      clientName: 'You (Client)',
      clientPhone: '',
      locationLabel: locationLabel.isEmpty
          ? 'GPS site location captured'
          : locationLabel,
      latitude: latitude,
      longitude: longitude,
      startDate: startDate,
      endDate: endDate,
    );

    _loadedWorkerJobRecord = false;
    state = job;
    await _saveToCache(job);
    ref.invalidate(customerRequestsProvider);
  }

  Future<void> acceptQuote(QuoteItem quote) async {
    if (state == null) return;
    final requestId = state!.id;
    final response = await ref
        .read(dioProvider)
        .put('/quotes/${quote.id}/accept');
    final data = response.data;
    final jobId = data is Map ? int.tryParse('${data['jobId']}') : null;
    final startPin = data is Map ? data['startPin']?.toString() : null;
    if (jobId == null ||
        jobId < 1 ||
        startPin == null ||
        !RegExp(r'^\d{4}$').hasMatch(startPin)) {
      throw const FormatException(
        'The server did not return the accepted job and 4-digit start PIN.',
      );
    }
    final updated = state!.copyWith(
      id: jobId,
      status: JobStatus.accepted,
      startPin: startPin,
      workerName: quote.technicianName,
      workerPhone: quote.technicianPhone,
      workerKycBadge: quote.kycBadge,
      workerRating: quote.rating,
      baseQuoteTotal: quote.total,
    );
    state = updated;
    await _saveToCache(updated);
    ref.invalidate(customerRequestsProvider);
    ref.invalidate(customerJobsProvider);
    ref.invalidate(requestQuotesProvider(requestId));
  }

  Future<void> markOnTheWay() async {
    if (state == null) return;
    await _updateServerStatus('TECHNICIAN_ON_THE_WAY');
  }

  Future<void> markArrived() async {
    if (state == null) return;
    await _updateServerStatus('ARRIVED');
  }

  Future<bool> verifyPinAndStart(String enteredPin) async {
    if (state == null) return false;
    try {
      await _updateServerStatus('IN_PROGRESS', startPin: enteredPin);
      return true;
    } on DioException catch (error) {
      final data = error.response?.data;
      if (data is Map &&
          data['error']?.toString().contains('Invalid start PIN') == true) {
        return false;
      }
      rethrow;
    }
  }

  Future<void> requestExtraCost(double amount, String reason) async {
    if (state == null) return;
    final updated = state!.copyWith(
      pendingExtraCost: amount,
      pendingExtraReason: reason,
    );
    state = updated;
    await _saveToCache(updated);
  }

  Future<void> approveExtraCost(bool approve) async {
    if (state == null) return;
    final updated = state!.copyWith(
      approvedExtraCost: approve
          ? state!.approvedExtraCost + state!.pendingExtraCost
          : state!.approvedExtraCost,
      clearPendingExtra: true,
    );
    state = updated;
    await _saveToCache(updated);
  }

  Future<void> uploadJobPhoto({
    required XFile image,
    required String photoType,
  }) async {
    final job = state;
    if (job == null) throw StateError('There is no active job.');
    final bytes = await image.readAsBytes();
    final filename = image.name.isNotEmpty ? image.name : '${photoType}_photo.jpg';
    await ref.read(dioProvider).post(
      '/jobs/${job.id}/photos',
      data: FormData.fromMap({
        'photoType': photoType,
        'file': MultipartFile.fromBytes(bytes, filename: filename),
      }),
    );
    final updated = job.copyWith(
      beforePhotoUploaded: photoType == 'before' ? true : null,
      afterPhotoUploaded: photoType == 'after' ? true : null,
    );
    state = updated;
    if (!_loadedWorkerJobRecord) await _saveToCache(updated);
    ref.invalidate(workerJobsProvider);
    ref.invalidate(customerJobsProvider);
  }

  Future<void> markAfterPhotoAndComplete() async {
    if (state == null) return;
    await _updateServerStatus('COMPLETED');
  }

  Future<void> confirmPayment() async {
    if (state == null) return;
    await _updateServerStatus('CUSTOMER_CONFIRMED');
  }

  Future<({String status, bool quarantined})> submitReview({
    required bool isClient,
    required int rating,
    List<String> behaviorTags = const [],
    String? comment,
  }) async {
    final job = state;
    if (job == null) throw StateError('There is no active job to review.');
    if ((isClient && job.clientReviewed) || (!isClient && job.workerReviewed)) {
      throw StateError('You have already submitted a rating for this job.');
    }

    final trimmedComment = comment?.trim();
    late final Response<dynamic> response;
    try {
      response = await ref.read(dioProvider).post(
        '/jobs/${job.id}/reviews',
        data: {
          'rating': rating,
          'behaviorTags': behaviorTags,
          if (trimmedComment != null && trimmedComment.isNotEmpty)
            'comment': trimmedComment,
        },
      );
    } on DioException catch (error) {
      if (error.response?.statusCode == 409) {
        final synced = job.copyWith(
          clientReviewed: isClient ? true : job.clientReviewed,
          workerReviewed: !isClient ? true : job.workerReviewed,
          status: isClient ? JobStatus.reviewed : job.status,
        );
        state = synced;
        if (!_loadedWorkerJobRecord) await _saveToCache(synced);
      }
      rethrow;
    }
    final responseData = response.data;
    final reviewStatus = responseData is Map
        ? responseData['status']?.toString() ?? 'PUBLISHED'
        : 'PUBLISHED';
    final quarantined = responseData is Map && responseData['quarantined'] == true;

    final updated = job.copyWith(
      clientReviewed: isClient ? true : job.clientReviewed,
      workerReviewed: !isClient ? true : job.workerReviewed,
      status: isClient ? JobStatus.reviewed : job.status,
    );
    state = updated;
    if (!_loadedWorkerJobRecord) await _saveToCache(updated);
    ref.invalidate(workerJobsProvider);
    ref.invalidate(customerJobsProvider);
    ref.invalidate(customerRequestsProvider);
    return (status: reviewStatus, quarantined: quarantined);
  }

  Future<void> clearJob() async {
    state = null;
    _loadedWorkerJobRecord = false;
    await _saveToCache(null);
  }
}

class WorkerLeadsNotifier extends Notifier<List<OpenJobLead>> {
  @override
  List<OpenJobLead> build() {
    return const [];
  }

  Future<void> loadNearbyJobs({
    required double latitude,
    required double longitude,
  }) async {
    final response = await ref
        .read(dioProvider)
        .get(
          '/requests',
          queryParameters: {
            'latitude': latitude,
            'longitude': longitude,
            'radius': 50,
          },
        );
    if (response.data is! List) {
      throw const FormatException(
        'The server returned an invalid nearby jobs list.',
      );
    }
    state = (response.data as List)
        .map((item) => OpenJobLead.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> submitQuote({
    required int requestId,
    required double laborCost,
    required double materialCost,
    required String description,
  }) async {
    await ref
        .read(dioProvider)
        .post(
          '/requests/$requestId/quotes',
          data: {
            'laborCost': laborCost,
            'materialCost': materialCost,
            'description': description,
          },
        );
  }

  void markQuoteSubmitted(int requestId) {
    state = [
      for (final lead in state)
        if (lead.requestId == requestId)
          lead.copyWith(quoteSubmitted: true)
        else
          lead,
    ];
  }
}

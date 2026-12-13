import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/jobs/data/job_models.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('jobStatusFromServer maps every server status accurately', () {
    expect(jobStatusFromServer('REQUESTED'), JobStatus.openForQuotes);
    expect(jobStatusFromServer('QUOTED'), JobStatus.openForQuotes);
    expect(jobStatusFromServer('ACCEPTED'), JobStatus.accepted);
    expect(jobStatusFromServer('TECHNICIAN_ON_THE_WAY'), JobStatus.onTheWay);
    expect(jobStatusFromServer('ARRIVED'), JobStatus.arrived);
    expect(jobStatusFromServer('IN_PROGRESS'), JobStatus.inProgress);
    expect(jobStatusFromServer('COMPLETED'), JobStatus.pendingPayment);
    expect(jobStatusFromServer('CUSTOMER_CONFIRMED'), JobStatus.completed);
    expect(jobStatusFromServer('REVIEWED'), JobStatus.reviewed);
  });

  test('ActiveJobNotifier drives full job lifecycle including photos and reviews', () async {
    final recordedCalls = <(String method, String path, dynamic data)>[];
    var rejectNextPin = true;

    final tempDir = await Directory.systemTemp.createTemp('wedapola-job-photo-');
    addTearDown(() => tempDir.delete(recursive: true));
    final photoFile = File('${tempDir.path}\\after.jpg');
    await photoFile.writeAsBytes([10, 20, 30]);

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                recordedCalls.add((options.method, options.path, options.data));
                if (options.path == '/requests' && options.method == 'POST') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 201,
                      data: {'id': 50},
                    ),
                  );
                  return;
                }
                if (options.path == '/quotes/12/accept') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'jobId': 88, 'startPin': '4321'},
                    ),
                  );
                  return;
                }
                if (options.path == '/jobs/88/status') {
                  final body = options.data as Map;
                  if (body['status'] == 'IN_PROGRESS' && rejectNextPin) {
                    rejectNextPin = false;
                    handler.reject(
                      DioException(
                        requestOptions: options,
                        response: Response(
                          requestOptions: options,
                          statusCode: 400,
                          data: {'error': 'Invalid start PIN provided by customer'},
                        ),
                      ),
                    );
                    return;
                  }
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'success': true},
                    ),
                  );
                  return;
                }
                if (options.path == '/jobs/88/photos') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {'success': true, 'photoType': 'after'},
                    ),
                  );
                  return;
                }
                if (options.path == '/jobs/88/reviews') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 201,
                      data: {'reviewId': 9, 'status': 'QUARANTINED', 'quarantined': true},
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: <dynamic>[]),
                );
              },
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(activeJobProvider.notifier);

    await notifier.postJobRequest(
      categoryId: 14,
      categoryName: 'Electrical & Wiring',
      description: 'Fix breaker',
      equipmentProvided: true,
      nearHazard: false,
      locationLabel: 'Nugegoda',
      latitude: 6.86,
      longitude: 79.89,
      startDate: DateTime(2026, 12, 13),
      endDate: DateTime(2026, 12, 20),
      urgency: 'HIGH',
    );
    expect(container.read(activeJobProvider)?.id, 50);
    expect(container.read(activeJobProvider)?.status, JobStatus.openForQuotes);
    expect((recordedCalls.last.$3 as Map)['urgency'], 'HIGH');

    await notifier.acceptQuote(
      const QuoteItem(
        id: 12,
        technicianId: 7,
        technicianName: 'Sunil',
        technicianPhone: '+94771234567',
        kycBadge: 'PRO',
        rating: 4.9,
        laborCost: 3000,
        materialCost: 500,
        etaText: '20 mins',
        notes: 'Ready',
      ),
    );
    expect(container.read(activeJobProvider)?.id, 88);
    expect(container.read(activeJobProvider)?.startPin, '4321');
    expect(container.read(activeJobProvider)?.status, JobStatus.accepted);

    await notifier.markOnTheWay();
    expect(container.read(activeJobProvider)?.status, JobStatus.onTheWay);

    await notifier.markArrived();
    expect(container.read(activeJobProvider)?.status, JobStatus.arrived);

    expect(await notifier.verifyPinAndStart('0000'), isFalse);
    expect(await notifier.verifyPinAndStart('4321'), isTrue);
    expect(container.read(activeJobProvider)?.status, JobStatus.inProgress);

    await notifier.uploadJobPhoto(
      image: XFile(photoFile.path),
      photoType: 'after',
    );
    expect(container.read(activeJobProvider)?.afterPhotoUploaded, isTrue);

    await notifier.markAfterPhotoAndComplete();
    expect(container.read(activeJobProvider)?.status, JobStatus.pendingPayment);

    await notifier.confirmPayment();
    expect(container.read(activeJobProvider)?.status, JobStatus.completed);

    final reviewResult = await notifier.submitReview(
      isClient: true,
      rating: 2,
      behaviorTags: const ['⏱️ On Time • වේලාවට පැමිණියා'],
      comment: 'Arrived late',
    );
    expect(reviewResult.quarantined, isTrue);
    expect(container.read(activeJobProvider)?.status, JobStatus.reviewed);
    expect(container.read(activeJobProvider)?.clientReviewed, isTrue);

    final reviewCall = recordedCalls.last;
    expect(reviewCall.$1, 'POST');
    expect(reviewCall.$2, '/jobs/88/reviews');
    expect((reviewCall.$3 as Map)['rating'], 2);
    expect((reviewCall.$3 as Map)['comment'], 'Arrived late');

    await expectLater(
      notifier.submitReview(isClient: true, rating: 5),
      throwsA(isA<StateError>()),
    );
    expect(
      recordedCalls.where((call) => call.$2 == '/jobs/88/reviews').length,
      1,
    );
  });

  test('WorkerJobRecord and CustomerJobRecord parse one-time review flags', () {
    final workerRecord = WorkerJobRecord.fromJson({
      'id': 10,
      'request_id': 3,
      'status': 'CUSTOMER_CONFIRMED',
      'client_reviewed': 1,
      'worker_reviewed': 0,
    });
    expect(workerRecord.clientReviewed, isTrue);
    expect(workerRecord.workerReviewed, isFalse);

    final customerRecord = CustomerJobRecord.fromJson({
      'id': 10,
      'request_id': 3,
      'status': 'REVIEWED',
      'start_pin': '1234',
      'client_reviewed': 1,
      'worker_reviewed': 1,
    });
    expect(customerRecord.clientReviewed, isTrue);
    expect(customerRecord.workerReviewed, isTrue);
  });
}

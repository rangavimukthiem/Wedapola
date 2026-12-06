import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/jobs/providers/active_job_provider.dart';

void main() {
  test('posting a request sends its start and end dates', () async {
    Map<String, dynamic>? postedData;
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                postedData = Map<String, dynamic>.from(options.data as Map);
                handler.resolve(
                  Response(
                    requestOptions: options,
                    statusCode: 201,
                    data: {'id': 42},
                  ),
                );
              },
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    await container
        .read(activeJobProvider.notifier)
        .postJobRequest(
          categoryId: 14,
          categoryName: 'Electrical',
          description: 'Repair a socket',
          equipmentProvided: false,
          nearHazard: false,
          locationLabel: 'Colombo',
          latitude: 6.9,
          longitude: 79.8,
          startDate: DateTime(2026, 12, 7),
          endDate: DateTime(2026, 12, 14),
        );

    expect(postedData?['startDate'], '2026-12-07');
    expect(postedData?['endDate'], '2026-12-14');
  });
}

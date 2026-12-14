import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/network/api_client.dart';
import 'package:mobile/features/home/data/home_repository.dart';
import 'package:mobile/features/worker/data/monetization_models.dart';
import 'package:mobile/features/worker/presentation/worker_monetization_screen.dart';

void main() {
  test('WorkerWallet and TechnicianItem parse monetization fields', () {
    final wallet = WorkerWallet.fromJson({
      'technicianId': 12,
      'verificationStatus': 'PRO',
      'isVerified': true,
      'starterCreditsAllowance': 5,
      'starterCreditsGranted': true,
      'quoteCredits': 3,
      'isFeatured': 1,
      'featuredUntil': '2026-12-20T12:00:00.000Z',
      'hasActiveSubscription': 1,
      'subscriptionPlanCode': 'SUB_MONTHLY_PRO',
      'subscriptionPlanName': 'Monthly Pro Plan',
      'subscriptionQuotesRemaining': 48,
      'isUnlimitedSubscription': false,
      'hasPriorityAlerts': 1,
      'transactions': [],
    });

    expect(wallet.canSubmitQuote, isTrue);
    expect(wallet.quoteAllowanceSummary, '48 plan + 3 credits');
    expect(wallet.isFeatured, isTrue);
    expect(wallet.hasPriorityAlerts, isTrue);

    final worker = TechnicianItem.fromJson({
      'id': 1,
      'name': 'Sunil',
      'bio': 'Master Electrician',
      'verification_status': 'PRO',
      'rating': 4.9,
      'total_reviews': 20,
      'completed_jobs_count': 30,
      'is_featured': 1,
      'is_subscribed': true,
      'categories': [
        {'name_en': 'Electrical & Wiring'},
      ],
    });
    expect(worker.isFeatured, isTrue);
    expect(worker.isSubscribed, isTrue);
  });

  testWidgets('WorkerMonetizationScreen lists plans and purchases credit bundle', (
    tester,
  ) async {
    var quoteCredits = 5;
    String? purchasedPlanCode;

    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                if (options.path == '/monetization/plans') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: [
                        {
                          'id': 1,
                          'code': 'CREDITS_10',
                          'type': 'CREDIT_BUNDLE',
                          'name_en': '10 Quote Credits',
                          'name_si': 'Quote ක්‍රෙඩිට් 10',
                          'description_en': 'Submit up to 10 customer quotes.',
                          'price_lkr': 450,
                          'credits_amount': 10,
                          'boost_days': 0,
                          'subscription_days': 0,
                          'monthly_quote_limit': null,
                          'priority_alerts': false,
                        },
                        {
                          'id': 2,
                          'code': 'BOOST_7D',
                          'type': 'VISIBILITY_BOOST',
                          'name_en': '7-Day Local Spotlight',
                          'name_si': 'දින 7 ප්‍රමුඛ ස්ථානගත කිරීම',
                          'description_en':
                              'Top placement in matching local search.',
                          'price_lkr': 500,
                          'credits_amount': 0,
                          'boost_days': 7,
                          'subscription_days': 0,
                          'monthly_quote_limit': null,
                          'priority_alerts': false,
                        },
                        {
                          'id': 3,
                          'code': 'SUB_MONTHLY_PRO',
                          'type': 'SUBSCRIPTION',
                          'name_en': 'Monthly Pro Plan',
                          'name_si': 'මාසික Pro සාමාජිකත්වය',
                          'description_en':
                              '50 quotes/month and Priority job alerts.',
                          'price_lkr': 2500,
                          'credits_amount': 0,
                          'boost_days': 7,
                          'subscription_days': 30,
                          'monthly_quote_limit': 50,
                          'priority_alerts': true,
                        },
                      ],
                    ),
                  );
                  return;
                }
                if (options.path == '/monetization/wallet') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {
                        'technicianId': 12,
                        'verificationStatus': 'BASIC_VERIFIED',
                        'isVerified': true,
                        'starterCreditsAllowance': 5,
                        'starterCreditsGranted': true,
                        'quoteCredits': quoteCredits,
                        'isFeatured': false,
                        'hasActiveSubscription': false,
                        'hasPriorityAlerts': false,
                        'transactions': [],
                      },
                    ),
                  );
                  return;
                }
                if (options.path == '/monetization/purchase') {
                  final body = Map<String, dynamic>.from(options.data);
                  purchasedPlanCode = body['planCode']?.toString();
                  quoteCredits += 10;
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 201,
                      data: {
                        'status': 'COMPLETED',
                        'wallet': {
                          'technicianId': 12,
                          'verificationStatus': 'BASIC_VERIFIED',
                          'isVerified': true,
                          'starterCreditsAllowance': 5,
                          'starterCreditsGranted': true,
                          'quoteCredits': quoteCredits,
                          'isFeatured': false,
                          'hasActiveSubscription': false,
                          'hasPriorityAlerts': false,
                          'transactions': [],
                        },
                      },
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: {}),
                );
              },
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkerMonetizationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('5 quote credits'), findsOneWidget);
    expect(find.text('10 Quote Credits'), findsWidgets);

    await tester.tap(find.text('Select Package • LKR 450'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & Pay'));
    await tester.pumpAndSettle();

    expect(purchasedPlanCode, 'CREDITS_10');
    expect(find.text('15 quote credits'), findsOneWidget);
    expect(find.text('10 Quote Credits is now active!'), findsOneWidget);

    await tester.tap(find.text('Search Boosts'));
    await tester.pumpAndSettle();
    expect(find.text('7-Day Local Spotlight'), findsOneWidget);

    await tester.tap(find.text('Monthly Plans'));
    await tester.pumpAndSettle();
    expect(find.text('Monthly Pro Plan'), findsOneWidget);
    expect(find.text('⚡ Priority Job Alerts'), findsOneWidget);
  });

  testWidgets('Pending KYC worker sees KYC Approval Required and cannot buy boosts', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        dioProvider.overrideWith((ref) {
          final dio = Dio();
          dio.interceptors.add(
            InterceptorsWrapper(
              onRequest: (options, handler) {
                if (options.path == '/monetization/plans') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: [
                        {
                          'id': 2,
                          'code': 'BOOST_7D',
                          'type': 'VISIBILITY_BOOST',
                          'name_en': '7-Day Local Spotlight',
                          'name_si': '',
                          'description_en': 'Top local placement.',
                          'price_lkr': 500,
                          'credits_amount': 0,
                          'boost_days': 7,
                          'subscription_days': 0,
                          'monthly_quote_limit': null,
                          'priority_alerts': false,
                        },
                      ],
                    ),
                  );
                  return;
                }
                if (options.path == '/monetization/wallet') {
                  handler.resolve(
                    Response(
                      requestOptions: options,
                      statusCode: 200,
                      data: {
                        'technicianId': 12,
                        'verificationStatus': 'PENDING',
                        'isVerified': false,
                        'starterCreditsAllowance': 5,
                        'starterCreditsGranted': false,
                        'quoteCredits': 0,
                        'isFeatured': false,
                        'hasActiveSubscription': false,
                        'hasPriorityAlerts': false,
                        'transactions': [],
                      },
                    ),
                  );
                  return;
                }
                handler.resolve(
                  Response(requestOptions: options, statusCode: 200, data: {}),
                );
              },
            ),
          );
          return dio;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WorkerMonetizationScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('KYC Approval Required'), findsOneWidget);
    await tester.tap(find.text('Search Boosts'));
    await tester.pumpAndSettle();
    expect(find.text('Requires KYC Approval'), findsOneWidget);
  });
}

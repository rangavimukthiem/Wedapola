import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';
import '../../../core/profile/user_profile_provider.dart';
import '../../home/providers/home_provider.dart';
import '../data/monetization_models.dart';

final monetizationPlansProvider = FutureProvider<List<MonetizationPlan>>((
  ref,
) async {
  final response = await ref.read(dioProvider).get('/monetization/plans');
  if (response.data is! List) {
    throw const FormatException('The server returned an invalid plans list.');
  }
  return (response.data as List)
      .whereType<Map>()
      .map(
        (item) => MonetizationPlan.fromJson(Map<String, dynamic>.from(item)),
      )
      .toList();
});

final workerWalletProvider =
    AsyncNotifierProvider<WorkerWalletNotifier, WorkerWallet>(
      WorkerWalletNotifier.new,
    );

class PurchasePlanResult {
  const PurchasePlanResult({required this.status, required this.wallet});

  final String status;
  final WorkerWallet wallet;

  bool get isPendingApproval => status == 'PENDING';
}

class WorkerWalletNotifier extends AsyncNotifier<WorkerWallet> {
  @override
  Future<WorkerWallet> build() async {
    return _fetchWallet();
  }

  Future<WorkerWallet> _fetchWallet() async {
    final response = await ref.read(dioProvider).get('/monetization/wallet');
    if (response.data is! Map) {
      throw const FormatException(
        'The server returned an invalid worker wallet payload.',
      );
    }
    return WorkerWallet.fromJson(Map<String, dynamic>.from(response.data));
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetchWallet);
  }

  Future<PurchasePlanResult> purchasePlan({
    required String planCode,
    required String paymentMethod,
    String? paymentReference,
  }) async {
    final response = await ref
        .read(dioProvider)
        .post(
          '/monetization/purchase',
          data: {
            'planCode': planCode,
            'paymentMethod': paymentMethod,
            if (paymentReference != null && paymentReference.trim().isNotEmpty)
              'paymentReference': paymentReference.trim(),
          },
        );
    final payload = response.data is Map
        ? Map<String, dynamic>.from(response.data)
        : <String, dynamic>{};
    final status = payload['status']?.toString() ?? 'COMPLETED';
    final walletMap = payload['wallet'] is Map
        ? Map<String, dynamic>.from(payload['wallet'])
        : null;
    final wallet = walletMap != null
        ? WorkerWallet.fromJson(walletMap)
        : await _fetchWallet();
    state = AsyncValue.data(wallet);
    ref.invalidate(userProfileProvider);
    ref.invalidate(availableTechniciansProvider);
    return PurchasePlanResult(status: status, wallet: wallet);
  }
}

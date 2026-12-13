enum MonetizationPlanType { creditBundle, visibilityBoost, subscription }

class MonetizationPlan {
  const MonetizationPlan({
    required this.id,
    required this.code,
    required this.type,
    required this.nameEn,
    required this.nameSi,
    required this.descriptionEn,
    required this.priceLkr,
    required this.creditsAmount,
    required this.boostDays,
    required this.subscriptionDays,
    this.monthlyQuoteLimit,
    this.priorityAlerts = false,
  });

  final int id;
  final String code;
  final MonetizationPlanType type;
  final String nameEn;
  final String nameSi;
  final String descriptionEn;
  final double priceLkr;
  final int creditsAmount;
  final int boostDays;
  final int subscriptionDays;
  final int? monthlyQuoteLimit;
  final bool priorityAlerts;

  factory MonetizationPlan.fromJson(Map<String, dynamic> json) {
    final rawType = json['type']?.toString() ?? 'CREDIT_BUNDLE';
    final parsedType = switch (rawType) {
      'VISIBILITY_BOOST' => MonetizationPlanType.visibilityBoost,
      'SUBSCRIPTION' => MonetizationPlanType.subscription,
      _ => MonetizationPlanType.creditBundle,
    };

    return MonetizationPlan(
      id: _toInt(json['id']),
      code: json['code']?.toString() ?? '',
      type: parsedType,
      nameEn: json['name_en']?.toString() ?? '',
      nameSi: json['name_si']?.toString() ?? '',
      descriptionEn: json['description_en']?.toString() ?? '',
      priceLkr: _toDouble(json['price_lkr']),
      creditsAmount: _toInt(json['credits_amount']),
      boostDays: _toInt(json['boost_days']),
      subscriptionDays: _toInt(json['subscription_days']),
      monthlyQuoteLimit: json['monthly_quote_limit'] == null
          ? null
          : _toInt(json['monthly_quote_limit']),
      priorityAlerts: _toBool(json['priority_alerts']),
    );
  }
}

class MonetizationTransaction {
  const MonetizationTransaction({
    required this.id,
    this.planCode,
    this.planName,
    required this.transactionType,
    required this.amountLkr,
    required this.creditsDelta,
    required this.paymentMethod,
    this.paymentReference,
    required this.status,
    this.notes,
    this.createdAt,
  });

  final int id;
  final String? planCode;
  final String? planName;
  final String transactionType;
  final double amountLkr;
  final int creditsDelta;
  final String paymentMethod;
  final String? paymentReference;
  final String status;
  final String? notes;
  final String? createdAt;

  factory MonetizationTransaction.fromJson(Map<String, dynamic> json) {
    return MonetizationTransaction(
      id: _toInt(json['id']),
      planCode: json['plan_code']?.toString(),
      planName: json['plan_name']?.toString(),
      transactionType: json['transaction_type']?.toString() ?? '',
      amountLkr: _toDouble(json['amount_lkr']),
      creditsDelta: _toInt(json['credits_delta']),
      paymentMethod: json['payment_method']?.toString() ?? 'FREE',
      paymentReference: json['payment_reference']?.toString(),
      status: json['status']?.toString() ?? 'COMPLETED',
      notes: json['notes']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }
}

class WorkerWallet {
  const WorkerWallet({
    required this.technicianId,
    required this.verificationStatus,
    required this.isVerified,
    this.starterCreditsAllowance = 5,
    this.starterCreditsGranted = false,
    this.quoteCredits = 0,
    this.isFeatured = false,
    this.featuredUntil,
    this.hasActiveSubscription = false,
    this.subscriptionPlanCode,
    this.subscriptionPlanName,
    this.subscriptionExpiresAt,
    this.subscriptionQuotesRemaining,
    this.isUnlimitedSubscription = false,
    this.hasPriorityAlerts = false,
    this.priorityAlertsUntil,
    this.transactions = const [],
  });

  final int technicianId;
  final String verificationStatus;
  final bool isVerified;
  final int starterCreditsAllowance;
  final bool starterCreditsGranted;
  final int quoteCredits;
  final bool isFeatured;
  final String? featuredUntil;
  final bool hasActiveSubscription;
  final String? subscriptionPlanCode;
  final String? subscriptionPlanName;
  final String? subscriptionExpiresAt;
  final int? subscriptionQuotesRemaining;
  final bool isUnlimitedSubscription;
  final bool hasPriorityAlerts;
  final String? priorityAlertsUntil;
  final List<MonetizationTransaction> transactions;

  bool get canSubmitQuote {
    if (!isVerified) return false;
    if (hasActiveSubscription &&
        (isUnlimitedSubscription || (subscriptionQuotesRemaining ?? 0) > 0)) {
      return true;
    }
    return quoteCredits > 0;
  }

  String get quoteAllowanceSummary {
    if (hasActiveSubscription) {
      if (isUnlimitedSubscription) return 'Unlimited quotes (Plan)';
      final subLeft = subscriptionQuotesRemaining ?? 0;
      if (subLeft > 0) {
        return quoteCredits > 0
            ? '$subLeft plan + $quoteCredits credits'
            : '$subLeft monthly quotes left';
      }
    }
    return '$quoteCredits quote ${quoteCredits == 1 ? 'credit' : 'credits'}';
  }

  factory WorkerWallet.fromJson(Map<String, dynamic> json) {
    final rawTransactions = json['transactions'];
    final transactions = rawTransactions is List
        ? rawTransactions
              .whereType<Map>()
              .map(
                (item) => MonetizationTransaction.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList()
        : const <MonetizationTransaction>[];

    return WorkerWallet(
      technicianId: _toInt(json['technicianId']),
      verificationStatus: json['verificationStatus']?.toString() ?? 'PENDING',
      isVerified: _toBool(json['isVerified']),
      starterCreditsAllowance: _toInt(
        json['starterCreditsAllowance'],
        fallback: 5,
      ),
      starterCreditsGranted: _toBool(json['starterCreditsGranted']),
      quoteCredits: _toInt(json['quoteCredits']),
      isFeatured: _toBool(json['isFeatured']),
      featuredUntil: json['featuredUntil']?.toString(),
      hasActiveSubscription: _toBool(json['hasActiveSubscription']),
      subscriptionPlanCode: json['subscriptionPlanCode']?.toString(),
      subscriptionPlanName: json['subscriptionPlanName']?.toString(),
      subscriptionExpiresAt: json['subscriptionExpiresAt']?.toString(),
      subscriptionQuotesRemaining: json['subscriptionQuotesRemaining'] == null
          ? null
          : _toInt(json['subscriptionQuotesRemaining']),
      isUnlimitedSubscription: _toBool(json['isUnlimitedSubscription']),
      hasPriorityAlerts: _toBool(json['hasPriorityAlerts']),
      priorityAlertsUntil: json['priorityAlertsUntil']?.toString(),
      transactions: transactions,
    );
  }
}

int _toInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  return int.tryParse('${value ?? ''}') ?? fallback;
}

double _toDouble(dynamic value, {double fallback = 0.0}) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? fallback;
}

bool _toBool(dynamic value) {
  return value == true || value == 1 || value?.toString() == '1';
}

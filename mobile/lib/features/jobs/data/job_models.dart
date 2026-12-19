enum JobStatus {
  openForQuotes,
  accepted,
  onTheWay,
  arrived,
  inProgress,
  pendingPayment,
  completed,
  reviewed,
}

JobStatus jobStatusFromServer(
  String? status, {
  JobStatus fallback = JobStatus.accepted,
}) {
  return switch (status) {
    'REQUESTED' || 'QUOTED' => JobStatus.openForQuotes,
    'ACCEPTED' => JobStatus.accepted,
    'TECHNICIAN_ON_THE_WAY' => JobStatus.onTheWay,
    'ARRIVED' => JobStatus.arrived,
    'IN_PROGRESS' => JobStatus.inProgress,
    'COMPLETED' => JobStatus.pendingPayment,
    'CUSTOMER_CONFIRMED' => JobStatus.completed,
    'REVIEWED' => JobStatus.reviewed,
    _ => fallback,
  };
}

extension JobStatusX on JobStatus {
  String get label {
    switch (this) {
      case JobStatus.openForQuotes:
        return 'Open for Quotes';
      case JobStatus.accepted:
        return 'Accepted';
      case JobStatus.onTheWay:
        return 'Worker On The Way';
      case JobStatus.arrived:
        return 'Arrived at Site';
      case JobStatus.inProgress:
        return 'Work In Progress';
      case JobStatus.pendingPayment:
        return 'Pending Confirmation & Payment';
      case JobStatus.completed:
        return 'Completed';
      case JobStatus.reviewed:
        return 'Reviewed';
    }
  }
}

class QuoteItem {
  final int id;
  final int technicianId;
  final String technicianName;
  final String technicianPhone;
  final String? technicianAvatarUrl;
  final String kycBadge;
  final double rating;
  final int totalReviews;
  final int completedJobsCount;
  final bool isFeatured;
  final bool isSubscribed;
  final double laborCost;
  final double materialCost;
  final String etaText;
  final String notes;

  const QuoteItem({
    required this.id,
    required this.technicianId,
    required this.technicianName,
    required this.technicianPhone,
    this.technicianAvatarUrl,
    required this.kycBadge,
    required this.rating,
    this.totalReviews = 0,
    this.completedJobsCount = 0,
    this.isFeatured = false,
    this.isSubscribed = false,
    required this.laborCost,
    required this.materialCost,
    required this.etaText,
    required this.notes,
  });

  double get total => laborCost + materialCost;

  Map<String, dynamic> toJson() => {
    'id': id,
    'technicianId': technicianId,
    'technicianName': technicianName,
    'technicianPhone': technicianPhone,
    'technicianAvatarUrl': technicianAvatarUrl,
    'kycBadge': kycBadge,
    'rating': rating,
    'totalReviews': totalReviews,
    'completedJobsCount': completedJobsCount,
    'isFeatured': isFeatured,
    'isSubscribed': isSubscribed,
    'laborCost': laborCost,
    'materialCost': materialCost,
    'etaText': etaText,
    'notes': notes,
  };

  factory QuoteItem.fromJson(Map<String, dynamic> json) {
    final notes = json['notes']?.toString() ?? '';
    final etaMatch = RegExp(
      r'^Arrival ETA:\s*(.+)$',
      multiLine: true,
    ).firstMatch(notes);
    final etaText =
        json['etaText']?.toString() ??
        json['availableTime']?.toString() ??
        etaMatch?.group(1) ??
        'Not specified';
    return QuoteItem(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      technicianId: int.tryParse('${json['technicianId'] ?? 0}') ?? 0,
      technicianName: json['technicianName']?.toString() ?? '',
      technicianPhone: json['technicianPhone']?.toString() ?? '',
      technicianAvatarUrl: json['technicianAvatarUrl']?.toString(),
      kycBadge: json['kycBadge']?.toString() ?? 'BASIC_VERIFIED',
      rating: double.tryParse('${json['rating'] ?? 0}') ?? 0,
      totalReviews: int.tryParse('${json['totalReviews'] ?? 0}') ?? 0,
      completedJobsCount: int.tryParse('${json['completedJobsCount'] ?? 0}') ?? 0,
      isFeatured: json['isFeatured'] == true || json['isFeatured'] == 1,
      isSubscribed: json['isSubscribed'] == true || json['isSubscribed'] == 1,
      laborCost: double.tryParse('${json['laborCost'] ?? 0}') ?? 0,
      materialCost: double.tryParse('${json['materialCost'] ?? 0}') ?? 0,
      etaText: etaText,
      notes: etaMatch == null
          ? notes
          : notes.replaceFirst(etaMatch.group(0)!, '').trim(),
    );
  }
}

class OpenJobLead {
  final int requestId;
  final String categoryName;
  final String description;
  final String areaName;
  final double? distanceKm;
  final bool equipmentProvided;
  final bool nearHazard;
  final String urgency;
  final bool quoteSubmitted;
  final DateTime? startDate;
  final DateTime? endDate;

  const OpenJobLead({
    required this.requestId,
    required this.categoryName,
    required this.description,
    required this.areaName,
    required this.distanceKm,
    required this.equipmentProvided,
    required this.nearHazard,
    required this.urgency,
    this.quoteSubmitted = false,
    this.startDate,
    this.endDate,
  });

  factory OpenJobLead.fromJson(Map<String, dynamic> json) {
    final equipmentProvided = json['equipment_provided'];
    final nearHazard = json['near_hazard'];
    return OpenJobLead(
      requestId: int.tryParse('${json['id']}') ?? 0,
      categoryName: json['category_name_en']?.toString() ?? 'Service request',
      description: json['description']?.toString() ?? '',
      areaName: json['location_label']?.toString().trim().isNotEmpty == true
          ? json['location_label'].toString()
          : 'Job site',
      distanceKm: json['distance_km'] == null
          ? null
          : double.tryParse('${json['distance_km']}'),
      equipmentProvided:
          equipmentProvided == true ||
          equipmentProvided == 1 ||
          equipmentProvided?.toString() == '1',
      nearHazard:
          nearHazard == true ||
          nearHazard == 1 ||
          nearHazard?.toString() == '1',
      urgency: json['urgency']?.toString() ?? 'MEDIUM',
      startDate: DateTime.tryParse(json['start_date']?.toString() ?? ''),
      endDate: DateTime.tryParse(json['end_date']?.toString() ?? ''),
      quoteSubmitted:
          json['quote_submitted'] == true ||
          json['quote_submitted'] == 1 ||
          json['quote_submitted']?.toString() == '1',
    );
  }

  OpenJobLead copyWith({bool? quoteSubmitted}) => OpenJobLead(
    requestId: requestId,
    categoryName: categoryName,
    description: description,
    areaName: areaName,
    distanceKm: distanceKm,
    equipmentProvided: equipmentProvided,
    nearHazard: nearHazard,
    urgency: urgency,
    quoteSubmitted: quoteSubmitted ?? this.quoteSubmitted,
    startDate: startDate,
    endDate: endDate,
  );
}

class WorkerJobRecord {
  final int id;
  final int requestId;
  final String status;
  final String categoryName;
  final String description;
  final String locationLabel;
  final String customerName;
  final String customerPhone;
  final double latitude;
  final double longitude;
  final bool equipmentProvided;
  final bool nearHazard;
  final double agreedTotal;
  final DateTime? createdAt;
  final DateTime? startedAt;
  final bool afterPhotoUploaded;
  final bool clientReviewed;
  final bool workerReviewed;

  const WorkerJobRecord({
    required this.id,
    required this.requestId,
    required this.status,
    required this.categoryName,
    required this.description,
    required this.locationLabel,
    required this.customerName,
    required this.customerPhone,
    required this.latitude,
    required this.longitude,
    required this.equipmentProvided,
    required this.nearHazard,
    required this.agreedTotal,
    required this.createdAt,
    required this.startedAt,
    required this.afterPhotoUploaded,
    this.clientReviewed = false,
    this.workerReviewed = false,
  });

  bool get isCompleted =>
      const {'COMPLETED', 'CUSTOMER_CONFIRMED', 'REVIEWED'}.contains(status);
  bool get isCancelledOrDisputed =>
      const {'CANCELLED', 'DISPUTED'}.contains(status);
  bool get isActive => !isCompleted && !isCancelledOrDisputed;

  JobStatus get jobStatus => jobStatusFromServer(status);

  ActiveJob toActiveJob() => ActiveJob(
    id: id,
    categoryName: categoryName,
    description: description,
    status: jobStatus,
    equipmentProvided: equipmentProvided,
    nearHazard: nearHazard,
    startPin: '',
    clientName: customerName,
    clientPhone: customerPhone,
    locationLabel: locationLabel,
    latitude: latitude,
    longitude: longitude,
    baseQuoteTotal: agreedTotal,
    afterPhotoUploaded: afterPhotoUploaded,
    startedAt: startedAt,
    clientReviewed: clientReviewed,
    workerReviewed: workerReviewed,
  );

  static bool _jsonBool(dynamic value) =>
      value == true || value == 1 || value?.toString() == '1';

  factory WorkerJobRecord.fromJson(Map<String, dynamic> json) =>
      WorkerJobRecord(
        id: int.tryParse('${json['id'] ?? 0}') ?? 0,
        requestId: int.tryParse('${json['request_id'] ?? 0}') ?? 0,
        status: json['status']?.toString() ?? 'ACCEPTED',
        categoryName: json['category_name_en']?.toString() ?? 'Service job',
        description: json['description']?.toString() ?? '',
        locationLabel: json['location_label']?.toString() ?? '',
        customerName: json['customer_name']?.toString() ?? 'Customer',
        customerPhone: json['customer_phone']?.toString() ?? '',
        latitude: double.tryParse('${json['latitude'] ?? 0}') ?? 0,
        longitude: double.tryParse('${json['longitude'] ?? 0}') ?? 0,
        equipmentProvided: _jsonBool(json['equipment_provided']),
        nearHazard: _jsonBool(json['near_hazard']),
        agreedTotal: double.tryParse('${json['agreed_total'] ?? 0}') ?? 0,
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        startedAt: DateTime.tryParse(json['started_time']?.toString() ?? ''),
        afterPhotoUploaded: _jsonBool(json['after_photo_uploaded']),
        clientReviewed: _jsonBool(json['client_reviewed']),
        workerReviewed: _jsonBool(json['worker_reviewed']),
      );
}

class CustomerJobRecord {
  final int id;
  final int requestId;
  final String status;
  final String startPin;
  final String workerName;
  final String workerPhone;
  final double agreedTotal;
  final DateTime? createdAt;
  final DateTime? startedAt;
  final bool afterPhotoUploaded;
  final bool clientReviewed;
  final bool workerReviewed;

  const CustomerJobRecord({
    required this.id,
    required this.requestId,
    required this.status,
    required this.startPin,
    required this.workerName,
    required this.workerPhone,
    required this.agreedTotal,
    this.createdAt,
    this.startedAt,
    this.afterPhotoUploaded = false,
    this.clientReviewed = false,
    this.workerReviewed = false,
  });

  bool get isCompleted =>
      const {'COMPLETED', 'CUSTOMER_CONFIRMED', 'REVIEWED'}.contains(status);
  bool get isCancelledOrDisputed =>
      const {'CANCELLED', 'DISPUTED'}.contains(status);
  bool get isActive => !isCompleted && !isCancelledOrDisputed;

  JobStatus get jobStatus => jobStatusFromServer(status);

  ActiveJob toActiveJob({CustomerRequest? request}) => ActiveJob(
    id: id,
    categoryName: request?.categoryName ?? 'Service job',
    description: request?.description ?? 'Booked service job #$id',
    status: jobStatus,
    equipmentProvided: false,
    nearHazard: false,
    startPin: startPin,
    clientName: 'You (Client)',
    clientPhone: '',
    locationLabel: request?.locationLabel ?? '',
    latitude: 0,
    longitude: 0,
    workerName: workerName,
    workerPhone: workerPhone,
    baseQuoteTotal: agreedTotal,
    afterPhotoUploaded: afterPhotoUploaded,
    startedAt: startedAt,
    clientReviewed: clientReviewed,
    workerReviewed: workerReviewed,
    startDate: request?.startDate,
    endDate: request?.endDate,
  );

  factory CustomerJobRecord.fromJson(Map<String, dynamic> json) =>
      CustomerJobRecord(
        id: int.tryParse('${json['id'] ?? 0}') ?? 0,
        requestId: int.tryParse('${json['request_id'] ?? 0}') ?? 0,
        status: json['status']?.toString() ?? 'ACCEPTED',
        startPin: json['start_pin']?.toString() ?? '',
        workerName: json['technician_name']?.toString() ?? 'Worker',
        workerPhone: json['technician_phone']?.toString() ?? '',
        agreedTotal: double.tryParse('${json['agreed_total'] ?? 0}') ?? 0,
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
        startedAt: DateTime.tryParse(json['started_time']?.toString() ?? ''),
        afterPhotoUploaded:
            json['after_photo_key'] != null &&
            json['after_photo_key'].toString().isNotEmpty,
        clientReviewed: WorkerJobRecord._jsonBool(json['client_reviewed']),
        workerReviewed: WorkerJobRecord._jsonBool(json['worker_reviewed']),
      );
}

class CustomerRequest {
  final int id;
  final String categoryName;
  final String description;
  final String status;
  final String locationLabel;
  final double latitude;
  final double longitude;
  final bool equipmentProvided;
  final bool nearHazard;
  final DateTime? createdAt;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isExpired;

  const CustomerRequest({
    required this.id,
    required this.categoryName,
    required this.description,
    required this.status,
    required this.locationLabel,
    this.latitude = 0,
    this.longitude = 0,
    this.equipmentProvided = false,
    this.nearHazard = false,
    this.createdAt,
    this.startDate,
    this.endDate,
    this.isExpired = false,
  });

  bool get canAcceptQuotes =>
      !isExpired && (status == 'REQUESTED' || status == 'QUOTED');
  bool get isCompleted =>
      const {'COMPLETED', 'CUSTOMER_CONFIRMED', 'REVIEWED'}.contains(status);
  bool get isCancelledOrDisputed =>
      isExpired || const {'CANCELLED', 'DISPUTED'}.contains(status);
  bool get isActive => !isCompleted && !isCancelledOrDisputed;

  ActiveJob toActiveJob() => ActiveJob(
    id: id,
    categoryName: categoryName,
    description: description,
    status: jobStatusFromServer(status, fallback: JobStatus.openForQuotes),
    equipmentProvided: equipmentProvided,
    nearHazard: nearHazard,
    startPin: '',
    clientName: 'You (Client)',
    clientPhone: '',
    locationLabel: locationLabel,
    latitude: latitude,
    longitude: longitude,
    startDate: startDate,
    endDate: endDate,
  );

  String get statusLabel {
    if (isExpired) return 'Expired';
    switch (status) {
      case 'REQUESTED':
        return 'Open for quotes';
      case 'QUOTED':
        return 'Quotes received';
      default:
        return status.replaceAll('_', ' ').toLowerCase();
    }
  }

  factory CustomerRequest.fromJson(Map<String, dynamic> json) {
    return CustomerRequest(
      id: int.tryParse('${json['id'] ?? 0}') ?? 0,
      categoryName: json['category_name_en']?.toString() ?? 'Service request',
      description: json['description']?.toString() ?? '',
      status: json['status']?.toString() ?? 'REQUESTED',
      locationLabel: json['location_label']?.toString() ?? '',
      latitude: double.tryParse('${json['latitude'] ?? 0}') ?? 0,
      longitude: double.tryParse('${json['longitude'] ?? 0}') ?? 0,
      equipmentProvided:
          json['equipment_provided'] == true ||
          json['equipment_provided'] == 1 ||
          json['equipment_provided']?.toString() == '1',
      nearHazard:
          json['near_hazard'] == true ||
          json['near_hazard'] == 1 ||
          json['near_hazard']?.toString() == '1',
      startDate: DateTime.tryParse(json['start_date']?.toString() ?? ''),
      endDate: DateTime.tryParse(json['end_date']?.toString() ?? ''),
      isExpired:
          json['is_expired'] == true ||
          json['is_expired'] == 1 ||
          json['is_expired']?.toString() == '1',
      createdAt: json['created_at'] == null
          ? null
          : DateTime.tryParse(json['created_at'].toString()),
    );
  }
}

class ActiveJob {
  final int id;
  final String categoryName;
  final String description;
  final JobStatus status;
  final bool equipmentProvided;
  final bool nearHazard;
  final String startPin;
  final String clientName;
  final String clientPhone;
  final String locationLabel;
  final double latitude;
  final double longitude;
  final String? workerName;
  final String? workerPhone;
  final String? workerKycBadge;
  final double? workerRating;
  final double baseQuoteTotal;
  final double pendingExtraCost;
  final String? pendingExtraReason;
  final double approvedExtraCost;
  final bool beforePhotoUploaded;
  final bool afterPhotoUploaded;
  final DateTime? startedAt;
  final List<QuoteItem> quotes;
  final bool clientReviewed;
  final bool workerReviewed;
  final DateTime? startDate;
  final DateTime? endDate;

  const ActiveJob({
    required this.id,
    required this.categoryName,
    required this.description,
    required this.status,
    required this.equipmentProvided,
    required this.nearHazard,
    required this.startPin,
    required this.clientName,
    required this.clientPhone,
    required this.locationLabel,
    required this.latitude,
    required this.longitude,
    this.workerName,
    this.workerPhone,
    this.workerKycBadge,
    this.workerRating,
    this.baseQuoteTotal = 0,
    this.pendingExtraCost = 0,
    this.pendingExtraReason,
    this.approvedExtraCost = 0,
    this.beforePhotoUploaded = false,
    this.afterPhotoUploaded = false,
    this.startedAt,
    this.quotes = const [],
    this.clientReviewed = false,
    this.workerReviewed = false,
    this.startDate,
    this.endDate,
  });

  double get finalBillTotal => baseQuoteTotal + approvedExtraCost;

  ActiveJob copyWith({
    int? id,
    JobStatus? status,
    String? startPin,
    String? workerName,
    String? workerPhone,
    String? workerKycBadge,
    double? workerRating,
    bool clearWorkerDetails = false,
    double? baseQuoteTotal,
    double? pendingExtraCost,
    String? pendingExtraReason,
    bool clearPendingExtra = false,
    double? approvedExtraCost,
    bool? beforePhotoUploaded,
    bool? afterPhotoUploaded,
    DateTime? startedAt,
    List<QuoteItem>? quotes,
    bool? clientReviewed,
    bool? workerReviewed,
    DateTime? startDate,
    DateTime? endDate,
  }) {
    return ActiveJob(
      id: id ?? this.id,
      categoryName: categoryName,
      description: description,
      status: status ?? this.status,
      equipmentProvided: equipmentProvided,
      nearHazard: nearHazard,
      startPin: startPin ?? this.startPin,
      clientName: clientName,
      clientPhone: clientPhone,
      locationLabel: locationLabel,
      latitude: latitude,
      longitude: longitude,
      workerName: clearWorkerDetails ? null : workerName ?? this.workerName,
      workerPhone: clearWorkerDetails ? null : workerPhone ?? this.workerPhone,
      workerKycBadge: clearWorkerDetails
          ? null
          : workerKycBadge ?? this.workerKycBadge,
      workerRating: clearWorkerDetails
          ? null
          : workerRating ?? this.workerRating,
      baseQuoteTotal: baseQuoteTotal ?? this.baseQuoteTotal,
      pendingExtraCost: clearPendingExtra
          ? 0
          : (pendingExtraCost ?? this.pendingExtraCost),
      pendingExtraReason: clearPendingExtra
          ? null
          : (pendingExtraReason ?? this.pendingExtraReason),
      approvedExtraCost: approvedExtraCost ?? this.approvedExtraCost,
      beforePhotoUploaded: beforePhotoUploaded ?? this.beforePhotoUploaded,
      afterPhotoUploaded: afterPhotoUploaded ?? this.afterPhotoUploaded,
      startedAt: startedAt ?? this.startedAt,
      quotes: quotes ?? this.quotes,
      clientReviewed: clientReviewed ?? this.clientReviewed,
      workerReviewed: workerReviewed ?? this.workerReviewed,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'categoryName': categoryName,
    'description': description,
    'status': status.index,
    'equipmentProvided': equipmentProvided,
    'nearHazard': nearHazard,
    'startPin': startPin,
    'clientName': clientName,
    'clientPhone': clientPhone,
    'locationLabel': locationLabel,
    'latitude': latitude,
    'longitude': longitude,
    'workerName': workerName,
    'workerPhone': workerPhone,
    'workerKycBadge': workerKycBadge,
    'workerRating': workerRating,
    'baseQuoteTotal': baseQuoteTotal,
    'pendingExtraCost': pendingExtraCost,
    'pendingExtraReason': pendingExtraReason,
    'approvedExtraCost': approvedExtraCost,
    'beforePhotoUploaded': beforePhotoUploaded,
    'afterPhotoUploaded': afterPhotoUploaded,
    'startedAt': startedAt?.toIso8601String(),
    'quotes': quotes.map((q) => q.toJson()).toList(),
    'clientReviewed': clientReviewed,
    'workerReviewed': workerReviewed,
    'startDate': startDate?.toIso8601String(),
    'endDate': endDate?.toIso8601String(),
  };

  factory ActiveJob.fromJson(Map<String, dynamic> json) => ActiveJob(
    id: json['id'] ?? 0,
    categoryName: json['categoryName'] ?? '',
    description: json['description'] ?? '',
    status: JobStatus.values[(json['status'] ?? 0) as int],
    equipmentProvided: json['equipmentProvided'] ?? false,
    nearHazard: json['nearHazard'] ?? false,
    startPin: json['startPin'] ?? '4829',
    clientName: json['clientName'] ?? 'Customer',
    clientPhone: json['clientPhone'] ?? '+94770000000',
    locationLabel: json['locationLabel'] ?? 'Colombo 05',
    latitude: (json['latitude'] ?? 6.8906).toDouble(),
    longitude: (json['longitude'] ?? 79.8744).toDouble(),
    workerName: json['workerName'],
    workerPhone: json['workerPhone'],
    workerKycBadge: json['workerKycBadge'],
    workerRating: json['workerRating'] != null
        ? (json['workerRating'] as num).toDouble()
        : null,
    baseQuoteTotal: (json['baseQuoteTotal'] ?? 0).toDouble(),
    pendingExtraCost: (json['pendingExtraCost'] ?? 0).toDouble(),
    pendingExtraReason: json['pendingExtraReason'],
    approvedExtraCost: (json['approvedExtraCost'] ?? 0).toDouble(),
    beforePhotoUploaded: json['beforePhotoUploaded'] ?? false,
    afterPhotoUploaded: json['afterPhotoUploaded'] ?? false,
    startedAt: json['startedAt'] != null
        ? DateTime.tryParse(json['startedAt'])
        : null,
    quotes: (json['quotes'] as List? ?? [])
        .map((q) => QuoteItem.fromJson(Map<String, dynamic>.from(q)))
        .toList(),
    clientReviewed: json['clientReviewed'] ?? false,
    workerReviewed: json['workerReviewed'] ?? false,
    startDate: json['startDate'] == null
        ? null
        : DateTime.tryParse(json['startDate'].toString()),
    endDate: json['endDate'] == null
        ? null
        : DateTime.tryParse(json['endDate'].toString()),
  );
}

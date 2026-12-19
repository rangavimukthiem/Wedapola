import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_client.dart';

class ServiceCategory {
  final int id;
  final String nameEn;
  final String nameSi;
  final String groupNameEn;

  const ServiceCategory({
    required this.id,
    required this.nameEn,
    required this.nameSi,
    required this.groupNameEn,
  });

  factory ServiceCategory.fromJson(Map<String, dynamic> json) {
    return ServiceCategory(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      nameEn: json['name_en']?.toString() ?? '',
      nameSi: json['name_si']?.toString() ?? '',
      groupNameEn: json['group_name_en']?.toString() ?? '',
    );
  }
}

class TechnicianItem {
  final int id;
  final String name;
  final String phone;
  final String? avatarUrl;
  final String bio;
  final String verificationStatus;
  final bool policeReportVerified;
  final double rating;
  final int totalReviews;
  final int completedJobsCount;
  final double? distance;
  final List<String> categoryNames;
  final bool isFeatured;
  final bool isSubscribed;

  const TechnicianItem({
    required this.id,
    required this.name,
    required this.phone,
    this.avatarUrl,
    required this.bio,
    required this.verificationStatus,
    this.policeReportVerified = false,
    required this.rating,
    required this.totalReviews,
    required this.completedJobsCount,
    this.distance,
    required this.categoryNames,
    this.isFeatured = false,
    this.isSubscribed = false,
  });

  factory TechnicianItem.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'];
    final List<String> catNames = [];
    if (rawCats is List) {
      for (final c in rawCats) {
        if (c is Map && c['name_en'] != null) {
          catNames.add(c['name_en'].toString());
        } else if (c is String) {
          catNames.add(c);
        }
      }
    }

    return TechnicianItem(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      name: json['name']?.toString() ?? 'Worker',
      phone: json['phone']?.toString() ?? '',
      avatarUrl: json['avatar_url']?.toString(),
      bio: json['bio']?.toString() ?? '',
      verificationStatus:
          json['verification_status']?.toString() ?? 'BASIC_VERIFIED',
      policeReportVerified: json['police_report_status']?.toString() == 'VERIFIED',
      rating: double.tryParse('${json['rating'] ?? 0}') ?? 0.0,
      totalReviews: int.tryParse('${json['total_reviews'] ?? 0}') ?? 0,
      completedJobsCount:
          int.tryParse('${json['completed_jobs_count'] ?? 0}') ?? 0,
      distance: json['distance'] != null
          ? double.tryParse('${json['distance']}')
          : null,
      categoryNames: catNames,
      isFeatured:
          json['is_featured'] == true ||
          json['is_featured'] == 1 ||
          json['is_featured']?.toString() == '1',
      isSubscribed:
          json['is_subscribed'] == true ||
          json['is_subscribed'] == 1 ||
          json['is_subscribed']?.toString() == '1',
    );
  }
}

final homeRepositoryProvider = Provider(
  (ref) => HomeRepository(ref.watch(dioProvider)),
);

class HomeRepository {
  final Dio _dio;
  HomeRepository(this._dio);

  Future<List<ServiceCategory>> getCategories() async {
    final response = await _dio.get('/categories');
    final payload = response.data is Map
        ? response.data['categories'] ?? response.data['data']
        : response.data;
    if (payload is! List) {
      throw const FormatException(
        'The server returned invalid service categories.',
      );
    }
    final categories = payload
        .whereType<Map>()
        .map(
          (item) => ServiceCategory.fromJson(Map<String, dynamic>.from(item)),
        )
        .where((category) => category.id > 0 && category.nameEn.isNotEmpty)
        .toList();
    if (categories.isEmpty) {
      throw const FormatException('No service categories are available yet.');
    }
    return categories;
  }

  Future<List<TechnicianItem>> getAvailableTechnicians({
    int? categoryId,
    String? search,
    double? latitude,
    double? longitude,
  }) async {
    final query = <String, dynamic>{'radius': 50};
    if (categoryId != null) query['categoryId'] = categoryId;
    if (search != null && search.trim().isNotEmpty) {
      query['search'] = search.trim();
    }
    if (latitude != null && longitude != null) {
      query['latitude'] = latitude;
      query['longitude'] = longitude;
    }

    final response = await _dio.get(
      '/technicians/available',
      queryParameters: query,
    );
    final raw = response.data is Map ? response.data['data'] : response.data;
    if (raw is! List) {
      throw const FormatException(
        'The server returned an invalid available workers list.',
      );
    }
    return raw
        .map((item) => TechnicianItem.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  Future<void> submitInquiry({
    required String customerName,
    required String customerPhone,
    required String description,
    int? technicianId,
    int? categoryId,
    String urgency = 'MEDIUM',
  }) async {
    await _dio.post(
      '/technicians/inquiry',
      data: {
        'customerName': customerName,
        'customerPhone': customerPhone,
        'description': description,
        'technicianId': technicianId,
        'categoryId': categoryId,
        'urgency': urgency,
      },
    );
  }
}

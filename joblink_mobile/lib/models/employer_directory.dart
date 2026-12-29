import 'job.dart';

class EmployerSummary {
  const EmployerSummary({
    required this.id,
    required this.companyName,
    this.contactName,
    this.employerType,
    this.logoUrl,
    this.address,
    this.industry,
    this.companySize,
    this.description,
    this.verificationStatus = 'UNVERIFIED',
    this.isVip = false,
    this.verificationLabel,
    this.responseRate,
    this.avgResponseMinutes,
    this.averageRating = 0,
    this.reviewCount = 0,
    this.activeJobCount = 0,
  });

  final String id;
  final String companyName;
  final String? contactName;
  final String? employerType;
  final String? logoUrl;
  final String? address;
  final String? industry;
  final String? companySize;
  final String? description;
  final String verificationStatus;
  final bool isVip;
  final String? verificationLabel;
  final double? responseRate;
  final int? avgResponseMinutes;
  final double averageRating;
  final int reviewCount;
  final int activeJobCount;

  bool get isVerified =>
      isVip ||
          verificationStatus == 'VERIFIED' ||
          (verificationLabel != null && verificationLabel!.trim().isNotEmpty);

  String get typeLabel => employerType == 'INDIVIDUAL'
      ? 'Cá nhân / Hộ gia đình'
      : 'Doanh nghiệp / Cửa hàng';

  String get responseTimeText {
    final mins = avgResponseMinutes;
    if (mins == null || mins <= 0) return 'Chưa có thống kê';
    if (mins < 60) return 'Phản hồi trong ~$mins phút';
    final hours = (mins / 60).round();
    return 'Phản hồi trong ~$hours giờ';
  }

  factory EmployerSummary.fromJson(Map<String, dynamic> json) {
    final countMap = json['_count'] is Map
        ? Map<String, dynamic>.from(json['_count'] as Map)
        : const <String, dynamic>{};
    final ratingSummary = json['ratingSummary'] is Map
        ? Map<String, dynamic>.from(json['ratingSummary'] as Map)
        : const <String, dynamic>{};

    final rawCompanyName = json['companyName']?.toString().trim();
    final rawContactName = json['contactName']?.toString().trim();
    final rawLogo = json['logoUrl']?.toString().trim();
    final rawAvatar = json['avatarUrl']?.toString().trim();

    return EmployerSummary(
      id: json['id']?.toString() ?? '',
      companyName: (rawCompanyName != null && rawCompanyName.isNotEmpty)
          ? rawCompanyName
          : (rawContactName != null && rawContactName.isNotEmpty
          ? rawContactName
          : 'Nhà tuyển dụng'),
      contactName: json['contactName']?.toString(),
      employerType: json['employerType']?.toString(),
      logoUrl: (rawLogo != null && rawLogo.isNotEmpty)
          ? rawLogo
          : (rawAvatar != null && rawAvatar.isNotEmpty ? rawAvatar : null),
      address: json['address']?.toString(),
      industry: json['industry']?.toString(),
      companySize: json['companySize']?.toString(),
      description: json['description']?.toString(),
      verificationStatus:
      json['verificationStatus']?.toString() ?? 'UNVERIFIED',
      isVip: json['isVip'] == true,
      verificationLabel: json['verificationLabel']?.toString(),
      responseRate: _toDouble(json['responseRate']),
      avgResponseMinutes: _toInt(json['avgResponseMinutes']),
      averageRating: _toDouble(
        json['averageRating'] ??
            json['ratingAvg'] ??
            ratingSummary['averageRating'],
      ) ??
          0.0,
      reviewCount: _toInt(
        json['reviewCount'] ??
            json['totalReviews'] ??
            ratingSummary['totalReviews'] ??
            countMap['reviews'],
      ) ??
          0,
      activeJobCount: _toInt(
        json['activeJobCount'] ??
            json['activeJobsCount'] ??
            countMap['jobs'],
      ) ??
          0,
    );
  }
}

class EmployerReviewItem {
  const EmployerReviewItem({
    required this.id,
    required this.rating,
    this.comment,
    required this.workerName,
    this.workerAvatarUrl,
    this.jobTitle,
    this.createdAt,
  });

  final String id;
  final int rating;
  final String? comment;
  final String workerName;
  final String? workerAvatarUrl;
  final String? jobTitle;
  final DateTime? createdAt;

  String get timeAgoText {
    if (createdAt == null) return '';
    final diff = DateTime.now().difference(createdAt!);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inHours < 1) return '${diff.inMinutes} phút trước';
    if (diff.inDays < 1) return '${diff.inHours} giờ trước';
    if (diff.inDays < 30) return '${diff.inDays} ngày trước';
    return '${createdAt!.day.toString().padLeft(2, '0')}/${createdAt!.month.toString().padLeft(2, '0')}/${createdAt!.year}';
  }

  factory EmployerReviewItem.fromJson(Map<String, dynamic> json) {
    final rawReviewer = json['worker'] is Map
        ? json['worker']
        : (json['reviewer'] is Map ? json['reviewer'] : null);
    final worker = rawReviewer is Map
        ? Map<String, dynamic>.from(rawReviewer)
        : const <String, dynamic>{};
    final job = json['job'] is Map
        ? Map<String, dynamic>.from(json['job'] as Map)
        : const <String, dynamic>{};

    final rawName = worker['fullName']?.toString().trim();
    final rawAvatar = worker['avatarUrl']?.toString().trim();

    return EmployerReviewItem(
      id: json['id']?.toString() ?? '',
      rating: (_toInt(json['rating']) ?? 5).clamp(1, 5),
      comment: json['comment']?.toString(),
      workerName: (rawName != null && rawName.isNotEmpty)
          ? rawName
          : 'Ứng viên JobLink',
      workerAvatarUrl:
      (rawAvatar != null && rawAvatar.isNotEmpty) ? rawAvatar : null,
      jobTitle: job['title']?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

class EmployerDetail {
  const EmployerDetail({
    required this.summary,
    this.website,
    this.jobs = const [],
    this.reviews = const [],
    this.ratingBreakdown = const {},
    this.canReview = true,
  });

  final EmployerSummary summary;
  final String? website;
  final List<Job> jobs;
  final List<EmployerReviewItem> reviews;
  final Map<int, int> ratingBreakdown;
  final bool canReview;

  factory EmployerDetail.fromJson(Map<String, dynamic> json) {
    final summary = EmployerSummary.fromJson(json);

    final rawJobs = json['jobs'] is List ? json['jobs'] as List : const [];
    final jobs = rawJobs
        .whereType()
        .map((item) {
      final map = Map<String, dynamic>.from(item);
      map['employer'] ??= {
        'id': summary.id,
        'companyName': summary.companyName,
        'logoUrl': summary.logoUrl,
        'employerType': summary.employerType,
        'verificationStatus': summary.verificationStatus,
        'isVip': summary.isVip,
        'verificationLabel': summary.verificationLabel,
      };
      return Job.fromJson(map);
    })
        .where((j) => j.id.isNotEmpty)
        .toList();

    final rawReviews =
    json['reviews'] is List ? json['reviews'] as List : const [];
    final reviews = rawReviews
        .whereType()
        .map(
          (item) =>
          EmployerReviewItem.fromJson(Map<String, dynamic>.from(item)),
    )
        .toList();

    final breakdown = <int, int>{1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
    final ratingSummary = json['ratingSummary'] is Map
        ? Map<String, dynamic>.from(json['ratingSummary'] as Map)
        : const <String, dynamic>{};
    final rawBreakdown =
        json['ratingBreakdown'] ??
            json['starCounts'] ??
            ratingSummary['distribution'];
    if (rawBreakdown is Map) {
      for (final entry in rawBreakdown.entries) {
        final star = int.tryParse(entry.key.toString());
        final count = _toInt(entry.value);
        if (star != null && star >= 1 && star <= 5 && count != null) {
          breakdown[star] = count;
        }
      }
    } else {
      for (final r in reviews) {
        breakdown[r.rating] = (breakdown[r.rating] ?? 0) + 1;
      }
    }

    return EmployerDetail(
      summary: summary,
      website: json['website']?.toString(),
      jobs: jobs,
      reviews: reviews,
      ratingBreakdown: breakdown,
      canReview: json['canReview'] != false,
    );
  }
}

class EmployerListResult {
  const EmployerListResult({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  });

  final List<EmployerSummary> items;
  final int page;
  final int limit;
  final int total;
  final int totalPages;
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

int? _toInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value.toString());
}
import '../core/constants/api_constants.dart';

class JobBranchItem {
  final String id;
  final String branchName;
  final String address;
  final double latitude;
  final double longitude;
  final int headcount;
  final int acceptedCount;

  const JobBranchItem({
    required this.id,
    required this.branchName,
    required this.address,
    required this.latitude,
    required this.longitude,
    this.headcount = 1,
    this.acceptedCount = 0,
  });

  factory JobBranchItem.fromJson(Map<String, dynamic> json) {
    return JobBranchItem(
      id: json['id']?.toString() ?? '',
      branchName: json['branchName']?.toString() ?? 'Chi nhánh',
      address: json['address']?.toString() ?? '',
      latitude: Job._toDouble(json['latitude']) ?? 0,
      longitude: Job._toDouble(json['longitude']) ?? 0,
      headcount: Job._toInt(json['headcount']) ?? 1,
      acceptedCount: Job._toInt(json['acceptedCount']) ?? 0,
    );
  }

  Map<String, dynamic> toPayload() => {
    'branchName': branchName,
    'address': address,
    'latitude': latitude,
    'longitude': longitude,
    'headcount': headcount,
  };
}

class JobShiftItem {
  final String id;
  final String label;
  final String? dayOfWeek;
  final DateTime? shiftDate;
  final int startMinute;
  final int endMinute;
  final int headcount;
  final int acceptedCount;

  const JobShiftItem({
    required this.id,
    required this.label,
    this.dayOfWeek,
    this.shiftDate,
    required this.startMinute,
    required this.endMinute,
    this.headcount = 1,
    this.acceptedCount = 0,
  });

  factory JobShiftItem.fromJson(Map<String, dynamic> json) {
    return JobShiftItem(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? 'Ca làm việc',
      dayOfWeek: json['dayOfWeek']?.toString(),
      shiftDate: Job._parseDateTime(json['shiftDate']),
      startMinute: Job._toInt(json['startMinute']) ?? 0,
      endMinute: Job._toInt(json['endMinute']) ?? 0,
      headcount: Job._toInt(json['headcount']) ?? 1,
      acceptedCount: Job._toInt(json['acceptedCount']) ?? 0,
    );
  }

  String get timeRangeText {
    String fmt(int mins) {
      final normalized = mins % (24 * 60);
      final h = (normalized ~/ 60).toString().padLeft(2, '0');
      final m = (normalized % 60).toString().padLeft(2, '0');
      return '$h:$m';
    }

    return '${fmt(startMinute)} - ${fmt(endMinute)}';
  }

  String get dayText {
    if (dayOfWeek != null && dayOfWeek!.isNotEmpty) {
      final order = Job._dayOrder(dayOfWeek!);
      if (order != null) return Job._dayTextFromOrder(order);
    }
    if (shiftDate != null) {
      final local = shiftDate!.toLocal();
      return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}';
    }
    return '';
  }

  Map<String, dynamic> toPayload() => {
    'label': label,
    if (dayOfWeek != null && dayOfWeek!.isNotEmpty) 'dayOfWeek': dayOfWeek,
    if (shiftDate != null) 'shiftDate': shiftDate!.toUtc().toIso8601String(),
    'startMinute': startMinute,
    'endMinute': endMinute,
    'headcount': headcount,
  };
}

class Job {
  final String id;
  final String title;
  final String? description;
  final String? requirements;

  final double? salary;
  final String? salaryType;

  final String? location;
  final double? latitude;
  final double? longitude;
  final double? distanceKm;

  final String? shiftType;
  final String? startTime;
  final String? endTime;
  final List<String> workDays;
  final String? categoryId;
  final DateTime? createdAt;

  final bool cvRequired;
  final DateTime? deadline;
  final String? status;

  final String? employerId;
  final String? employerName;
  final String? employerAvatarUrl;
  final String? employerType;
  final String? employerVerificationLabel;
  final String? categoryName;

  final bool employerVerified;
  final int applicationCount;

  final List<String> skills;

  final String? workType;
  final bool? flexibleSchedule;
  final String? payoutFrequency;
  final String? contactPerson;
  final String? contactPhone;
  final String? experienceLevel;
  final String? benefits;

  // High-volume & Shift-based fields
  final int headcount;
  final int acceptedCount;
  final String hireMode; // MANUAL | INSTANT_BOOK
  final String shiftSelectionMode; // FLEXIBLE_SHIFT | FIXED_PACKAGE
  final int minShiftsPerWeek;
  final bool autoCloseWhenFull;
  final double? maxRadiusKm;
  final double minReliabilityScore;
  final bool requireReconfirm;
  final List<JobBranchItem> branches;
  final List<JobShiftItem> shifts;

  const Job({
    required this.id,
    required this.title,
    this.description,
    this.requirements,
    this.salary,
    this.salaryType,
    this.location,
    this.latitude,
    this.longitude,
    this.distanceKm,
    this.shiftType,
    this.startTime,
    this.endTime,
    this.workDays = const [],
    this.categoryId,
    this.createdAt,
    this.cvRequired = false,
    this.deadline,
    this.status,
    this.employerId,
    this.employerName,
    this.employerAvatarUrl,
    this.employerType,
    this.employerVerificationLabel,
    this.categoryName,
    this.employerVerified = false,
    this.applicationCount = 0,
    this.skills = const [],
    this.workType,
    this.flexibleSchedule,
    this.payoutFrequency,
    this.contactPerson,
    this.contactPhone,
    this.experienceLevel,
    this.benefits,
    this.headcount = 1,
    this.acceptedCount = 0,
    this.hireMode = 'MANUAL',
    this.shiftSelectionMode = 'FLEXIBLE_SHIFT',
    this.minShiftsPerWeek = 1,
    this.autoCloseWhenFull = true,
    this.maxRadiusKm,
    this.minReliabilityScore = 70.0,
    this.requireReconfirm = true,
    this.branches = const [],
    this.shifts = const [],
  });

  factory Job.fromJson(Map<String, dynamic> json) {
    // =====================================================
    // EMPLOYER
    // =====================================================

    final employer = json['employer'];

    String? employerName;
    String? employerAvatarUrl;
    String? employerType;
    String? employerVerificationLabel;

    if (employer is Map) {
      final rawCompany = employer['companyName']?.toString().trim();
      final rawContact = employer['contactName']?.toString().trim();
      employerName = (rawCompany != null && rawCompany.isNotEmpty)
          ? rawCompany
          : (rawContact != null && rawContact.isNotEmpty ? rawContact : null);

      final employerUser = employer['user'];
      employerAvatarUrl = ApiConstants.resolveUrl(
        employer['avatarUrl']?.toString() ??
            employer['avatar']?.toString() ??
            (employerUser is Map ? employerUser['avatarUrl']?.toString() : null),
      );
      employerType = employer['employerType']?.toString();
      employerVerificationLabel = employer['verificationLabel']?.toString();
    }

    employerAvatarUrl ??= ApiConstants.resolveUrl(
      json['employerAvatarUrl']?.toString(),
    );

    // =====================================================
    // CATEGORY
    // =====================================================

    final category = json['category'];

    String? categoryName;
    final categoryId = json['categoryId']?.toString() ??
        (category is Map ? category['id']?.toString() : null);

    if (category is Map) {
      categoryName = category['name']?.toString();
    }

    // =====================================================
    // SKILLS
    // =====================================================

    final skills = <String>[];
    final jobSkills = json['jobSkills'];

    if (jobSkills is List) {
      for (final item in jobSkills) {
        if (item is! Map) continue;
        final skill = item['skill'];
        if (skill is! Map) continue;
        final name = skill['name']?.toString();
        if (name != null && name.isNotEmpty) {
          skills.add(name);
        }
      }
    }

    if (skills.isEmpty && json['skills'] is List) {
      for (final item in json['skills']) {
        if (item is Map) {
          final name = item['name']?.toString();
          if (name != null && name.isNotEmpty) {
            skills.add(name);
          }
        } else {
          final name = item?.toString().trim() ?? '';
          if (name.isNotEmpty) {
            skills.add(name);
          }
        }
      }
    }

    // =====================================================
    // WORK DAYS, BRANCHES & SHIFTS
    // =====================================================

    final workDays = <String>[];
    final rawWorkDays = json['workDays'];
    if (rawWorkDays is List) {
      for (final item in rawWorkDays) {
        final value = item.toString();
        if (value.isNotEmpty) {
          workDays.add(value);
        }
      }
    }

    final branches = <JobBranchItem>[];
    if (json['branches'] is List) {
      for (final item in json['branches']) {
        if (item is Map) {
          branches.add(JobBranchItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    final shifts = <JobShiftItem>[];
    if (json['shifts'] is List) {
      for (final item in json['shifts']) {
        if (item is Map) {
          shifts.add(JobShiftItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }

    // =====================================================
    // DATES & COUNTS
    // =====================================================

    final deadline = _parseDateTime(json['deadline']);
    final createdAt = _parseDateTime(json['createdAt']);

    bool employerVerified = false;
    if (employer is Map) {
      employerVerified = employerType == 'COMPANY' &&
          employer['verificationStatus']?.toString() == 'VERIFIED';
    }

    int applicationCount = 0;
    final rawCount = json['_count'];
    if (rawCount is Map) {
      applicationCount = _toInt(rawCount['applications']) ?? 0;
    } else {
      applicationCount = _toInt(json['applicationCount']) ?? 0;
    }

    return Job(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Công việc',
      description: json['description']?.toString(),
      requirements: json['requirements']?.toString(),
      salary: _toDouble(json['salary']),
      salaryType: json['salaryType']?.toString(),
      location: json['location']?.toString(),
      latitude: _toDouble(json['latitude']),
      longitude: _toDouble(json['longitude']),
      distanceKm: _toDouble(json['distanceKm']),
      shiftType: json['shiftType']?.toString(),
      startTime: _parseClockTime(json['startTime']),
      endTime: _parseClockTime(json['endTime']),
      workDays: workDays,
      categoryId: categoryId,
      createdAt: createdAt,
      cvRequired: json['cvRequired'] == true,
      deadline: deadline,
      status: json['status']?.toString(),
      employerId: json['employerId']?.toString() ??
          (employer is Map ? employer['id']?.toString() : null),
      employerName:
      employerName ?? json['companyName']?.toString() ?? 'Nhà tuyển dụng',
      employerVerified: employerVerified,
      employerType: employerType,
      employerVerificationLabel: employerVerificationLabel,
      applicationCount: applicationCount,
      employerAvatarUrl: employerAvatarUrl,
      categoryName: categoryName,
      skills: skills,
      workType: json['workType']?.toString(),
      flexibleSchedule: json['flexibleSchedule'] == true,
      payoutFrequency: json['payoutFrequency']?.toString(),
      contactPerson: json['contactPerson']?.toString(),
      contactPhone: json['contactPhone']?.toString(),
      experienceLevel: json['experienceLevel']?.toString(),
      benefits: json['benefits']?.toString(),
      headcount: _toInt(json['headcount']) ?? 1,
      acceptedCount: _toInt(json['acceptedCount']) ?? 0,
      hireMode: json['hireMode']?.toString() ?? 'MANUAL',
      shiftSelectionMode:
      json['shiftSelectionMode']?.toString() ?? 'FLEXIBLE_SHIFT',
      minShiftsPerWeek: _toInt(json['minShiftsPerWeek']) ?? 1,
      autoCloseWhenFull: json['autoCloseWhenFull'] != false,
      maxRadiusKm: _toDouble(json['maxRadiusKm']),
      minReliabilityScore: _toDouble(json['minReliabilityScore']) ?? 70.0,
      requireReconfirm: json['requireReconfirm'] != false,
      branches: branches,
      shifts: shifts,
    );
  }

  // =====================================================
  // HIGH-VOLUME & SHIFT GETTERS
  // =====================================================

  bool get isInstantBook => hireMode == 'INSTANT_BOOK';

  bool get isFull =>
      status == 'FULL' || (headcount > 0 && acceptedCount >= headcount);

  int get remainingSlots => (headcount - acceptedCount).clamp(0, headcount);

  String get headcountSummaryText => 'Đã nhận $acceptedCount/$headcount suất';

  String get hireModeText => isInstantBook
      ? 'Chốt suất tự động (Instant Book)'
      : 'Duyệt hồ sơ thủ công';

  // =====================================================
  // SALARY
  // =====================================================

  String get salaryText {
    if (salary == null) {
      return 'Thỏa thuận';
    }

    final amount = '${_formatMoney(salary!)}đ';

    switch (salaryType) {
      case 'HOURLY':
        return '$amount/giờ';
      case 'DAILY':
        return '$amount/ngày';
      case 'SHIFT':
        return '$amount/ca';
      case 'MONTHLY':
        return '$amount/tháng';
      case 'FIXED':
        return '$amount/trọn việc';
      default:
        return amount;
    }
  }

  String get salaryTypeText {
    switch (salaryType) {
      case 'HOURLY':
        return 'Theo giờ';
      case 'DAILY':
        return 'Theo ngày';
      case 'SHIFT':
        return 'Theo ca';
      case 'MONTHLY':
        return 'Theo tháng';
      case 'FIXED':
        return 'Trọn công việc';
      default:
        return 'Chưa xác định';
    }
  }

  // =====================================================
  // SHIFT
  // =====================================================

  String get shiftTypeText {
    switch (shiftType) {
      case 'MORNING':
        return 'Ca sáng';
      case 'AFTERNOON':
        return 'Ca chiều';
      case 'EVENING':
        return 'Ca tối';
      case 'NIGHT':
        return 'Ca đêm';
      case 'FLEXIBLE':
        return 'Linh hoạt';
      default:
        return 'Chưa xác định';
    }
  }

  // =====================================================
  // WORK DAYS & SCHEDULE
  // =====================================================

  String get workDaysText {
    final formatted = _formatWorkDays(workDays, omitIfEmptyOrComplex: false);
    if (formatted.isEmpty) {
      return 'Chưa cập nhật ngày làm';
    }
    return formatted;
  }

  String get compactWorkDaysText {
    return _formatWorkDays(workDays, omitIfEmptyOrComplex: true);
  }

  String get timeText {
    if (startTime != null && endTime != null) {
      return '$startTime - $endTime';
    }
    return shiftTypeText;
  }

  String get scheduleText {
    final compact = compactScheduleText;
    if (compact.isEmpty) {
      return 'Chưa cập nhật lịch làm';
    }
    return compact;
  }

  String get compactScheduleText {
    final parts = <String>[];

    final days = compactWorkDaysText;
    if (days.isNotEmpty) {
      parts.add(days);
    }

    if (startTime != null && endTime != null) {
      parts.add('$startTime - $endTime');
    } else if (shiftType != null) {
      final shift = shiftTypeText;
      if (shift != 'Chưa xác định') {
        parts.add(shift);
      }
    }

    return parts.join(' • ');
  }

  // =====================================================
  // DEADLINE & DISTANCE
  // =====================================================

  String get deadlineText {
    if (deadline == null) {
      return 'Không giới hạn';
    }

    final local = deadline!.toLocal();

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}';
  }

  String get distanceText {
    if (distanceKm == null) {
      return location ?? 'Chưa cập nhật địa điểm';
    }
    return '${distanceKm!.toStringAsFixed(1)} km';
  }

  String get locationDistanceText {
    final cleanLocation = location?.trim();

    if (distanceKm != null) {
      final distance = '${distanceKm!.toStringAsFixed(1)} km';

      if (cleanLocation != null && cleanLocation.isNotEmpty) {
        return '$cleanLocation • $distance';
      }

      return distance;
    }

    if (cleanLocation != null && cleanLocation.isNotEmpty) {
      return cleanLocation;
    }

    return 'Chưa cập nhật địa điểm';
  }

  String? get formattedDistanceKm {
    if (distanceKm == null) return null;
    return '${distanceKm!.toStringAsFixed(1)} km';
  }

  Job copyWith({
    double? distanceKm,
    int? applicationCount,
    int? acceptedCount,
    String? status,
  }) {
    return Job(
      id: id,
      title: title,
      description: description,
      requirements: requirements,
      salary: salary,
      salaryType: salaryType,
      location: location,
      latitude: latitude,
      longitude: longitude,
      distanceKm: distanceKm ?? this.distanceKm,
      shiftType: shiftType,
      startTime: startTime,
      endTime: endTime,
      workDays: workDays,
      categoryId: categoryId,
      createdAt: createdAt,
      cvRequired: cvRequired,
      deadline: deadline,
      status: status ?? this.status,
      employerId: employerId,
      employerName: employerName,
      employerAvatarUrl: employerAvatarUrl,
      employerType: employerType,
      employerVerificationLabel: employerVerificationLabel,
      categoryName: categoryName,
      employerVerified: employerVerified,
      applicationCount: applicationCount ?? this.applicationCount,
      skills: skills,
      workType: workType,
      flexibleSchedule: flexibleSchedule,
      payoutFrequency: payoutFrequency,
      contactPerson: contactPerson,
      contactPhone: contactPhone,
      experienceLevel: experienceLevel,
      benefits: benefits,
      headcount: headcount,
      acceptedCount: acceptedCount ?? this.acceptedCount,
      hireMode: hireMode,
      shiftSelectionMode: shiftSelectionMode,
      minShiftsPerWeek: minShiftsPerWeek,
      autoCloseWhenFull: autoCloseWhenFull,
      maxRadiusKm: maxRadiusKm,
      minReliabilityScore: minReliabilityScore,
      requireReconfirm: requireReconfirm,
      branches: branches,
      shifts: shifts,
    );
  }

  String get postedAgoText {
    if (createdAt == null) {
      return '';
    }

    final days = DateTime.now().difference(createdAt!.toLocal()).inDays;
    if (days <= 0) return 'Vừa đăng';
    if (days == 1) return 'Đăng hôm qua';
    if (days < 7) return 'Đăng $days ngày trước';

    final weeks = (days / 7).floor();
    if (weeks < 5) return 'Đăng $weeks tuần trước';

    final months = (days / 30).floor();
    return 'Đăng $months tháng trước';
  }

  String get cvText {
    return cvRequired ? 'Yêu cầu CV' : 'Không cần CV';
  }

  String get applicationCountText {
    if (applicationCount == 0) {
      return 'Chưa có ứng viên';
    }
    return '$applicationCount ứng viên';
  }

  bool get hasCoordinates {
    return latitude != null && longitude != null;
  }

  // =====================================================
  // HELPERS
  // =====================================================

  static String? resolveImageUrl(String? rawUrl) {
    return ApiConstants.resolveUrl(rawUrl);
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  static String? _parseClockTime(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;

    final parsed = DateTime.tryParse(text);
    if (parsed != null) {
      final utc = parsed.toUtc();
      final hour = utc.hour.toString().padLeft(2, '0');
      final minute = utc.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    }

    final parts = text.split(':');
    if (parts.length >= 2) {
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);

      if (hour != null &&
          minute != null &&
          hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59) {
        return '${hour.toString().padLeft(2, '0')}:'
            '${minute.toString().padLeft(2, '0')}';
      }
    }

    return null;
  }

  static int? _dayOrder(String value) {
    switch (value.trim().toUpperCase()) {
      case 'MONDAY':
      case 'MON':
      case 'T2':
      case '2':
        return 1;
      case 'TUESDAY':
      case 'TUE':
      case 'T3':
      case '3':
        return 2;
      case 'WEDNESDAY':
      case 'WED':
      case 'T4':
      case '4':
        return 3;
      case 'THURSDAY':
      case 'THU':
      case 'T5':
      case '5':
        return 4;
      case 'FRIDAY':
      case 'FRI':
      case 'T6':
      case '6':
        return 5;
      case 'SATURDAY':
      case 'SAT':
      case 'T7':
      case '7':
        return 6;
      case 'SUNDAY':
      case 'SUN':
      case 'CN':
      case '8':
        return 7;
      default:
        return null;
    }
  }

  static String _dayTextFromOrder(int order) {
    switch (order) {
      case 1:
        return 'T2';
      case 2:
        return 'T3';
      case 3:
        return 'T4';
      case 4:
        return 'T5';
      case 5:
        return 'T6';
      case 6:
        return 'T7';
      case 7:
        return 'CN';
      default:
        return '';
    }
  }

  static String _formatWorkDays(
      List<String> rawDays, {
        required bool omitIfEmptyOrComplex,
      }) {
    if (rawDays.isEmpty) return '';

    final orderSet = <int>{};
    for (final raw in rawDays) {
      final order = _dayOrder(raw);
      if (order != null) orderSet.add(order);
    }

    if (orderSet.isEmpty) return '';

    final orders = orderSet.toList()..sort();

    if (orders.length == 2 && orders[0] == 6 && orders[1] == 7) {
      return 'Cuối tuần';
    }

    final isContiguous = orders.last - orders.first + 1 == orders.length;
    if (isContiguous) {
      if (orders.length == 1) {
        return _dayTextFromOrder(orders.first);
      }
      return '${_dayTextFromOrder(orders.first)} - ${_dayTextFromOrder(orders.last)}';
    }

    if (orders.length <= 3) {
      return orders.map(_dayTextFromOrder).join(', ');
    }

    if (omitIfEmptyOrComplex) return '';

    return orders.map(_dayTextFromOrder).join(', ');
  }

  static String _formatMoney(double value) {
    final text = value.round().toString();
    final buffer = StringBuffer();

    for (int i = 0; i < text.length; i++) {
      if (i > 0 && (text.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(text[i]);
    }

    return buffer.toString();
  }
}

// =======================================================
// AI RECOMMENDATION
// =======================================================

class JobRecommendation {
  final Job job;
  final double score;
  final List<String> reasons;

  const JobRecommendation({
    required this.job,
    required this.score,
    required this.reasons,
  });

  factory JobRecommendation.fromJson(Map<String, dynamic> json) {
    final rawJob = json['job'];
    final Map<String, dynamic> jobJson;

    if (rawJob is Map) {
      jobJson = Map<String, dynamic>.from(rawJob);
      jobJson['distanceKm'] ??= json['distanceKm'];
    } else {
      jobJson = Map<String, dynamic>.from(json);
    }

    final rawReasons = json['reasons'];
    final reasons = <String>[];

    if (rawReasons is List) {
      for (final reason in rawReasons) {
        reasons.add(reason.toString());
      }
    } else if (rawReasons != null) {
      reasons.add(rawReasons.toString());
    }

    return JobRecommendation(
      job: Job.fromJson(jobJson),
      score: Job._toDouble(json['score']) ?? 0,
      reasons: reasons,
    );
  }

  int get percentage {
    if (score <= 1) {
      return (score * 100).round();
    }
    return score.round();
  }
}
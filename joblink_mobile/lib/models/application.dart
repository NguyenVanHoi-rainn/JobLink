import 'job.dart';

class JobApplication {
  final String id;
  final String jobId;
  final String? workerId;
  final String? cvId;
  final String status;
  final String? note;
  final DateTime? createdAt;
  final double? matchingScore;
  final Job? job;

  // High-volume & Shift-based fields
  final List<String> selectedShiftIds;
  final List<String> selectedBranchIds;
  final String? assignedBranchId;
  final JobBranchItem? assignedBranch;
  final double shiftMatchRate;
  final double? distanceKm;
  final int? waitlistRank;
  final DateTime? offerExpiresAt;
  final DateTime? reconfirmedAt;
  final DateTime? arrivedAt;

  const JobApplication({
    required this.id,
    required this.jobId,
    this.workerId,
    this.cvId,
    required this.status,
    this.note,
    this.createdAt,
    this.matchingScore,
    this.job,
    this.selectedShiftIds = const [],
    this.selectedBranchIds = const [],
    this.assignedBranchId,
    this.assignedBranch,
    this.shiftMatchRate = 0,
    this.distanceKm,
    this.waitlistRank,
    this.offerExpiresAt,
    this.reconfirmedAt,
    this.arrivedAt,
  });

  factory JobApplication.fromJson(
      Map<String, dynamic> json,
      ) {
    final rawJob = json['job'];
    Job? job;
    if (rawJob is Map) {
      job = Job.fromJson(
        Map<String, dynamic>.from(rawJob),
      );
    }

    final rawBranch = json['assignedBranch'];
    JobBranchItem? assignedBranch;
    if (rawBranch is Map) {
      assignedBranch = JobBranchItem.fromJson(
        Map<String, dynamic>.from(rawBranch),
      );
    }

    final candidateMatch = json['candidateMatch'];
    dynamic rawMatchScore = json['scoreMatching'] ?? json['matchingScore'];
    if (rawMatchScore == null && candidateMatch is Map) {
      rawMatchScore =
          candidateMatch['matchingScore'] ?? candidateMatch['score'];
    }

    return JobApplication(
      id: json['id']?.toString() ?? '',
      jobId: json['jobId']?.toString() ?? job?.id ?? '',
      workerId: json['workerId']?.toString(),
      cvId: json['cvId']?.toString(),
      status: json['status']?.toString() ?? 'APPLIED',
      note: json['note']?.toString(),
      createdAt: _parseDate(json['appliedAt'] ?? json['createdAt']),
      matchingScore: _toDouble(rawMatchScore),
      job: job,
      selectedShiftIds: _parseStringList(json['selectedShiftIds']),
      selectedBranchIds: _parseStringList(json['selectedBranchIds']),
      assignedBranchId:
      json['assignedBranchId']?.toString() ?? assignedBranch?.id,
      assignedBranch: assignedBranch,
      shiftMatchRate: _toDouble(json['shiftMatchRate']) ?? 0,
      distanceKm: _toDouble(json['distanceKm']),
      waitlistRank: _toInt(json['waitlistRank']),
      offerExpiresAt: _parseDate(json['offerExpiresAt']),
      reconfirmedAt: _parseDate(json['reconfirmedAt']),
      arrivedAt: _parseDate(json['arrivedAt']),
    );
  }

  // =====================================================
  // HIGH-VOLUME & WORKFLOW GETTERS
  // =====================================================

  bool get isAccepted => status == 'ACCEPTED';

  bool get isWaitlist => status == 'WAITLIST';

  bool get hasActiveWaitlistOffer {
    if (status != 'WAITLIST' || offerExpiresAt == null) return false;
    return offerExpiresAt!.isAfter(DateTime.now());
  }

  int get offerRemainingMinutes {
    if (!hasActiveWaitlistOffer) return 0;
    final diff = offerExpiresAt!.difference(DateTime.now()).inMinutes;
    return diff < 1 ? 1 : diff;
  }

  bool get needsReconfirm {
    if (status != 'ACCEPTED' || reconfirmedAt != null) return false;
    return job?.requireReconfirm ?? true;
  }

  bool get hasArrived => arrivedAt != null;

  bool get canCheckInArrival => status == 'ACCEPTED' && arrivedAt == null;

  List<JobShiftItem> get selectedShifts {
    if (job == null || job!.shifts.isEmpty) return const [];
    if (selectedShiftIds.isEmpty) return job!.shifts;
    return job!.shifts
        .where((shift) => selectedShiftIds.contains(shift.id))
        .toList();
  }

  List<JobBranchItem> get selectedBranches {
    if (job == null || job!.branches.isEmpty) return const [];
    if (selectedBranchIds.isEmpty) return job!.branches;
    return job!.branches
        .where((branch) => selectedBranchIds.contains(branch.id))
        .toList();
  }

  String? get formattedDistanceKm {
    if (distanceKm == null) return null;
    return '${distanceKm!.toStringAsFixed(1)} km';
  }

  // =====================================================
  // STATUS & LEGACY GETTERS
  // =====================================================

  String get statusText {
    switch (status) {
      case 'APPLIED':
        return 'Đã ứng tuyển';
      case 'REVIEWING':
        return 'Đang xem xét';
      case 'SHORTLISTED':
        return 'Danh sách tiềm năng';
      case 'ACCEPTED':
        return 'Đã được nhận';
      case 'WAITLIST':
        return waitlistRank != null
            ? 'Hàng chờ dự bị (#$waitlistRank)'
            : 'Hàng chờ dự bị';
      case 'REJECTED':
        return 'Không phù hợp';
      case 'WITHDRAWN':
        return 'Đã rút đơn';
      case 'AUTO_RELEASED':
        return 'Tự động thu hồi suất';
      case 'NO_SHOW':
        return 'Vắng mặt không báo trước';
      case 'COMPLETED':
        return 'Đã hoàn thành';
      default:
        return status;
    }
  }

  String get createdAtText {
    if (createdAt == null) {
      return '';
    }

    final date = createdAt!.toLocal();

    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  int? get matchPercentage {
    if (matchingScore == null) {
      return null;
    }

    if (matchingScore! <= 1) {
      return (matchingScore! * 100).round();
    }

    return matchingScore!.round();
  }

  // =====================================================
  // PARSERS
  // =====================================================

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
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

  static List<String> _parseStringList(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }
}
class WorkAppointment {
  const WorkAppointment({
    required this.id,
    required this.appointmentDate,
    required this.location,
    required this.status,
    required this.jobTitle,
    required this.companyName,
    required this.workDays,
    required this.startTime,
    required this.endTime,
    this.instruction,
    this.latitude,
    this.longitude,
  });

  final String id;
  final DateTime appointmentDate;
  final String location;
  final String status;
  final String jobTitle;
  final String companyName;
  final List<String> workDays;
  final String? startTime;
  final String? endTime;
  final String? instruction;
  final double? latitude;
  final double? longitude;

  bool get isPending => status == 'PENDING';
  bool get isConfirmed => status == 'CONFIRMED';
  bool get isDeclined => status == 'DECLINED';
  bool get isCancelled => status == 'CANCELLED';
  bool get isCompleted => status == 'COMPLETED';
  bool get isNoShow => status == 'NO_SHOW';
  bool get isUpcoming => appointmentDate.isAfter(DateTime.now());

  bool get hasCoordinates => _isValidCoords(latitude, longitude);

  String get formattedDateTime {
    final local = appointmentDate.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year.toString();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year • $hour:$minute';
  }

  factory WorkAppointment.fromJson(Map<String, dynamic> json) {
    final application = _mapOf(json['application']);
    final job = _mapOf(application['job']).isNotEmpty
        ? _mapOf(application['job'])
        : _mapOf(json['job']);
    final employer = _mapOf(job['employer']).isNotEmpty
        ? _mapOf(job['employer'])
        : _mapOf(json['employer']);

    final rawDate = json['appointmentDate'] ?? json['appointment_date'];
    final appointmentDate =
        DateTime.tryParse(rawDate?.toString() ?? '') ?? DateTime.now();

    final rawWorkDays = (job['workDays'] ?? json['workDays']) as List?;

    // Ưu tiên cặp tọa độ ghim trên job; fallback sang root json nếu API làm phẳng field
    final jobLat = _parseDouble(job['latitude'] ?? job['lat']);
    final jobLng = _parseDouble(job['longitude'] ?? job['lng']);
    final hasJobCoords = _isValidCoords(jobLat, jobLng);

    final rootLat = _parseDouble(json['latitude'] ?? json['lat']);
    final rootLng = _parseDouble(json['longitude'] ?? json['lng']);
    final hasRootCoords = _isValidCoords(rootLat, rootLng);

    return WorkAppointment(
      id: json['id']?.toString() ?? '',
      appointmentDate: appointmentDate.toLocal(),
      location:
      json['location']?.toString() ?? job['location']?.toString() ?? '',
      status: json['status']?.toString() ?? 'PENDING',
      jobTitle: (job['title'] ?? json['jobTitle'])?.toString() ?? 'Công việc',
      companyName:
      (employer['companyName'] ?? json['companyName'])?.toString() ??
          'Nhà tuyển dụng',
      workDays: rawWorkDays?.map((day) => day.toString()).toList() ?? const [],
      startTime: _timeOfDay(job['startTime'] ?? json['startTime']),
      endTime: _timeOfDay(job['endTime'] ?? json['endTime']),
      instruction: json['instruction']?.toString(),
      latitude: hasJobCoords ? jobLat : (hasRootCoords ? rootLat : null),
      longitude: hasJobCoords ? jobLng : (hasRootCoords ? rootLng : null),
    );
  }

  static Map<String, dynamic> _mapOf(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return const {};
  }

  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final d = value.toDouble();
      return d.isFinite ? d : null;
    }
    if (value is String) {
      final cleaned = value.trim().replaceAll(',', '.');
      if (cleaned.isEmpty) return null;
      final d = double.tryParse(cleaned);
      return (d != null && d.isFinite) ? d : null;
    }
    return null;
  }

  static bool _isValidCoords(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    if (!lat.isFinite || !lng.isFinite) return false;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return false;
    return !(lat == 0 && lng == 0);
  }

  static String? _timeOfDay(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    if (parsed != null) {
      final utc = parsed.toUtc();
      return '${utc.hour.toString().padLeft(2, '0')}:'
          '${utc.minute.toString().padLeft(2, '0')}';
    }
    final text = value.toString();
    return text.length >= 5 ? text.substring(0, 5) : text;
  }
}
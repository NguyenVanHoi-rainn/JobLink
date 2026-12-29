import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/work_appointment.dart';
import '../../services/work_appointment_service.dart';

enum _ScheduleFilter { upcoming, pending, history }

class WorkerScheduleScreen extends StatefulWidget {
  const WorkerScheduleScreen({super.key, this.refreshTrigger = 0});

  final int refreshTrigger;

  @override
  State<WorkerScheduleScreen> createState() => _WorkerScheduleScreenState();
}

class _WorkerScheduleScreenState extends State<WorkerScheduleScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _bg = Color(0xFFF5F7FB);

  final WorkAppointmentService _service = WorkAppointmentService();

  List<WorkAppointment> _appointments = [];
  bool _loading = true;
  String? _error;
  final Set<String> _busyIds = <String>{};
  int _loadRequestId = 0;

  late DateTime _weekStart;
  DateTime? _selectedDay;
  _ScheduleFilter _activeFilter = _ScheduleFilter.upcoming;

  @override
  void initState() {
    super.initState();
    _weekStart = _startOfWeek(DateTime.now());
    _loadAppointments();
  }

  @override
  void didUpdateWidget(covariant WorkerScheduleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTrigger != oldWidget.refreshTrigger) {
      _loadAppointments();
    }
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime _startOfWeek(DateTime d) {
    final clean = _dateOnly(d);
    return clean.subtract(Duration(days: clean.weekday - 1));
  }

  bool _isSameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _weekdayCode(DateTime d) {
    const map = {
      DateTime.monday: 'MONDAY',
      DateTime.tuesday: 'TUESDAY',
      DateTime.wednesday: 'WEDNESDAY',
      DateTime.thursday: 'THURSDAY',
      DateTime.friday: 'FRIDAY',
      DateTime.saturday: 'SATURDAY',
      DateTime.sunday: 'SUNDAY',
    };
    return map[d.weekday] ?? 'MONDAY';
  }

  int? _parseTimeMinutes(String? raw) {
    final value = raw?.trim();
    if (value == null || !value.contains(':')) return null;

    final parts = value.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = parts.length > 1 ? int.tryParse(parts[1]) : 0;

    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }

    return hour * 60 + minute;
  }

  int _startMinutes(WorkAppointment item) {
    final parsed = _parseTimeMinutes(item.startTime);
    if (parsed != null) return parsed;

    final local = item.appointmentDate.toLocal();
    return local.hour * 60 + local.minute;
  }

  bool _matchesDay(WorkAppointment item, DateTime day) {
    final appointmentDate = _dateOnly(item.appointmentDate.toLocal());
    if (_isSameDate(appointmentDate, day)) return true;

    if ((item.isConfirmed || item.isPending) &&
        item.workDays.isNotEmpty &&
        !day.isBefore(appointmentDate)) {
      return item.workDays.contains(_weekdayCode(day));
    }

    return false;
  }

  bool _isUpcoming(WorkAppointment item, DateTime today) {
    if (item.isPending) return true;

    if (item.isConfirmed) {
      final appointmentDate = _dateOnly(item.appointmentDate.toLocal());
      if (!appointmentDate.isBefore(today)) return true;
      if (item.workDays.isNotEmpty) return true;
    }

    return false;
  }

  DateTime? _nextOccurrence(
      WorkAppointment item,
      DateTime today,
      DateTime now,
      ) {
    final appointmentDate = _dateOnly(item.appointmentDate.toLocal());
    final nowMinutes = now.hour * 60 + now.minute;

    bool hasEndedToday() {
      final start = _parseTimeMinutes(item.startTime);
      final end = _parseTimeMinutes(item.endTime);

      if (start == null || end == null || end <= start) return false;
      return nowMinutes >= end;
    }

    if (item.workDays.isEmpty) {
      if (appointmentDate.isBefore(today)) return null;
      if (_isSameDate(appointmentDate, today) && hasEndedToday()) {
        return null;
      }
      return appointmentDate;
    }

    final searchStart =
    appointmentDate.isAfter(today) ? appointmentDate : today;

    for (int offset = 0; offset < 8; offset++) {
      final date = searchStart.add(Duration(days: offset));

      if (!item.workDays.contains(_weekdayCode(date))) continue;
      if (_isSameDate(date, today) && hasEndedToday()) continue;

      return date;
    }

    return null;
  }

  (WorkAppointment, DateTime)? _findNextShift(
      List<WorkAppointment> upcoming,
      DateTime today,
      DateTime now,
      ) {
    WorkAppointment? bestAppointment;
    DateTime? bestDate;

    for (final item in upcoming) {
      if (!item.isConfirmed) continue;

      final candidate = _nextOccurrence(item, today, now);
      if (candidate == null) continue;

      if (bestDate == null ||
          candidate.isBefore(bestDate) ||
          (_isSameDate(candidate, bestDate) &&
              _startMinutes(item) < _startMinutes(bestAppointment!))) {
        bestDate = candidate;
        bestAppointment = item;
      }
    }

    if (bestAppointment == null || bestDate == null) return null;
    return (bestAppointment, bestDate);
  }

  Future<void> _loadAppointments() async {
    final requestId = ++_loadRequestId;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final appointments = await _service.getMyAppointments();
      appointments.sort(
            (a, b) => a.appointmentDate.compareTo(b.appointmentDate),
      );

      if (!mounted || requestId != _loadRequestId) return;
      setState(() => _appointments = appointments);
    } catch (error) {
      if (!mounted || requestId != _loadRequestId) return;

      setState(() {
        _error = 'Không thể tải lịch làm việc. Vui lòng thử lại.';
      });
      debugPrint('Không thể tải lịch làm việc: $error');
    } finally {
      if (mounted && requestId == _loadRequestId) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _confirm(
      WorkAppointment appointment, {
        bool ignoreConflict = false,
      }) async {
    if (!ignoreConflict && _busyIds.contains(appointment.id)) return;

    setState(() => _busyIds.add(appointment.id));
    var retryIgnoreConflict = false;

    try {
      await _service.confirm(
        appointment.id,
        ignoreConflict: ignoreConflict,
      );

      await _loadAppointments();

      if (mounted) {
        _showMessage('Đã xác nhận lịch nhận việc.');
      }
    } on DioException catch (error) {
      final conflicts = _conflictsFrom(error.response?.data);

      if (!ignoreConflict &&
          error.response?.statusCode == 409 &&
          conflicts.isNotEmpty) {
        if (!mounted) return;
        retryIgnoreConflict = await _showConflictDialog(conflicts);
      } else if (mounted) {
        _showMessage(_apiErrorMessage(error, 'Không thể xác nhận lịch.'));
      }
    } catch (error) {
      debugPrint('Không thể xác nhận lịch: $error');
      if (mounted) {
        _showMessage('Không thể xác nhận lịch. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(appointment.id));
      }
    }

    if (retryIgnoreConflict && mounted) {
      await _confirm(appointment, ignoreConflict: true);
    }
  }

  Future<void> _decline(WorkAppointment appointment) async {
    if (_busyIds.contains(appointment.id)) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Text(
          'Từ chối lịch nhận việc?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Nhà tuyển dụng sẽ nhận được thông báo từ chối lịch này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Từ chối'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    if (_busyIds.contains(appointment.id)) return;

    setState(() => _busyIds.add(appointment.id));

    try {
      await _service.decline(appointment.id);
      await _loadAppointments();

      if (mounted) {
        _showMessage('Đã từ chối lịch nhận việc.');
      }
    } on DioException catch (error) {
      if (mounted) {
        _showMessage(_apiErrorMessage(error, 'Không thể từ chối lịch.'));
      }
    } catch (error) {
      debugPrint('Không thể từ chối lịch: $error');
      if (mounted) {
        _showMessage('Không thể từ chối lịch. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) {
        setState(() => _busyIds.remove(appointment.id));
      }
    }
  }

  bool _hasDirectionsTarget(WorkAppointment appointment) =>
      appointment.hasCoordinates || appointment.location.trim().isNotEmpty;

  Future<void> _openDirections(WorkAppointment appointment) async {
    final destination = appointment.hasCoordinates
        ? '${appointment.latitude},${appointment.longitude}'
        : appointment.location.trim();

    if (destination.isEmpty) {
      _showMessage('Chưa có địa điểm để chỉ đường.');
      return;
    }

    final uri = Uri.https(
      'www.google.com',
      '/maps/dir/',
      {'api': '1', 'destination': destination},
    );

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!opened && mounted) {
        _showMessage('Không thể mở ứng dụng bản đồ.');
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Không thể mở ứng dụng bản đồ.');
      }
    }
  }

  Future<void> _copyLocation(String rawLocation) async {
    final text = rawLocation.trim();
    if (text.isEmpty) return;

    await Clipboard.setData(ClipboardData(text: text));

    if (!mounted) return;
    _showMessage('Đã sao chép địa chỉ làm việc');
  }

  void _openAppointmentDetail(WorkAppointment appointment) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _AppointmentDetailSheet(
        appointment: appointment,
        busy: _busyIds.contains(appointment.id),
        onConfirm: () {
          Navigator.pop(sheetContext);
          _confirm(appointment);
        },
        onDecline: () {
          Navigator.pop(sheetContext);
          _decline(appointment);
        },
        onOpenDirections: () => _openDirections(appointment),
        onCopyLocation: () => _copyLocation(appointment.location),
      ),
    );
  }

  Future<bool> _showConflictDialog(
      List<Map<String, dynamic>> conflicts,
      ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFD97706),
            ),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Lịch làm bị trùng',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ca mới trùng với lịch bạn đã xác nhận:'),
                const SizedBox(height: 12),
                ...conflicts.map(
                      (conflict) => Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFFDE68A),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${conflict['jobTitle'] ?? 'Công việc'}'
                              '${_nonEmpty(conflict['companyName']) ? ' • ${conflict['companyName']}' : ''}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: Color(0xFF92400E),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${_dayLabel(conflict['day']?.toString())}, '
                              '${conflict['startTime'] ?? '--:--'} - '
                              '${conflict['endTime'] ?? '--:--'}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF78350F),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Text(
                  'Bạn vẫn có thể xác nhận nếu muốn tiếp tục chịu trách nhiệm cho cả hai lịch.',
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Vẫn xác nhận'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  List<Map<String, dynamic>> _conflictsFrom(dynamic data) {
    if (data is! Map || data['conflicts'] is! List) {
      return const <Map<String, dynamic>>[];
    }

    return (data['conflicts'] as List)
        .whereType<Map>()
        .map(
          (item) => item.map<String, dynamic>(
            (key, value) => MapEntry(key.toString(), value),
      ),
    )
        .toList();
  }

  String _apiErrorMessage(DioException error, String fallback) {
    final data = error.response?.data;

    if (data is Map) {
      final message = data['message'];

      if (message is String && message.trim().isNotEmpty) {
        return message;
      }

      if (message is List) {
        final joined = message
            .whereType<String>()
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .join('\n');

        if (joined.isNotEmpty) return joined;
      }
    }

    return fallback;
  }

  bool _nonEmpty(dynamic value) =>
      value is String && value.isNotEmpty;

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(message),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = _dateOnly(now);

    final upcomingList =
    _appointments.where((item) => _isUpcoming(item, today)).toList();
    final pendingList =
    upcomingList.where((item) => item.isPending).toList();
    final historyList = _appointments
        .where((item) => !_isUpcoming(item, today))
        .toList()
        .reversed
        .toList();

    final nextShift = _findNextShift(upcomingList, today, now);

    final List<WorkAppointment> displayedList;
    if (_selectedDay != null) {
      displayedList = _appointments
          .where((item) => _matchesDay(item, _selectedDay!))
          .toList();
    } else {
      displayedList = switch (_activeFilter) {
        _ScheduleFilter.upcoming => upcomingList,
        _ScheduleFilter.pending => pendingList,
        _ScheduleFilter.history => historyList,
      };
    }

    return ColoredBox(
      color: _bg,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildCalendarHeader(
              today: today,
              upcomingCount: upcomingList.length,
              pendingCount: pendingList.length,
              historyCount: historyList.length,
            ),
            Expanded(
              child: RefreshIndicator(
                color: _primary,
                onRefresh: _loadAppointments,
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    if (_loading && _appointments.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      )
                    else if (_error != null && _appointments.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _ScheduleMessage(
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          actionLabel: 'Thử lại',
                          onAction: _loadAppointments,
                        ),
                      )
                    else if (_appointments.isEmpty)
                        const SliverFillRemaining(
                          hasScrollBody: false,
                          child: _ScheduleMessage(
                            icon: Icons.event_available_outlined,
                            message: 'Chưa có lịch nhận việc nào.',
                            detail:
                            'Khi nhà tuyển dụng gửi lịch hẹn hoặc chốt ca làm, thông tin sẽ hiển thị tại đây.',
                          ),
                        )
                      else ...[
                          if (_selectedDay == null &&
                              _activeFilter == _ScheduleFilter.upcoming &&
                              nextShift != null)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                              sliver: SliverToBoxAdapter(
                                child: _NextShiftHeroCard(
                                  appointment: nextShift.$1,
                                  nextDate: nextShift.$2,
                                  today: today,
                                  onTap: () =>
                                      _openAppointmentDetail(nextShift.$1),
                                  onDirections: () =>
                                      _openDirections(nextShift.$1),
                                ),
                              ),
                            ),
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(18, 12, 16, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _selectedDay != null
                                          ? 'LỊCH NGÀY ${_formatShortDate(_selectedDay!)}'
                                          : switch (_activeFilter) {
                                        _ScheduleFilter.upcoming =>
                                        'DANH SÁCH CA LÀM (${displayedList.length})',
                                        _ScheduleFilter.pending =>
                                        'CHỜ XÁC NHẬN (${displayedList.length})',
                                        _ScheduleFilter.history =>
                                        'LỊCH SỬ (${displayedList.length})',
                                      },
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.6,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                  if (_selectedDay != null)
                                    TextButton.icon(
                                      onPressed: () {
                                        setState(() => _selectedDay = null);
                                      },
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      icon: const Icon(
                                        Icons.filter_alt_off_rounded,
                                        size: 15,
                                      ),
                                      label: const Text(
                                        'Xem tất cả',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (displayedList.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: _ScheduleMessage(
                                icon: Icons.event_busy_outlined,
                                message: _selectedDay != null
                                    ? 'Không có lịch làm vào ngày ${_formatShortDate(_selectedDay!)}.'
                                    : switch (_activeFilter) {
                                  _ScheduleFilter.upcoming =>
                                  'Bạn chưa có lịch sắp tới.',
                                  _ScheduleFilter.pending =>
                                  'Không có lịch nào đang chờ xác nhận.',
                                  _ScheduleFilter.history =>
                                  'Chưa có lịch sử làm việc.',
                                },
                                detail: _selectedDay != null
                                    ? 'Bạn đang rảnh trong ngày này.'
                                    : null,
                              ),
                            )
                          else
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                              sliver: SliverList.separated(
                                itemCount: displayedList.length,
                                separatorBuilder: (context, index) =>
                                const SizedBox(height: 11),
                                itemBuilder: (context, index) {
                                  final item = displayedList[index];
                                  final isHistory = !_isUpcoming(item, today);

                                  return _AppointmentCard(
                                    appointment: item,
                                    displayDate: _selectedDay ??
                                        item.appointmentDate.toLocal(),
                                    busy: _busyIds.contains(item.id),
                                    compact: isHistory,
                                    onTap: () =>
                                        _openAppointmentDetail(item),
                                    onConfirm: () => _confirm(item),
                                    onDecline: () => _decline(item),
                                    onDirections: _hasDirectionsTarget(item)
                                        ? () => _openDirections(item)
                                        : null,
                                  );
                                },
                              ),
                            ),
                        ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarHeader({
    required DateTime today,
    required int upcomingCount,
    required int pendingCount,
    required int historyCount,
  }) {
    final weekDays = List.generate(
      7,
          (index) => _weekStart.add(Duration(days: index)),
    );
    final isCurrentWeek = _isSameDate(_weekStart, _startOfWeek(today));

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE8EDF4)),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              _CircleIconBtn(
                icon: Icons.chevron_left_rounded,
                onTap: () {
                  setState(() {
                    _weekStart =
                        _weekStart.subtract(const Duration(days: 7));
                    _selectedDay = null;
                  });
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tháng ${_weekStart.month}/${_weekStart.year}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      '${_formatShortDate(weekDays.first)} - '
                          '${_formatShortDate(weekDays.last)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isCurrentWeek || _selectedDay != null) ...[
                TextButton(
                  onPressed: () {
                    setState(() {
                      _weekStart = _startOfWeek(today);
                      _selectedDay = null;
                    });
                  },
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFEFF6FF),
                    foregroundColor: _primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Hôm nay',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              _CircleIconBtn(
                icon: Icons.chevron_right_rounded,
                onTap: () {
                  setState(() {
                    _weekStart = _weekStart.add(const Duration(days: 7));
                    _selectedDay = null;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: weekDays.map((day) {
              final isToday = _isSameDate(day, today);
              final isSelected =
                  _selectedDay != null && _isSameDate(day, _selectedDay!);

              var hasConfirmed = false;
              var hasPending = false;

              for (final item in _appointments) {
                if (_matchesDay(item, day)) {
                  if (item.isConfirmed) hasConfirmed = true;
                  if (item.isPending) hasPending = true;
                }
              }

              final shortDayLabel = switch (day.weekday) {
                DateTime.monday => 'T2',
                DateTime.tuesday => 'T3',
                DateTime.wednesday => 'T4',
                DateTime.thursday => 'T5',
                DateTime.friday => 'T6',
                DateTime.saturday => 'T7',
                _ => 'CN',
              };

              return Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedDay = isSelected ? null : day;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? _primary
                          : isToday
                          ? const Color(0xFFEFF6FF)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: isSelected
                            ? _primary
                            : isToday
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          shortDayLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.85)
                                : Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${day.day}',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: isSelected
                                ? Colors.white
                                : isToday
                                ? _primary
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 6,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (hasConfirmed)
                                Container(
                                  width: 5.5,
                                  height: 5.5,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF16A34A),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              if (hasConfirmed && hasPending)
                                const SizedBox(width: 2.5),
                              if (hasPending)
                                Container(
                                  width: 5.5,
                                  height: 5.5,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFFFDE68A)
                                        : const Color(0xFFF59E0B),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 11),
          SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChipBtn(
                    label: 'Sắp tới ($upcomingCount)',
                    selected: _selectedDay == null &&
                        _activeFilter == _ScheduleFilter.upcoming,
                    onTap: () {
                      setState(() {
                        _selectedDay = null;
                        _activeFilter = _ScheduleFilter.upcoming;
                      });
                    },
                  ),
                  const SizedBox(width: 8),
                  _FilterChipBtn(
                    label: pendingCount > 0
                        ? 'Chờ xác nhận ($pendingCount)'
                        : 'Chờ xác nhận',
                    selected: _selectedDay == null &&
                        _activeFilter == _ScheduleFilter.pending,
                    highlightDot: pendingCount > 0,
                    onTap: () {
                      setState(() {
                        _selectedDay = null;
                        _activeFilter = _ScheduleFilter.pending;
                      });
                    },
                  ),
                  const SizedBox(width: 8),
                  _FilterChipBtn(
                    label: 'Lịch sử ($historyCount)',
                    selected: _selectedDay == null &&
                        _activeFilter == _ScheduleFilter.history,
                    onTap: () {
                      setState(() {
                        _selectedDay = null;
                        _activeFilter = _ScheduleFilter.history;
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _formatShortDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
          '${date.month.toString().padLeft(2, '0')}';
}

// =======================================================
// NEXT SHIFT HERO CARD
// =======================================================

class _NextShiftHeroCard extends StatelessWidget {
  const _NextShiftHeroCard({
    required this.appointment,
    required this.nextDate,
    required this.today,
    required this.onTap,
    required this.onDirections,
  });

  final WorkAppointment appointment;
  final DateTime nextDate;
  final DateTime today;
  final VoidCallback onTap;
  final VoidCallback onDirections;

  @override
  Widget build(BuildContext context) {
    final diffDays = nextDate.difference(today).inDays;
    final relativeLabel = switch (diffDays) {
      0 => 'Hôm nay',
      1 => 'Ngày mai',
      _ => 'Còn $diffDays ngày',
    };

    final timeDisplay = _formatShiftTime(appointment);
    final dateDisplay =
        '${_weekdayName(nextDate)}, '
        '${nextDate.day.toString().padLeft(2, '0')}/'
        '${nextDate.month.toString().padLeft(2, '0')}';

    final hasLocation = appointment.location.trim().isNotEmpty;
    final hasDirectionsTarget = appointment.hasCoordinates || hasLocation;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.28),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 14,
                          color: Color(0xFFFDE047),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'CA LÀM TIẾP THEO',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      relativeLabel,
                      style: const TextStyle(
                        color: Color(0xFF1D4ED8),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                appointment.jobTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                appointment.companyName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.access_time_filled_rounded,
                    size: 15,
                    color: Color(0xFFBFDBFE),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '$dateDisplay · $timeDisplay',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (hasDirectionsTarget) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 15,
                      color: Color(0xFFBFDBFE),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hasLocation
                            ? appointment.location
                            : 'Vị trí đã ghim trên bản đồ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.92),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: onDirections,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF1D4ED8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      icon: const Icon(
                        Icons.directions_rounded,
                        size: 15,
                      ),
                      label: const Text(
                        'Chỉ đường',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// =======================================================
// APPOINTMENT CARD
// =======================================================

class _AppointmentCard extends StatelessWidget {
  const _AppointmentCard({
    required this.appointment,
    required this.displayDate,
    this.busy = false,
    this.compact = false,
    this.onTap,
    this.onConfirm,
    this.onDecline,
    this.onDirections,
  });

  final WorkAppointment appointment;
  final DateTime displayDate;
  final bool busy;
  final bool compact;
  final VoidCallback? onTap;
  final VoidCallback? onConfirm;
  final VoidCallback? onDecline;
  final VoidCallback? onDirections;

  @override
  Widget build(BuildContext context) {
    final pending = appointment.isPending;
    final statusColor = _appointmentStatusColor(appointment);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: pending
                  ? const Color(0xFFFDE68A)
                  : const Color(0xFFE8EDF4),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x080F172A),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _DateBadge(date: displayDate),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                appointment.jobTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                _appointmentStatusLabel(
                                  appointment.status,
                                ),
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          appointment.companyName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.schedule_rounded,
                              size: 14,
                              color: Color(0xFF2563EB),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                _formatShiftTime(appointment),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF1D4ED8),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0xFFF1F5F9)),
              const SizedBox(height: 10),
              if (appointment.workDays.isNotEmpty) ...[
                _InfoLine(
                  icon: Icons.repeat_rounded,
                  text: appointment.workDays.map(_dayLabel).join(', '),
                ),
                const SizedBox(height: 7),
              ],
              _InfoLine(
                icon: Icons.location_on_outlined,
                text: appointment.location.trim().isNotEmpty
                    ? appointment.location
                    : appointment.hasCoordinates
                    ? 'Vị trí đã ghim trên bản đồ'
                    : 'Chưa cập nhật địa điểm',
              ),
              if (appointment.instruction?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 7),
                _InfoLine(
                  icon: Icons.notes_rounded,
                  text: appointment.instruction!.trim(),
                ),
              ],
              if (pending && !compact) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : onDecline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          side: const BorderSide(
                            color: Color(0xFFFECACA),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Từ chối',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: busy ? null : onConfirm,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: busy
                            ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                            : const Text(
                          'Xác nhận',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else if (appointment.isConfirmed &&
                  !compact &&
                  onDirections != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onDirections,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF2563EB),
                          side: const BorderSide(
                            color: Color(0xFFBFDBFE),
                          ),
                          backgroundColor: const Color(0xFFF8FAFC),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(
                          Icons.directions_rounded,
                          size: 17,
                        ),
                        label: const Text(
                          'Chỉ đường đến nơi làm',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// =======================================================
// APPOINTMENT DETAIL BOTTOM SHEET
// =======================================================

class _AppointmentDetailSheet extends StatelessWidget {
  const _AppointmentDetailSheet({
    required this.appointment,
    required this.busy,
    required this.onConfirm,
    required this.onDecline,
    required this.onOpenDirections,
    required this.onCopyLocation,
  });

  final WorkAppointment appointment;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onDecline;
  final VoidCallback onOpenDirections;
  final VoidCallback onCopyLocation;

  @override
  Widget build(BuildContext context) {
    final localDate = appointment.appointmentDate.toLocal();
    final dateText =
        '${_weekdayName(localDate)}, '
        '${localDate.day.toString().padLeft(2, '0')}/'
        '${localDate.month.toString().padLeft(2, '0')}/'
        '${localDate.year}';

    final statusColor = _appointmentStatusColor(appointment);
    final hasLocation = appointment.location.trim().isNotEmpty;
    final hasDirectionsTarget = appointment.hasCoordinates || hasLocation;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(24),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  appointment.jobTitle,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  appointment.companyName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _appointmentStatusLabel(appointment.status),
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Divider(
                        height: 1,
                        color: Color(0xFFF1F5F9),
                      ),
                      const SizedBox(height: 14),
                      _InfoLine(
                        icon: Icons.calendar_today_rounded,
                        text: 'Ngày bắt đầu / hẹn: $dateText',
                      ),
                      const SizedBox(height: 10),
                      _InfoLine(
                        icon: Icons.access_time_rounded,
                        text: 'Thời gian: ${_formatShiftTime(appointment)}',
                      ),
                      if (appointment.workDays.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _InfoLine(
                          icon: Icons.repeat_rounded,
                          text:
                          'Lịch hàng tuần: ${appointment.workDays.map(_dayLabel).join(', ')}',
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 18,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              hasLocation
                                  ? appointment.location
                                  : appointment.hasCoordinates
                                  ? 'Vị trí đã ghim trên bản đồ'
                                  : 'Chưa cập nhật địa điểm',
                              style: const TextStyle(
                                color: Color(0xFF334155),
                                height: 1.35,
                              ),
                            ),
                          ),
                          if (hasLocation)
                            IconButton(
                              onPressed: onCopyLocation,
                              tooltip: 'Sao chép địa chỉ',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(
                                Icons.copy_rounded,
                                size: 17,
                                color: Color(0xFF2563EB),
                              ),
                            ),
                        ],
                      ),
                      if (appointment.instruction?.trim().isNotEmpty ==
                          true) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12),
                            border: const Border(
                              left: BorderSide(
                                color: Color(0xFF2563EB),
                                width: 3,
                              ),
                            ),
                          ),
                          child: Text(
                            appointment.instruction!.trim(),
                            style: const TextStyle(
                              fontSize: 13,
                              color: Color(0xFF334155),
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      if (appointment.isPending) ...[
                        if (hasDirectionsTarget) ...[
                          SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: OutlinedButton.icon(
                              onPressed: onOpenDirections,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF2563EB),
                                side: const BorderSide(
                                  color: Color(0xFFBFDBFE),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              icon: const Icon(
                                Icons.directions_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'Xem đường đi trên Google Maps',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: busy ? null : onDecline,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFDC2626),
                                  side: const BorderSide(
                                    color: Color(0xFFFECACA),
                                  ),
                                  minimumSize: const Size.fromHeight(46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Text(
                                  'Từ chối',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: busy ? null : onConfirm,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  minimumSize: const Size.fromHeight(46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                child: const Text(
                                  'Xác nhận lịch',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ] else if (hasDirectionsTarget)
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton.icon(
                            onPressed: onOpenDirections,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(
                              Icons.directions_rounded,
                              size: 19,
                            ),
                            label: const Text(
                              'Mở Google Maps chỉ đường',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =======================================================
// HELPER WIDGETS & FORMATTERS
// =======================================================

class _CircleIconBtn extends StatelessWidget {
  const _CircleIconBtn({
    required this.icon,
    required this.onTap,
  });

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF1F5F9),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(
            icon,
            size: 20,
            color: const Color(0xFF334155),
          ),
        ),
      ),
    );
  }
}

class _FilterChipBtn extends StatelessWidget {
  const _FilterChipBtn({
    required this.label,
    required this.selected,
    required this.onTap,
    this.highlightDot = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool highlightDot;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 7,
        ),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF2563EB)
              : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF2563EB)
                : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (highlightDot && !selected) ...[
              Container(
                width: 6.5,
                height: 6.5,
                decoration: const BoxDecoration(
                  color: Color(0xFFF59E0B),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: selected
                    ? Colors.white
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateBadge extends StatelessWidget {
  const _DateBadge({required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    const months = [
      'THG 1',
      'THG 2',
      'THG 3',
      'THG 4',
      'THG 5',
      'THG 6',
      'THG 7',
      'THG 8',
      'THG 9',
      'THG 10',
      'THG 11',
      'THG 12',
    ];

    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            months[date.month - 1],
            style: const TextStyle(
              color: Color(0xFF2563EB),
              fontSize: 9,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            '${date.day}',
            style: const TextStyle(
              color: Color(0xFF1E3A8A),
              fontSize: 21,
              fontWeight: FontWeight.w800,
              height: 1.15,
            ),
          ),
          Text(
            '${date.year}',
            style: const TextStyle(
              color: Color(0xFF64748B),
              fontSize: 9.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 17,
          color: const Color(0xFF64748B),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: Color(0xFF334155),
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

class _ScheduleMessage extends StatelessWidget {
  const _ScheduleMessage({
    required this.icon,
    required this.message,
    this.detail,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 34,
                color: const Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 6),
              Text(
                detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  height: 1.45,
                ),
              ),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 14),
              FilledButton(
                onPressed: onAction,
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Color _appointmentStatusColor(WorkAppointment appointment) {
  if (appointment.isPending) return const Color(0xFFD97706);
  if (appointment.isConfirmed) return const Color(0xFF15803D);
  if (appointment.status == 'DECLINED') return const Color(0xFFDC2626);
  return const Color(0xFF64748B);
}

String _appointmentStatusLabel(String status) {
  switch (status) {
    case 'PENDING':
      return 'Chờ xác nhận';
    case 'CONFIRMED':
      return 'Đã xác nhận';
    case 'DECLINED':
      return 'Đã từ chối';
    case 'CANCELLED':
      return 'Đã hủy';
    default:
      return status;
  }
}

String _formatShiftTime(WorkAppointment value) {
  if (value.startTime != null && value.endTime != null) {
    return '${value.startTime} - ${value.endTime}';
  }

  final local = value.appointmentDate.toLocal();
  if (local.hour != 0 || local.minute != 0) {
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  return 'Chưa cập nhật giờ ca';
}

String _weekdayName(DateTime date) {
  const names = {
    DateTime.monday: 'Thứ 2',
    DateTime.tuesday: 'Thứ 3',
    DateTime.wednesday: 'Thứ 4',
    DateTime.thursday: 'Thứ 5',
    DateTime.friday: 'Thứ 6',
    DateTime.saturday: 'Thứ 7',
    DateTime.sunday: 'Chủ nhật',
  };

  return names[date.weekday] ?? '';
}

String _dayLabel(String? value) {
  const labels = {
    'MONDAY': 'Thứ 2',
    'TUESDAY': 'Thứ 3',
    'WEDNESDAY': 'Thứ 4',
    'THURSDAY': 'Thứ 5',
    'FRIDAY': 'Thứ 6',
    'SATURDAY': 'Thứ 7',
    'SUNDAY': 'Chủ nhật',
  };

  return labels[value] ?? value ?? 'Ngày chưa rõ';
}
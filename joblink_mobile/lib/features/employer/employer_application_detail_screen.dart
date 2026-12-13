import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/chat_service.dart';
import '../../services/cv_assistant_service.dart';
import '../../services/employer_application_service.dart';
import '../../widgets/app_avatar.dart';
import '../worker/chat_screen.dart';
import 'applicant_cv_viewer_screen.dart';

class EmployerApplicationDetailScreen extends StatefulWidget {
  const EmployerApplicationDetailScreen({
    super.key,
    required this.applicationId,
  });

  final String applicationId;

  @override
  State<EmployerApplicationDetailScreen> createState() =>
      _EmployerApplicationDetailScreenState();
}

class _EmployerApplicationDetailScreenState
    extends State<EmployerApplicationDetailScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _aiColor = Color(0xFF7C3AED);
  static const Color _background = Color(0xFFF6F8FC);

  final EmployerApplicationService _service = EmployerApplicationService();
  final CvAssistantService _cvAssistant = CvAssistantService();

  Map<String, dynamic>? _application;
  bool _loading = true;
  bool _updatingStatus = false;
  bool _openingChat = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final data = await _service.getApplicationDetail(widget.applicationId);
      final jobId = _asMap(data['job'])?['id']?.toString() ??
          data['jobId']?.toString() ??
          '';

      if (jobId.isNotEmpty && data['isStarred'] == null) {
        final prefs = await SharedPreferences.getInstance();
        final cached =
            prefs.getStringList('starred_applications_$jobId') ?? const [];
        if (cached.contains(widget.applicationId)) {
          data['isStarred'] = true;
        }
      }

      if (!mounted) return;
      setState(() {
        _application = data;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Không thể tải chi tiết đơn ứng tuyển';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleStar() async {
    final app = _application;
    if (app == null) return;

    final previous = app['isStarred'] == true;
    final next = !previous;

    setState(() {
      app['isStarred'] = next;
    });

    final jobId = _asMap(app['job'])?['id']?.toString() ??
        app['jobId']?.toString() ??
        '';
    if (jobId.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      final key = 'starred_applications_$jobId';
      final list = (prefs.getStringList(key) ?? const <String>[]).toSet();
      if (next) {
        list.add(widget.applicationId);
      } else {
        list.remove(widget.applicationId);
      }
      await prefs.setStringList(key, list.toList());
    }

    try {
      await _service.toggleApplicationStar(
        applicationId: widget.applicationId,
        isStarred: next,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode != 404 && mounted) {
        setState(() {
          app['isStarred'] = previous;
        });
        _showMessage(_dioMessage(e) ?? 'Không thể cập nhật đánh dấu');
      }
    } catch (_) {}
  }

  Future<void> _changeStatus(String newStatus) async {
    if (_updatingStatus) return;
    setState(() => _updatingStatus = true);

    try {
      await _service.updateApplicationStatus(
        applicationId: widget.applicationId,
        status: newStatus,
      );
      if (!mounted) return;
      _showMessage(
        newStatus == 'REVIEWING'
            ? 'Đã chuyển sang xem xét'
            : newStatus == 'ACCEPTED'
            ? 'Đã chấp nhận ứng viên'
            : 'Đã từ chối ứng viên',
      );
      await _load();
    } on DioException catch (e) {
      _showMessage(_dioMessage(e) ?? 'Cập nhật trạng thái thất bại');
    } catch (_) {
      _showMessage('Lỗi cập nhật');
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _startChat() async {
    if (_openingChat) return;
    setState(() => _openingChat = true);

    try {
      final conversation = await ChatService().createApplicationConversation(
        widget.applicationId,
      );
      if (!mounted) return;

      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(conversation: conversation),
        ),
      );
    } on DioException catch (e) {
      _showMessage(_dioMessage(e) ?? 'Không thể mở cuộc trò chuyện');
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _openApplicantCv({
    String? cvId,
    String? cvName,
    String? cvUrl,
  }) async {
    final app = _application;
    if (app == null) return;

    if (cvUrl != null && cvUrl.trim().isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ApplicantCvViewerScreen(
            applications: [app],
            initialIndex: 0,
            resolveFileUrl: _service.resolveFileUrl,
            onToggleStar: (_) => _toggleStar(),
            onUpdateStatus: (_, newStatus) => _changeStatus(newStatus),
            onOpenExternalFallback: (_) async {
              await _cvAssistant.openCv(
                cvId: cvId,
                fileName: cvName,
                directUrl: cvUrl,
              );
            },
          ),
        ),
      );
      if (mounted) setState(() {});
      return;
    }

    try {
      await _cvAssistant.openCv(
        cvId: cvId,
        fileName: cvName,
        directUrl: cvUrl,
      );
    } catch (e) {
      _showMessage(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _showCreateAppointmentDialog() async {
    final job = _asMap(_application?['job']);
    final branchLabels = _extractBranchLabels(_application);
    final defaultLocation = branchLabels.isNotEmpty
        ? branchLabels.first
        : (job?['location']?.toString() ?? '');

    final locationCtrl = TextEditingController(text: defaultLocation);
    final instructionCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
    TimeOfDay selectedTime = const TimeOfDay(hour: 8, minute: 0);

    try {
      final created = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final fullDateTime = DateTime(
              selectedDate.year,
              selectedDate.month,
              selectedDate.day,
              selectedTime.hour,
              selectedTime.minute,
            );

            return AlertDialog(
              title: const Text('Gửi lịch nhận việc'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today_rounded),
                      title: Text(
                        'Ngày: ${selectedDate.day}/${selectedDate.month}/${selectedDate.year}',
                      ),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate,
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 90)),
                        );
                        if (picked != null) {
                          setDialogState(() => selectedDate = picked);
                        }
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.access_time_rounded),
                      title: Text('Giờ: ${selectedTime.format(ctx)}'),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: selectedTime,
                        );
                        if (picked != null) {
                          setDialogState(() => selectedTime = picked);
                        }
                      },
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: locationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Địa điểm làm việc *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: instructionCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Ghi chú / Dặn dò (tùy chọn)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Hủy'),
                ),
                FilledButton(
                  onPressed: () async {
                    if (locationCtrl.text.trim().isEmpty) {
                      _showMessage('Vui lòng nhập địa điểm làm việc');
                      return;
                    }
                    if (fullDateTime.isBefore(DateTime.now())) {
                      _showMessage('Thời gian nhận việc phải ở tương lai');
                      return;
                    }
                    try {
                      await _service.createWorkAppointment(
                        applicationId: widget.applicationId,
                        appointmentDate: fullDateTime,
                        location: locationCtrl.text.trim(),
                        instruction: instructionCtrl.text,
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } on DioException catch (e) {
                      _showMessage(
                        _dioMessage(e) ?? 'Không thể gửi lịch nhận việc',
                      );
                    }
                  },
                  child: const Text('Gửi lịch'),
                ),
              ],
            );
          },
        ),
      );

      if (created == true && mounted) {
        _showMessage('Đã gửi lịch nhận việc cho ứng viên!');
        await _load();
      }
    } finally {
      locationCtrl.dispose();
      instructionCtrl.dispose();
    }
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(msg),
        ),
      );
  }

  String? _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final msg = data['message'];
      if (msg is List) return msg.join(', ');
      return msg?.toString();
    }
    return null;
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  List<String> _parseStringList(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) {
      return raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    if (raw is String) {
      final text = raw.trim();
      if (text.isEmpty) return [];
      if (text.startsWith('[') && text.endsWith(']')) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is List) {
            return decoded
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList();
          }
        } catch (_) {}
      }
      if (text.contains('\n')) {
        return text
            .split('\n')
            .map((e) => e.replaceFirst(RegExp(r'^[-•*]\s*'), '').trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
      return [text];
    }
    return [];
  }

  double? _extractDistanceKm(
      Map<String, dynamic>? app,
      Map<String, dynamic>? match,
      ) {
    if (app == null) return null;
    for (final raw in [
      app['distanceKm'],
      app['appliedDistanceKm'],
      match?['distanceKm'],
    ]) {
      if (raw is num) return raw.toDouble();
      final parsed = double.tryParse(raw?.toString() ?? '');
      if (parsed != null) return parsed;
    }
    return null;
  }

  List<String> _extractShiftLabels(Map<String, dynamic>? app) {
    if (app == null) return const [];
    final raw =
        app['selectedShifts'] ?? app['applicationShifts'] ?? app['shifts'];
    if (raw is! List) return const [];
    final labels = <String>[];
    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        labels.add(item.trim());
      } else if (item is Map) {
        final nested = _asMap(item['shift']) ?? Map<String, dynamic>.from(item);
        final label =
            (nested['label'] ?? nested['name'])?.toString().trim() ?? '';
        final start = nested['startTime']?.toString().trim() ?? '';
        final end = nested['endTime']?.toString().trim() ?? '';
        if (label.isNotEmpty) {
          labels.add(
            (start.isNotEmpty && end.isNotEmpty)
                ? '$label ($start - $end)'
                : label,
          );
        }
      }
    }
    return labels;
  }

  List<String> _extractBranchLabels(Map<String, dynamic>? app) {
    if (app == null) return const [];
    final raw = app['selectedBranches'] ??
        app['applicationBranches'] ??
        app['branches'];
    if (raw is! List) return const [];
    final labels = <String>[];
    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        labels.add(item.trim());
      } else if (item is Map) {
        final nested =
            _asMap(item['branch']) ?? Map<String, dynamic>.from(item);
        final name =
            (nested['branchName'] ?? nested['name'])?.toString().trim() ?? '';
        final addr = nested['address']?.toString().trim() ?? '';
        if (name.isNotEmpty) {
          labels.add(addr.isNotEmpty ? '$name ($addr)' : name);
        }
      }
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final app = _application;
    final job = _asMap(app?['job']);
    final jobTitle = job?['title']?.toString().trim() ?? '';
    final worker = _asMap(app?['worker']);
    final user = _asMap(worker?['user']);

    final fullName = worker?['fullName']?.toString() ?? 'Ứng viên';
    final avatarUrl = worker?['avatarUrl']?.toString();
    final email = user?['email']?.toString() ?? '';
    final phone = worker?['phone']?.toString().trim();
    final bio = worker?['bio']?.toString().trim();
    final searchArea = worker?['searchArea']?.toString().trim();
    final status = app?['status']?.toString() ?? 'APPLIED';
    final isStarred = app?['isStarred'] == true;
    final waitlistRank = app?['waitlistRank'];
    final isInstantBooked =
        app?['isInstantBooked'] == true || app?['autoAccepted'] == true;
    final note = app?['note']?.toString().trim();

    // CV
    final cv = _asMap(app?['cv']);
    final cvId = (app?['cvId'] ?? cv?['id'])?.toString();
    final cvUrl = (cv?['fileUrl'] ?? cv?['url'] ?? app?['cvUrl'])?.toString();
    final cvName = cv?['fileName']?.toString();
    final hasCv = (cvUrl != null && cvUrl.trim().isNotEmpty) ||
        (cvId != null && cvId.trim().isNotEmpty);

    // AI Match & GPS & Selections
    final match = _asMap(app?['candidateMatch']);
    final rawScore = match?['matchingScore'] ?? match?['score'];
    final score = rawScore is num ? rawScore.round() : null;
    final reasons = _parseStringList(match?['reasons']);
    final distanceKm = _extractDistanceKm(app, match);
    final shiftLabels = _extractShiftLabels(app);
    final branchLabels = _extractBranchLabels(app);

    // Kỹ năng & Lịch rảnh
    final skills = (worker?['workerSkills'] as List<dynamic>?) ?? [];
    final availabilities = (worker?['availabilities'] as List<dynamic>?) ?? [];

    final hasAdditionalInfo = (searchArea != null && searchArea.isNotEmpty) ||
        (bio != null && bio.isNotEmpty) ||
        (note != null && note.isNotEmpty) ||
        shiftLabels.isNotEmpty ||
        branchLabels.isNotEmpty;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hồ sơ ứng viên',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            if (jobTitle.isNotEmpty)
              Text(
                'Ứng tuyển: $jobTitle',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF64748B),
                ),
              ),
          ],
        ),
        actions: [
          if (app != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: IconButton(
                tooltip: isStarred ? 'Bỏ đánh dấu' : 'Đánh dấu ứng viên',
                onPressed: _toggleStar,
                icon: Icon(
                  isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: isStarred
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF64748B),
                  size: 26,
                ),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 44,
                  color: Colors.redAccent,
                ),
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Thử lại'),
                ),
              ],
            ),
          ),
        ),
      )
          : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
          children: [
            // 1. CARD THÔNG TIN ỨNG VIÊN
            _card(
              borderColor:
              isStarred ? const Color(0xFFFCD34D) : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppAvatar(
                        imageUrl: avatarUrl,
                        name: fullName,
                        radius: 26,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Text(
                              fullName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            if (email.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.mail_outline_rounded,
                                    size: 14,
                                    color: Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 5),
                                  Expanded(
                                    child: Text(
                                      email,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (phone != null &&
                                phone.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.phone_outlined,
                                    size: 14,
                                    color: Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    phone,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _statusBadge(
                        status,
                        waitlistRank: waitlistRank,
                      ),
                    ],
                  ),
                  if (isInstantBooked || distanceKm != null) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (isInstantBooked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFA7F3D0),
                              ),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.bolt_rounded,
                                  size: 14,
                                  color: Color(0xFF16A34A),
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Chốt suất tự động (Instant Book)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (distanceKm != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.near_me_rounded,
                                  size: 13.5,
                                  color: _primary,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Cách điểm làm ${distanceKm.toStringAsFixed(1)} km',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(
                      height: 1,
                      color: Color(0xFFF1F5F9),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 38,
                    child: OutlinedButton.icon(
                      onPressed: _openingChat ? null : _startChat,
                      icon: _openingChat
                          ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                        ),
                      )
                          : const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 17,
                      ),
                      label: const Text(
                        'Nhắn tin trao đổi',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _primary,
                        side: const BorderSide(
                          color: Color(0xFFBFDBFE),
                        ),
                        backgroundColor: const Color(0xFFEFF6FF),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. FILE CV ĐÍNH KÈM
            if (hasCv) ...[
              const SizedBox(height: 12),
              _card(
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: Color(0xFFDC2626),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cvName ?? 'CV Ứng viên',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Hồ sơ đính kèm (PDF)',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 36,
                      child: FilledButton.tonalIcon(
                        onPressed: () => _openApplicantCv(
                          cvId: cvId,
                          cvName: cvName,
                          cvUrl: cvUrl,
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEFF6FF),
                          foregroundColor: _primary,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: const Icon(
                          Icons.visibility_outlined,
                          size: 16,
                        ),
                        label: const Text(
                          'Xem CV',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // 3. CARD AI MATCH
            if (score != null) ...[
              const SizedBox(height: 12),
              _card(
                backgroundColor: const Color(0xFFFAF5FF),
                borderColor: const Color(0xFFE9D5FF),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: _aiColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.auto_awesome_rounded,
                            color: _aiColor,
                            size: 17,
                          ),
                        ),
                        const SizedBox(width: 9),
                        const Expanded(
                          child: Text(
                            'Đánh giá độ phù hợp AI',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF581C87),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: _aiColor,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$score%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (reasons.isEmpty)
                      const Text(
                        'Hồ sơ đáp ứng các tiêu chuẩn cơ bản của công việc.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Color(0xFF4C1D95),
                        ),
                      )
                    else
                      ...reasons.map(
                            (r) => Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Row(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.check_circle_rounded,
                                  size: 14,
                                  color: _aiColor,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Expanded(
                                child: Text(
                                  r,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF3B0764),
                                    height: 1.35,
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
            ],

            // 4. THÔNG TIN BỔ SUNG, CA/CHI NHÁNH ĐĂNG KÝ & LỜI NHẮN
            if (hasAdditionalInfo) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Thông tin ứng tuyển',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (branchLabels.isNotEmpty) ...[
                      _infoRow(
                        Icons.storefront_rounded,
                        'Chi nhánh / Cơ sở đăng ký',
                        branchLabels.join('\n'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (shiftLabels.isNotEmpty) ...[
                      _infoRow(
                        Icons.access_time_rounded,
                        'Khung ca đăng ký',
                        shiftLabels.join('\n'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (searchArea != null &&
                        searchArea.isNotEmpty) ...[
                      _infoRow(
                        Icons.location_on_outlined,
                        'Khu vực mong muốn',
                        searchArea,
                      ),
                      if ((bio != null && bio.isNotEmpty) ||
                          (note != null && note.isNotEmpty))
                        const SizedBox(height: 12),
                    ],
                    if (bio != null && bio.isNotEmpty) ...[
                      _infoRow(
                        Icons.person_outline_rounded,
                        'Giới thiệu bản thân',
                        bio,
                      ),
                      if (note != null && note.isNotEmpty)
                        const SizedBox(height: 12),
                    ],
                    if (note != null && note.isNotEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.format_quote_rounded,
                                  size: 16,
                                  color: Color(0xFF64748B),
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Lời nhắn từ ứng viên',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              note,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: Color(0xFF1E293B),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],

            // 5. KỸ NĂNG
            if (skills.isNotEmpty) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Kỹ năng của ứng viên',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 11),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: skills.map((s) {
                        final skillMap = _asMap(s['skill']);
                        final name =
                            skillMap?['name']?.toString() ??
                                'Kỹ năng';
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF334155),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],

            // 6. CA LÀM RẢNH
            if (availabilities.isNotEmpty) ...[
              const SizedBox(height: 12),
              _card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Lịch có thể làm việc',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 11),
                    ...availabilities.map((a) {
                      final day = _dayString(
                        a['dayOfWeek']?.toString() ?? '',
                      );
                      final start = _formatTime(a['startTime']);
                      final end = _formatTime(a['endTime']);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 82,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius:
                                BorderRadius.circular(7),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                day,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: _primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Icon(
                              Icons.access_time_rounded,
                              size: 15,
                              color: Color(0xFF64748B),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$start - $end',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: _buildActionButtons(status),
        ),
      ),
    );
  }

  Widget _buildActionButtons(String status) {
    if (_updatingStatus) {
      return const SizedBox(
        height: 46,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (status == 'APPLIED') {
      return SizedBox(
        width: double.infinity,
        height: 46,
        child: FilledButton.icon(
          onPressed: () => _changeStatus('REVIEWING'),
          style: FilledButton.styleFrom(
            backgroundColor: _primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.visibility_outlined, size: 19),
          label: const Text(
            'Bắt đầu xem xét hồ sơ',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (status == 'REVIEWING' || status == 'WAITLIST') {
      return Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 46,
              child: OutlinedButton.icon(
                onPressed: () => _changeStatus('REJECTED'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                  side: const BorderSide(color: Color(0xFFFECACA)),
                  backgroundColor: const Color(0xFFFEF2F2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text(
                  'Từ chối',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: status == 'WAITLIST' ? 2 : 1,
            child: SizedBox(
              height: 46,
              child: FilledButton.icon(
                onPressed: () => _changeStatus('ACCEPTED'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(
                  status == 'WAITLIST' ? 'Duyệt từ hàng chờ' : 'Chấp nhận',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ),
        ],
      );
    }

    if (status == 'ACCEPTED') {
      final appointment = _asMap(_application?['workAppointment']);
      final aptStatus = appointment?['status']?.toString();
      final hasActiveAppointment = appointment != null &&
          (aptStatus == 'PENDING' || aptStatus == 'CONFIRMED');

      if (hasActiveAppointment) {
        return Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFA7F3D0)),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.event_available_rounded,
                size: 18,
                color: Color(0xFF059669),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  aptStatus == 'CONFIRMED'
                      ? 'Ứng viên đã xác nhận lịch nhận việc.'
                      : 'Đã gửi lịch nhận việc (Chờ xác nhận).',
                  style: const TextStyle(
                    color: Color(0xFF065F46),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      }

      return SizedBox(
        width: double.infinity,
        height: 46,
        child: FilledButton.icon(
          onPressed: _showCreateAppointmentDialog,
          style: FilledButton.styleFrom(
            backgroundColor: _primary,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: const Icon(Icons.event_available_rounded, size: 19),
          label: const Text(
            'Gửi lịch nhận việc',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: const Text(
        'Đơn ứng tuyển đã kết thúc xét duyệt.',
        style: TextStyle(
          color: Color(0xFF64748B),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _card({
    required Widget child,
    Color? borderColor,
    Color? backgroundColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? const Color(0xFFE2E8F0)),
      ),
      child: child,
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: const Color(0xFF64748B)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _statusBadge(String status, {dynamic waitlistRank}) {
    final (label, color) = switch (status) {
      'REVIEWING' => ('Đang xem xét', const Color(0xFFD97706)),
      'WAITLIST' => (
      waitlistRank != null ? 'Hàng chờ #$waitlistRank' : 'Hàng chờ',
      const Color(0xFF9333EA),
      ),
      'ACCEPTED' => ('Đã nhận', const Color(0xFF16A34A)),
      'REJECTED' => ('Từ chối', const Color(0xFFDC2626)),
      'WITHDRAWN' => ('Đã rút đơn', const Color(0xFF64748B)),
      _ => ('Mới nộp', _primary),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }

  String _dayString(String day) {
    switch (day) {
      case 'MONDAY':
        return 'Thứ 2';
      case 'TUESDAY':
        return 'Thứ 3';
      case 'WEDNESDAY':
        return 'Thứ 4';
      case 'THURSDAY':
        return 'Thứ 5';
      case 'FRIDAY':
        return 'Thứ 6';
      case 'SATURDAY':
        return 'Thứ 7';
      case 'SUNDAY':
        return 'Chủ nhật';
      default:
        return day;
    }
  }

  String _formatTime(dynamic timeValue) {
    if (timeValue == null) return '';
    final text = timeValue.toString();
    final match = RegExp(r'T?(\d{2}:\d{2})').firstMatch(text);
    return match != null ? match.group(1)! : text;
  }
}

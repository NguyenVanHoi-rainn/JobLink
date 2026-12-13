import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/cv_assistant_service.dart';
import '../../services/employer_job_service.dart';
import '../../widgets/app_avatar.dart';
import 'employer_edit_job_screen.dart';
import 'employer_job_applications_screen.dart';

class EmployerJobDetailScreen extends StatefulWidget {
  const EmployerJobDetailScreen({
    super.key,
    required this.jobId,
  });

  final String jobId;

  @override
  State<EmployerJobDetailScreen> createState() =>
      _EmployerJobDetailScreenState();
}

class _EmployerJobDetailScreenState extends State<EmployerJobDetailScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

  final EmployerJobService _service = EmployerJobService();

  Map<String, dynamic>? _job;

  bool _loading = true;
  bool _processing = false;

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
      final job = await _service.getMyJobById(widget.jobId);
      if (!mounted) return;

      setState(() {
        _job = job;
      });
    } catch (error) {
      debugPrint('Load employer job detail failed: $error');
      if (!mounted) return;

      setState(() {
        _error = 'Không thể tải chi tiết tin tuyển dụng';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _edit() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EmployerEditJobScreen(jobId: widget.jobId),
      ),
    );

    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _openApplications() async {
    final job = _job;
    if (job == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmployerJobApplicationsScreen(
          jobId: widget.jobId,
          jobTitle: job['title']?.toString() ?? 'Tin tuyển dụng',
        ),
      ),
    );

    if (mounted) {
      await _load();
    }
  }

  Future<void> _openNearbyTalents() async {
    final job = _job;
    if (job == null) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: _background,
      builder: (_) => _NearbyTalentsSheet(
        jobId: widget.jobId,
        jobTitle: job['title']?.toString() ?? 'Công việc',
        service: _service,
      ),
    );
  }

  Future<void> _runStatusAction() async {
    final job = _job;
    if (job == null || _processing) return;

    final status = job['status']?.toString() ?? '';
    String message;

    switch (status) {
      case 'DRAFT':
        message = 'Bạn muốn đăng tin tuyển dụng này?';
        break;
      case 'PUBLISHED':
        message = 'Bạn muốn đóng tin tuyển dụng này?';
        break;
      case 'CLOSED':
        message = 'Bạn muốn đăng lại tin tuyển dụng này?';
        break;
      default:
        return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xác nhận'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Đồng ý'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _processing = true);

    try {
      if (status == 'DRAFT') {
        await _service.publishJob(widget.jobId);
        _showMessage('Đăng tin thành công');
      } else if (status == 'PUBLISHED') {
        await _service.closeJob(widget.jobId);
        _showMessage('Đã đóng tin tuyển dụng');
      } else if (status == 'CLOSED') {
        await _service.republishJob(widget.jobId);
        _showMessage('Đăng lại tin thành công');
      }

      await _load();
    } on DioException catch (error) {
      _showMessage(_dioMessage(error) ?? 'Không thể cập nhật trạng thái tin');
    } finally {
      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }

  String? _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is List) return message.join(', ');
      return message?.toString();
    }
    return null;
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;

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
        title: const Text(
          'Chi tiết tin',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        actions: [
          if (job != null && job['status']?.toString() != 'HIDDEN')
            IconButton(
              tooltip: 'Sửa tin',
              onPressed: _edit,
              icon: const Icon(
                Icons.edit_outlined,
                color: Color(0xFF334155),
              ),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(fontWeight: FontWeight.w600),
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
      );
    }

    final job = _job;
    if (job == null) {
      return const Center(child: Text('Không tìm thấy tin tuyển dụng'));
    }

    final status = job['status']?.toString() ?? 'DRAFT';
    final category = _asMap(job['category']);
    final count = _asMap(job['_count']);
    final applicantCount =
        int.tryParse(count?['applications']?.toString() ?? '0') ?? 0;

    final headcount =
    (int.tryParse(job['headcount']?.toString() ?? '') ?? 1).clamp(1, 9999);
    final acceptedCount = int.tryParse(
      (job['acceptedCount'] ?? count?['accepted'])?.toString() ?? '',
    ) ??
        0;
    final waitlistCount = int.tryParse(
      (job['waitlistCount'] ?? count?['waitlist'])?.toString() ?? '',
    ) ??
        0;

    final isInstantBook = job['hireMode']?.toString() == 'INSTANT_BOOK' ||
        job['isInstantBook'] == true;
    final maxRadiusKm = double.tryParse(job['maxRadiusKm']?.toString() ?? '');
    final minReliability =
    num.tryParse(job['minReliabilityScore']?.toString() ?? '')?.round();
    final autoCloseWhenFull = job['autoCloseWhenFull'] == true;
    final requireReconfirm = job['requireReconfirm'] == true;

    final shifts = _extractMapList(job['shifts']);
    final branches = _extractMapList(job['branches']);
    final shiftSelectionMode = job['shiftSelectionMode']?.toString();
    final minShiftsPerWeek =
    int.tryParse(job['minShiftsPerWeek']?.toString() ?? '');

    final jobSkills = job['jobSkills'];
    final skills = <String>[];

    if (jobSkills is List) {
      for (final item in jobSkills) {
        if (item is! Map) continue;
        final map = Map<String, dynamic>.from(item);
        final skill = _asMap(map['skill']);
        final name = skill?['name']?.toString();
        if (name != null && name.isNotEmpty) {
          skills.add(name);
        }
      }
    }

    final salaryText = _formatSalaryWithUnit(job);
    final shiftSummary = _buildShiftSummary(job);
    final deadline = _formatDateTime(job['deadline']);
    final createdAt = _formatDateTime(job['createdAt']);
    final updatedAt = _formatDateTime(job['updatedAt']);
    final description = job['description']?.toString().trim() ?? '';
    final requirements = job['requirements']?.toString().trim() ?? '';
    final statusData = _statusData(status);

    final hireModeParts = <String>[
      isInstantBook
          ? 'Chốt suất tự động (Instant Book)'
          : 'Xét duyệt hồ sơ thủ công',
      if (maxRadiusKm != null) 'Bán kính ≤ ${maxRadiusKm.toStringAsFixed(0)} km',
      if (isInstantBook && minReliability != null)
        'Uy tín tối thiểu $minReliability điểm',
      if (autoCloseWhenFull) 'Tự đóng tin khi đủ người',
      if (requireReconfirm) 'Nhắc xác nhận trước ca',
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          // 1. HEADER CARD
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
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
                            job['title']?.toString() ?? 'Tin tuyển dụng',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              height: 1.3,
                            ),
                          ),
                          if (category?['name'] != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              category!['name'].toString(),
                              style: const TextStyle(
                                color: Color(0xFF64748B),
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusData.$2.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        statusData.$1,
                        style: TextStyle(
                          color: statusData.$2,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                if (isInstantBook || headcount > 1 || waitlistCount > 0) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (isInstantBook)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.5,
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
                                size: 13.5,
                                color: Color(0xFF16A34A),
                              ),
                              SizedBox(width: 3),
                              Text(
                                'Instant Book',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8.5,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Đã nhận $acceptedCount/$headcount suất',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                      ),
                      if (waitlistCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8.5,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFAF5FF),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Hàng chờ: $waitlistCount',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF7E22CE),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFECFDF5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        salaryText,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF059669),
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (createdAt != null)
                      Text(
                        'Đăng $createdAt',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. QUICK ACTIONS ROW (Ứng viên & Quét quanh đây)
          Row(
            children: [
              Expanded(
                child: _QuickActionTile(
                  icon: Icons.groups_rounded,
                  accent: const Color(0xFF1E3A5F),
                  title: 'Ứng viên ($applicantCount)',
                  subtitle: waitlistCount > 0
                      ? 'Có $waitlistCount người hàng chờ'
                      : 'Xem hồ sơ đã nộp',
                  onTap: _openApplications,
                ),
              ),
              if (status == 'PUBLISHED') ...[
                const SizedBox(width: 10),
                Expanded(
                  child: _QuickActionTile(
                    icon: Icons.radar_rounded,
                    accent: _primary,
                    title: 'Quét quanh đây',
                    subtitle: 'Mời người phù hợp',
                    highlighted: true,
                    onTap: _openNearbyTalents,
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 12),

          // 3. GENERAL INFORMATION SECTION
          _section(
            title: 'Chi tiết công việc',
            children: [
              _infoRow(
                Icons.bolt_outlined,
                'Chế độ tuyển & GPS',
                hireModeParts.join(' · '),
              ),
              _infoRow(
                Icons.people_outline_rounded,
                'Chỉ tiêu tuyển dụng',
                '$headcount người (Đã nhận $acceptedCount)',
              ),
              if (shiftSummary.isNotEmpty)
                _infoRow(
                  Icons.schedule_rounded,
                  'Lịch làm việc',
                  shiftSummary,
                ),
              _infoRow(
                Icons.location_on_outlined,
                'Địa điểm làm việc',
                job['location']?.toString() ?? 'Chưa cập nhật',
              ),
              _infoRow(
                Icons.badge_outlined,
                'Yêu cầu hồ sơ (CV)',
                job['cvRequired'] == true
                    ? 'Bắt buộc đính kèm CV'
                    : 'Không bắt buộc CV',
              ),
              _infoRow(
                Icons.event_outlined,
                'Hạn nộp hồ sơ',
                deadline ?? 'Không giới hạn',
                isLast: updatedAt == null,
              ),
              if (updatedAt != null)
                _infoRow(
                  Icons.update_rounded,
                  'Cập nhật lần cuối',
                  updatedAt,
                  isLast: true,
                ),
            ],
          ),

          // 4. MULTI-SHIFT SECTION
          if (shifts.isNotEmpty) ...[
            const SizedBox(height: 12),
            _section(
              title: 'Khung ca làm việc (${shifts.length} ca)',
              children: [
                if (shiftSelectionMode != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      shiftSelectionMode == 'FIXED_PACKAGE'
                          ? 'Ứng viên nhận trọn gói tất cả ca bên dưới'
                          : 'Ứng viên tự chọn ca (tối thiểu ${minShiftsPerWeek ?? 1} ca/tuần)',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                  ),
                ],
                ...shifts.asMap().entries.map((entry) {
                  final isLast = entry.key == shifts.length - 1;
                  final s = entry.value;
                  final label = s['label']?.toString() ?? 'Ca làm';
                  final start = _formatRawTime(s['startTime']);
                  final end = _formatRawTime(s['endTime']);
                  final daysText = _formatWorkDaysCompact(
                    s['workDays'] ?? s['days'],
                  );
                  final hc = int.tryParse(s['headcount']?.toString() ?? '') ?? 1;

                  return Container(
                    margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (start.isNotEmpty && end.isNotEmpty)
                                    '$start - $end',
                                  if (daysText.isNotEmpty) daysText,
                                ].join(' · '),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Text(
                            '$hc người',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ],

          // 5. MULTI-BRANCH SECTION
          if (branches.isNotEmpty) ...[
            const SizedBox(height: 12),
            _section(
              title: 'Cơ sở / Chi nhánh (${branches.length})',
              children: branches.asMap().entries.map((entry) {
                final isLast = entry.key == branches.length - 1;
                final b = entry.value;
                final name = b['branchName']?.toString() ?? 'Chi nhánh';
                final addr = b['address']?.toString() ?? '';
                final hc = int.tryParse(b['headcount']?.toString() ?? '') ?? 1;

                return Container(
                  margin: EdgeInsets.only(bottom: isLast ? 0 : 8),
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.storefront_rounded,
                        size: 18,
                        color: _primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            if (addr.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                addr,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Text(
                          '$hc suất',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF334155),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],

          // 6. DESCRIPTION SECTION
          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            _section(
              title: 'Mô tả công việc',
              children: [
                Text(
                  description,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF334155),
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ],

          // 7. REQUIREMENTS SECTION
          if (requirements.isNotEmpty) ...[
            const SizedBox(height: 12),
            _section(
              title: 'Yêu cầu ứng tuyển',
              children: [
                Text(
                  requirements,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF334155),
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ],

          // 8. REQUIRED SKILLS SECTION
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 12),
            _section(
              title: 'Kỹ năng yêu cầu',
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: skills
                      .map(
                        (skill) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Text(
                        skill,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  )
                      .toList(),
                ),
              ],
            ),
          ],

          const SizedBox(height: 18),

          // 9. PRIMARY STATUS ACTION BUTTON
          if (status == 'DRAFT' || status == 'PUBLISHED' || status == 'CLOSED')
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                onPressed: _processing ? null : _runStatusAction,
                style: FilledButton.styleFrom(
                  backgroundColor: status == 'PUBLISHED'
                      ? const Color(0xFFDC2626)
                      : _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _processing
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : Icon(
                  status == 'DRAFT'
                      ? Icons.publish_rounded
                      : status == 'PUBLISHED'
                      ? Icons.stop_circle_outlined
                      : Icons.replay_rounded,
                  size: 20,
                ),
                label: Text(
                  status == 'DRAFT'
                      ? 'Đăng tin ngay'
                      : status == 'PUBLISHED'
                      ? 'Đóng tuyển dụng'
                      : 'Đăng lại tin',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _section({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _infoRow(
      IconData icon,
      String label,
      String value, {
        bool isLast = false,
      }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              size: 17,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 11.5,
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
      ),
    );
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  List<Map<String, dynamic>> _extractMapList(dynamic value) {
    if (value is! List) return const [];
    return value
        .whereType()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String? _formatDateTime(dynamic value) {
    if (value == null) return null;

    final date = DateTime.tryParse(value.toString())?.toLocal();
    if (date == null) return null;

    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(date.day)}/${two(date.month)}/${date.year}';
  }

  String _formatSalaryWithUnit(Map<String, dynamic> job) {
    final salaryNum = num.tryParse(job['salary']?.toString() ?? '');
    if (salaryNum == null || salaryNum <= 0) {
      return 'Thỏa thuận';
    }

    final unit = switch (job['salaryType']?.toString()) {
      'HOURLY' => '/giờ',
      'DAILY' => '/ngày',
      'SHIFT' => '/ca',
      'MONTHLY' => '/tháng',
      _ => '',
    };

    return '${_formatMoney(salaryNum)} VNĐ$unit';
  }

  String _formatWorkDaysCompact(dynamic rawDays) {
    if (rawDays is! List || rawDays.isEmpty) return '';

    const orderMap = {
      'MONDAY': (1, 'T2'),
      'TUESDAY': (2, 'T3'),
      'WEDNESDAY': (3, 'T4'),
      'THURSDAY': (4, 'T5'),
      'FRIDAY': (5, 'T6'),
      'SATURDAY': (6, 'T7'),
      'SUNDAY': (7, 'CN'),
    };

    final entries = <int, String>{};
    for (final d in rawDays) {
      final mapped = orderMap[d.toString()];
      if (mapped != null) {
        entries[mapped.$1] = mapped.$2;
      }
    }

    if (entries.isEmpty) return '';

    final sortedKeys = entries.keys.toList()..sort();
    final parts = <String>[];

    var startIdx = 0;
    while (startIdx < sortedKeys.length) {
      var endIdx = startIdx;
      while (endIdx + 1 < sortedKeys.length &&
          sortedKeys[endIdx + 1] == sortedKeys[endIdx] + 1) {
        endIdx++;
      }

      final runLength = endIdx - startIdx + 1;
      if (runLength >= 3) {
        parts.add(
          '${entries[sortedKeys[startIdx]]}-${entries[sortedKeys[endIdx]]}',
        );
      } else {
        for (var i = startIdx; i <= endIdx; i++) {
          parts.add(entries[sortedKeys[i]]!);
        }
      }
      startIdx = endIdx + 1;
    }

    return parts.join(', ');
  }

  String _formatRawTime(dynamic val) {
    if (val == null) return '';
    final m = RegExp(r'T?(\d{1,2}:\d{2})').firstMatch(val.toString());
    return m != null ? m.group(1)! : '';
  }

  String _buildShiftSummary(Map<String, dynamic> job) {
    if (job['flexibleSchedule'] == true) {
      return 'Lịch làm việc linh hoạt';
    }

    final days = _formatWorkDaysCompact(job['workDays']);
    final start = _formatRawTime(job['startTime']);
    final end = _formatRawTime(job['endTime']);
    final hasTime = start.isNotEmpty && end.isNotEmpty;

    if (days.isNotEmpty && hasTime) {
      return '$days · $start - $end';
    }
    if (days.isNotEmpty) {
      return days;
    }
    if (hasTime) {
      return '$start - $end';
    }
    return '';
  }

  String _formatMoney(dynamic value) {
    final number = double.tryParse(value?.toString() ?? '');
    if (number == null) {
      return value?.toString() ?? '0';
    }

    final text = number.round().toString();
    final buffer = StringBuffer();

    for (var i = 0; i < text.length; i++) {
      final remaining = text.length - i;
      buffer.write(text[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write('.');
      }
    }

    return buffer.toString();
  }

  (String, Color) _statusData(String status) {
    switch (status) {
      case 'PUBLISHED':
        return ('Đang đăng', const Color(0xFF16A34A));
      case 'CLOSED':
        return ('Đã đóng', const Color(0xFF64748B));
      case 'HIDDEN':
        return ('Admin đã ẩn', const Color(0xFFDC2626));
      default:
        return ('Bản nháp', const Color(0xFFD97706));
    }
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.accent,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted ? const Color(0xFFEFF6FF) : Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: highlighted
                  ? const Color(0xFFBFDBFE)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: highlighted ? accent : accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  size: 19,
                  color: highlighted ? Colors.white : accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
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
  }
}

// =========================================================
// NEARBY TALENTS & DIRECT INVITE SHEET
// =========================================================

class _NearbyTalentsSheet extends StatefulWidget {
  const _NearbyTalentsSheet({
    required this.jobId,
    required this.jobTitle,
    required this.service,
  });

  final String jobId;
  final String jobTitle;
  final EmployerJobService service;

  @override
  State<_NearbyTalentsSheet> createState() => _NearbyTalentsSheetState();
}

class _NearbyTalentsSheetState extends State<_NearbyTalentsSheet> {
  static const Color _primary = Color(0xFF2563EB);

  final CvAssistantService _cvAssistant = CvAssistantService();

  List<Map<String, dynamic>> _talents = [];
  final Set<String> _invitedWorkerIds = <String>{};
  final Set<String> _invitingWorkerIds = <String>{};

  double? _maxDistanceKm;
  bool _onlyMatchingSchedule = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTalents();
  }

  Future<void> _loadTalents() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await widget.service.getNearbyTalents(
        jobId: widget.jobId,
        maxDistanceKm: _maxDistanceKm,
        onlyMatchingSchedule: _onlyMatchingSchedule,
        limit: 30,
      );

      if (!mounted) return;

      final rawList = result['data'];
      final list = rawList is List
          ? rawList
          .whereType()
          .map((item) => Map<String, dynamic>.from(item))
          .where((worker) {
        final user = worker['user'];
        final role = user is Map
            ? user['role']?.toString().toUpperCase()
            : null;
        if (role != null && role != 'WORKER') {
          return false;
        }
        return worker['isAvailableNow'] == true;
      }).toList()
          : <Map<String, dynamic>>[];

    setState(() {
    _talents = list;
    });
    } on DioException catch (e) {
    if (!mounted) return;
    final data = e.response?.data;
    final msg = data is Map ? data['message']?.toString() : null;
    setState(() {
    _error = msg ?? 'Không thể tải danh sách ứng viên quanh đây';
    });
    } catch (_) {
    if (!mounted) return;
    setState(() {
    _error = 'Không thể tải danh sách ứng viên quanh đây';
    });
    } finally {
    if (mounted) {
    setState(() {
    _loading = false;
    });
    }
    }
  }

  Map<String, dynamic>? _extractWorkerCv(Map<String, dynamic> worker) {
    if (worker['cv'] is Map) {
      return Map<String, dynamic>.from(worker['cv'] as Map);
    }
    if (worker['defaultCv'] is Map) {
      return Map<String, dynamic>.from(worker['defaultCv'] as Map);
    }
    final cvs = worker['cvs'];
    if (cvs is List && cvs.isNotEmpty && cvs.first is Map) {
      return Map<String, dynamic>.from(cvs.first as Map);
    }
    return null;
  }

  bool _hasWorkerCv(Map<String, dynamic> worker) {
    final cv = _extractWorkerCv(worker);
    final cvId = (worker['cvId'] ?? cv?['id'])?.toString().trim() ?? '';
    final cvUrl =
        (cv?['fileUrl'] ?? cv?['url'] ?? worker['cvUrl'])?.toString().trim() ??
            '';
    return cvId.isNotEmpty || cvUrl.isNotEmpty;
  }

  Future<void> _openWorkerCv(Map<String, dynamic> worker) async {
    final cv = _extractWorkerCv(worker);
    final cvId = (worker['cvId'] ?? cv?['id'])?.toString();
    final cvUrl =
    (cv?['fileUrl'] ?? cv?['url'] ?? worker['cvUrl'])?.toString();
    final cvName = cv?['fileName']?.toString();

    try {
      await _cvAssistant.openCv(
        cvId: cvId,
        fileName: cvName,
        directUrl: cvUrl,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(e.toString().replaceFirst('Exception: ', '')),
          ),
        );
    }
  }

  Future<void> _openWorkerDetail(Map<String, dynamic> worker) async {
    final workerId = worker['id']?.toString() ?? '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (_) => _WorkerProfileSheet(
        worker: worker,
        invited: _invitedWorkerIds.contains(workerId),
        inviting: _invitingWorkerIds.contains(workerId),
        onViewCv: _hasWorkerCv(worker) ? () => _openWorkerCv(worker) : null,
        onInvite: () {
          Navigator.pop(context);
          _promptAndInvite(worker);
        },
      ),
    );
  }

  Future<void> _promptAndInvite(Map<String, dynamic> worker) async {
    final workerId = worker['id']?.toString() ?? '';
    final fullName = worker['fullName']?.toString() ?? 'Ứng viên';
    if (workerId.isEmpty ||
        _invitedWorkerIds.contains(workerId) ||
        _invitingWorkerIds.contains(workerId)) {
      return;
    }

    final msgController = TextEditingController(
      text:
      'Chào $fullName, bên mình đang tuyển "${widget.jobTitle}" rất phù hợp với hồ sơ của bạn. Mời bạn tham gia nhé!',
    );

    String? message;
    try {
      message = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Mời $fullName nhận việc'),
          content: TextField(
            controller: msgController,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Lời nhắn gửi ứng viên',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Hủy'),
            ),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.pop(dialogContext, msgController.text),
              icon: const Icon(Icons.send_rounded, size: 17),
              label: const Text('Gửi lời mời'),
            ),
          ],
        ),
      );
    } finally {
      msgController.dispose();
    }

    if (message == null || !mounted) return;

    setState(() {
      _invitingWorkerIds.add(workerId);
    });

    try {
      await widget.service.inviteWorker(
        jobId: widget.jobId,
        workerId: workerId,
        message: message,
      );

      if (!mounted) return;
      setState(() {
        _invitedWorkerIds.add(workerId);
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Đã gửi lời mời đến $fullName!'),
          ),
        );
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final errMsg = data is Map ? data['message']?.toString() : null;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade700,
            content: Text(errMsg ?? 'Không thể gửi lời mời'),
          ),
        );
    } finally {
      if (mounted) {
        setState(() {
          _invitingWorkerIds.remove(workerId);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: 0.86,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 4, 14, 8),
            child: Row(
              children: [
                const Icon(Icons.radar_rounded, color: _primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Ứng viên phù hợp quanh đây',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _loading ? null : _loadTalents,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
            child: Row(
              children: [
                for (final option in <(String, double?)>[
                  ('Tất cả bán kính', null),
                  ('≤ 5 km', 5),
                  ('≤ 10 km', 10),
                  ('≤ 20 km', 20),
                ]) ...[
                  ChoiceChip(
                    label: Text(option.$1),
                    selected: _maxDistanceKm == option.$2,
                    showCheckmark: false,
                    onSelected: (_) {
                      setState(() => _maxDistanceKm = option.$2);
                      _loadTalents();
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                FilterChip(
                  label: const Text('Hợp lịch rảnh'),
                  selected: _onlyMatchingSchedule,
                  onSelected: (val) {
                    setState(() => _onlyMatchingSchedule = val);
                    _loadTalents();
                  },
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _loadTalents,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            )
                : _talents.isEmpty
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  'Chưa có ứng viên nào đang bật trạng thái rảnh quanh đây.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ),
            )
                : ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
              itemCount: _talents.length,
              separatorBuilder: (_, _) =>
              const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final worker = _talents[index];
                final workerId = worker['id']?.toString() ?? '';
                return _TalentCard(
                  worker: worker,
                  invited: _invitedWorkerIds.contains(workerId),
                  inviting:
                  _invitingWorkerIds.contains(workerId),
                  onTap: () => _openWorkerDetail(worker),
                  onInvite: () => _promptAndInvite(worker),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TalentCard extends StatelessWidget {
  const _TalentCard({
    required this.worker,
    required this.invited,
    required this.inviting,
    required this.onTap,
    required this.onInvite,
  });

  final Map<String, dynamic> worker;
  final bool invited;
  final bool inviting;
  final VoidCallback onTap;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final fullName = worker['fullName']?.toString() ?? 'Ứng viên';
    final avatarUrl = worker['avatarUrl']?.toString();
    final bio = worker['bio']?.toString().trim() ?? '';
    final distanceKm = double.tryParse(worker['distanceKm']?.toString() ?? '');
    final reliability =
        num.tryParse(worker['reliabilityScore']?.toString() ?? '')?.round() ??
            100;
    final scheduleMatched = worker['scheduleMatched'] == true;
    final isAvailableNow = worker['isAvailableNow'] == true;

    final rawSkills = worker['workerSkills'];
    final skills = rawSkills is List
        ? rawSkills
        .whereType()
        .map((s) => s['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList()
        : <String>[];

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AppAvatar(
                    imageUrl: avatarUrl,
                    name: fullName,
                    radius: 22,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: Color(0xFF94A3B8),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (isAvailableNow)
                              const _Badge(
                                text: 'Đang rảnh',
                                bg: Color(0xFFDCFCE7),
                                fg: Color(0xFF15803D),
                              ),
                            if (distanceKm != null)
                              _Badge(
                                text: '~${distanceKm.toStringAsFixed(1)} km',
                                bg: const Color(0xFFEFF6FF),
                                fg: const Color(0xFF1D4ED8),
                              ),
                            _Badge(
                              text: 'Uy tín $reliability%',
                              bg: const Color(0xFFE0F2FE),
                              fg: const Color(0xFF0369A1),
                            ),
                            if (scheduleMatched)
                              const _Badge(
                                text: 'Hợp lịch',
                                bg: Color(0xFFFEF3C7),
                                fg: Color(0xFFB45309),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  bio,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF475569),
                    height: 1.35,
                  ),
                ),
              ],
              if (skills.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: skills
                      .take(5)
                      .map(
                        (skill) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        skill,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  )
                      .toList(),
                ),
              ],
              const SizedBox(height: 11),
              SizedBox(
                width: double.infinity,
                height: 38,
                child: invited
                    ? OutlinedButton.icon(
                  onPressed: null,
                  icon: const Icon(Icons.check_circle_rounded, size: 17),
                  label: const Text('Đã gửi lời mời'),
                )
                    : FilledButton.icon(
                  onPressed: inviting ? null : onInvite,
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: inviting
                      ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : const Icon(
                    Icons.person_add_alt_1_rounded,
                    size: 17,
                  ),
                  label: const Text(
                    'Mời nhận việc',
                    style: TextStyle(fontWeight: FontWeight.w700),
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

class _WorkerProfileSheet extends StatelessWidget {
  const _WorkerProfileSheet({
    required this.worker,
    required this.invited,
    required this.inviting,
    required this.onInvite,
    this.onViewCv,
  });

  final Map<String, dynamic> worker;
  final bool invited;
  final bool inviting;
  final VoidCallback onInvite;
  final VoidCallback? onViewCv;

  @override
  Widget build(BuildContext context) {
    final user = worker['user'] is Map
        ? Map<String, dynamic>.from(worker['user'] as Map)
        : null;

    final fullName = worker['fullName']?.toString() ?? 'Ứng viên';
    final avatarUrl = worker['avatarUrl']?.toString();
    final email = user?['email']?.toString().trim() ?? '';
    final phone =
        (worker['phone'] ?? user?['phone'])?.toString().trim() ?? '';
    final bio = worker['bio']?.toString().trim() ?? '';
    final address = worker['address']?.toString().trim() ?? '';
    final experience = worker['experience']?.toString().trim() ?? '';
    final distanceKm = double.tryParse(worker['distanceKm']?.toString() ?? '');
    final reliability =
        num.tryParse(worker['reliabilityScore']?.toString() ?? '')?.round() ??
            100;
    final completedJobs =
    num.tryParse(worker['completedJobsCount']?.toString() ?? '')?.toInt();
    final scheduleMatched = worker['scheduleMatched'] == true;
    final isAvailableNow = worker['isAvailableNow'] == true;

    final rawSkills = worker['workerSkills'];
    final skills = rawSkills is List
        ? rawSkills
        .whereType()
        .map((s) => s['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList()
        : <String>[];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  AppAvatar(
                    imageUrl: avatarUrl,
                    name: fullName,
                    radius: 30,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        if (email.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (isAvailableNow)
                              const _Badge(
                                text: 'Đang rảnh',
                                bg: Color(0xFFDCFCE7),
                                fg: Color(0xFF15803D),
                              ),
                            if (distanceKm != null)
                              _Badge(
                                text: '~${distanceKm.toStringAsFixed(1)} km',
                                bg: const Color(0xFFEFF6FF),
                                fg: const Color(0xFF1D4ED8),
                              ),
                            _Badge(
                              text: 'Uy tín $reliability%',
                              bg: const Color(0xFFE0F2FE),
                              fg: const Color(0xFF0369A1),
                            ),
                            if (scheduleMatched)
                              const _Badge(
                                text: 'Hợp lịch',
                                bg: Color(0xFFFEF3C7),
                                fg: Color(0xFFB45309),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (address.isNotEmpty ||
                  phone.isNotEmpty ||
                  completedJobs != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      if (phone.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: (address.isNotEmpty || completedJobs != null)
                                ? 8
                                : 0,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.phone_outlined,
                                size: 16,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                phone,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (address.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: completedJobs != null ? 8 : 0,
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 16,
                                color: Color(0xFF64748B),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  address,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (completedJobs != null)
                        Row(
                          children: [
                            const Icon(
                              Icons.verified_outlined,
                              size: 16,
                              color: Color(0xFF059669),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Đã hoàn thành $completedJobs công việc',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF334155),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
              if (bio.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Giới thiệu bản thân',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  bio,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF334155),
                    height: 1.45,
                  ),
                ),
              ],
              if (experience.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Kinh nghiệm làm việc',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  experience,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF334155),
                    height: 1.45,
                  ),
                ),
              ],
              if (skills.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Kỹ năng',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: skills
                      .map(
                        (skill) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        skill,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                  )
                      .toList(),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  if (onViewCv != null) ...[
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton.icon(
                          onPressed: onViewCv,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF2563EB),
                            side: const BorderSide(color: Color(0xFFBFDBFE)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.picture_as_pdf_outlined,
                            size: 18,
                          ),
                          label: const Text(
                            'Xem CV',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 44,
                      child: invited
                          ? OutlinedButton.icon(
                        onPressed: null,
                        icon: const Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                        ),
                        label: const Text('Đã gửi lời mời'),
                      )
                          : FilledButton.icon(
                        onPressed: inviting ? null : onInvite,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF2563EB),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(
                          Icons.person_add_alt_1_rounded,
                          size: 18,
                        ),
                        label: const Text(
                          'Mời nhận việc',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.text,
    required this.bg,
    required this.fg,
  });

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
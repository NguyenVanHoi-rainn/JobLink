import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../models/job.dart';
import '../../services/application_service.dart';
import '../../services/chat_service.dart';
import 'chat_screen.dart';
import 'employer_detail_screen.dart';
import 'job_detail_screen.dart';

class WorkerApplicationDetailScreen extends StatefulWidget {
  const WorkerApplicationDetailScreen({
    super.key,
    required this.applicationId,
  });

  final String applicationId;

  @override
  State<WorkerApplicationDetailScreen> createState() =>
      _WorkerApplicationDetailScreenState();
}

class _WorkerApplicationDetailScreenState
    extends State<WorkerApplicationDetailScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _bg = Color(0xFFF5F7FB);

  final ApplicationService _service = ApplicationService();
  final ChatService _chatService = ChatService();

  Map<String, dynamic>? _application;
  bool _loading = true;
  bool _withdrawing = false;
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
      final data = await _service.getMyApplicationById(widget.applicationId);
      if (!mounted) return;
      setState(() {
        _application = data;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Không thể tải chi tiết đơn ứng tuyển';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _withdraw() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Rút đơn ứng tuyển?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Bạn có chắc muốn rút đơn không? Nhà tuyển dụng sẽ nhận được thông báo về việc này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Rút đơn'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _withdrawing = true);

    try {
      await _service.withdrawApplication(widget.applicationId);
      if (!mounted) return;
      _showMessage('Đã rút đơn ứng tuyển thành công');
      await _load();
    } on DioException catch (e) {
      final msg = (e.response?.data is Map)
          ? e.response?.data['message']?.toString()
          : null;
      _showMessage(msg ?? 'Lỗi khi rút đơn');
    } catch (_) {
      _showMessage('Không thể rút đơn');
    } finally {
      if (mounted) setState(() => _withdrawing = false);
    }
  }

  Future<void> _openChat() async {
    if (_openingChat) return;
    setState(() => _openingChat = true);

    try {
      final conversation = await _chatService.createApplicationConversation(
        widget.applicationId,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(conversation: conversation),
        ),
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      final message = data is Map ? data['message']?.toString() : null;
      _showMessage(message ?? 'Không thể mở cuộc trò chuyện');
    } catch (_) {
      _showMessage('Không thể mở cuộc trò chuyện');
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  Future<void> _openCv(String rawUrl) async {
    final fullUrl = _service.resolveFileUrl(rawUrl);
    final uri = Uri.tryParse(fullUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showMessage('Không thể mở file CV');
    }
  }

  void _showMessage(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          content: Text(msg),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final app = _application;
    final rawJob = app?['job'];
    final jobMap = rawJob is Map
        ? Map<String, dynamic>.from(rawJob)
        : const <String, dynamic>{};
    final jobModel = jobMap.isNotEmpty ? Job.fromJson(jobMap) : null;

    final rawEmployer = jobMap['employer'];
    final employer = rawEmployer is Map
        ? Map<String, dynamic>.from(rawEmployer)
        : const <String, dynamic>{};

    final employerId = employer['id']?.toString();
    final jobTitle = jobMap['title']?.toString() ?? 'Chi tiết công việc';
    final companyName =
    employer['companyName']?.toString().trim().isNotEmpty == true
        ? employer['companyName'].toString().trim()
        : 'Nhà tuyển dụng';
    final avatarUrl = ApiConstants.resolveUrl(
      employer['avatarUrl']?.toString() ?? jobModel?.employerAvatarUrl,
    );
    final isVerified =
        employer['verificationStatus']?.toString() == 'VERIFIED' ||
            (jobModel?.employerVerified ?? false);

    final status = app?['status']?.toString() ?? 'APPLIED';
    final note = app?['note']?.toString().trim();
    final applyDate =
    (app?['appliedAt'] ?? app?['createdAt'])?.toString();

    final rawCv = app?['cv'];
    final cv = rawCv is Map
        ? Map<String, dynamic>.from(rawCv)
        : const <String, dynamic>{};
    final cvUrl = cv['fileUrl']?.toString();
    final cvName = cv['fileName']?.toString();

    final rawAppointment = app?['workAppointment'];
    final appointment = rawAppointment is Map
        ? Map<String, dynamic>.from(rawAppointment)
        : null;

    final canWithdraw = status == 'APPLIED' || status == 'REVIEWING';
    final canReapply =
        status == 'WITHDRAWN' && jobMap['status']?.toString() == 'PUBLISHED';

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Chi tiết ứng tuyển',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _buildErrorState()
          : RefreshIndicator(
        color: _primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            _buildHeaderCard(
              jobTitle: jobTitle,
              companyName: companyName,
              avatarUrl: avatarUrl,
              isVerified: isVerified,
              employerId: employerId,
              status: status,
              applyDate: applyDate,
            ),
            const SizedBox(height: 14),
            _buildProgressCard(status),
            if (appointment != null) ...[
              const SizedBox(height: 14),
              _buildAppointmentCard(appointment),
            ],
            if (jobModel != null) ...[
              const SizedBox(height: 14),
              _buildJobSummaryCard(jobModel),
            ],
            if (cvUrl != null && cvUrl.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildCvCard(cvName, cvUrl),
            ],
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 14),
              _buildNoteCard(note),
            ],
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: _openingChat ? null : _openChat,
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _openingChat
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.chat_bubble_outline_rounded),
                label: const Text(
                  'Nhắn tin với nhà tuyển dụng',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (canReapply && jobModel != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            JobDetailScreen(job: jobModel),
                      ),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFEFF6FF),
                    foregroundColor: _primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                  label: const Text(
                    'Xem tin để ứng tuyển lại',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
            if (canWithdraw) ...[
              const SizedBox(height: 12),
              _withdrawing
                  ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child:
                Center(child: CircularProgressIndicator()),
              )
                  : SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _withdraw,
                  icon: const Icon(
                    Icons.cancel_outlined,
                    size: 19,
                  ),
                  label: const Text(
                    'Rút đơn ứng tuyển',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(
                      color: Color(0xFFFECACA),
                    ),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Colors.redAccent.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                size: 34,
                color: Colors.redAccent,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard({
    required String jobTitle,
    required String companyName,
    required String? avatarUrl,
    required bool isVerified,
    required String? employerId,
    required String status,
    required String? applyDate,
  }) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: employerId != null && employerId.isNotEmpty
                ? () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      EmployerDetailScreen(employerId: employerId),
                ),
              );
            }
                : null,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCompanyAvatar(avatarUrl, companyName),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        jobTitle,
                        style: const TextStyle(
                          fontSize: 17.5,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              companyName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ),
                          if (isVerified) ...[
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.verified_rounded,
                              size: 16,
                              color: Color(0xFF16A34A),
                            ),
                          ],
                          if (employerId != null && employerId.isNotEmpty) ...[
                            const SizedBox(width: 2),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: Colors.grey.shade500,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          Row(
            children: [
              _statusBadge(status),
              const Spacer(),
              if (applyDate != null)
                Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Nộp ${_formatDate(applyDate)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyAvatar(String? avatarUrl, String companyName) {
    Widget fallback() {
      final cleaned = companyName.trim();
      final initial = cleaned.isNotEmpty &&
          cleaned.toLowerCase() != 'nhà tuyển dụng'
          ? cleaned.characters.first.toUpperCase()
          : '';
      return Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: _primary.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(15),
        ),
        alignment: Alignment.center,
        child: initial.isNotEmpty
            ? Text(
          initial,
          style: const TextStyle(
            color: _primary,
            fontSize: 20,
            fontWeight: FontWeight.w800,
          ),
        )
            : const Icon(Icons.apartment_rounded, color: _primary, size: 28),
      );
    }

    if (avatarUrl == null || avatarUrl.isEmpty) {
      return fallback();
    }

    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        color: const Color(0xFFF8FAFC),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          avatarUrl,
          width: 56,
          height: 56,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      ),
    );
  }

  Widget _buildProgressCard(String status) {
    final isWithdrawn = status == 'WITHDRAWN';
    final isRejected = status == 'REJECTED';
    final isAccepted = status == 'ACCEPTED';

    final int currentStep = switch (status) {
      'APPLIED' => 0,
      'REVIEWING' => 1,
      'ACCEPTED' || 'REJECTED' => 2,
      _ => 0,
    };

    final (bannerColor, bannerIcon, bannerText) = switch (status) {
      'REVIEWING' => (
      const Color(0xFFD97706),
      Icons.visibility_outlined,
      'Nhà tuyển dụng đang xem xét hồ sơ của bạn. Bạn có thể chủ động nhắn tin để trao đổi thêm.',
      ),
      'ACCEPTED' => (
      const Color(0xFF15803D),
      Icons.celebration_rounded,
      'Chúc mừng! Bạn đã được chấp nhận vào vị trí này. Hãy nhắn tin để xác nhận lịch làm việc.',
      ),
      'REJECTED' => (
      const Color(0xFFDC2626),
      Icons.info_outline_rounded,
      'Rất tiếc hồ sơ chưa phù hợp lần này. Bạn có thể khám phá thêm các công việc khác trên trang chủ.',
      ),
      'WITHDRAWN' => (
      const Color(0xFF475569),
      Icons.undo_rounded,
      'Bạn đã chủ động rút đơn ứng tuyển cho công việc này.',
      ),
      _ => (
      _primary,
      Icons.hourglass_top_rounded,
      'Hồ sơ đã được gửi đến nhà tuyển dụng và đang chờ phản hồi.',
      ),
    };

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Tiến trình ứng tuyển',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          if (!isWithdrawn) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                _stepDot(
                  label: 'Đã nộp',
                  active: currentStep >= 0,
                  completed: currentStep > 0,
                  color: _primary,
                ),
                _stepLine(active: currentStep >= 1),
                _stepDot(
                  label: 'Đang duyệt',
                  active: currentStep >= 1,
                  completed: currentStep > 1,
                  color: const Color(0xFFF59E0B),
                ),
                _stepLine(active: currentStep >= 2),
                _stepDot(
                  label: isRejected
                      ? 'Từ chối'
                      : (isAccepted ? 'Đã nhận' : 'Kết quả'),
                  active: currentStep >= 2,
                  completed: isAccepted,
                  color: isRejected
                      ? const Color(0xFFDC2626)
                      : const Color(0xFF16A34A),
                  isError: isRejected,
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bannerColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(bannerIcon, size: 18, color: bannerColor),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    bannerText,
                    style: TextStyle(
                      color: bannerColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepDot({
    required String label,
    required bool active,
    required bool completed,
    required Color color,
    bool isError = false,
  }) {
    final fillColor = active ? color : const Color(0xFFE2E8F0);
    return Column(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: fillColor,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Icon(
            isError
                ? Icons.close_rounded
                : (completed ? Icons.check_rounded : Icons.circle),
            size: completed || isError ? 15 : 8,
            color: active ? Colors.white : const Color(0xFF94A3B8),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? const Color(0xFF0F172A) : Colors.grey.shade500,
          ),
        ),
      ],
    );
  }

  Widget _stepLine({required bool active}) {
    return Expanded(
      child: Container(
        height: 2.5,
        margin: const EdgeInsets.only(bottom: 20, left: 4, right: 4),
        decoration: BoxDecoration(
          color: active ? _primary : const Color(0xFFE2E8F0),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }

  Widget _buildAppointmentCard(Map<String, dynamic> appointment) {
    final rawDate = appointment['appointmentDate']?.toString();
    final location = appointment['location']?.toString();
    final instruction = appointment['instruction']?.toString();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.event_available_rounded, color: _primary, size: 20),
              SizedBox(width: 8),
              Text(
                'Lịch hẹn làm việc / phỏng vấn',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (rawDate != null)
            _detailRow(
              icon: Icons.calendar_today_rounded,
              label: 'Thời gian',
              value: _formatDateTime(rawDate),
            ),
          if (location != null && location.isNotEmpty) ...[
            const SizedBox(height: 8),
            _detailRow(
              icon: Icons.location_on_outlined,
              label: 'Địa điểm',
              value: location,
            ),
          ],
          if (instruction != null && instruction.isNotEmpty) ...[
            const SizedBox(height: 8),
            _detailRow(
              icon: Icons.notes_rounded,
              label: 'Ghi chú',
              value: instruction,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJobSummaryCard(Job job) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Thông tin công việc',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => JobDetailScreen(job: job),
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text(
                  'Xem tin gốc',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _detailRow(
            icon: Icons.payments_outlined,
            label: 'Mức lương',
            value: job.salaryText,
            valueColor: const Color(0xFF15803D),
          ),
          if (job.location?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 9),
            _detailRow(
              icon: Icons.location_on_outlined,
              label: 'Địa điểm',
              value: job.location!,
            ),
          ],
          const SizedBox(height: 9),
          _detailRow(
            icon: Icons.access_time_rounded,
            label: 'Lịch làm',
            value: job.scheduleText,
          ),
          if (job.categoryName?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 9),
            _detailRow(
              icon: Icons.category_outlined,
              label: 'Ngành nghề',
              value: job.categoryName!,
            ),
          ],
          if (job.skills.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: job.skills.map((skill) {
                return Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCvCard(String? cvName, String cvUrl) {
    return _card(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.picture_as_pdf_rounded,
              color: Color(0xFFDC2626),
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cvName ?? 'CV đính kèm',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'Hồ sơ đã gửi kèm đơn ứng tuyển',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: () => _openCv(cvUrl),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFEFF6FF),
              foregroundColor: _primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Xem CV',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoteCard(String note) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Lời nhắn của bạn',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: const Border(
                left: BorderSide(color: _primary, width: 3),
              ),
            ),
            child: Text(
              '"$note"',
              style: TextStyle(
                fontStyle: FontStyle.italic,
                color: Colors.grey.shade700,
                height: 1.45,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: Colors.grey.shade500),
        const SizedBox(width: 8),
        SizedBox(
          width: 74,
          child: Text(
            label,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor ?? const Color(0xFF0F172A),
            ),
          ),
        ),
      ],
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF4)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _statusBadge(String status) {
    final (label, color) = switch (status) {
      'APPLIED' => ('Chờ duyệt', _primary),
      'REVIEWING' => ('Đang xem xét', const Color(0xFFF59E0B)),
      'ACCEPTED' => ('Đã nhận', const Color(0xFF16A34A)),
      'REJECTED' => ('Bị từ chối', const Color(0xFFDC2626)),
      'WITHDRAWN' => ('Đã rút đơn', const Color(0xFF64748B)),
      _ => ('Không xác định', const Color(0xFF64748B)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }

  String _formatDate(String rawDate) {
    final date = DateTime.tryParse(rawDate);
    if (date == null) return rawDate;
    final local = date.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  String _formatDateTime(String rawDate) {
    final date = DateTime.tryParse(rawDate);
    if (date == null) return rawDate;
    final local = date.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$hour:$min - ${_formatDate(rawDate)}';
  }
}
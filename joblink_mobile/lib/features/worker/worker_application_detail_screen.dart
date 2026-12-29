import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../models/application.dart';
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
  static const Color _bg = Color(0xFFF3F6FA);
  static const Color _border = Color(0xFFE6ECF3);
  static const Color _textPrimary = Color(0xFF0F172A);
  static const Color _textSecondary = Color(0xFF475569);
  static const Color _textMuted = Color(0xFF64748B);

  final ApplicationService _service = ApplicationService();
  final ChatService _chatService = ChatService();

  Map<String, dynamic>? _application;
  bool _loading = true;
  bool _withdrawing = false;
  bool _openingChat = false;
  String? _activeFieldAction;
  String? _error;

  bool get _submittingAction => _activeFieldAction != null;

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
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _extractDioError(e, 'Không thể tải chi tiết đơn ứng tuyển');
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

  Future<void> _handleReconfirm() async {
    if (_submittingAction) return;
    setState(() => _activeFieldAction = 'reconfirm');
    try {
      await _service.reconfirmApplication(widget.applicationId);
      if (!mounted) return;
      _showMessage('Đã xác nhận đi làm thành công!');
      await _load();
    } on DioException catch (e) {
      _showMessage(_extractDioError(e, 'Không thể xác nhận đi làm'));
    } catch (_) {
      _showMessage('Không thể xác nhận đi làm');
    } finally {
      if (mounted) setState(() => _activeFieldAction = null);
    }
  }

  Future<void> _handleClaimWaitlist() async {
    if (_submittingAction) return;
    setState(() => _activeFieldAction = 'waitlist');
    try {
      await _service.claimWaitlistOffer(widget.applicationId);
      if (!mounted) return;
      _showMessage('Chúc mừng! Bạn đã chốt suất dự bị thành công.');
      await _load();
    } on DioException catch (e) {
      _showMessage(_extractDioError(e, 'Không thể chốt suất dự bị'));
    } catch (_) {
      _showMessage('Không thể chốt suất dự bị');
    } finally {
      if (mounted) setState(() => _activeFieldAction = null);
    }
  }

  Future<void> _withdraw(String currentStatus) async {
    final isAccepted = currentStatus == 'ACCEPTED';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isAccepted ? 'Hủy nhận ca làm việc?' : 'Rút đơn ứng tuyển?',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        content: Text(
          isAccepted
              ? 'Bạn đã chốt suất cho công việc này. Việc hủy nhận ca sát giờ làm có thể làm giảm điểm uy tín của bạn. Bạn vẫn muốn tiếp tục?'
              : 'Bạn có chắc muốn rút đơn không? Nhà tuyển dụng sẽ nhận được thông báo về việc này.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: Text(isAccepted ? 'Xác nhận hủy' : 'Rút đơn'),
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
      _showMessage(_extractDioError(e, 'Lỗi khi rút đơn'));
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
      _showMessage(_extractDioError(error, 'Không thể mở cuộc trò chuyện'));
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

  Future<void> _openMapsAddress(String address) async {
    final query = Uri.encodeComponent(address.trim());
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$query',
    );
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showMessage('Không thể mở ứng dụng bản đồ');
    }
  }

  String _extractDioError(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null) {
      final raw = data['message'];
      if (raw is List) return raw.join(', ');
      return raw.toString();
    }
    return fallback;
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
    final appModel = app != null ? JobApplication.fromJson(app) : null;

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
    final applyDate = (app?['appliedAt'] ?? app?['createdAt'])?.toString();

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

    final canWithdraw = const [
      'APPLIED',
      'REVIEWING',
      'SHORTLISTED',
      'WAITLIST',
      'ACCEPTED',
    ].contains(status);
    final canReapply =
        status == 'WITHDRAWN' && jobMap['status']?.toString() == 'PUBLISHED';

    final showBottomBar = !_loading && _error == null && app != null;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'Chi tiết ứng tuyển',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: _textPrimary,
          ),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _border),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _buildErrorState()
          : RefreshIndicator(
        color: _primary,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
          children: [
            _buildHeaderCard(
              jobTitle: jobTitle,
              companyName: companyName,
              avatarUrl: avatarUrl,
              isVerified: isVerified,
              employerId: employerId,
              status: status,
              applyDate: applyDate,
              waitlistRank: appModel?.waitlistRank,
            ),
            if (appModel != null &&
                (appModel.hasActiveWaitlistOffer ||
                    appModel.needsReconfirm)) ...[
              const SizedBox(height: 12),
              _buildFieldActionCard(appModel),
            ],
            const SizedBox(height: 12),
            _buildProgressCard(status, appModel?.waitlistRank),
            if (appointment != null) ...[
              const SizedBox(height: 12),
              _buildAppointmentCard(appointment),
            ],
            if (appModel != null &&
                (appModel.assignedBranch != null ||
                    appModel.selectedBranches.isNotEmpty ||
                    appModel.selectedShifts.isNotEmpty ||
                    appModel.distanceKm != null)) ...[
              const SizedBox(height: 12),
              _buildShiftBranchCard(appModel, status: status),
            ],
            if (jobModel != null) ...[
              const SizedBox(height: 12),
              _buildJobSummaryCard(jobModel),
            ],
            if (cvUrl != null && cvUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildCvCard(cvName, cvUrl),
            ],
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildNoteCard(note),
            ],
            if (canReapply && jobModel != null) ...[
              const SizedBox(height: 16),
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
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                    ),
                  ),
                ),
              )
                  : SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: () => _withdraw(status),
                  icon: const Icon(
                    Icons.cancel_outlined,
                    size: 18,
                  ),
                  label: Text(
                    status == 'ACCEPTED'
                        ? 'Hủy nhận ca làm việc'
                        : 'Rút đơn ứng tuyển',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    side: const BorderSide(
                      color: Color(0xFFFECACA),
                    ),
                    backgroundColor: const Color(0xFFFFFBFB),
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
      bottomNavigationBar: showBottomBar ? _buildBottomActionBar() : null,
    );
  }

  Widget _buildBottomActionBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D0F172A),
            blurRadius: 14,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: _openingChat ? null : _openChat,
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                elevation: 0,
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
                  : const Icon(Icons.chat_bubble_outline_rounded, size: 19),
              label: Text(
                _openingChat
                    ? 'Đang mở trò chuyện...'
                    : 'Nhắn tin với nhà tuyển dụng',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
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
    int? waitlistRank,
  }) {
    final (_, statusColor, _) = _statusMeta(status, waitlistRank: waitlistRank);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0B0F172A),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  statusColor.withValues(alpha: 0.08),
                  Colors.white,
                ],
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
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
                crossAxisAlignment: CrossAxisAlignment.center,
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
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: _textPrimary,
                            height: 1.25,
                            letterSpacing: -0.2,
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
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: _textSecondary,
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
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (employerId != null && employerId.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: _textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 11, 16, 12),
            child: Row(
              children: [
                _statusBadge(status, waitlistRank: waitlistRank),
                const SizedBox(width: 8),
                if (applyDate != null)
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const Icon(
                          Icons.schedule_rounded,
                          size: 14,
                          color: _textMuted,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Nộp ${_formatDate(applyDate)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyAvatar(String? avatarUrl, String companyName) {
    Widget fallback() {
      final cleaned = companyName.trim();
      final initial =
      cleaned.isNotEmpty && cleaned.toLowerCase() != 'nhà tuyển dụng'
          ? cleaned.characters.first.toUpperCase()
          : '';
      return Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: _primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        alignment: Alignment.center,
        child: initial.isNotEmpty
            ? Text(
          initial,
          style: const TextStyle(
            color: _primary,
            fontSize: 21,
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
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140F172A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
        color: const Color(0xFFF8FAFC),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          avatarUrl,
          width: 58,
          height: 58,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback(),
        ),
      ),
    );
  }

  Widget _buildFieldActionCard(JobApplication appModel) {
    if (appModel.hasActiveWaitlistOffer) {
      final claiming = _activeFieldAction == 'waitlist';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFCD34D)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD97706),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Có suất trống! Còn ${appModel.offerRemainingMinutes} phút để chốt',
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Hệ thống vừa mở suất dự bị cho bạn. Hãy xác nhận ngay trước khi suất chuyển cho người tiếp theo.',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF78350F),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: FilledButton.icon(
                onPressed: _submittingAction ? null : _handleClaimWaitlist,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: claiming
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.check_circle_rounded, size: 19),
                label: Text(
                  claiming ? 'Đang chốt suất...' : 'Chốt suất dự bị ngay',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final reconfirming = _activeFieldAction == 'reconfirm';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFBFDBFE)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x122563EB),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.fact_check_rounded,
                  color: _primary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Xác nhận tham gia ca làm',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Vui lòng xác nhận chắc chắn sẽ đi làm để giữ suất. Nếu quá hạn xác nhận, hệ thống sẽ tự động nhả suất cho ứng viên dự bị.',
            style: TextStyle(
              fontSize: 12.5,
              color: _textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: _submittingAction ? null : _handleReconfirm,
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: reconfirming
                  ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.thumb_up_alt_rounded, size: 18),
              label: Text(
                reconfirming ? 'Đang xác nhận...' : 'Xác nhận đi làm',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressCard(String status, int? waitlistRank) {
    final isWithdrawn = status == 'WITHDRAWN';
    final isRejected = status == 'REJECTED' ||
        status == 'NO_SHOW' ||
        status == 'AUTO_RELEASED';
    final isAccepted = status == 'ACCEPTED' || status == 'COMPLETED';

    final int currentStep = switch (status) {
      'APPLIED' => 0,
      'REVIEWING' || 'SHORTLISTED' || 'WAITLIST' => 1,
      'ACCEPTED' ||
      'COMPLETED' ||
      'REJECTED' ||
      'NO_SHOW' ||
      'AUTO_RELEASED' =>
      2,
      _ => 0,
    };

    final Color themeColor = isAccepted
        ? const Color(0xFF16A34A)
        : (isRejected
        ? const Color(0xFFDC2626)
        : (currentStep == 1 ? const Color(0xFFD97706) : _primary));

    final (bannerColor, bannerIcon, bannerText) = switch (status) {
      'REVIEWING' || 'SHORTLISTED' => (
      const Color(0xFFD97706),
      Icons.visibility_outlined,
      'Nhà tuyển dụng đang xem xét hồ sơ của bạn. Bạn có thể chủ động nhắn tin để trao đổi thêm.',
      ),
      'WAITLIST' => (
      const Color(0xFFD97706),
      Icons.hourglass_bottom_rounded,
      'Bạn đang ở hàng chờ dự bị${waitlistRank != null ? ' (vị trí #$waitlistRank)' : ''}. Hệ thống sẽ thông báo ngay khi có suất trống.',
      ),
      'ACCEPTED' => (
      const Color(0xFF15803D),
      Icons.celebration_rounded,
      'Chúc mừng! Bạn đã được chấp nhận vào vị trí này. Hãy xác nhận đi làm đúng hạn và có mặt đúng giờ.',
      ),
      'COMPLETED' => (
      const Color(0xFF15803D),
      Icons.task_alt_rounded,
      'Bạn đã hoàn thành ca làm việc này và được cộng điểm uy tín.',
      ),
      'NO_SHOW' => (
      const Color(0xFFDC2626),
      Icons.warning_amber_rounded,
      'Hệ thống ghi nhận bạn vắng mặt không báo trước trong ca làm này.',
      ),
      'AUTO_RELEASED' => (
      const Color(0xFF64748B),
      Icons.timer_off_outlined,
      'Suất làm việc đã được tự động chuyển cho ứng viên dự bị do quá hạn xác nhận.',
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
          _sectionHeader(
            icon: Icons.timeline_rounded,
            title: 'Tiến trình ứng tuyển',
          ),
          if (!isWithdrawn) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _progressNode(
                  label: 'Đã nộp',
                  active: currentStep >= 0,
                  completed: currentStep > 0,
                  isCurrent: currentStep == 0,
                  activeColor: themeColor,
                  showLeftLine: false,
                  showRightLine: true,
                  leftLineActive: false,
                  rightLineActive: currentStep >= 1,
                ),
                _progressNode(
                  label: status == 'WAITLIST' ? 'Hàng chờ' : 'Đang duyệt',
                  active: currentStep >= 1,
                  completed: currentStep > 1,
                  isCurrent: currentStep == 1,
                  activeColor: themeColor,
                  showLeftLine: true,
                  showRightLine: true,
                  leftLineActive: currentStep >= 1,
                  rightLineActive: currentStep >= 2,
                ),
                _progressNode(
                  label: isRejected
                      ? 'Kết thúc'
                      : (isAccepted ? 'Đã nhận' : 'Kết quả'),
                  active: currentStep >= 2,
                  completed: isAccepted,
                  isCurrent: currentStep == 2,
                  activeColor: themeColor,
                  isError: isRejected,
                  showLeftLine: true,
                  showRightLine: false,
                  leftLineActive: currentStep >= 2,
                  rightLineActive: false,
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bannerColor.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: bannerColor.withValues(alpha: 0.16)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: bannerColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(bannerIcon, size: 16, color: bannerColor),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(
                      bannerText,
                      style: TextStyle(
                        color: bannerColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        height: 1.42,
                      ),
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

  Widget _progressNode({
    required String label,
    required bool active,
    required bool completed,
    required bool isCurrent,
    required Color activeColor,
    required bool showLeftLine,
    required bool showRightLine,
    required bool leftLineActive,
    required bool rightLineActive,
    bool isError = false,
  }) {
    const inactiveLine = Color(0xFFE2E8F0);
    final fillColor = active ? activeColor : const Color(0xFFE2E8F0);

    return Expanded(
      child: Column(
        children: [
          SizedBox(
            height: 30,
            child: Row(
              children: [
                Expanded(
                  child: showLeftLine
                      ? Container(
                    height: 2.5,
                    color: leftLineActive ? activeColor : inactiveLine,
                  )
                      : const SizedBox.shrink(),
                ),
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: fillColor,
                    shape: BoxShape.circle,
                    border: isCurrent
                        ? Border.all(
                      color: activeColor.withValues(alpha: 0.25),
                      width: 3,
                    )
                        : null,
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
                Expanded(
                  child: showRightLine
                      ? Container(
                    height: 2.5,
                    color: rightLineActive ? activeColor : inactiveLine,
                  )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? _textPrimary : _textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppointmentCard(Map<String, dynamic> appointment) {
    final rawDate = appointment['appointmentDate']?.toString();
    final parsed = rawDate != null ? DateTime.tryParse(rawDate)?.toLocal() : null;
    final location = appointment['location']?.toString().trim();
    final instruction = appointment['instruction']?.toString().trim();

    final hasLocation = location != null && location.isNotEmpty;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: Icons.event_available_rounded,
            title: 'Lịch hẹn làm việc / phỏng vấn',
            trailing: hasLocation
                ? TextButton.icon(
              onPressed: () => _openMapsAddress(location),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.directions_outlined, size: 15),
              label: const Text(
                'Chỉ đường',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
                : null,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                if (parsed != null) ...[
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFBFDBFE)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          parsed.day.toString().padLeft(2, '0'),
                          style: const TextStyle(
                            fontSize: 19,
                            height: 1.05,
                            fontWeight: FontWeight.w800,
                            color: _primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Th${parsed.month}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (parsed != null)
                        Text(
                          '${parsed.hour.toString().padLeft(2, '0')}:'
                              '${parsed.minute.toString().padLeft(2, '0')} • '
                              '${_formatWeekday(parsed.weekday)}',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: _textPrimary,
                          ),
                        )
                      else if (rawDate != null)
                        Text(
                          rawDate,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                        ),
                      if (hasLocation) ...[
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 15,
                              color: _textMuted,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                location,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: _textSecondary,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (instruction != null && instruction.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.notes_rounded,
                    size: 16,
                    color: Color(0xFFD97706),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      instruction,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF92400E),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildShiftBranchCard(
      JobApplication appModel, {
        required String status,
      }) {
    final assignedBranch = appModel.assignedBranch;
    final assignedAddress = assignedBranch?.address.trim() ?? '';
    final hasAssigned = assignedBranch != null;
    final branchNames =
    appModel.selectedBranches.map((b) => b.branchName).join(', ');

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: Icons.schedule_rounded,
            title: 'Ca làm & Chi nhánh',
            trailing: appModel.distanceKm != null
                ? Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 3.5,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.near_me_rounded,
                    size: 12,
                    color: _primary,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '${appModel.distanceKm!.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ],
              ),
            )
                : null,
          ),
          if (hasAssigned || appModel.selectedBranches.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: hasAssigned
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasAssigned ? const Color(0xFFBBF7D0) : _border,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: hasAssigned
                          ? const Color(0xFFDCFCE7)
                          : const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      hasAssigned
                          ? Icons.storefront_rounded
                          : Icons.storefront_outlined,
                      size: 18,
                      color: hasAssigned ? const Color(0xFF15803D) : _primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasAssigned ? 'Cơ sở nhận' : 'Chi nhánh đăng ký',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _textMuted,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          hasAssigned ? assignedBranch.branchName : branchNames,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: hasAssigned
                                ? const Color(0xFF15803D)
                                : _textPrimary,
                          ),
                        ),
                        if (hasAssigned && assignedAddress.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            assignedAddress,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (hasAssigned &&
                      assignedAddress.isNotEmpty &&
                      status == 'ACCEPTED')
                    IconButton(
                      tooltip: 'Mở bản đồ chỉ đường',
                      onPressed: () => _openMapsAddress(assignedAddress),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF15803D),
                      ),
                      icon: const Icon(Icons.directions_rounded, size: 19),
                    ),
                ],
              ),
            ),
          ],
          if (appModel.selectedShifts.isNotEmpty) ...[
            const SizedBox(height: 13),
            Text(
              'Khung ca đã chọn (${appModel.selectedShifts.length})',
              style: const TextStyle(
                fontSize: 12,
                color: _textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: appModel.selectedShifts.map((s) {
                final (title, time) = _parseShiftParts(s.label, s.timeRangeText);
                return _buildShiftChip(title, time);
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  /// Tránh lặp chuỗi giờ khi `label` đã chứa sẵn khoảng thời gian (vd: "Thứ 2 (08:00 - 12:00)").
  (String title, String? time) _parseShiftParts(
      String rawLabel,
      String rawTime,
      ) {
    final label = rawLabel.trim();
    final time = rawTime.trim();
    if (time.isEmpty) return (label, null);

    String normalize(String s) =>
        s.replaceAll(RegExp(r'[\s–\-]+'), '').toLowerCase();

    final normTime = normalize(time);
    final trailingParen = RegExp(r'\s*\(([^)]+)\)\s*$').firstMatch(label);

    if (trailingParen != null &&
        normalize(trailingParen.group(1)!) == normTime) {
      final dayPart = label.substring(0, trailingParen.start).trim();
      return (
      dayPart.isNotEmpty ? dayPart : label,
      time.replaceAll(RegExp(r'\s*-\s*'), '–'),
      );
    }

    if (normalize(label).contains(normTime)) {
      return (label, null);
    }

    return (label, time.replaceAll(RegExp(r'\s*-\s*'), '–'));
  }

  Widget _buildShiftChip(String title, String? time) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F6FF),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD6E4FF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1E40AF),
            ),
          ),
          if (time != null) ...[
            Container(
              width: 3,
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              decoration: const BoxDecoration(
                color: Color(0xFF93C5FD),
                shape: BoxShape.circle,
              ),
            ),
            Text(
              time,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: _primary,
              ),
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
          _sectionHeader(
            icon: Icons.work_outline_rounded,
            title: 'Thông tin công việc',
            trailing: TextButton.icon(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => JobDetailScreen(job: job),
                  ),
                );
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.open_in_new_rounded, size: 15),
              label: const Text(
                'Xem tin gốc',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFDCFCE7)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.payments_outlined,
                  size: 18,
                  color: Color(0xFF15803D),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Mức lương',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF166534),
                  ),
                ),
                const Spacer(),
                Text(
                  job.salaryText,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF15803D),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (job.location?.trim().isNotEmpty == true) ...[
            _detailRow(
              icon: Icons.location_on_outlined,
              label: 'Địa điểm',
              value: job.location!,
            ),
            const SizedBox(height: 9),
          ],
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
            const SizedBox(height: 13),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: job.skills.map((skill) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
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
              border: Border.all(color: const Color(0xFFFECACA)),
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
                  cvName ?? 'CV đính kèm',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: _textPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                const Text(
                  'Hồ sơ đã gửi kèm đơn ứng tuyển',
                  style: TextStyle(fontSize: 12, color: _textMuted),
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
              padding: const EdgeInsets.symmetric(horizontal: 14),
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
          _sectionHeader(
            icon: Icons.chat_outlined,
            title: 'Lời nhắn của bạn',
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
              style: const TextStyle(
                fontStyle: FontStyle.italic,
                color: _textSecondary,
                height: 1.45,
                fontSize: 13,
              ),
            ),
          ),
        ],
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

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: _primary),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
        ),
        ?trailing,
      ],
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
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: _textMuted),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 86,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12.5, color: _textMuted),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor ?? _textPrimary,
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
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x090F172A),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  (String label, Color color, IconData icon) _statusMeta(
      String status, {
        int? waitlistRank,
      }) {
    return switch (status) {
      'APPLIED' => ('Chờ duyệt', _primary, Icons.schedule_rounded),
      'REVIEWING' => (
      'Đang xem xét',
      const Color(0xFFD97706),
      Icons.visibility_outlined,
      ),
      'SHORTLISTED' => (
      'Tiềm năng',
      const Color(0xFF0284C7),
      Icons.star_outline_rounded,
      ),
      'WAITLIST' => (
      waitlistRank != null ? 'Hàng chờ (#$waitlistRank)' : 'Hàng chờ',
      const Color(0xFFD97706),
      Icons.hourglass_bottom_rounded,
      ),
      'ACCEPTED' => (
      'Đã nhận',
      const Color(0xFF16A34A),
      Icons.check_circle_rounded,
      ),
      'COMPLETED' => (
      'Hoàn thành',
      const Color(0xFF15803D),
      Icons.task_alt_rounded,
      ),
      'REJECTED' => (
      'Bị từ chối',
      const Color(0xFFDC2626),
      Icons.cancel_outlined,
      ),
      'NO_SHOW' => (
      'Vắng mặt',
      const Color(0xFFDC2626),
      Icons.warning_amber_rounded,
      ),
      'AUTO_RELEASED' => (
      'Thu hồi suất',
      const Color(0xFF64748B),
      Icons.timer_off_outlined,
      ),
      'WITHDRAWN' => (
      'Đã rút đơn',
      const Color(0xFF64748B),
      Icons.undo_rounded,
      ),
      _ => ('Không xác định', const Color(0xFF64748B), Icons.help_outline),
    };
  }

  Widget _statusBadge(String status, {int? waitlistRank}) {
    final (label, color, icon) = _statusMeta(status, waitlistRank: waitlistRank);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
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

  String _formatWeekday(int weekday) {
    if (weekday == DateTime.sunday) return 'Chủ nhật';
    return 'Thứ ${weekday + 1}';
  }
}
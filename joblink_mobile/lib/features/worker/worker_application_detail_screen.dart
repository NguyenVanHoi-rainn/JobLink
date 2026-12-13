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
  static const Color _bg = Color(0xFFF5F7FB);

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
              waitlistRank: appModel?.waitlistRank,
            ),
            if (appModel != null &&
                (appModel.hasActiveWaitlistOffer ||
                    appModel.needsReconfirm)) ...[
              const SizedBox(height: 14),
              _buildFieldActionCard(appModel),
            ],
            const SizedBox(height: 14),
            _buildProgressCard(status, appModel?.waitlistRank),
            if (appModel != null &&
                (appModel.assignedBranch != null ||
                    appModel.selectedBranches.isNotEmpty ||
                    appModel.selectedShifts.isNotEmpty ||
                    appModel.distanceKm != null)) ...[
              const SizedBox(height: 14),
              _buildShiftBranchCard(appModel, status: status),
            ],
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
                  onPressed: () => _withdraw(status),
                  icon: const Icon(
                    Icons.cancel_outlined,
                    size: 19,
                  ),
                  label: Text(
                    status == 'ACCEPTED'
                        ? 'Hủy nhận ca làm việc'
                        : 'Rút đơn ứng tuyển',
                    style: const TextStyle(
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

  Widget _buildFieldActionCard(JobApplication appModel) {
    if (appModel.hasActiveWaitlistOffer) {
      final claiming = _activeFieldAction == 'waitlist';
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFFCD34D)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.bolt_rounded,
                  color: Color(0xFFD97706),
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Có suất trống! Còn ${appModel.offerRemainingMinutes} phút để chốt',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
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
                    : const Icon(Icons.check_circle_rounded),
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
            color: Color(0x0D2563EB),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.fact_check_rounded, color: _primary, size: 20),
              SizedBox(width: 8),
              Text(
                'Xác nhận tham gia ca làm',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Vui lòng xác nhận chắc chắn sẽ đi làm để giữ suất. Nếu quá hạn xác nhận, hệ thống sẽ tự động nhả suất cho ứng viên dự bị.',
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.grey.shade600,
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

  Widget _buildShiftBranchCard(
      JobApplication appModel, {
        required String status,
      }) {
    final assignedAddress = appModel.assignedBranch?.address.trim() ?? '';
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Ca làm & Chi nhánh',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              if (appModel.distanceKm != null)
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Cách ${appModel.distanceKm!.toStringAsFixed(1)} km',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _primary,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (appModel.assignedBranch != null) ...[
            _detailRow(
              icon: Icons.storefront_rounded,
              label: 'Cơ sở nhận',
              value:
              '${appModel.assignedBranch!.branchName}${assignedAddress.isNotEmpty ? ' • $assignedAddress' : ''}',
              valueColor: const Color(0xFF15803D),
            ),
            if (assignedAddress.isNotEmpty && status == 'ACCEPTED') ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => _openMapsAddress(assignedAddress),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.directions_outlined, size: 16),
                  label: const Text(
                    'Mở bản đồ chỉ đường',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ] else if (appModel.selectedBranches.isNotEmpty)
            _detailRow(
              icon: Icons.storefront_outlined,
              label: 'Chi nhánh',
              value: appModel.selectedBranches
                  .map((b) => b.branchName)
                  .join(', '),
            ),
          if (appModel.selectedShifts.isNotEmpty) ...[
            if (appModel.assignedBranch != null ||
                appModel.selectedBranches.isNotEmpty)
              const SizedBox(height: 10),
            const Text(
              'Khung ca đã chọn:',
              style: TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: appModel.selectedShifts.map((s) {
                return Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Text(
                    '${s.label} (${s.timeRangeText})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _primary,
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
    int? waitlistRank,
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
              _statusBadge(status, waitlistRank: waitlistRank),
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
      final initial =
      cleaned.isNotEmpty && cleaned.toLowerCase() != 'nhà tuyển dụng'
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
                  label: status == 'WAITLIST' ? 'Hàng chờ' : 'Đang duyệt',
                  active: currentStep >= 1,
                  completed: currentStep > 1,
                  color: const Color(0xFFF59E0B),
                ),
                _stepLine(active: currentStep >= 2),
                _stepDot(
                  label: isRejected
                      ? 'Kết thúc'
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

  Widget _statusBadge(String status, {int? waitlistRank}) {
    final (label, color) = switch (status) {
      'APPLIED' => ('Chờ duyệt', _primary),
      'REVIEWING' => ('Đang xem xét', const Color(0xFFF59E0B)),
      'SHORTLISTED' => ('Tiềm năng', const Color(0xFF0284C7)),
      'WAITLIST' => (
      waitlistRank != null ? 'Hàng chờ (#$waitlistRank)' : 'Hàng chờ',
      const Color(0xFFD97706),
      ),
      'ACCEPTED' => ('Đã nhận', const Color(0xFF16A34A)),
      'COMPLETED' => ('Hoàn thành', const Color(0xFF15803D)),
      'REJECTED' => ('Bị từ chối', const Color(0xFFDC2626)),
      'NO_SHOW' => ('Vắng mặt', const Color(0xFFDC2626)),
      'AUTO_RELEASED' => ('Thu hồi suất', const Color(0xFF64748B)),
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
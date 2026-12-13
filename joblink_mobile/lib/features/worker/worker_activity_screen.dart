import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../models/application.dart';
import '../../services/application_service.dart';
import '../../services/chat_service.dart';
import '../../services/job_invitation_service.dart';
import 'chat_screen.dart';
import 'worker_application_detail_screen.dart';
import 'worker_saved_jobs_screen.dart';

class WorkerActivityScreen extends StatefulWidget {
  const WorkerActivityScreen({super.key});

  @override
  State<WorkerActivityScreen> createState() => _WorkerActivityScreenState();
}

class _WorkerActivityScreenState extends State<WorkerActivityScreen> {
  static const Color _primaryColor = Color(0xFF2563EB);
  static const Color _backgroundColor = Color(0xFFF5F7FB);

  final ApplicationService _applicationService = ApplicationService();
  final JobInvitationService _invitationService = JobInvitationService();
  final ChatService _chatService = ChatService();

  List<JobApplication> _applications = [];
  List<JobInvitationItem> _invitations = [];

  bool _loading = true;
  bool _loadingInvitations = true;
  String? _openingChatApplicationId;
  String? _processingApplicationId;
  final Set<String> _respondingInvitationIds = <String>{};
  String? _error;
  String? _invitationError;
  int _selectedTabIndex = 0;

  int get _pendingInvitationCount =>
      _invitations.where((item) => item.isPending).length;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadApplications(),
      _loadInvitations(),
    ]);
  }

  String _extractErrorMessage(Object error, String fallback) {
    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        final text = msg is List ? msg.join(', ') : msg.toString();
        if (text.trim().isNotEmpty) return text;
      }
      if (statusCode == 401) {
        return 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.';
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.connectionError) {
        return 'Không thể kết nối đến máy chủ. Vui lòng kiểm tra mạng.';
      }
      if (statusCode != null) {
        return '$fallback (Mã lỗi $statusCode)';
      }
    }
    return fallback;
  }

  Future<void> _loadApplications() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final applications = await _applicationService.getMyApplications();
      if (!mounted) return;

      setState(() {
        _applications = applications;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _error = _extractErrorMessage(e, 'Không thể tải danh sách ứng tuyển');
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadInvitations() async {
    setState(() {
      _loadingInvitations = true;
      _invitationError = null;
    });

    try {
      final invitations = await _invitationService.getMyInvitations();
      if (!mounted) return;

      setState(() {
        _invitations = invitations;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _invitationError =
            _extractErrorMessage(e, 'Không thể tải danh sách lời mời');
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingInvitations = false;
        });
      }
    }
  }

  Future<void> _quickReconfirm(JobApplication app) async {
    if (_processingApplicationId != null) return;
    setState(() => _processingApplicationId = app.id);
    try {
      await _applicationService.reconfirmApplication(app.id);
      if (!mounted) return;
      _showMessage('Đã xác nhận đi làm thành công!');
      await _loadApplications();
    } catch (error) {
      _showMessage(_extractErrorMessage(error, 'Không thể xác nhận đi làm'));
    } finally {
      if (mounted) setState(() => _processingApplicationId = null);
    }
  }

  Future<void> _quickClaimWaitlist(JobApplication app) async {
    if (_processingApplicationId != null) return;
    setState(() => _processingApplicationId = app.id);
    try {
      await _applicationService.claimWaitlistOffer(app.id);
      if (!mounted) return;
      _showMessage('Chúc mừng! Bạn đã chốt suất dự bị thành công.');
      await _loadApplications();
    } catch (error) {
      _showMessage(_extractErrorMessage(error, 'Không thể chốt suất dự bị'));
    } finally {
      if (mounted) setState(() => _processingApplicationId = null);
    }
  }

  Future<void> _quickArrivalCheckIn(JobApplication app) async {
    if (_processingApplicationId != null) return;
    setState(() => _processingApplicationId = app.id);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _showMessage('Vui lòng bật GPS để check-in có mặt đầu ca.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        _showMessage('Cần cấp quyền truy cập GPS để check-in.');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      await _applicationService.confirmArrivalCheckIn(
        app.id,
        lat: pos.latitude,
        lng: pos.longitude,
      );
      if (!mounted) return;
      _showMessage('Check-in có mặt đầu ca thành công!');
      await _loadApplications();
    } catch (error) {
      _showMessage(
        _extractErrorMessage(
          error,
          'Bạn chưa ở trong bán kính 100m của điểm làm việc.',
        ),
      );
    } finally {
      if (mounted) setState(() => _processingApplicationId = null);
    }
  }

  Future<void> _respondInvitation(
      JobInvitationItem invitation,
      bool accept,
      ) async {
    if (_respondingInvitationIds.contains(invitation.id)) return;

    if (!accept) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Từ chối lời mời?',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            'Bạn chắc chắn muốn từ chối lời mời làm "${invitation.jobTitle}" từ ${invitation.companyName}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Từ chối'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
    }

    setState(() {
      _respondingInvitationIds.add(invitation.id);
    });

    try {
      final applicationId = await _invitationService.respondToInvitation(
        invitationId: invitation.id,
        accept: accept,
      );

      if (!mounted) return;

      await _loadAll();
      if (!mounted) return;

      if (accept) {
        _showMessage('Đã đồng ý lời mời! Đang mở phòng trò chuyện...');
        if (applicationId != null && applicationId.isNotEmpty) {
          await _openChat(applicationId);
        }
      } else {
        _showMessage('Đã từ chối lời mời.');
      }
    } catch (error) {
      _showMessage(_extractErrorMessage(error, 'Không thể phản hồi lời mời'));
    } finally {
      if (mounted) {
        setState(() {
          _respondingInvitationIds.remove(invitation.id);
        });
      }
    }
  }

  Future<void> _openChat(String applicationId) async {
    if (_openingChatApplicationId != null) return;
    setState(() => _openingChatApplicationId = applicationId);

    try {
      final conversation = await _chatService.createApplicationConversation(
        applicationId,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(conversation: conversation),
        ),
      );
    } catch (error) {
      _showMessage(
        _extractErrorMessage(error, 'Không thể mở cuộc trò chuyện'),
      );
    } finally {
      if (mounted) setState(() => _openingChatApplicationId = null);
    }
  }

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
    return ColoredBox(
      color: _backgroundColor,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildCompactTabHeader(),
            Expanded(
              child: IndexedStack(
                index: _selectedTabIndex,
                children: [
                  _buildApplicationsTab(),
                  _buildInvitationsTab(),
                  const WorkerSavedJobsScreen(embedded: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactTabHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: Color(0xFFE8EDF4)),
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            _buildTabPill(
              index: 0,
              label: 'Ứng tuyển',
              badgeCount: _applications.length,
              highlightBadge: false,
            ),
            _buildTabPill(
              index: 1,
              label: 'Lời mời',
              badgeCount: _pendingInvitationCount,
              highlightBadge: true,
            ),
            _buildTabPill(
              index: 2,
              label: 'Đã lưu',
              badgeCount: 0,
              highlightBadge: false,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabPill({
    required int index,
    required String label,
    required int badgeCount,
    required bool highlightBadge,
  }) {
    final isSelected = _selectedTabIndex == index;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (_selectedTabIndex != index) {
            setState(() => _selectedTabIndex = index);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? const [
              BoxShadow(
                color: Color(0x120F172A),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color:
                    isSelected ? _primaryColor : const Color(0xFF64748B),
                  ),
                ),
              ),
              if (badgeCount > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: highlightBadge
                        ? (isSelected
                        ? _primaryColor
                        : const Color(0xFFEF4444))
                        : (isSelected
                        ? _primaryColor.withValues(alpha: 0.12)
                        : const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeCount > 99 ? '99+' : '$badgeCount',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: highlightBadge
                          ? Colors.white
                          : (isSelected
                          ? _primaryColor
                          : const Color(0xFF475569)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApplicationsTab() {
    return RefreshIndicator(
      color: _primaryColor,
      onRefresh: _loadApplications,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _ErrorView(message: _error!, onRetry: _loadApplications),
            )
          else if (_applications.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyView(
                  icon: Icons.assignment_outlined,
                  title: 'Chưa có đơn ứng tuyển nào',
                  subtitle:
                  'Các công việc bạn ứng tuyển sẽ được cập nhật trạng thái tại đây.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                sliver: SliverList.separated(
                  itemCount: _applications.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final app = _applications[index];
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => WorkerApplicationDetailScreen(
                              applicationId: app.id,
                            ),
                          ),
                        );

                        if (mounted) {
                          _loadApplications();
                        }
                      },
                      child: _ApplicationCard(
                        application: app,
                        onChat: () => _openChat(app.id),
                        openingChat: _openingChatApplicationId == app.id,
                        processingAction: _processingApplicationId == app.id,
                        onClaimWaitlist: () => _quickClaimWaitlist(app),
                        onReconfirm: () => _quickReconfirm(app),
                        onCheckIn: () => _quickArrivalCheckIn(app),
                      ),
                    );
                  },
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildInvitationsTab() {
    return RefreshIndicator(
      color: _primaryColor,
      onRefresh: _loadInvitations,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_loadingInvitations)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_invitationError != null)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _ErrorView(
                message: _invitationError!,
                onRetry: _loadInvitations,
              ),
            )
          else if (_invitations.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyView(
                  icon: Icons.mark_email_unread_outlined,
                  title: 'Chưa có lời mời nhận việc',
                  subtitle:
                  'Khi nhà tuyển dụng gửi lời mời trực tiếp cho bạn, thông tin sẽ hiển thị tại đây.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                sliver: SliverList.separated(
                  itemCount: _invitations.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final invitation = _invitations[index];
                    return _InvitationCard(
                      invitation: invitation,
                      responding:
                      _respondingInvitationIds.contains(invitation.id),
                      onAccept: () => _respondInvitation(invitation, true),
                      onDecline: () => _respondInvitation(invitation, false),
                    );
                  },
                ),
              ),
        ],
      ),
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({
    required this.invitation,
    required this.responding,
    required this.onAccept,
    required this.onDecline,
  });

  final JobInvitationItem invitation;
  final bool responding;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final (statusText, statusColor) = switch (invitation.status) {
      'ACCEPTED' => ('Đã đồng ý', const Color(0xFF16A34A)),
      'DECLINED' => ('Đã từ chối', const Color(0xFFDC2626)),
      'EXPIRED' => ('Hết hạn', const Color(0xFF64748B)),
      _ => ('Mới nhận', const Color(0xFF2563EB)),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: invitation.isPending
              ? const Color(0xFF93C5FD)
              : const Color(0xFFE8EDF4),
          width: invitation.isPending ? 1.3 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EmployerAvatar(
                imageUrl: invitation.employerAvatarUrl,
                name: invitation.companyName,
                fallbackIcon: Icons.mark_email_unread_outlined,
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invitation.jobTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invitation.companyName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          _InfoRow(
            icon: Icons.payments_outlined,
            text: invitation.salaryText,
            textColor: const Color(0xFF15803D),
            fontWeight: FontWeight.w700,
          ),
          if (invitation.location.isNotEmpty) ...[
            const SizedBox(height: 6),
            _InfoRow(
              icon: Icons.location_on_outlined,
              text: invitation.location,
            ),
          ],
          if (invitation.message != null &&
              invitation.message!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: const Border(
                  left: BorderSide(color: Color(0xFF2563EB), width: 3),
                ),
              ),
              child: Text(
                '"${invitation.message!.trim()}"',
                style: TextStyle(
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade700,
                  height: 1.4,
                ),
              ),
            ),
          ],
          if (invitation.isPending) ...[
            const SizedBox(height: 14),
            if (responding)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  ),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 42,
                      child: OutlinedButton(
                        onPressed: onDecline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFDC2626),
                          side: const BorderSide(color: Color(0xFFFECACA)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text(
                          'Từ chối',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 42,
                      child: FilledButton.icon(
                        onPressed: onAccept,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text(
                          'Đồng ý & Nhắn tin',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

class _ApplicationCard extends StatelessWidget {
  const _ApplicationCard({
    required this.application,
    required this.onChat,
    required this.openingChat,
    required this.processingAction,
    required this.onClaimWaitlist,
    required this.onReconfirm,
    required this.onCheckIn,
  });

  final JobApplication application;
  final VoidCallback onChat;
  final bool openingChat;
  final bool processingAction;
  final VoidCallback onClaimWaitlist;
  final VoidCallback onReconfirm;
  final VoidCallback onCheckIn;

  @override
  Widget build(BuildContext context) {
    final job = application.job;
    final statusColor = _statusColor(application.status);
    final effectiveDistance = application.distanceKm ?? job?.distanceKm;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: application.hasActiveWaitlistOffer
              ? const Color(0xFFFCD34D)
              : const Color(0xFFE8EDF4),
          width: application.hasActiveWaitlistOffer ? 1.4 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EmployerAvatar(
                imageUrl: job?.employerAvatarUrl,
                name: job?.employerName,
                size: 46,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job?.title ?? 'Công việc',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      job?.employerName ?? 'Nhà tuyển dụng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  application.statusText,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 12),
          if (job != null) ...[
            _InfoRow(
              icon: Icons.payments_outlined,
              text: job.salaryText,
              textColor: const Color(0xFF15803D),
              fontWeight: FontWeight.w700,
            ),
            const SizedBox(height: 6),
          ],
          if (application.assignedBranch != null) ...[
            _InfoRow(
              icon: Icons.storefront_rounded,
              text: 'Cơ sở: ${application.assignedBranch!.branchName}',
              distanceKm: effectiveDistance,
              textColor: const Color(0xFF0F172A),
              fontWeight: FontWeight.w600,
            ),
            const SizedBox(height: 6),
          ] else if (job?.location != null) ...[
            _InfoRow(
              icon: Icons.location_on_outlined,
              text: job!.location!,
              distanceKm: effectiveDistance,
            ),
            const SizedBox(height: 6),
          ],
          if (application.createdAtText.isNotEmpty)
            _InfoRow(
              icon: Icons.schedule_rounded,
              text: 'Ứng tuyển ${application.createdAtText}',
            ),
          if (application.matchPercentage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFF5F3FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 15,
                    color: Color(0xFF7C3AED),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'AI đánh giá phù hợp ${application.matchPercentage}%',
                    style: const TextStyle(
                      color: Color(0xFF6D28D9),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (application.hasActiveWaitlistOffer) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: FilledButton.icon(
                onPressed: processingAction ? null : onClaimWaitlist,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFD97706),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                icon: const Icon(Icons.bolt_rounded, size: 18),
                label: Text(
                  'Chốt suất dự bị (${application.offerRemainingMinutes}p)',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ] else if (application.status == 'ACCEPTED') ...[
            const SizedBox(height: 12),
            if (application.hasArrived)
              Container(
                width: double.infinity,
                padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      color: Color(0xFF16A34A),
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Đã check-in có mặt tại điểm làm việc.',
                        style: TextStyle(
                          color: Color(0xFF15803D),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Row(
                children: [
                  if (application.needsReconfirm) ...[
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: FilledButton.icon(
                          onPressed: processingAction ? null : onReconfirm,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.thumb_up_alt_rounded, size: 15),
                          label: const Text(
                            'Xác nhận đi làm',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: SizedBox(
                      height: 38,
                      child: FilledButton.icon(
                        onPressed: processingAction ? null : onCheckIn,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        icon: const Icon(Icons.my_location_rounded, size: 15),
                        label: const Text(
                          'Check-in 100m',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Nhấn để xem chi tiết',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade500,
                ),
              ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: openingChat ? null : onChat,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFEFF6FF),
                  foregroundColor: const Color(0xFF2563EB),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: openingChat
                    ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                    : const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                label: const Text(
                  'Nhắn tin',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'APPLIED':
        return const Color(0xFF2563EB);
      case 'REVIEWING':
      case 'SHORTLISTED':
        return const Color(0xFFF59E0B);
      case 'WAITLIST':
        return const Color(0xFFD97706);
      case 'ACCEPTED':
      case 'COMPLETED':
        return const Color(0xFF16A34A);
      case 'REJECTED':
      case 'NO_SHOW':
        return const Color(0xFFDC2626);
      case 'AUTO_RELEASED':
      case 'WITHDRAWN':
      default:
        return const Color(0xFF64748B);
    }
  }
}

class _EmployerAvatar extends StatelessWidget {
  const _EmployerAvatar({
    this.imageUrl,
    this.name,
    this.fallbackIcon = Icons.work_rounded,
    this.size = 46,
  });

  final String? imageUrl;
  final String? name;
  final IconData fallbackIcon;
  final double size;

  String _initials(String? rawName) {
    final cleaned = (rawName ?? '').trim();
    if (cleaned.isEmpty || cleaned.toLowerCase() == 'nhà tuyển dụng') {
      return '';
    }
    final parts = cleaned.split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim() ?? '';
    if (url.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          color: const Color(0xFFF8FAFC),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallback(),
          ),
        ),
      );
    }

    return _fallback();
  }

  Widget _fallback() {
    final initials = _initials(name);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
      ),
      alignment: Alignment.center,
      child: initials.isNotEmpty
          ? Text(
        initials,
        style: TextStyle(
          color: const Color(0xFF1D4ED8),
          fontSize: size * 0.35,
          fontWeight: FontWeight.w800,
        ),
      )
          : Icon(fallbackIcon, color: const Color(0xFF2563EB), size: 22),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.text,
    this.distanceKm,
    this.textColor,
    this.fontWeight,
  });

  final IconData icon;
  final String text;
  final double? distanceKm;
  final Color? textColor;
  final FontWeight? fontWeight;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: distanceKm != null
              ? const Color(0xFF2563EB)
              : (textColor ?? Colors.grey.shade500),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: distanceKm != null ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              color: textColor ?? Colors.grey.shade700,
              fontWeight: fontWeight ?? FontWeight.w500,
            ),
          ),
        ),
        if (distanceKm != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: Text(
              '${distanceKm!.toStringAsFixed(1)} km',
              style: const TextStyle(
                color: Color(0xFF2563EB),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 36,
                color: const Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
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
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEFF6FF),
                foregroundColor: const Color(0xFF2563EB),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'Thử lại',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
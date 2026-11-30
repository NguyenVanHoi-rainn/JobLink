import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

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
  final ApplicationService _applicationService = ApplicationService();
  final JobInvitationService _invitationService = JobInvitationService();
  final ChatService _chatService = ChatService();

  List<JobApplication> _applications = [];
  List<JobInvitationItem> _invitations = [];

  bool _loading = true;
  bool _loadingInvitations = true;
  String? _openingChatApplicationId;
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
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Không thể tải danh sách ứng tuyển';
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
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _invitationError = 'Không thể tải danh sách lời mời';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingInvitations = false;
        });
      }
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
          title: const Text('Từ chối lời mời?'),
          content: Text(
            'Bạn chắc chắn muốn từ chối lời mời làm "${invitation.jobTitle}" từ ${invitation.companyName}?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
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
    } on DioException catch (error) {
      final data = error.response?.data;
      final message = data is Map ? data['message']?.toString() : null;
      _showMessage(message ?? 'Không thể phản hồi lời mời');
    } catch (_) {
      _showMessage('Không thể phản hồi lời mời');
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
    } on DioException catch (error) {
      final data = error.response?.data;
      final message = data is Map ? data['message']?.toString() : null;
      _showMessage(message ?? 'Không thể mở cuộc trò chuyện');
    } catch (_) {
      _showMessage('Không thể mở cuộc trò chuyện');
    } finally {
      if (mounted) setState(() => _openingChatApplicationId = null);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final inviteLabel = _pendingInvitationCount > 0
        ? 'Lời mời ($_pendingInvitationCount)'
        : 'Lời mời';

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text(
              'Hoạt động',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Text(
              'Theo dõi đơn ứng tuyển, lời mời nhận việc và việc đã lưu.',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: SegmentedButton<int>(
              segments: [
                const ButtonSegment(
                  value: 0,
                  label: Text('Ứng tuyển'),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text(inviteLabel),
                ),
                const ButtonSegment(
                  value: 2,
                  label: Text('Đã lưu'),
                ),
              ],
              selected: {_selectedTabIndex},
              showSelectedIcon: false,
              onSelectionChanged: (selection) {
                setState(() => _selectedTabIndex = selection.first);
              },
            ),
          ),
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
    );
  }

  Widget _buildApplicationsTab() {
    return RefreshIndicator(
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
                  title: 'Chưa có hoạt động',
                  subtitle: 'Các công việc bạn ứng tuyển sẽ xuất hiện tại đây.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 28),
                sliver: SliverList.separated(
                  itemCount: _applications.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => WorkerApplicationDetailScreen(
                              applicationId: _applications[index].id,
                            ),
                          ),
                        );

                        if (mounted) {
                          _loadApplications();
                        }
                      },
                      child: _ApplicationCard(
                        application: _applications[index],
                        onChat: () => _openChat(_applications[index].id),
                        openingChat:
                        _openingChatApplicationId == _applications[index].id,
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
                  title: 'Chưa có lời mời nhận việc',
                  subtitle:
                  'Khi nhà tuyển dụng gửi lời mời trực tiếp cho bạn, thông tin sẽ hiển thị tại đây.',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 28),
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
      'EXPIRED' => ('Hết hạn', Colors.grey),
      _ => ('Mới nhận', const Color(0xFF2563EB)),
    };

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: invitation.isPending
              ? const Color(0xFFBFDBFE)
              : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.mark_email_unread_outlined,
                  color: Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invitation.jobTitle,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invitation.companyName,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(9),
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
          const SizedBox(height: 14),
          if (invitation.location.isNotEmpty) ...[
            _InfoRow(
              icon: Icons.location_on_outlined,
              text: invitation.location,
            ),
            const SizedBox(height: 6),
          ],
          _InfoRow(
            icon: Icons.payments_outlined,
            text: invitation.salaryText,
          ),
          if (invitation.message != null &&
              invitation.message!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '"${invitation.message!.trim()}"',
                style: TextStyle(
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
          ],
          if (invitation.isPending) ...[
            const SizedBox(height: 14),
            if (responding)
              const Center(child: CircularProgressIndicator())
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: onDecline,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFDC2626),
                        side: const BorderSide(color: Color(0xFFFECACA)),
                      ),
                      child: const Text('Từ chối'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: onAccept,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF16A34A),
                      ),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Đồng ý & Nhắn tin'),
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
  });

  final JobApplication application;
  final VoidCallback onChat;
  final bool openingChat;

  @override
  Widget build(BuildContext context) {
    final job = application.job;

    final statusColor = _statusColor(application.status);

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 49,
                height: 49,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.work_rounded, color: Color(0xFF2563EB)),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job?.title ?? 'Công việc',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    const SizedBox(height: 5),

                    Text(
                      job?.employerName ?? 'Nhà tuyển dụng',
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
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(9),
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

          const SizedBox(height: 16),

          if (job?.location != null) ...[
            _InfoRow(
              icon: Icons.location_on_outlined,
              text: job!.location!,
              distanceKm: job.distanceKm,
            ),
            const SizedBox(height: 6),
          ],

          if (job != null)
            _InfoRow(icon: Icons.payments_outlined, text: job.salaryText),

          if (application.createdAtText.isNotEmpty) ...[
            const SizedBox(height: 6),
            _InfoRow(
              icon: Icons.schedule_rounded,
              text: 'Ứng tuyển ${application.createdAtText}',
            ),
          ],

          if (application.matchPercentage != null) ...[
            const SizedBox(height: 14),

            Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 17,
                  color: Color(0xFF7C3AED),
                ),
                const SizedBox(width: 6),
                Text(
                  'AI đánh giá độ phù hợp: '
                      '${application.matchPercentage}%',
                  style: const TextStyle(
                    color: Color(0xFF7C3AED),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],

          if (application.status == 'ACCEPTED') ...[
            const SizedBox(height: 15),

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF16A34A),
                    size: 19,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bạn đã được nhà tuyển dụng chấp nhận.',
                      style: TextStyle(
                        color: Color(0xFF15803D),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: openingChat ? null : onChat,
              icon: openingChat
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.chat_bubble_outline_rounded, size: 18),
              label: const Text('Nhắn tin'),
            ),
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
        return const Color(0xFFF59E0B);

      case 'ACCEPTED':
        return const Color(0xFF16A34A);

      case 'REJECTED':
        return const Color(0xFFDC2626);

      case 'WITHDRAWN':
        return Colors.grey;

      default:
        return Colors.grey;
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.text,
    this.distanceKm,
  });

  final IconData icon;
  final String text;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: distanceKm != null
              ? const Color(0xFF2563EB)
              : Colors.grey.shade500,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: distanceKm != null ? 1 : 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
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
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.work_history_outlined,
                size: 40,
                color: Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, height: 1.5),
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
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 45,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }
}
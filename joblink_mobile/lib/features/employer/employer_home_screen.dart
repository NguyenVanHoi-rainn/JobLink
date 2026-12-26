import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/employer_job_service.dart';
import '../../services/notification_service.dart';
import '../../services/push_notification_service.dart';
import '../auth/login_screen.dart';
import 'employer_create_job_screen.dart';
import 'employer_job_applications_screen.dart';
import 'employer_job_detail_screen.dart';
import 'employer_messages_screen.dart';
import 'employer_notifications_screen.dart';
import 'employer_profile_screen.dart';

class EmployerHomeScreen extends StatefulWidget {
  const EmployerHomeScreen({super.key});

  @override
  State<EmployerHomeScreen> createState() => _EmployerHomeScreenState();
}

class _EmployerHomeScreenState extends State<EmployerHomeScreen>
    with WidgetsBindingObserver {
  static const Color _background = Color(0xFFF5F7FB);

  final EmployerJobService _jobService = EmployerJobService();
  final ChatService _chatService = ChatService();
  final NotificationService _notificationService = NotificationService();

  final Set<String> _processingJobIds = <String>{};

  int _selectedIndex = 0;
  String _jobsFilterStatus = 'ALL';

  int _unreadMessages = 0;
  int _unreadNotifications = 0;

  List<Map<String, dynamic>> _jobs = [];

  bool _loadingJobs = true;
  String? _jobsError;

  StreamSubscription<void>? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _loadJobs();
    _loadUnreadMessages();
    _loadUnreadNotifications();

    _notificationSubscription =
        PushNotificationService.instance.onNotificationReceived.listen((_) {
          _loadUnreadNotifications();
          _loadUnreadMessages();
          if (_selectedIndex == 0 || _selectedIndex == 1) {
            _loadJobs();
          }
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadUnreadMessages();
      _loadUnreadNotifications();
      if (_selectedIndex == 0 || _selectedIndex == 1) {
        _loadJobs();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSubscription?.cancel();
    super.dispose();
  }

  // =====================================================
  // JOBS
  // =====================================================

  Future<void> _loadJobs() async {
    if (mounted) {
      setState(() {
        _loadingJobs = true;
        _jobsError = null;
      });
    }

    try {
      final jobs = await _jobService.getMyJobs();
      if (!mounted) return;

      setState(() {
        _jobs = jobs;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _jobsError = 'Không thể tải tin tuyển dụng';
      });
      debugPrint('Load employer jobs failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _loadingJobs = false;
        });
      }
    }
  }

  // =====================================================
  // MESSAGE BADGE
  // =====================================================

  Future<void> _loadUnreadMessages() async {
    try {
      final count = await _chatService.getTotalUnreadCount();
      if (!mounted) return;

      setState(() {
        _unreadMessages = count;
      });
    } catch (error) {
      debugPrint('Không thể tải số tin nhắn chưa đọc: $error');
    }
  }

  void _updateUnreadMessages(int count) {
    if (!mounted) return;

    setState(() {
      _unreadMessages = count;
    });
  }

  // =====================================================
  // NOTIFICATION BADGE
  // =====================================================

  Future<void> _loadUnreadNotifications() async {
    try {
      final count = await _notificationService.getUnreadCount();
      if (!mounted) return;

      setState(() {
        _unreadNotifications = count;
      });
    } catch (error) {
      debugPrint('Không thể tải số thông báo Employer: $error');
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const EmployerNotificationsScreen()),
    );

    if (!mounted) return;
    await _loadUnreadNotifications();
  }

  // =====================================================
  // LOGOUT
  // =====================================================

  Future<void> _logout() async {
    await AuthService().logout();
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
    );
  }

  // =====================================================
  // CREATE JOB
  // =====================================================

  Future<void> _openCreateJob({Map<String, dynamic>? templateJob}) async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EmployerCreateJobScreen(initialJob: templateJob),
      ),
    );

    if (created == true && mounted) {
      await _loadJobs();
      if (!mounted) return;
      setState(() {
        _jobsFilterStatus = 'ALL';
        _selectedIndex = 1;
      });
    }
  }

  // =====================================================
  // JOB DETAIL
  // =====================================================

  Future<void> _openJobDetail(Map<String, dynamic> job) async {
    final id = job['id']?.toString();
    if (id == null || id.isEmpty) return;

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => EmployerJobDetailScreen(jobId: id)),
    );

    if (!mounted) return;
    await _loadJobs();
  }

  // =====================================================
  // APPLICATIONS
  // =====================================================

  Future<void> _openApplications(Map<String, dynamic> job) async {
    final id = job['id']?.toString();
    if (id == null || id.isEmpty) return;

    final title = job['title']?.toString() ?? 'Tin tuyển dụng';

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            EmployerJobApplicationsScreen(jobId: id, jobTitle: title),
      ),
    );

    if (!mounted) return;
    await _loadJobs();
    await _loadUnreadNotifications();
  }

  // =====================================================
  // PUBLISH / CLOSE / REPUBLISH
  // =====================================================

  Future<void> _runJobAction(Map<String, dynamic> job) async {
    final id = job['id']?.toString();
    final status = job['status']?.toString();

    if (id == null ||
        id.isEmpty ||
        status == null ||
        _processingJobIds.contains(id)) {
      return;
    }

    setState(() => _processingJobIds.add(id));

    try {
      if (status == 'DRAFT') {
        await _jobService.publishJob(id);
        _showMessage('Đăng tin thành công');
      } else if (status == 'PUBLISHED') {
        await _jobService.closeJob(id);
        _showMessage('Đã đóng tin tuyển dụng');
      } else if (status == 'CLOSED') {
        await _jobService.republishJob(id);
        _showMessage('Đăng lại tin thành công');
      }

      await _loadJobs();
    } on DioException catch (error) {
      _showMessage(_dioMessage(error) ?? 'Không thể cập nhật tin tuyển dụng');
    } catch (error) {
      debugPrint('Job action failed: $error');
      _showMessage('Không thể cập nhật tin tuyển dụng');
    } finally {
      if (mounted) {
        setState(() => _processingJobIds.remove(id));
      }
    }
  }

  // =====================================================
  // ERROR
  // =====================================================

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

  // =====================================================
  // BOTTOM NAVIGATION
  // =====================================================

  void _onNavigationSelected(int index) {
    if (index == 2) {
      _openCreateJob();
      return;
    }

    setState(() {
      _selectedIndex = index;
    });

    if (index == 0 || index == 1) {
      _loadJobs();
    }

    if (index == 3) {
      _loadUnreadMessages();
    }

    if (index == 4) {
      _loadUnreadNotifications();
    }
  }

  void _openJobsTabWithStatus(String status) {
    setState(() {
      _jobsFilterStatus = status;
      _selectedIndex = 1;
    });
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final pageIndex = switch (_selectedIndex) {
      0 => 0,
      1 => 1,
      3 => 2,
      4 => 3,
      _ => 0,
    };

    final pages = <Widget>[
      _EmployerDashboard(
        jobs: _jobs,
        loading: _loadingJobs,
        error: _jobsError,
        unreadNotifications: _unreadNotifications,
        onOpenNotifications: _openNotifications,
        onRefresh: _loadJobs,
        onViewPublished: () => _openJobsTabWithStatus('PUBLISHED'),
        onViewDrafts: () => _openJobsTabWithStatus('DRAFT'),
        onViewClosed: () => _openJobsTabWithStatus('CLOSED'),
        onViewAllJobs: () => _openJobsTabWithStatus('ALL'),
        onOpenDetail: _openJobDetail,
        onViewApplicants: _openApplications,
      ),
      _EmployerJobsTab(
        jobs: _jobs,
        loading: _loadingJobs,
        error: _jobsError,
        selectedStatus: _jobsFilterStatus,
        unreadNotifications: _unreadNotifications,
        onOpenNotifications: _openNotifications,
        onStatusChanged: (status) {
          setState(() => _jobsFilterStatus = status);
        },
        onRefresh: _loadJobs,
        onOpenDetail: _openJobDetail,
        onViewApplicants: _openApplications,
        onJobAction: _runJobAction,
        onDuplicateJob: (job) => _openCreateJob(templateJob: job),
      ),
      EmployerMessagesScreen(onUnreadChanged: _updateUnreadMessages),
      SafeArea(
        bottom: false,
        child: _EmployerProfileTab(onLogout: _logout),
      ),
    ];

    return Scaffold(
      backgroundColor: _background,
      body: IndexedStack(index: pageIndex, children: pages),
      bottomNavigationBar: _EmployerBottomBar(
        selectedIndex: _selectedIndex,
        unreadMessages: _unreadMessages,
        onSelected: _onNavigationSelected,
      ),
    );
  }
}

// =========================================================
// CUSTOM BOTTOM NAVIGATION BAR
// =========================================================

class _EmployerBottomBar extends StatelessWidget {
  const _EmployerBottomBar({
    required this.selectedIndex,
    required this.unreadMessages,
    required this.onSelected,
  });

  final int selectedIndex;
  final int unreadMessages;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE8EDF5))),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: 'Tổng quan',
                  selected: selectedIndex == 0,
                  onTap: () => onSelected(0),
                ),
              ),
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.work_outline_rounded,
                  selectedIcon: Icons.work_rounded,
                  label: 'Tin đăng',
                  selected: selectedIndex == 1,
                  onTap: () => onSelected(1),
                ),
              ),
              Expanded(
                child: Center(
                  child: Tooltip(
                    message: 'Đăng tin',
                    child: Material(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(15),
                      elevation: 2,
                      shadowColor:
                      const Color(0xFF2563EB).withValues(alpha: 0.35),
                      child: InkWell(
                        onTap: () => onSelected(2),
                        borderRadius: BorderRadius.circular(15),
                        child: const SizedBox(
                          width: 46,
                          height: 44,
                          child: Icon(
                            Icons.add_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: _BottomNavItem(
                  label: 'Tin nhắn',
                  selected: selectedIndex == 3,
                  onTap: () => onSelected(3),
                  customIcon: _MessageNavIcon(
                    count: unreadMessages,
                    selected: selectedIndex == 3,
                  ),
                ),
              ),
              Expanded(
                child: _BottomNavItem(
                  icon: Icons.person_outline_rounded,
                  selectedIcon: Icons.person_rounded,
                  label: 'Hồ sơ',
                  selected: selectedIndex == 4,
                  onTap: () => onSelected(4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  const _BottomNavItem({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.selectedIcon,
    this.customIcon,
  });

  final IconData? icon;
  final IconData? selectedIcon;
  final Widget? customIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const activeColor = Color(0xFF2563EB);
    const inactiveColor = Color(0xFF64748B);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          customIcon ??
              Icon(
                selected ? selectedIcon : icon,
                size: 23,
                color: selected ? activeColor : inactiveColor,
              ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? activeColor : inactiveColor,
            ),
          ),
        ],
      ),
    );
  }
}

// =========================================================
// EMPLOYER DASHBOARD (MINIMAL & CLEAN)
// =========================================================

class _EmployerDashboard extends StatefulWidget {
  const _EmployerDashboard({
    required this.jobs,
    required this.loading,
    required this.error,
    required this.unreadNotifications,
    required this.onOpenNotifications,
    required this.onRefresh,
    required this.onViewPublished,
    required this.onViewDrafts,
    required this.onViewClosed,
    required this.onViewAllJobs,
    required this.onOpenDetail,
    required this.onViewApplicants,
  });

  final List<Map<String, dynamic>> jobs;
  final bool loading;
  final String? error;
  final int unreadNotifications;
  final VoidCallback onOpenNotifications;
  final Future<void> Function() onRefresh;
  final VoidCallback onViewPublished;
  final VoidCallback onViewDrafts;
  final VoidCallback onViewClosed;
  final VoidCallback onViewAllJobs;
  final Future<void> Function(Map<String, dynamic> job) onOpenDetail;
  final Future<void> Function(Map<String, dynamic> job) onViewApplicants;

  @override
  State<_EmployerDashboard> createState() => _EmployerDashboardState();
}

class _EmployerDashboardState extends State<_EmployerDashboard> {
  int _selectedChartIndex = 0;
  bool _showStatusChart = false;

  int _applicantCountOf(Map<String, dynamic> job) {
    final count = _asMap(job['_count']);
    return int.tryParse(count?['applications']?.toString() ?? '0') ?? 0;
  }

  @override
  Widget build(BuildContext context) {
    final jobs = widget.jobs;
    final isInitialLoading = widget.loading && jobs.isEmpty;

    final published =
        jobs.where((job) => job['status']?.toString() == 'PUBLISHED').length;
    final draft =
        jobs.where((job) => job['status']?.toString() == 'DRAFT').length;
    final closed =
        jobs.where((job) => job['status']?.toString() == 'CLOSED').length;
    final full =
        jobs.where((job) => job['status']?.toString() == 'FULL').length;

    final applicants = jobs.fold<int>(
      0,
          (sum, job) => sum + _applicantCountOf(job),
    );

    Map<String, dynamic>? topApplicantJob;
    int topCount = 0;
    for (final job in jobs) {
      final c = _applicantCountOf(job);
      if (c > topCount) {
        topCount = c;
        topApplicantJob = job;
      }
    }

    final chartJobs = jobs.take(6).toList();
    final safeSelectedIdx = chartJobs.isEmpty
        ? 0
        : _selectedChartIndex.clamp(0, chartJobs.length - 1);

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            // Header tối giản
            Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'JOBLINK',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.1,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      SizedBox(height: 1),
                      Text(
                        'Tổng quan',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                _EmployerNotificationButton(
                  count: widget.unreadNotifications,
                  onPressed: widget.onOpenNotifications,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Hero Summary Card: Ứng viên + Tổng tin / Đang đăng · Nháp · Đã đóng
            _EmployerHeroCard(
              applicantsText: isInitialLoading ? '—' : '$applicants',
              totalText: isInitialLoading ? '—' : '${jobs.length}',
              publishedText: isInitialLoading ? '—' : '$published',
              draftText: isInitialLoading ? '—' : '$draft',
              closedText: isInitialLoading ? '—' : '$closed',
              onTapApplicants: topApplicantJob != null && topCount > 0
                  ? () => widget.onViewApplicants(topApplicantJob!)
                  : widget.onViewAllJobs,
              onViewAllJobs: widget.onViewAllJobs,
              onViewPublished: widget.onViewPublished,
              onViewDrafts: widget.onViewDrafts,
              onViewClosed: widget.onViewClosed,
            ),

            // Biểu đồ gọn
            if (!widget.loading && widget.error == null && jobs.isNotEmpty) ...[
              const SizedBox(height: 16),
              _EmployerAnalyticsChartCard(
                chartJobs: chartJobs,
                selectedIndex: safeSelectedIdx,
                showStatusChart: _showStatusChart,
                publishedCount: published,
                fullCount: full,
                draftCount: draft,
                closedCount: closed,
                applicantCountOf: _applicantCountOf,
                onToggleMode: (statusMode) {
                  setState(() => _showStatusChart = statusMode);
                },
                onSelectBar: (idx) {
                  setState(() => _selectedChartIndex = idx);
                },
                onOpenJobApplicants: widget.onViewApplicants,
              ),
            ],

            const SizedBox(height: 20),

            // Danh sách gần đây
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Gần đây',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                if (jobs.isNotEmpty)
                  InkWell(
                    onTap: widget.onViewAllJobs,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Tất cả',
                            style: TextStyle(
                              color: Color(0xFF2563EB),
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 17,
                            color: Color(0xFF2563EB),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 10),

            if (isInitialLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (widget.error != null)
              _SimpleMessage(
                icon: Icons.cloud_off_rounded,
                title: widget.error!,
              )
            else if (jobs.isEmpty)
                const _SimpleMessage(
                  icon: Icons.work_outline_rounded,
                  title: 'Chưa có tin tuyển dụng',
                  subtitle: 'Nhấn nút + bên dưới để đăng tin.',
                )
              else
                ...jobs.take(3).map((job) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _RecentJobCompactCard(
                      job: job,
                      onOpenDetail: () => widget.onOpenDetail(job),
                      onViewApplicants: () => widget.onViewApplicants(job),
                    ),
                  );
                }),
          ],
        ),
      ),
    );
  }
}

class _EmployerHeroCard extends StatelessWidget {
  const _EmployerHeroCard({
    required this.applicantsText,
    required this.totalText,
    required this.publishedText,
    required this.draftText,
    required this.closedText,
    required this.onTapApplicants,
    required this.onViewAllJobs,
    required this.onViewPublished,
    required this.onViewDrafts,
    required this.onViewClosed,
  });

  final String applicantsText;
  final String totalText;
  final String publishedText;
  final String draftText;
  final String closedText;
  final VoidCallback onTapApplicants;
  final VoidCallback onViewAllJobs;
  final VoidCallback onViewPublished;
  final VoidCallback onViewDrafts;
  final VoidCallback onViewClosed;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2563EB), Color(0xFF1E3A8A)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1D4ED8).withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          type: MaterialType.transparency,
          child: Stack(
            children: [
              Positioned(
                right: -34,
                top: -40,
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: onTapApplicants,
                            borderRadius: BorderRadius.circular(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Ứng viên',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.80),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  applicantsText,
                                  style: const TextStyle(
                                    fontSize: 34,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1.05,
                                    letterSpacing: -0.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        InkWell(
                          onTap: onViewAllJobs,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.18),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Tổng tin',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white.withValues(alpha: 0.82),
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      totalText,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        height: 1.1,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 17,
                                      color:
                                      Colors.white.withValues(alpha: 0.85),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _HeroStatItem(
                            value: publishedText,
                            label: 'Đang đăng',
                            onTap: onViewPublished,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 28,
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                        Expanded(
                          child: _HeroStatItem(
                            value: draftText,
                            label: 'Nháp',
                            onTap: onViewDrafts,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 28,
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                        Expanded(
                          child: _HeroStatItem(
                            value: closedText,
                            label: 'Đã đóng',
                            onTap: onViewClosed,
                          ),
                        ),
                      ],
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

class _HeroStatItem extends StatelessWidget {
  const _HeroStatItem({
    required this.value,
    required this.label,
    required this.onTap,
  });

  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(
          children: [
            Text(
              value,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: 0.78),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmployerAnalyticsChartCard extends StatelessWidget {
  const _EmployerAnalyticsChartCard({
    required this.chartJobs,
    required this.selectedIndex,
    required this.showStatusChart,
    required this.publishedCount,
    required this.fullCount,
    required this.draftCount,
    required this.closedCount,
    required this.applicantCountOf,
    required this.onToggleMode,
    required this.onSelectBar,
    required this.onOpenJobApplicants,
  });

  final List<Map<String, dynamic>> chartJobs;
  final int selectedIndex;
  final bool showStatusChart;
  final int publishedCount;
  final int fullCount;
  final int draftCount;
  final int closedCount;
  final int Function(Map<String, dynamic> job) applicantCountOf;
  final ValueChanged<bool> onToggleMode;
  final ValueChanged<int> onSelectBar;
  final Future<void> Function(Map<String, dynamic> job) onOpenJobApplicants;

  @override
  Widget build(BuildContext context) {
    final selectedJob = chartJobs.isNotEmpty ? chartJobs[selectedIndex] : null;
    final selectedApplicants =
    selectedJob != null ? applicantCountOf(selectedJob) : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Thống kê',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ChartModeChip(
                      label: 'Ứng viên',
                      selected: !showStatusChart,
                      onTap: () => onToggleMode(false),
                    ),
                    _ChartModeChip(
                      label: 'Tỉ lệ',
                      selected: showStatusChart,
                      onTap: () => onToggleMode(true),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!showStatusChart) ...[
            _buildApplicantBarChart(),
            if (selectedJob != null) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: () => onOpenJobApplicants(selectedJob),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F7FB),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '#${selectedIndex + 1}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          selectedJob['title']?.toString() ?? 'Tin đăng',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$selectedApplicants',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: Color(0xFF2563EB),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ] else
            _buildStatusDistributionChart(),
        ],
      ),
    );
  }

  Widget _buildApplicantBarChart() {
    final counts = chartJobs.map(applicantCountOf).toList();
    final maxCount = counts.fold<int>(1, (m, c) => c > m ? c : m);

    return SizedBox(
      height: 126,
      child: Row(
        children: List.generate(chartJobs.length, (index) {
          final count = counts[index];
          final isSelected = index == selectedIndex;
          final ratio = count == 0 ? 0.08 : (count / maxCount).clamp(0.16, 1.0);

          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelectBar(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Column(
                  children: [
                    Text(
                      '$count',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                        isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected
                            ? const Color(0xFF2563EB)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final barHeight = constraints.maxHeight * ratio;
                          return Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              Container(
                                width: 22,
                                height: constraints.maxHeight,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                width: 22,
                                height: barHeight,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF2563EB)
                                      : const Color(0xFFBFDBFE),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '#${index + 1}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight:
                        isSelected ? FontWeight.w800 : FontWeight.w600,
                        color: isSelected
                            ? const Color(0xFF0F172A)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStatusDistributionChart() {
    final items = <(String, int, Color)>[
      ('Đang đăng', publishedCount, const Color(0xFF16A34A)),
      if (fullCount > 0) ('Đủ suất', fullCount, const Color(0xFF0284C7)),
      ('Nháp', draftCount, const Color(0xFFD97706)),
      ('Đã đóng', closedCount, const Color(0xFF64748B)),
    ];

    final sum = items.fold<int>(0, (acc, item) => acc + item.$2);
    final safeTotal = sum == 0 ? 1 : sum;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 12,
            child: sum == 0
                ? Container(color: const Color(0xFFE2E8F0))
                : Row(
              children: items.map((item) {
                if (item.$2 <= 0) return const SizedBox.shrink();
                return Expanded(
                  flex: item.$2,
                  child: Container(color: item.$3),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: items.map((item) {
            final pct = sum == 0 ? 0 : ((item.$2 / safeTotal) * 100).round();
            return Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: item.$3,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          item.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '${item.$2} ',
                          style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        TextSpan(
                          text: '$pct%',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _ChartModeChip extends StatelessWidget {
  const _ChartModeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          boxShadow: selected
              ? const [
            BoxShadow(
              color: Color(0x0F0F172A),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? const Color(0xFF0F172A) : const Color(0xFF64748B),
          ),
        ),
      ),
    );
  }
}

class _RecentJobCompactCard extends StatelessWidget {
  const _RecentJobCompactCard({
    required this.job,
    required this.onOpenDetail,
    required this.onViewApplicants,
  });

  final Map<String, dynamic> job;
  final VoidCallback onOpenDetail;
  final VoidCallback onViewApplicants;

  @override
  Widget build(BuildContext context) {
    final title = job['title']?.toString() ?? 'Tin tuyển dụng';
    final status = job['status']?.toString() ?? 'DRAFT';
    final statusData = _jobStatus(status);
    final metrics = _extractJobMetrics(job);

    final salaryNum = num.tryParse(job['salary']?.toString() ?? '');
    final salaryUnit = _salaryUnitLabel(job['salaryType']?.toString());
    final salaryText = (salaryNum != null && salaryNum > 0)
        ? '${_formatMoney(salaryNum)}đ$salaryUnit'
        : 'Thỏa thuận';

    final hasApplicants = metrics.applicantCount > 0;

    final (leadingIcon, leadingFg, leadingBg) = switch (status) {
      'CLOSED' => (
      Icons.lock_outline_rounded,
      const Color(0xFF64748B),
      const Color(0xFFF1F5F9),
      ),
      'HIDDEN' => (
      Icons.visibility_off_outlined,
      const Color(0xFFDC2626),
      const Color(0xFFFEE2E2),
      ),
      'DRAFT' => (
      Icons.edit_note_rounded,
      const Color(0xFFD97706),
      const Color(0xFFFEF3C7),
      ),
      'FULL' => (
      Icons.how_to_reg_rounded,
      const Color(0xFF0284C7),
      const Color(0xFFE0F2FE),
      ),
      _ => metrics.isInstantBook
          ? (
      Icons.bolt_rounded,
      const Color(0xFF16A34A),
      const Color(0xFFECFDF5),
      )
          : (
      Icons.work_outline_rounded,
      const Color(0xFF2563EB),
      const Color(0xFFEFF6FF),
      ),
    };

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onOpenDetail,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE8EDF5)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: leadingBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  leadingIcon,
                  size: 21,
                  color: leadingFg,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            salaryText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF059669),
                            ),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            '·',
                            style: TextStyle(color: Color(0xFFCBD5E1)),
                          ),
                        ),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: statusData.$2,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          statusData.$1,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: statusData.$2,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Material(
                color: hasApplicants
                    ? const Color(0xFFEFF6FF)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: onViewApplicants,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.people_outline_rounded,
                          size: 15,
                          color: hasApplicants
                              ? const Color(0xFF2563EB)
                              : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${metrics.applicantCount}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: hasApplicants
                                ? const Color(0xFF2563EB)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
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

// =========================================================
// JOBS TAB
// =========================================================

class _EmployerJobsTab extends StatelessWidget {
  const _EmployerJobsTab({
    required this.jobs,
    required this.loading,
    required this.error,
    required this.selectedStatus,
    required this.unreadNotifications,
    required this.onOpenNotifications,
    required this.onStatusChanged,
    required this.onRefresh,
    required this.onOpenDetail,
    required this.onViewApplicants,
    required this.onJobAction,
    this.onDuplicateJob,
  });

  final List<Map<String, dynamic>> jobs;
  final bool loading;
  final String? error;
  final String selectedStatus;
  final int unreadNotifications;
  final VoidCallback onOpenNotifications;
  final ValueChanged<String> onStatusChanged;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Map<String, dynamic> job) onOpenDetail;
  final Future<void> Function(Map<String, dynamic> job) onViewApplicants;
  final Future<void> Function(Map<String, dynamic> job) onJobAction;
  final void Function(Map<String, dynamic> job)? onDuplicateJob;

  @override
  Widget build(BuildContext context) {
    final filteredJobs = selectedStatus == 'ALL'
        ? jobs
        : jobs
        .where((j) => j['status']?.toString() == selectedStatus)
        .toList();

    final fullCount =
        jobs.where((j) => j['status']?.toString() == 'FULL').length;

    final filters = [
      ('ALL', 'Tất cả', jobs.length),
      (
      'PUBLISHED',
      'Đang đăng',
      jobs.where((j) => j['status']?.toString() == 'PUBLISHED').length,
      ),
      if (fullCount > 0) ('FULL', 'Đủ suất', fullCount),
      (
      'DRAFT',
      'Nháp',
      jobs.where((j) => j['status']?.toString() == 'DRAFT').length,
      ),
      (
      'CLOSED',
      'Đã đóng',
      jobs.where((j) => j['status']?.toString() == 'CLOSED').length,
      ),
    ];

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Tin đăng',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                _EmployerNotificationButton(
                  count: unreadNotifications,
                  onPressed: onOpenNotifications,
                ),
              ],
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: filters.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = filters[index];
                return _StatusFilterChip(
                  label: item.$2,
                  count: item.$3,
                  selected: selectedStatus == item.$1,
                  onTap: () => onStatusChanged(item.$1),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 28),
                children: [
                  if (loading && jobs.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(40),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (error != null)
                    _SimpleMessage(
                      icon: Icons.cloud_off_rounded,
                      title: error!,
                    )
                  else if (filteredJobs.isEmpty)
                      _SimpleMessage(
                        icon: Icons.work_outline_rounded,
                        title: jobs.isEmpty
                            ? 'Chưa có tin tuyển dụng'
                            : 'Không có tin phù hợp',
                        subtitle: jobs.isEmpty
                            ? 'Nhấn nút + bên dưới để tạo tin mới.'
                            : null,
                      )
                    else
                      ...filteredJobs.map((job) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _EmployerJobCard(
                            job: job,
                            onOpenDetail: () => onOpenDetail(job),
                            onViewApplicants: () => onViewApplicants(job),
                            onJobAction: () => onJobAction(job),
                            onDuplicate: onDuplicateJob != null
                                ? () => onDuplicateJob!(job)
                                : null,
                          ),
                        );
                      }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusFilterChip extends StatelessWidget {
  const _StatusFilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? const Color(0xFF0F172A) : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? const Color(0xFF0F172A)
                  : const Color(0xFFE8EDF5),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : const Color(0xFF475569),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : const Color(0xFF64748B),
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

class _EmployerJobCard extends StatelessWidget {
  const _EmployerJobCard({
    required this.job,
    required this.onOpenDetail,
    required this.onViewApplicants,
    this.onJobAction,
    this.onDuplicate,
  });

  final Map<String, dynamic> job;
  final VoidCallback onOpenDetail;
  final VoidCallback onViewApplicants;
  final VoidCallback? onJobAction;
  final VoidCallback? onDuplicate;

  @override
  Widget build(BuildContext context) {
    final title = job['title']?.toString() ?? 'Tin tuyển dụng';
    final status = job['status']?.toString() ?? 'DRAFT';
    final category = _asMap(job['category']);
    final categoryName = category?['name']?.toString().trim() ?? '';
    final metrics = _extractJobMetrics(job);

    final location = job['location']?.toString().trim() ?? '';
    final salaryNum = num.tryParse(job['salary']?.toString() ?? '');
    final salaryUnit = _salaryUnitLabel(job['salaryType']?.toString());
    final salaryText = (salaryNum != null && salaryNum > 0)
        ? '${_formatMoney(salaryNum)}đ$salaryUnit'
        : 'Thỏa thuận';

    final shiftSummary = _buildShiftSummary(job);
    final statusData = _jobStatus(status);

    final showCategoryBadge = categoryName.isNotEmpty &&
        categoryName.toLowerCase() != title.toLowerCase();

    final hasFeatureChips = metrics.isInstantBook ||
        metrics.headcount > 1 ||
        metrics.acceptedCount > 0 ||
        metrics.waitlistCount > 0 ||
        metrics.shiftCount > 0 ||
        metrics.branchCount > 0;

    final menuItems = <PopupMenuEntry<String>>[
      if (onJobAction != null &&
          (status == 'DRAFT' || status == 'PUBLISHED' || status == 'CLOSED'))
        PopupMenuItem(
          value: 'STATUS',
          child: Row(
            children: [
              Icon(
                status == 'PUBLISHED'
                    ? Icons.lock_outline_rounded
                    : Icons.publish_rounded,
                size: 18,
                color: const Color(0xFF334155),
              ),
              const SizedBox(width: 8),
              Text(
                status == 'DRAFT'
                    ? 'Đăng tin'
                    : status == 'PUBLISHED'
                    ? 'Đóng tin'
                    : 'Đăng lại',
              ),
            ],
          ),
        ),
      if (onDuplicate != null)
        const PopupMenuItem(
          value: 'DUPLICATE',
          child: Row(
            children: [
              Icon(Icons.copy_rounded, size: 18, color: Color(0xFF334155)),
              SizedBox(width: 8),
              Text('Nhân bản'),
            ],
          ),
        ),
    ];

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onOpenDetail,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE8EDF5)),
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
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Text(
                              salaryText,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF059669),
                              ),
                            ),
                            if (showCategoryBadge) ...[
                              const Text(
                                ' · ',
                                style: TextStyle(color: Color(0xFFCBD5E1)),
                              ),
                              Flexible(
                                child: Text(
                                  categoryName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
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
                      if (menuItems.isNotEmpty)
                        SizedBox(
                          width: 28,
                          height: 28,
                          child: PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            icon: const Icon(
                              Icons.more_vert_rounded,
                              size: 19,
                              color: Color(0xFF64748B),
                            ),
                            onSelected: (value) {
                              if (value == 'STATUS') onJobAction?.call();
                              if (value == 'DUPLICATE') onDuplicate?.call();
                            },
                            itemBuilder: (_) => menuItems,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (hasFeatureChips) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (metrics.isInstantBook)
                      const _JobTagPill(
                        icon: Icons.bolt_rounded,
                        label: 'Instant',
                        bgColor: Color(0xFFECFDF5),
                        fgColor: Color(0xFF15803D),
                      ),
                    if (metrics.headcount > 1 || metrics.acceptedCount > 0)
                      _JobTagPill(
                        icon: Icons.how_to_reg_rounded,
                        label:
                        '${metrics.acceptedCount}/${metrics.headcount} suất',
                        bgColor: const Color(0xFFEFF6FF),
                        fgColor: const Color(0xFF1D4ED8),
                      ),
                    if (metrics.waitlistCount > 0)
                      _JobTagPill(
                        icon: Icons.hourglass_top_rounded,
                        label: 'Chờ ${metrics.waitlistCount}',
                        bgColor: const Color(0xFFFAF5FF),
                        fgColor: const Color(0xFF7E22CE),
                      ),
                    if (metrics.shiftCount > 0)
                      _JobTagPill(
                        icon: Icons.access_time_rounded,
                        label: '${metrics.shiftCount} ca',
                        bgColor: const Color(0xFFF1F5F9),
                        fgColor: const Color(0xFF334155),
                      ),
                    if (metrics.branchCount > 0)
                      _JobTagPill(
                        icon: Icons.storefront_rounded,
                        label: '${metrics.branchCount} cơ sở',
                        bgColor: const Color(0xFFF1F5F9),
                        fgColor: const Color(0xFF334155),
                      ),
                  ],
                ),
              ],
              if (shiftSummary.isNotEmpty || location.isNotEmpty) ...[
                const SizedBox(height: 10),
                if (shiftSummary.isNotEmpty)
                  _MetaIconLine(
                    icon: Icons.schedule_rounded,
                    text: shiftSummary,
                  ),
                if (location.isNotEmpty) ...[
                  if (shiftSummary.isNotEmpty) const SizedBox(height: 4),
                  _MetaIconLine(
                    icon: Icons.location_on_outlined,
                    text: location,
                  ),
                ],
              ],
              const Padding(
                padding: EdgeInsets.only(top: 10, bottom: 10, right: 4),
                child: Divider(height: 1, color: Color(0xFFF1F5F9)),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.people_outline_rounded,
                      size: 16,
                      color: metrics.applicantCount > 0
                          ? const Color(0xFF2563EB)
                          : const Color(0xFF94A3B8),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        '${metrics.applicantCount} ứng viên',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: metrics.applicantCount > 0
                              ? const Color(0xFF0F172A)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 32,
                      child: FilledButton(
                        onPressed: onViewApplicants,
                        style: FilledButton.styleFrom(
                          backgroundColor: metrics.applicantCount > 0
                              ? const Color(0xFF2563EB)
                              : const Color(0xFF1E293B),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                        child: const Text(
                          'Xem hồ sơ',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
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

class _JobTagPill extends StatelessWidget {
  const _JobTagPill({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.fgColor,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color fgColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fgColor),
          const SizedBox(width: 3.5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaIconLine extends StatelessWidget {
  const _MetaIconLine({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: const Color(0xFF94A3B8)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              color: Color(0xFF475569),
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}

class _JobCardMetrics {
  const _JobCardMetrics({
    required this.isInstantBook,
    required this.headcount,
    required this.acceptedCount,
    required this.waitlistCount,
    required this.applicantCount,
    required this.shiftCount,
    required this.branchCount,
  });

  final bool isInstantBook;
  final int headcount;
  final int acceptedCount;
  final int waitlistCount;
  final int applicantCount;
  final int shiftCount;
  final int branchCount;
}

_JobCardMetrics _extractJobMetrics(Map<String, dynamic> job) {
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

  final shifts = job['shifts'];
  final shiftCount = shifts is List
      ? shifts.length
      : (int.tryParse(count?['shifts']?.toString() ?? '') ?? 0);

  final branches = job['branches'];
  final branchCount = branches is List
      ? branches.length
      : (int.tryParse(count?['branches']?.toString() ?? '') ?? 0);

  return _JobCardMetrics(
    isInstantBook: isInstantBook,
    headcount: headcount,
    acceptedCount: acceptedCount,
    waitlistCount: waitlistCount,
    applicantCount: applicantCount,
    shiftCount: shiftCount,
    branchCount: branchCount,
  );
}

String _salaryUnitLabel(String? type) {
  return switch (type) {
    'HOURLY' => '/giờ',
    'DAILY' => '/ngày',
    'SHIFT' => '/ca',
    'MONTHLY' => '/tháng',
    _ => '',
  };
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

String _buildShiftSummary(Map<String, dynamic> job) {
  if (job['flexibleSchedule'] == true) {
    return 'Lịch linh hoạt';
  }

  final days = _formatWorkDaysCompact(job['workDays']);

  String fmtTime(dynamic val) {
    if (val == null) return '';
    final m = RegExp(r'T?(\d{1,2}:\d{2})').firstMatch(val.toString());
    return m != null ? m.group(1)! : '';
  }

  final start = fmtTime(job['startTime']);
  final end = fmtTime(job['endTime']);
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

// =========================================================
// PROFILE
// =========================================================

class _EmployerProfileTab extends StatelessWidget {
  const _EmployerProfileTab({required this.onLogout});

  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return EmployerProfileScreen(onLogout: onLogout);
  }
}

// =========================================================
// MESSAGE BADGE
// =========================================================

class _MessageNavIcon extends StatelessWidget {
  const _MessageNavIcon({required this.count, this.selected = false});

  final int count;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 24,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: Icon(
              selected
                  ? Icons.chat_bubble_rounded
                  : Icons.chat_bubble_outline_rounded,
              size: 22,
              color: selected
                  ? const Color(0xFF2563EB)
                  : const Color(0xFF64748B),
            ),
          ),
          if (count > 0)
            Positioned(
              right: -5,
              top: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: const BoxDecoration(
                  color: Color(0xFFEF4444),
                  borderRadius: BorderRadius.all(Radius.circular(20)),
                ),
                alignment: Alignment.center,
                child: Text(
                  count > 99 ? '99+' : count.toString(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// =========================================================
// NOTIFICATION BUTTON
// =========================================================

class _EmployerNotificationButton extends StatelessWidget {
  const _EmployerNotificationButton({
    required this.count,
    required this.onPressed,
  });

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Thông báo',
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(
          side: BorderSide(color: Color(0xFFE8EDF5)),
        ),
        child: InkWell(
          onTap: onPressed,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Center(
                  child: Icon(
                    Icons.notifications_none_rounded,
                    size: 22,
                    color: Color(0xFF0F172A),
                  ),
                ),
                if (count > 0)
                  Positioned(
                    right: 5,
                    top: 5,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 16,
                        minHeight: 16,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        borderRadius: BorderRadius.all(Radius.circular(20)),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        count > 99 ? '99+' : count.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =========================================================
// EMPTY / ERROR
// =========================================================

class _SimpleMessage extends StatelessWidget {
  const _SimpleMessage({
    required this.icon,
    required this.title,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF5)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: const Color(0xFF94A3B8)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =========================================================
// HELPERS
// =========================================================

Map<String, dynamic>? _asMap(dynamic value) {
  if (value is Map) {
    return Map<String, dynamic>.from(value);
  }
  return null;
}

(String, Color) _jobStatus(String status) {
  switch (status) {
    case 'PUBLISHED':
      return ('Đang đăng', const Color(0xFF16A34A));
    case 'FULL':
      return ('Đủ suất', const Color(0xFF0284C7));
    case 'CLOSED':
      return ('Đã đóng', const Color(0xFF64748B));
    case 'HIDDEN':
      return ('Đã ẩn', const Color(0xFFDC2626));
    default:
      return ('Bản nháp', const Color(0xFFD97706));
  }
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
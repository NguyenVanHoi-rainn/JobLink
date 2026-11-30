import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/employer_job_service.dart';
import '../../services/notification_service.dart';
import '../../services/push_notification_service.dart';
import '../auth/login_screen.dart';
import '../worker/worker_messages_screen.dart';
import 'employer_create_job_screen.dart';
import 'employer_job_applications_screen.dart';
import 'employer_job_detail_screen.dart';
import 'employer_notifications_screen.dart';
import 'employer_profile_screen.dart';

class EmployerHomeScreen extends StatefulWidget {
  const EmployerHomeScreen({super.key});

  @override
  State<EmployerHomeScreen> createState() => _EmployerHomeScreenState();
}

class _EmployerHomeScreenState extends State<EmployerHomeScreen>
    with WidgetsBindingObserver {
  static const Color _primary = Color(0xFF2563EB);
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
    // Nút + ở giữa chỉ dùng mở form đăng tin.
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

  void _openDraftJobsTab() {
    setState(() {
      _jobsFilterStatus = 'DRAFT';
      _selectedIndex = 1;
    });
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    /*
      Bottom Navigation:

      0 = Trang chủ
      1 = Tin đăng
      2 = + Đăng tin
      3 = Tin nhắn
      4 = Hồ sơ

      IndexedStack chỉ có 4 page vì index 2
      mở màn hình đăng tin riêng.
    */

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
        onRefresh: _loadJobs,
        onCreateJob: _openCreateJob,
        onViewDrafts: _openDraftJobsTab,
        onOpenDetail: _openJobDetail,
        onViewApplicants: _openApplications,
      ),
      _EmployerJobsTab(
        jobs: _jobs,
        loading: _loadingJobs,
        error: _jobsError,
        selectedStatus: _jobsFilterStatus,
        onStatusChanged: (status) {
          setState(() => _jobsFilterStatus = status);
        },
        onRefresh: _loadJobs,
        onOpenDetail: _openJobDetail,
        onViewApplicants: _openApplications,
        onJobAction: _runJobAction,
        onDuplicateJob: (job) => _openCreateJob(templateJob: job),
      ),
      WorkerMessagesScreen(onUnreadChanged: _updateUnreadMessages),
      _EmployerProfileTab(onLogout: _logout),
    ];

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        title: Text(
          _appBarTitle(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_selectedIndex == 0 || _selectedIndex == 1)
            IconButton(
              tooltip: 'Làm mới',
              onPressed: _loadingJobs ? null : _loadJobs,
              icon: const Icon(Icons.refresh_rounded),
            ),
          _EmployerNotificationButton(
            count: _unreadNotifications,
            onPressed: _openNotifications,
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(index: pageIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        height: 72,
        selectedIndex: _selectedIndex,
        backgroundColor: Colors.white,
        indicatorColor: _primary.withValues(alpha: 0.12),
        onDestinationSelected: _onNavigationSelected,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded, color: _primary),
            label: 'Trang chủ',
          ),
          const NavigationDestination(
            icon: Icon(Icons.work_outline_rounded),
            selectedIcon: Icon(Icons.work_rounded, color: _primary),
            label: 'Tin đăng',
          ),
          NavigationDestination(
            icon: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: _primary.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.add_rounded,
                color: Colors.white,
                size: 29,
              ),
            ),
            label: 'Đăng tin',
          ),
          NavigationDestination(
            icon: _MessageNavIcon(count: _unreadMessages),
            selectedIcon: _MessageNavIcon(
              count: _unreadMessages,
              selected: true,
            ),
            label: 'Tin nhắn',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded, color: _primary),
            label: 'Hồ sơ',
          ),
        ],
      ),
    );
  }

  String _appBarTitle() {
    switch (_selectedIndex) {
      case 1:
        return 'Tin tuyển dụng';
      case 3:
        return 'Tin nhắn';
      case 4:
        return 'Hồ sơ Employer';
      default:
        return 'JobLink Employer';
    }
  }
}

// =========================================================
// EMPLOYER DASHBOARD
// =========================================================

class _EmployerDashboard extends StatelessWidget {
  const _EmployerDashboard({
    required this.jobs,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onCreateJob,
    required this.onViewDrafts,
    required this.onOpenDetail,
    required this.onViewApplicants,
  });

  final List<Map<String, dynamic>> jobs;
  final bool loading;
  final String? error;
  final Future<void> Function() onRefresh;
  final VoidCallback onCreateJob;
  final VoidCallback onViewDrafts;
  final Future<void> Function(Map<String, dynamic> job) onOpenDetail;
  final Future<void> Function(Map<String, dynamic> job) onViewApplicants;

  @override
  Widget build(BuildContext context) {
    final published = jobs.where((job) => job['status'] == 'PUBLISHED').length;
    final draft = jobs.where((job) => job['status'] == 'DRAFT').length;

    final applicants = jobs.fold<int>(0, (sum, job) {
      final count = _asMap(job['_count']);
      final value =
          int.tryParse(count?['applications']?.toString() ?? '0') ?? 0;
      return sum + value;
    });

    // Tìm tin đang có nhiều ứng viên nhất để gợi ý xử lý nhanh
    Map<String, dynamic>? topApplicantJob;
    int topCount = 0;
    for (final job in jobs) {
      final c = int.tryParse(
        _asMap(job['_count'])?['applications']?.toString() ?? '0',
      ) ??
          0;
      if (c > topCount) {
        topCount = c;
        topApplicantJob = job;
      }
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          // BANNER
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF4F7FF0)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.16),
                  blurRadius: 22,
                  offset: const Offset(0, 9),
                ),
              ],
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quản lý tuyển dụng',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 7),
                      Text(
                        'Theo dõi ứng viên, gửi lịch nhận việc và quản lý tin đăng của bạn.',
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.business_center_rounded,
                    color: Colors.white,
                    size: 34,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // STATS
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Tổng tin',
                  value: '${jobs.length}',
                  icon: Icons.work_outline_rounded,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _StatCard(
                  label: 'Đang đăng',
                  value: '$published',
                  icon: Icons.campaign_outlined,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _StatCard(
                  label: 'Ứng viên',
                  value: '$applicants',
                  icon: Icons.groups_outlined,
                ),
              ),
            ],
          ),

          // GỢI Ý XỬ LÝ NHANH ỨNG VIÊN
          if (topApplicantJob != null && topCount > 0) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: () => onViewApplicants(topApplicantJob!),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFF2563EB).withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.person_search_rounded,
                      color: Color(0xFF2563EB),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tin "${topApplicantJob['title']}" đang có $topCount ứng viên. Bấm để xem.',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFF2563EB),
                    ),
                  ],
                ),
              ),
            ),
          ],

          if (draft > 0) ...[
            const SizedBox(height: 10),
            InkWell(
              onTap: onViewDrafts,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.edit_note_rounded,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Bạn đang có $draft tin bản nháp chưa công khai.',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFFD97706),
                    ),
                  ],
                ),
              ),
            ),
          ],

          const SizedBox(height: 22),

          // RECENT JOBS
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Tin tuyển dụng gần đây',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${jobs.length} tin',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              ),
            ],
          ),

          const SizedBox(height: 12),

          if (loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(30),
                child: CircularProgressIndicator(),
              ),
            )
          else if (error != null)
            _SimpleMessage(icon: Icons.cloud_off_rounded, title: error!)
          else if (jobs.isEmpty)
              _SimpleMessage(
                icon: Icons.work_outline_rounded,
                title: 'Chưa có tin tuyển dụng',
                subtitle: 'Tạo tin tuyển dụng đầu tiên để bắt đầu tìm ứng viên.',
                actionLabel: 'Đăng tin ngay',
                onAction: onCreateJob,
              )
            else
              ...jobs.take(3).map((job) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _EmployerJobCard(
                    job: job,
                    compact: true,
                    onOpenDetail: () => onOpenDetail(job),
                    onViewApplicants: () => onViewApplicants(job),
                  ),
                );
              }),
        ],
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

    final filters = [
      ('ALL', 'Tất cả (${jobs.length})'),
      (
      'PUBLISHED',
      'Đang đăng (${jobs.where((j) => j['status'] == 'PUBLISHED').length})'
      ),
      (
      'DRAFT',
      'Nháp (${jobs.where((j) => j['status'] == 'DRAFT').length})'
      ),
      (
      'CLOSED',
      'Đã đóng (${jobs.where((j) => j['status'] == 'CLOSED').length})'
      ),
    ];

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 30),
        children: [
          // THANH LỌC TRẠNG THÁI
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: filters.map((item) {
                final selected = selectedStatus == item.$1;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(item.$2),
                    selected: selected,
                    onSelected: (_) => onStatusChanged(item.$1),
                    selectedColor:
                    const Color(0xFF2563EB).withValues(alpha: 0.14),
                    labelStyle: TextStyle(
                      color: selected
                          ? const Color(0xFF2563EB)
                          : Colors.grey.shade700,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 12.5,
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 14),

          if (loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(),
              ),
            )
          else if (error != null)
            _SimpleMessage(icon: Icons.cloud_off_rounded, title: error!)
          else if (filteredJobs.isEmpty)
              _SimpleMessage(
                icon: Icons.work_outline_rounded,
                title: jobs.isEmpty
                    ? 'Chưa có tin tuyển dụng nào'
                    : 'Không có tin ở trạng thái này',
                subtitle: jobs.isEmpty
                    ? 'Bấm nút "+" ở thanh dưới cùng để tạo tin mới.'
                    : 'Chọn bộ lọc khác hoặc tạo tin tuyển dụng mới.',
              )
            else
              ...filteredJobs.map((job) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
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
    this.compact = false,
  });

  final Map<String, dynamic> job;
  final VoidCallback onOpenDetail;
  final VoidCallback onViewApplicants;
  final VoidCallback? onJobAction;
  final VoidCallback? onDuplicate;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final title = job['title']?.toString() ?? 'Tin tuyển dụng';
    final status = job['status']?.toString() ?? 'DRAFT';
    final category = _asMap(job['category']);
    final categoryName = category?['name']?.toString() ?? '';
    final count = _asMap(job['_count']);
    final applicantCount =
        int.tryParse(count?['applications']?.toString() ?? '0') ?? 0;

    final location = job['location']?.toString();
    final salary = job['salary'];
    final salaryNum = num.tryParse(salary?.toString() ?? '');
    final salaryUnit = _salaryUnitLabel(job['salaryType']?.toString());
    final shiftSummary = _buildShiftSummary(job);
    final isUrgent = job['urgent'] == true;
    final statusData = _jobStatus(status);

    // Tránh lặp lại dòng phụ nếu tên danh mục trùng y hệt tiêu đề tin
    final subtitleText = shiftSummary.isNotEmpty
        ? shiftSummary
        : (categoryName.toLowerCase() != title.toLowerCase()
        ? categoryName
        : '');

    final menuItems = <PopupMenuEntry<String>>[
      if (onJobAction != null &&
          (status == 'DRAFT' || status == 'PUBLISHED' || status == 'CLOSED'))
        PopupMenuItem(
          value: 'STATUS',
          child: Text(
            status == 'DRAFT'
                ? 'Đăng tin ngay'
                : status == 'PUBLISHED'
                ? 'Đóng tin tuyển dụng'
                : 'Mở lại tin',
          ),
        ),
      if (onDuplicate != null)
        const PopupMenuItem(
          value: 'DUPLICATE',
          child: Text('Đăng tin tương tự'),
        ),
    ];

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onOpenDetail,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB).withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.work_rounded,
                      color: Color(0xFF2563EB),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (isUrgent)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEA580C)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Gấp',
                                  style: TextStyle(
                                    color: Color(0xFFEA580C),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (subtitleText.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusData.$2.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusData.$1,
                      style: TextStyle(
                        color: statusData.$2,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (!compact && menuItems.isNotEmpty)
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: Color(0xFF64748B),
                      ),
                      onSelected: (value) {
                        if (value == 'STATUS') onJobAction?.call();
                        if (value == 'DUPLICATE') onDuplicate?.call();
                      },
                      itemBuilder: (_) => menuItems,
                    ),
                ],
              ),

              if (location != null && location.isNotEmpty) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 16,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        location,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              if (salaryNum != null && salaryNum > 0) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.payments_outlined,
                      size: 16,
                      color: Color(0xFF64748B),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_formatMoney(salaryNum)} VNĐ$salaryUnit',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onOpenDetail,
                      icon: const Icon(Icons.visibility_outlined, size: 17),
                      label: const Text('Chi tiết'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onViewApplicants,
                      icon: const Icon(Icons.people_alt_outlined, size: 17),
                      label: Text('Ứng viên ($applicantCount)'),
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

String _salaryUnitLabel(String? type) {
  return switch (type) {
    'HOURLY' => '/giờ',
    'DAILY' => '/ngày',
    'SHIFT' => '/ca',
    'MONTHLY' => '/tháng',
    _ => '',
  };
}

String _buildShiftSummary(Map<String, dynamic> job) {
  final rawDays = job['workDays'];

  const dayMap = {
    'MONDAY': 'T2',
    'TUESDAY': 'T3',
    'WEDNESDAY': 'T4',
    'THURSDAY': 'T5',
    'FRIDAY': 'T6',
    'SATURDAY': 'T7',
    'SUNDAY': 'CN',
  };

  final days = rawDays is List
      ? rawDays
      .map((d) => dayMap[d.toString()] ?? '')
      .where((d) => d.isNotEmpty)
      .join(', ')
      : '';

  String fmtTime(dynamic val) {
    if (val == null) return '';
    final m = RegExp(r'T?(\d{1,2}:\d{2})').firstMatch(val.toString());
    return m != null ? m.group(1)! : '';
  }

  final start = fmtTime(job['startTime']);
  final end = fmtTime(job['endTime']);
  final hasTime = start.isNotEmpty && end.isNotEmpty;

  if (days.isNotEmpty && hasTime) {
    return '$days • $start - $end';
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
      width: 34,
      height: 30,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Center(
            child: Icon(
              selected
                  ? Icons.chat_bubble_rounded
                  : Icons.chat_bubble_outline_rounded,
              color: selected ? const Color(0xFF2563EB) : null,
            ),
          ),
          if (count > 0)
            Positioned(
              right: -5,
              top: -5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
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
// NOTIFICATION BADGE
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
    return IconButton(
      tooltip: 'Thông báo',
      onPressed: onPressed,
      icon: SizedBox(
        width: 30,
        height: 30,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Center(child: Icon(Icons.notifications_none_rounded)),
            if (count > 0)
              Positioned(
                right: -3,
                top: -3,
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 17,
                    minHeight: 17,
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
    );
  }
}

// =========================================================
// STAT CARD
// =========================================================

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF2563EB)),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
          ),
        ],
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
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, height: 1.4),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(actionLabel!),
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
    case 'CLOSED':
      return ('Đã đóng', Colors.grey);
    case 'HIDDEN':
      return ('Đã ẩn', const Color(0xFFDC2626));
    default:
      return ('Bản nháp', const Color(0xFFF59E0B));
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
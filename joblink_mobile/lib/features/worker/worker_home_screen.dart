import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../core/constants/api_constants.dart';
import '../../models/job.dart';
import '../../services/auth_service.dart';
import '../../services/chat_service.dart';
import '../../services/job_service.dart';
import '../../services/notification_service.dart';
import '../../services/push_notification_service.dart';
import '../auth/auth_prompt.dart';
import '../auth/login_screen.dart';
import 'employer_list_screen.dart';
import 'job_detail_screen.dart';
import 'worker_activity_screen.dart';
import 'worker_assistant_screen.dart';
import 'worker_messages_screen.dart';
import 'worker_notifications_screen.dart';
import 'worker_profile_screen.dart';
import 'worker_schedule_screen.dart';

// =======================================================
// WORKER HOME SCREEN
// =======================================================

class WorkerHomeScreen extends StatefulWidget {
  const WorkerHomeScreen({super.key, this.guestMode = false});

  final bool guestMode;

  @override
  State<WorkerHomeScreen> createState() => _WorkerHomeScreenState();
}

class _WorkerHomeScreenState extends State<WorkerHomeScreen>
    with WidgetsBindingObserver {
  static const Color primaryColor = Color(0xFF2563EB);
  static const Color backgroundColor = Color(0xFFF4F7FC);

  final ChatService _chatService = ChatService();
  StreamSubscription<void>? _notificationSubscription;

  int _currentIndex = 0;
  int _unreadMessageCount = 0;
  int _scheduleRefreshTrigger = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadUnreadMessageCount();

    _notificationSubscription =
        PushNotificationService.instance.onNotificationReceived.listen((_) {
          _loadUnreadMessageCount();
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _loadUnreadMessageCount();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _notificationSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadUnreadMessageCount() async {
    if (widget.guestMode) return;
    try {
      final count = await _chatService.getTotalUnreadCount();
      if (!mounted) return;
      setState(() {
        _unreadMessageCount = count;
      });
    } catch (e) {
      debugPrint('Không thể tải unread message count: $e');
    }
  }

  void _updateUnreadMessageCount(int count) {
    if (!mounted) return;
    setState(() {
      _unreadMessageCount = count;
    });
  }

  void _openProfileTab() {
    setState(() {
      _currentIndex = 4;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _WorkerHomePage(
        onOpenProfile: _openProfileTab,
        guestMode: widget.guestMode,
      ),
      if (widget.guestMode)
        _GuestAccountFeaturePage(
          title: 'Hoạt động ứng tuyển',
          description: 'Đăng nhập để theo dõi hồ sơ đã ứng tuyển.',
          onSignIn: () =>
              AuthPrompt.show(context, action: 'theo dõi ứng tuyển'),
        )
      else
        const WorkerActivityScreen(),
      if (widget.guestMode)
        _GuestAccountFeaturePage(
          title: 'Lịch làm việc',
          description: 'Đăng nhập để xem lịch làm và các ca đã nhận.',
          onSignIn: () => AuthPrompt.show(context, action: 'xem lịch làm việc'),
        )
      else
        WorkerScheduleScreen(refreshTrigger: _scheduleRefreshTrigger),
      if (widget.guestMode)
        _GuestAccountFeaturePage(
          title: 'Tin nhắn',
          description: 'Đăng nhập để chat với nhà tuyển dụng.',
          onSignIn: () =>
              AuthPrompt.show(context, action: 'chat với nhà tuyển dụng'),
        )
      else
        WorkerMessagesScreen(onUnreadChanged: _updateUnreadMessageCount),
      WorkerProfileScreen(
        guestMode: widget.guestMode,
        onSwitchToEmployer: () =>
            AuthPrompt.show(context, action: 'tiếp tục', role: 'EMPLOYER'),
      ),
    ];

    return Scaffold(
      backgroundColor: backgroundColor,
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          height: 66,
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          indicatorColor: primaryColor.withValues(alpha: 0.12),
          onDestinationSelected: (index) {
            if (widget.guestMode && index > 0 && index < 4) {
              final action = switch (index) {
                1 => 'theo dõi ứng tuyển',
                2 => 'xem lịch làm việc',
                _ => 'chat với nhà tuyển dụng',
              };
              AuthPrompt.show(context, action: action);
              return;
            }

            setState(() {
              _currentIndex = index;
              if (index == 2) {
                _scheduleRefreshTrigger++;
              }
            });

            if (index == 3) {
              _loadUnreadMessageCount();
            }
          },
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded, color: primaryColor),
              label: 'Trang chủ',
            ),
            const NavigationDestination(
              icon: Icon(Icons.work_outline_rounded),
              selectedIcon: Icon(Icons.work_rounded, color: primaryColor),
              label: 'Hoạt động',
            ),
            const NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(
                Icons.calendar_month_rounded,
                color: primaryColor,
              ),
              label: 'Lịch',
            ),
            NavigationDestination(
              icon: _MessageNavIcon(count: _unreadMessageCount),
              selectedIcon: _MessageNavIcon(
                count: _unreadMessageCount,
                selected: true,
              ),
              label: 'Tin nhắn',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded, color: primaryColor),
              label: 'Hồ sơ',
            ),
          ],
        ),
      ),
    );
  }
}

// =======================================================
// MESSAGE NAV BADGE
// =======================================================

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

class _GuestAccountFeaturePage extends StatelessWidget {
  const _GuestAccountFeaturePage({
    required this.title,
    required this.description,
    required this.onSignIn,
  });

  final String title;
  final String description;
  final VoidCallback onSignIn;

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
                color: const Color(0xFF2563EB).withValues(alpha: 0.09),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                size: 36,
                color: Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, height: 1.45),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onSignIn,
              child: const Text('Đăng nhập / Đăng ký'),
            ),
          ],
        ),
      ),
    );
  }
}

// =======================================================
// HOME PAGE
// =======================================================

class _WorkerHomePage extends StatefulWidget {
  const _WorkerHomePage({required this.onOpenProfile, required this.guestMode});

  final VoidCallback onOpenProfile;
  final bool guestMode;

  @override
  State<_WorkerHomePage> createState() => _WorkerHomePageState();
}

class _WorkerHomePageState extends State<_WorkerHomePage> {
  static const Color primaryColor = Color(0xFF2563EB);
  static const Color aiColor = Color(0xFF7C3AED);
  static const int _aiVirtualOffset = 10000;

  final JobService _jobService = JobService();
  final NotificationService _notificationService = NotificationService();

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final PageController _aiPageController = PageController(
    viewportFraction: 0.9,
    initialPage: _aiVirtualOffset,
  );

  StreamSubscription<void>? _notificationSubscription;

  Timer? _searchDebounce;
  Timer? _aiAutoScrollTimer;

  int _requestSerial = 0;
  int _aiPageIndex = _aiVirtualOffset;

  // =====================================================
  // DATA
  // =====================================================

  List<Job> _jobs = [];
  List<JobRecommendation> _recommendations = [];

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _skills = [];

  final Set<String> _savedJobIds = {};
  final Set<String> _savingJobIds = {};
  final List<_LocationHistoryEntry> _locationHistory = [];

  int _unreadNotificationCount = 0;
  int _totalJobs = 0;

  bool _loading = true;
  bool _aiLoading = false;
  bool _aiEnabled = false;

  String? _error;

  // =====================================================
  // FILTER STATE
  // =====================================================

  String? _categoryId;
  String? _employerType;
  double? _minSalary;
  double? _maxSalary;
  String? _salaryType;
  String? _shiftType;

  final Set<String> _workDays = {};
  final Set<String> _skillIds = {};

  bool? _cvRequired;
  double? _maxDistanceKm;
  double? _filterLatitude;
  double? _filterLongitude;
  bool _isCurrentLocation = false;
  bool _nearMeOnly = false;
  String _sort = 'NEWEST';

  // =====================================================
  // INIT
  // =====================================================

  @override
  void initState() {
    super.initState();

    _loadInitialData();

    _notificationSubscription =
        PushNotificationService.instance.onNotificationReceived.listen((_) {
          _loadUnreadNotificationCount();
        });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      PushNotificationService.instance.handlePendingNavigation();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _aiAutoScrollTimer?.cancel();
    _notificationSubscription?.cancel();

    _searchController.dispose();
    _locationController.dispose();
    _aiPageController.dispose();

    super.dispose();
  }

  Future<void> _loadInitialData() async {
    await Future.wait([
      _loadJobs(),
      _loadMeta(),
      _loadUnreadNotificationCount(),
      _loadSavedJobs(),
      if (!widget.guestMode) _tryEnableAiSilently(),
    ]);
  }

  // =====================================================
  // LOAD JOB
  // =====================================================

  Future<Object?> _loadJobs({bool showLoader = true}) async {
    final requestId = ++_requestSerial;

    if (showLoader && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (mounted) {
      setState(() {
        _error = null;
      });
    }

    try {
      final result = await _jobService.searchJobs(
        keyword: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
        categoryId: _categoryId,
        employerType: _employerType,
        location: _locationController.text.trim().isEmpty
            ? null
            : _locationController.text.trim(),
        minSalary: _minSalary,
        maxSalary: _maxSalary,
        salaryType: _salaryType,
        shiftType: _shiftType,
        workDays: _workDays.isEmpty ? null : _workDays.toList(),
        skillIds: _skillIds.isEmpty ? null : _skillIds.toList(),
        cvRequired: _cvRequired,
        latitude: _filterLatitude,
        longitude: _filterLongitude,
        maxDistanceKm: _maxDistanceKm,
        sort: _sort,
        page: 1,
        limit: 50,
      );

      if (!mounted || requestId != _requestSerial) {
        return null;
      }

      setState(() {
        _jobs = result.items;
        _totalJobs = result.total;
        _error = null;
      });

      if (_aiEnabled) {
        _scheduleAiCarousel();
      }

      return null;
    } catch (e) {
      if (!mounted || requestId != _requestSerial) {
        return e;
      }

      setState(() {
        _error = _friendlyError(e);
      });

      return e;
    } finally {
      if (mounted && requestId == _requestSerial) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // =====================================================
  // META & SAVED JOBS
  // =====================================================

  Future<void> _loadMeta() async {
    try {
      final results = await Future.wait([
        _jobService.getCategories(),
        _jobService.getSkills(),
      ]);

      if (!mounted) return;

      setState(() {
        _categories = results[0]
            .whereType()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
        _skills = results[1]
            .whereType()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      });
    } catch (e) {
      debugPrint('Không thể tải categories/skills: $e');
    }
  }

  Future<void> _loadSavedJobs() async {
    if (widget.guestMode) return;

    try {
      final records = await _jobService.getSavedJobs();
      final savedIds = <String>{};

      for (final record in records) {
        final job = record['job'];
        final id =
        job is Map ? job['id']?.toString() : record['id']?.toString();
        if (id != null && id.isNotEmpty) {
          savedIds.add(id);
        }
      }

      if (mounted) {
        setState(() {
          _savedJobIds
            ..clear()
            ..addAll(savedIds);
        });
      }
    } catch (error) {
      debugPrint('Không thể tải công việc đã lưu: $error');
    }
  }

  Future<void> _toggleSavedJob(Job job) async {
    if (widget.guestMode) {
      await AuthPrompt.show(context, action: 'lưu công việc yêu thích');
      return;
    }

    if (!_savingJobIds.add(job.id)) return;
    setState(() {});

    try {
      if (_savedJobIds.contains(job.id)) {
        await _jobService.unsaveJob(job.id);
        _savedJobIds.remove(job.id);
      } else {
        await _jobService.saveJob(job.id);
        _savedJobIds.add(job.id);
      }

      if (mounted) {
        setState(() {});
        _showSnackBar(
          _savedJobIds.contains(job.id)
              ? 'Đã lưu công việc'
              : 'Đã bỏ lưu công việc',
        );
      }
    } on DioException catch (error) {
      if (mounted) {
        _showSnackBar(_friendlyError(error));
      }
    } catch (error) {
      debugPrint('Không thể cập nhật công việc đã lưu: $error');
      if (mounted) {
        _showSnackBar('Không thể cập nhật công việc đã lưu.');
      }
    } finally {
      _savingJobIds.remove(job.id);
      if (mounted) setState(() {});
    }
  }

  // =====================================================
  // AI RECOMMENDATIONS (TOP 5 SPOTLIGHT + % ON ALL JOBS)
  // =====================================================

  bool get _hasSearchOrFilter =>
      _searchController.text.trim().isNotEmpty ||
          _locationController.text.trim().isNotEmpty ||
          _activeFilterCount > 0 ||
          _nearMeOnly;

  List<JobRecommendation> get _topAiRecommendations {
    final currentIds = _jobs.map((job) => job.id).toSet();
    final filtered = _hasSearchOrFilter
        ? _recommendations
        .where((item) => currentIds.contains(item.job.id))
        .toList()
        : List<JobRecommendation>.of(_recommendations);

    filtered.sort((a, b) => b.percentage.compareTo(a.percentage));
    return filtered.take(5).toList();
  }

  void _scheduleAiCarousel() {
    _aiAutoScrollTimer?.cancel();
    _aiAutoScrollTimer = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_aiEnabled || !_aiPageController.hasClients) return;
      if (_aiAutoScrollTimer != null) return;
      final count = _topAiRecommendations.length;
      if (count < 2) return;

      _aiAutoScrollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || !_aiPageController.hasClients) return;
        final currentCount = _topAiRecommendations.length;
        if (currentCount < 2) return;

        final nextPage = (_aiPageController.page?.round() ?? _aiPageIndex) + 1;
        _aiPageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeInOut,
        );
      });
    });
  }

  Future<void> _refreshAiSilently() async {
    if (!_aiEnabled || widget.guestMode) return;
    try {
      final recommendations = await _jobService.getRecommendations(
        latitude: _filterLatitude,
        longitude: _filterLongitude,
      );
      if (!mounted) return;
      setState(() {
        _recommendations = recommendations;
      });
      _scheduleAiCarousel();
    } catch (_) {}
  }

  Future<void> _tryEnableAiSilently() async {
    try {
      final recommendations = await _jobService.getRecommendations(
        latitude: _filterLatitude,
        longitude: _filterLongitude,
      );
      if (!mounted || recommendations.isEmpty) return;

      setState(() {
        _recommendations = recommendations;
        _aiEnabled = true;
      });
      _scheduleAiCarousel();
    } catch (e) {
      debugPrint('AI chưa sẵn sàng: $e');
    }
  }

  Future<void> _toggleAi() async {
    if (widget.guestMode) {
      await AuthPrompt.show(context, action: 'nhận gợi ý việc làm cá nhân hóa');
      return;
    }

    if (_aiLoading) return;

    if (_aiEnabled) {
      setState(() {
        _aiEnabled = false;
      });
      _aiAutoScrollTimer?.cancel();
      _aiAutoScrollTimer = null;
      return;
    }

    setState(() {
      _aiLoading = true;
    });

    try {
      final recommendations = await _jobService.getRecommendations(
        latitude: _filterLatitude,
        longitude: _filterLongitude,
      );
      if (!mounted) return;

      if (recommendations.isEmpty) {
        await _showAiProfileDialog();
        return;
      }

      setState(() {
        _recommendations = recommendations;
        _aiEnabled = true;
      });
      _scheduleAiCarousel();
    } catch (e) {
      if (!mounted) return;

      if (_isProfileAiError(e)) {
        await _showAiProfileDialog();
        return;
      }

      _showSnackBar('Không thể tải gợi ý AI lúc này.');
    } finally {
      if (mounted) {
        setState(() {
          _aiLoading = false;
        });
      }
    }
  }

  bool _isProfileAiError(Object error) {
    final message = _friendlyError(error).toLowerCase();

    if (error is DioException) {
      final status = error.response?.statusCode;
      if (status == 400 || status == 404) {
        return true;
      }
    }

    return message.contains('hồ sơ') ||
        message.contains('profile') ||
        message.contains('kỹ năng') ||
        message.contains('worker');
  }

  Future<void> _showAiProfileDialog() async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: const Icon(
            Icons.auto_awesome_rounded,
            color: aiColor,
            size: 34,
          ),
          title: const Text('Hoàn thiện hồ sơ AI'),
          content: const Text(
            'AI cần bạn hoàn thiện một số thông tin bắt buộc:\n\n'
                '• Kỹ năng\n'
                '• Lĩnh vực quan tâm\n'
                '• Ca làm và ngày rảnh\n\n'
                'Khu vực muốn làm và mức lương mong muốn là tùy chọn, '
                'nhưng sẽ giúp AI gợi ý chính xác hơn.\n\n'
                'Bạn vẫn có thể tìm việc bình thường mà không cần dùng AI.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Để sau'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                widget.onOpenProfile();
              },
              icon: const Icon(Icons.person_rounded),
              label: const Text('Đi tới hồ sơ'),
            ),
          ],
        );
      },
    );
  }

  List<Job> get _displayJobs => _jobs;

  int? _aiPercentageFor(String jobId) {
    if (!_aiEnabled) return null;

    for (final recommendation in _recommendations) {
      if (recommendation.job.id == jobId) {
        return recommendation.percentage;
      }
    }

    return null;
  }

  double? _distanceForJob(Job job) {
    if (job.distanceKm != null) return job.distanceKm;
    for (final item in _jobs) {
      if (item.id == job.id && item.distanceKm != null) {
        return item.distanceKm;
      }
    }
    return null;
  }

  // =====================================================
  // NOTIFICATION & LOGOUT
  // =====================================================

  Future<void> _loadUnreadNotificationCount() async {
    if (widget.guestMode) return;
    try {
      final count = await _notificationService.getUnreadCount();
      if (!mounted) return;
      setState(() {
        _unreadNotificationCount = count;
      });
    } catch (e) {
      debugPrint('Không thể tải notification count: $e');
    }
  }

  Future<void> _openNotifications() async {
    if (widget.guestMode) {
      await AuthPrompt.show(context, action: 'xem thông báo');
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const WorkerNotificationsScreen()),
    );

    if (!mounted) return;
    await _loadUnreadNotificationCount();
  }

  Future<void> _logout() async {
    await AuthService().logout();
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
    );
  }

  // =====================================================
  // SEARCH
  // =====================================================

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), () {
      _loadJobs(showLoader: false);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchDebounce?.cancel();
    _loadJobs(showLoader: false);
  }

  // =====================================================
  // NEAR ME & LOCATION PICKER
  // =====================================================

  Future<void> _toggleNearMe() async {
    if (_nearMeOnly) {
      setState(() {
        _nearMeOnly = false;
        _maxDistanceKm = null;
        _filterLatitude = null;
        _filterLongitude = null;
        _isCurrentLocation = false;
        if (_sort == 'DISTANCE') {
          _sort = 'NEWEST';
        }
      });
      await Future.wait([
        _loadJobs(),
        _refreshAiSilently(),
      ]);
      return;
    }

    final selection = await _showLocationPicker(
      initialAddress: _locationController.text,
      initialLatitude: _filterLatitude,
      initialLongitude: _filterLongitude,
      initialRadiusKm: _maxDistanceKm ?? 5,
      initialIsCurrentLocation: _isCurrentLocation,
    );
    if (selection == null || !mounted) return;

    setState(() {
      _filterLatitude = selection.latitude;
      _filterLongitude = selection.longitude;
      _isCurrentLocation = selection.isCurrentLocation;
      _locationController.text = selection.address ?? '';
      _nearMeOnly = selection.latitude != null && selection.longitude != null;
      _maxDistanceKm = _nearMeOnly ? selection.radiusKm : null;
      if (selection.latitude == null && _sort == 'DISTANCE') {
        _sort = 'NEWEST';
      }
    });
    _rememberLocation(selection);

    await Future.wait([
      _loadJobs(),
      _refreshAiSilently(),
    ]);
  }

  void _rememberLocation(_FilterLocation selection) {
    final address = selection.address?.trim() ?? '';
    final label = address.isNotEmpty
        ? address
        : selection.isCurrentLocation
        ? 'Vị trí hiện tại'
        : 'Vị trí trên bản đồ';
    _locationHistory.removeWhere((entry) => entry.label == label);
    _locationHistory.insert(
      0,
      _LocationHistoryEntry(
        label: label,
        address: selection.address,
        latitude: selection.latitude,
        longitude: selection.longitude,
        radiusKm: selection.radiusKm,
        isCurrentLocation: selection.isCurrentLocation,
      ),
    );
    if (_locationHistory.length > 5) {
      _locationHistory.removeLast();
    }
  }

  Future<Position?> _getDevicePosition() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (!mounted) return null;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.location_searching_rounded),
          title: const Text('Bật dịch vụ vị trí'),
          content: const Text(
            'Để tìm việc gần bạn, hãy bật tính năng vị trí của điện thoại. '
                'Bạn cũng có thể chọn điểm trên bản đồ hoặc nhập địa chỉ thủ công.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Để sau'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              icon: const Icon(Icons.settings_rounded),
              label: const Text('Mở cài đặt'),
            ),
          ],
        ),
      );
      if (openSettings != true) return null;
      await Geolocator.openLocationSettings();
      if (!await Geolocator.isLocationServiceEnabled()) return null;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      if (!mounted) return null;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(Icons.lock_outline_rounded),
          title: const Text('Cần quyền truy cập vị trí'),
          content: const Text(
            'Cho phép JobLink truy cập vị trí khi sử dụng ứng dụng để lọc việc '
                'gần bạn. Nếu không muốn cấp quyền, bạn có thể chọn vị trí trên '
                'bản đồ hoặc nhập địa chỉ.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Để sau'),
            ),
            if (permission == LocationPermission.deniedForever)
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Cài đặt ứng dụng'),
              ),
          ],
        ),
      );
      if (openSettings == true) {
        await Geolocator.openAppSettings();
      }
      return null;
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
    } catch (error) {
      if (mounted) {
        _showSnackBar(
          'Không lấy được vị trí hiện tại. Hãy thử lại hoặc chọn vị trí thủ công.',
        );
      }
      debugPrint('Không thể lấy vị trí hiện tại: $error');
      return null;
    }
  }

  Future<_FilterLocation?> _showLocationPicker({
    required String initialAddress,
    required double? initialLatitude,
    required double? initialLongitude,
    double? initialRadiusKm,
    bool initialIsCurrentLocation = false,
  }) {
    return showModalBottomSheet<_FilterLocation>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => _LocationPickerSheet(
        initialAddress: initialAddress,
        initialLatitude: initialLatitude,
        initialLongitude: initialLongitude,
        initialRadiusKm: initialRadiusKm ?? 5,
        initialIsCurrentLocation: initialIsCurrentLocation,
        history: List<_LocationHistoryEntry>.unmodifiable(_locationHistory),
        onGetCurrentPosition: _getDevicePosition,
        onPickOnMap: () =>
            _showMapLocationPicker(initialLatitude, initialLongitude),
      ),
    );
  }

  Future<LatLng?> _showMapLocationPicker(
      double? initialLatitude,
      double? initialLongitude,
      ) {
    final initialCenter = initialLatitude != null && initialLongitude != null
        ? LatLng(initialLatitude, initialLongitude)
        : const LatLng(10.7769, 106.7009);
    LatLng? selectedPoint = initialLatitude != null && initialLongitude != null
        ? initialCenter
        : null;

    return showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Chọn vị trí trên bản đồ',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: initialCenter,
                    initialZoom: 12,
                    onTap: (_, point) {
                      setSheetState(() => selectedPoint = point);
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.joblink.joblink_mobile',
                    ),
                    RichAttributionWidget(
                      attributions: [
                        TextSourceAttribution('OpenStreetMap contributors'),
                      ],
                    ),
                    if (selectedPoint != null)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: selectedPoint!,
                            width: 44,
                            height: 44,
                            child: const Icon(
                              Icons.location_pin,
                              color: Colors.red,
                              size: 42,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      selectedPoint == null
                          ? 'Chạm vào bản đồ để đặt điểm tìm việc.'
                          : 'Tọa độ: ${selectedPoint!.latitude.toStringAsFixed(5)}, '
                          '${selectedPoint!.longitude.toStringAsFixed(5)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: selectedPoint == null
                          ? null
                          : () => Navigator.pop(sheetContext, selectedPoint),
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Dùng vị trí này'),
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

  // =====================================================
  // SALARY QUICK SHEET
  // =====================================================

  Future<void> _showSalaryFilter() async {
    String? salaryType = _salaryType;

    final minController = TextEditingController(
      text: _minSalary == null ? '' : _minSalary!.round().toString(),
    );

    final maxController = TextEditingController(
      text: _maxSalary == null ? '' : _maxSalary!.round().toString(),
    );

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  14,
                  20,
                  20 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSheetHandle(),
                      const SizedBox(height: 14),
                      const Text(
                        'Lọc theo mức lương',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const _FilterSectionTitle(title: 'Đơn vị lương'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _choice(
                            label: 'Theo giờ',
                            value: 'HOURLY',
                            current: salaryType,
                            onSelected: (value) {
                              setSheetState(() => salaryType = value);
                            },
                          ),
                          _choice(
                            label: 'Theo ngày',
                            value: 'DAILY',
                            current: salaryType,
                            onSelected: (value) {
                              setSheetState(() => salaryType = value);
                            },
                          ),
                          _choice(
                            label: 'Theo ca',
                            value: 'SHIFT',
                            current: salaryType,
                            onSelected: (value) {
                              setSheetState(() => salaryType = value);
                            },
                          ),
                          _choice(
                            label: 'Theo tháng',
                            value: 'MONTHLY',
                            current: salaryType,
                            onSelected: (value) {
                              setSheetState(() => salaryType = value);
                            },
                          ),
                          _choice(
                            label: 'Trọn việc',
                            value: 'FIXED',
                            current: salaryType,
                            onSelected: (value) {
                              setSheetState(() => salaryType = value);
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      const _FilterSectionTitle(title: 'Khoảng lương'),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: minController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Từ',
                                hintText: '30000',
                                prefixIcon: Icon(Icons.payments_outlined),
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: maxController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Đến',
                                hintText: '50000',
                                prefixIcon: Icon(Icons.payments_outlined),
                                border: OutlineInputBorder(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                minController.clear();
                                maxController.clear();
                                setSheetState(() => salaryType = null);
                              },
                              child: const Text('Đặt lại'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: () {
                                var min = _parseMoney(minController.text);
                                var max = _parseMoney(maxController.text);

                                if ((min != null || max != null) &&
                                    salaryType == null) {
                                  salaryType = 'HOURLY';
                                }

                                if (min != null && max != null && min > max) {
                                  final temp = min;
                                  min = max;
                                  max = temp;
                                }

                                setState(() {
                                  _salaryType = salaryType;
                                  _minSalary = min;
                                  _maxSalary = max;
                                });

                                Navigator.pop(sheetContext, true);
                              },
                              child: const Text('Áp dụng'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (applied == true) {
      await _loadJobs();
    }

    await Future<void>.delayed(const Duration(milliseconds: 300));
    minController.dispose();
    maxController.dispose();
  }

  // =====================================================
  // ADVANCED FILTER
  // =====================================================

  Future<void> _showAdvancedFilter() async {
    String? categoryId = _categoryId;
    String? employerType = _employerType;
    String? salaryType = _salaryType;
    String? shiftType = _shiftType;
    bool? cvRequired = _cvRequired;

    double? distance = _maxDistanceKm;
    double? latitude = _filterLatitude;
    double? longitude = _filterLongitude;
    bool isCurrentLocation = _isCurrentLocation;
    String location = _locationController.text;
    bool nearMe = _nearMeOnly;

    final workDays = Set<String>.from(_workDays);
    final skillIds = Set<String>.from(_skillIds);

    String skillSearch = '';

    final minController = TextEditingController(
      text: _minSalary == null ? '' : _minSalary!.round().toString(),
    );

    final maxController = TextEditingController(
      text: _maxSalary == null ? '' : _maxSalary!.round().toString(),
    );

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final hasCoordinates = latitude != null && longitude != null;
            final visibleSkills = _skills.where((skill) {
              final name = _mapText(skill, 'name').toLowerCase();
              return name.contains(skillSearch.toLowerCase());
            }).toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.92,
              minChildSize: 0.65,
              maxChildSize: 0.96,
              expand: false,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    const SizedBox(height: 10),
                    _buildSheetHandle(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Bộ lọc việc làm',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              minController.clear();
                              maxController.clear();
                              setSheetState(() {
                                categoryId = null;
                                employerType = null;
                                salaryType = null;
                                shiftType = null;
                                cvRequired = null;
                                distance = null;
                                latitude = null;
                                longitude = null;
                                isCurrentLocation = false;
                                location = '';
                                nearMe = false;
                                workDays.clear();
                                skillIds.clear();
                                skillSearch = '';
                              });
                            },
                            child: const Text('Đặt lại'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
                        children: [
                          const _FilterSectionTitle(title: 'Lĩnh vực'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Tất cả'),
                                selected: categoryId == null,
                                onSelected: (_) {
                                  setSheetState(() => categoryId = null);
                                },
                              ),
                              ..._categories.map((category) {
                                final id = _mapText(category, 'id');
                                final name = _mapText(category, 'name');
                                return ChoiceChip(
                                  label: Text(name),
                                  selected: categoryId == id,
                                  onSelected: (_) {
                                    setSheetState(() => categoryId = id);
                                  },
                                );
                              }),
                            ],
                          ),
                          const SizedBox(height: 28),
                          const _FilterSectionTitle(
                            title: 'Loại hình chủ thuê',
                            subtitle:
                            'Chọn doanh nghiệp/cửa hàng hoặc cá nhân/hộ gia đình.',
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Tất cả'),
                                selected: employerType == null,
                                onSelected: (_) {
                                  setSheetState(() => employerType = null);
                                },
                              ),
                              ChoiceChip(
                                label: const Text('Doanh nghiệp / Cửa hàng'),
                                selected: employerType == 'COMPANY',
                                onSelected: (_) {
                                  setSheetState(() => employerType = 'COMPANY');
                                },
                              ),
                              ChoiceChip(
                                label: const Text('Cá nhân / Hộ gia đình'),
                                selected: employerType == 'INDIVIDUAL',
                                onSelected: (_) {
                                  setSheetState(
                                        () => employerType = 'INDIVIDUAL',
                                  );
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          const _FilterSectionTitle(
                            title: 'Ca làm',
                            subtitle:
                            'Ca chỉ là nhóm lọc; giờ cụ thể vẫn hiển thị trên từng công việc.',
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _choice(
                                label: '🌅 Sáng',
                                value: 'MORNING',
                                current: shiftType,
                                onSelected: (value) {
                                  setSheetState(() => shiftType = value);
                                },
                              ),
                              _choice(
                                label: '☀️ Chiều',
                                value: 'AFTERNOON',
                                current: shiftType,
                                onSelected: (value) {
                                  setSheetState(() => shiftType = value);
                                },
                              ),
                              _choice(
                                label: '🌆 Tối',
                                value: 'EVENING',
                                current: shiftType,
                                onSelected: (value) {
                                  setSheetState(() => shiftType = value);
                                },
                              ),
                              _choice(
                                label: '🌙 Đêm',
                                value: 'NIGHT',
                                current: shiftType,
                                onSelected: (value) {
                                  setSheetState(() => shiftType = value);
                                },
                              ),
                              _choice(
                                label: '🔄 Linh hoạt',
                                value: 'FLEXIBLE',
                                current: shiftType,
                                onSelected: (value) {
                                  setSheetState(() => shiftType = value);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          const _FilterSectionTitle(title: 'Ngày làm'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _dayOptions.entries.map((entry) {
                              return FilterChip(
                                label: Text(entry.value),
                                selected: workDays.contains(entry.key),
                                onSelected: (selected) {
                                  setSheetState(() {
                                    if (selected) {
                                      workDays.add(entry.key);
                                    } else {
                                      workDays.remove(entry.key);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 28),
                          const _FilterSectionTitle(title: 'Mức lương'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _choice(
                                label: '/ giờ',
                                value: 'HOURLY',
                                current: salaryType,
                                onSelected: (value) {
                                  setSheetState(() => salaryType = value);
                                },
                              ),
                              _choice(
                                label: '/ ngày',
                                value: 'DAILY',
                                current: salaryType,
                                onSelected: (value) {
                                  setSheetState(() => salaryType = value);
                                },
                              ),
                              _choice(
                                label: '/ ca',
                                value: 'SHIFT',
                                current: salaryType,
                                onSelected: (value) {
                                  setSheetState(() => salaryType = value);
                                },
                              ),
                              _choice(
                                label: '/ tháng',
                                value: 'MONTHLY',
                                current: salaryType,
                                onSelected: (value) {
                                  setSheetState(() => salaryType = value);
                                },
                              ),
                              _choice(
                                label: '/ công việc',
                                value: 'FIXED',
                                current: salaryType,
                                onSelected: (value) {
                                  setSheetState(() => salaryType = value);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: minController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Từ',
                                    hintText: '30000',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: TextField(
                                  controller: maxController,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Đến',
                                    hintText: '50000',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          const _FilterSectionTitle(
                            title: 'Vị trí',
                            subtitle:
                            'Bật GPS để lấy vị trí tự động, hoặc chọn trên bản đồ/nhập địa chỉ.',
                          ),
                          _LocationFilterCard(
                            location: location,
                            latitude: latitude,
                            longitude: longitude,
                            radiusKm: distance,
                            onChoose: () async {
                              final selection = await _showLocationPicker(
                                initialAddress: location,
                                initialLatitude: latitude,
                                initialLongitude: longitude,
                                initialRadiusKm: distance ?? 5,
                                initialIsCurrentLocation: isCurrentLocation,
                              );
                              if (selection == null) return;
                              _rememberLocation(selection);
                              setSheetState(() {
                                latitude = selection.latitude;
                                longitude = selection.longitude;
                                isCurrentLocation = selection.isCurrentLocation;
                                location = selection.address ?? '';
                                nearMe = latitude != null && longitude != null;
                                distance = selection.radiusKm;
                                if (latitude == null) {
                                  longitude = null;
                                  nearMe = false;
                                  distance = null;
                                }
                              });
                            },
                            onClear: () {
                              setSheetState(() {
                                latitude = null;
                                longitude = null;
                                isCurrentLocation = false;
                                location = '';
                                distance = null;
                                nearMe = false;
                              });
                            },
                          ),
                          const SizedBox(height: 24),
                          _FilterSectionTitle(
                            title: 'Khoảng cách',
                            subtitle: hasCoordinates
                                ? 'Giới hạn bán kính tính từ vị trí đã chọn.'
                                : 'Chọn GPS hoặc điểm trên bản đồ ở trên để lọc theo khoảng cách.',
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final km in const [
                                1.0,
                                3.0,
                                5.0,
                                10.0,
                                20.0,
                              ])
                                ChoiceChip(
                                  label: Text('Trong ${km.toInt()} km'),
                                  selected: distance == km,
                                  onSelected: hasCoordinates
                                      ? (selected) {
                                    setSheetState(() {
                                      distance = selected ? km : null;
                                      nearMe = selected;
                                    });
                                  }
                                      : null,
                                ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          const _FilterSectionTitle(title: 'CV'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: const Text('Tất cả'),
                                selected: cvRequired == null,
                                onSelected: (_) {
                                  setSheetState(() => cvRequired = null);
                                },
                              ),
                              ChoiceChip(
                                label: const Text('Không cần CV'),
                                selected: cvRequired == false,
                                onSelected: (_) {
                                  setSheetState(() => cvRequired = false);
                                },
                              ),
                              ChoiceChip(
                                label: const Text('Yêu cầu CV'),
                                selected: cvRequired == true,
                                onSelected: (_) {
                                  setSheetState(() => cvRequired = true);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 28),
                          _FilterSectionTitle(
                            title: 'Kỹ năng',
                            subtitle: skillIds.isEmpty
                                ? 'Không bắt buộc chọn kỹ năng.'
                                : 'Đã chọn ${skillIds.length} kỹ năng.',
                          ),
                          TextField(
                            decoration: const InputDecoration(
                              hintText: 'Tìm kỹ năng...',
                              prefixIcon: Icon(Icons.search_rounded),
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) {
                              setSheetState(() => skillSearch = value);
                            },
                          ),
                          const SizedBox(height: 12),
                          if (visibleSkills.isEmpty)
                            Text(
                              'Không tìm thấy kỹ năng.',
                              style: TextStyle(color: Colors.grey.shade600),
                            )
                          else
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: visibleSkills.map((skill) {
                                final id = _mapText(skill, 'id');
                                final name = _mapText(skill, 'name');
                                return FilterChip(
                                  label: Text(name),
                                  selected: skillIds.contains(id),
                                  onSelected: (selected) {
                                    setSheetState(() {
                                      if (selected) {
                                        skillIds.add(id);
                                      } else {
                                        skillIds.remove(id);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 16,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed: () {
                            var min = _parseMoney(minController.text);
                            var max = _parseMoney(maxController.text);

                            if ((min != null || max != null) &&
                                salaryType == null) {
                              salaryType = 'HOURLY';
                            }

                            if (min != null && max != null && min > max) {
                              final temp = min;
                              min = max;
                              max = temp;
                            }

                            setState(() {
                              _categoryId = categoryId;
                              _employerType = employerType;
                              _salaryType = salaryType;
                              _minSalary = min;
                              _maxSalary = max;
                              _shiftType = shiftType;
                              _workDays
                                ..clear()
                                ..addAll(workDays);
                              _skillIds
                                ..clear()
                                ..addAll(skillIds);
                              _cvRequired = cvRequired;
                              _maxDistanceKm = hasCoordinates ? distance : null;
                              _filterLatitude = latitude;
                              _filterLongitude = longitude;
                              _isCurrentLocation = isCurrentLocation;
                              _locationController.text = location.trim();
                              _nearMeOnly = nearMe && hasCoordinates;
                              if (latitude == null && _sort == 'DISTANCE') {
                                _sort = 'NEWEST';
                              }
                            });

                            Navigator.pop(sheetContext, true);
                          },
                          child: const Text('Xem kết quả'),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );

    if (result == true) {
      await Future.wait([
        _loadJobs(),
        _refreshAiSilently(),
      ]);
    }

    await Future<void>.delayed(const Duration(milliseconds: 300));
    minController.dispose();
    maxController.dispose();
  }

  // =====================================================
  // RESET FILTER
  // =====================================================

  Future<void> _resetFilters() async {
    setState(() {
      _categoryId = null;
      _employerType = null;
      _minSalary = null;
      _maxSalary = null;
      _salaryType = null;
      _shiftType = null;
      _workDays.clear();
      _skillIds.clear();
      _cvRequired = null;
      _maxDistanceKm = null;
      _filterLatitude = null;
      _filterLongitude = null;
      _isCurrentLocation = false;
      _locationController.clear();
      _nearMeOnly = false;
      _sort = 'NEWEST';
    });

    await Future.wait([
      _loadJobs(),
      _refreshAiSilently(),
    ]);
  }

  int get _activeFilterCount {
    var count = 0;
    if (_categoryId != null) count++;
    if (_employerType != null) count++;
    if (_minSalary != null || _maxSalary != null || _salaryType != null) {
      count++;
    }
    if (_shiftType != null) count++;
    if (_workDays.isNotEmpty) count++;
    if (_skillIds.isNotEmpty) count++;
    if (_cvRequired != null) count++;
    if (_maxDistanceKm != null) count++;
    if (_locationController.text.trim().isNotEmpty || _filterLatitude != null) {
      count++;
    }
    return count;
  }

  // =====================================================
  // SORT
  // =====================================================

  Future<void> _changeSort(String value) async {
    if (value == 'DISTANCE' && _filterLatitude == null) {
      final selection = await _showLocationPicker(
        initialAddress: _locationController.text,
        initialLatitude: _filterLatitude,
        initialLongitude: _filterLongitude,
        initialRadiusKm: _maxDistanceKm ?? 5,
        initialIsCurrentLocation: _isCurrentLocation,
      );
      if (selection == null || !mounted || selection.latitude == null) {
        _showSnackBar(
          'Chọn GPS hoặc vị trí trên bản đồ để sắp xếp theo khoảng cách.',
        );
        return;
      }
      setState(() {
        _filterLatitude = selection.latitude;
        _filterLongitude = selection.longitude;
        _isCurrentLocation = selection.isCurrentLocation;
        _locationController.text = selection.address ?? '';
        _nearMeOnly = true;
        _maxDistanceKm = selection.radiusKm;
      });
      _rememberLocation(selection);
      await _refreshAiSilently();
    }

    setState(() {
      _sort = value;
    });

    await _loadJobs();
  }

  String get _sortText {
    switch (_sort) {
      case 'SALARY_ASC':
        return 'Lương thấp → cao';
      case 'SALARY_DESC':
        return 'Lương cao nhất';
      case 'DISTANCE':
        return 'Gần nhất';
      case 'NEWEST':
      default:
        return 'Mới nhất';
    }
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final displayJobs = _displayJobs;
    final aiItems = _topAiRecommendations;
    final activeDotIndex =
    aiItems.isEmpty ? 0 : _aiPageIndex % aiItems.length;
    final topPadding = MediaQuery.paddingOf(context).top;

    return Stack(
      children: [
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 340,
          child: _HomeAtmosphericBackdrop(),
        ),
        RefreshIndicator(
          edgeOffset: topPadding + 12,
          onRefresh: () async {
            await Future.wait([
              _loadJobs(showLoader: false),
              _loadMeta(),
              _loadUnreadNotificationCount(),
              _loadSavedJobs(),
              _refreshAiSilently(),
            ]);
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, topPadding + 10, 16, 16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _buildHeader(),
                    const SizedBox(height: 14),
                    _buildSearchBox(),
                    const SizedBox(height: 11),
                    _buildQuickFilters(),
                    const SizedBox(height: 14),
                    _buildAssistantCta(),

                    // ===============================
                    // TOP 5 AI RECOMMENDATIONS
                    // ===============================
                    if (_aiEnabled && aiItems.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Expanded(
                            child: _SectionTitle(
                              title: '✨ Dành cho bạn',
                              subtitle:
                              'Top 5 công việc phù hợp nhất với hồ sơ.',
                            ),
                          ),
                          if (aiItems.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: List.generate(aiItems.length, (i) {
                                  final isActive = i == activeDotIndex;
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    margin: const EdgeInsets.only(left: 4),
                                    width: isActive ? 16 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: isActive
                                          ? aiColor
                                          : aiColor.withValues(alpha: 0.24),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  );
                                }),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 218,
                        child: PageView.builder(
                          controller: _aiPageController,
                          itemCount:
                          aiItems.length < 2 ? aiItems.length : null,
                          onPageChanged: (index) {
                            setState(() {
                              _aiPageIndex = index;
                            });
                          },
                          itemBuilder: (context, index) {
                            final realIndex = index % aiItems.length;
                            final recommendation = aiItems[realIndex];
                            return Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: _AiJobCard(
                                recommendation: recommendation,
                                distanceKm:
                                _distanceForJob(recommendation.job),
                                isSaved: _savedJobIds.contains(
                                  recommendation.job.id,
                                ),
                                saving: _savingJobIds.contains(
                                  recommendation.job.id,
                                ),
                                onToggleSaved: () =>
                                    _toggleSavedJob(recommendation.job),
                                onTap: () => _openJob(recommendation.job),
                              ),
                            );
                          },
                        ),
                      ),
                    ],

                    const SizedBox(height: 20),

                    // ===============================
                    // ALL JOBS HEADER
                    // ===============================
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Text(
                                    '🔥',
                                    style: TextStyle(fontSize: 17),
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'Tất cả việc làm',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$_totalJobs công việc đang mở tuyển',
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Sắp xếp',
                          initialValue: _sort,
                          onSelected: _changeSort,
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'NEWEST',
                              child: Text('Mới nhất'),
                            ),
                            PopupMenuItem(
                              value: 'DISTANCE',
                              child: Text('Gần nhất'),
                            ),
                            PopupMenuItem(
                              value: 'SALARY_DESC',
                              child: Text('Lương cao nhất'),
                            ),
                            PopupMenuItem(
                              value: 'SALARY_ASC',
                              child: Text('Lương thấp → cao'),
                            ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0F172A)
                                      .withValues(alpha: 0.03),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.sort_rounded,
                                  size: 15,
                                  color: Color(0xFF475569),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _sortText,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF1E293B),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 17,
                                  color: Color(0xFF475569),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // ===============================
                    // RESULTS
                    // ===============================
                    if (_loading)
                      const _LoadingBox()
                    else if (_error != null)
                      _ErrorBox(
                        message: _error!,
                        onRetry: () => _loadJobs(),
                      )
                    else if (displayJobs.isEmpty)
                        _EmptyBox(
                          icon: Icons.search_off_rounded,
                          title: 'Không tìm thấy việc làm',
                          description:
                          'Thử thay đổi từ khóa hoặc bỏ bớt một số bộ lọc.',
                          actionText: _activeFilterCount > 0 || _nearMeOnly
                              ? 'Xóa bộ lọc'
                              : null,
                          onAction: _activeFilterCount > 0 || _nearMeOnly
                              ? _resetFilters
                              : null,
                        )
                      else
                        ...displayJobs.map((job) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 13),
                            child: _JobCard(
                              job: job,
                              aiPercentage: _aiPercentageFor(job.id),
                              isSaved: _savedJobIds.contains(job.id),
                              saving: _savingJobIds.contains(job.id),
                              onToggleSaved: () => _toggleSavedJob(job),
                              onTap: () => _openJob(job),
                            ),
                          );
                        }),

                    const SizedBox(height: 16),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // =====================================================
  // HEADER
  // =====================================================

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.28),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.work_rounded,
            color: Colors.white,
            size: 22,
          ),
        ),
        const SizedBox(width: 11),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Xin chào 👋',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: 1),
              Text(
                'Tìm việc phù hợp hôm nay',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
        _NotificationButton(
          count: _unreadNotificationCount,
          onTap: _openNotifications,
        ),
        const SizedBox(width: 8),
        if (widget.guestMode)
          IconButton(
            tooltip: 'Tài khoản',
            onPressed: widget.onOpenProfile,
            icon: const Icon(Icons.person_outline_rounded),
            style: IconButton.styleFrom(
              backgroundColor: Colors.white,
              fixedSize: const Size(40, 40),
              padding: EdgeInsets.zero,
            ),
          )
        else
          IconButton(
            tooltip: 'Đăng xuất',
            onPressed: _logout,
            icon: const Icon(Icons.logout_rounded, size: 19),
            style: IconButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              backgroundColor: const Color(0xFFFEE2E2),
              fixedSize: const Size(40, 40),
              padding: EdgeInsets.zero,
            ),
          ),
      ],
    );
  }

  Widget _buildAssistantCta() {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  WorkerAssistantScreen(guestMode: widget.guestMode),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: [Color(0xFFDCE7FF), Color(0xFFE7E2FF)],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.85),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              const _ChopMascotBadge(),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tìm việc nhanh cùng trợ lý Chớp',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF1E293B),
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Mô tả nhu cầu bằng tiếng Việt tự nhiên...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  color: Color(0xFF2563EB),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white,
                  size: 19,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =====================================================
  // SEARCH
  // =====================================================

  Widget _buildSearchBox() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.07),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: _searchController,
        builder: (context, value, _) {
          return TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: (_) {
              _searchDebounce?.cancel();
              _loadJobs();
            },
            decoration: InputDecoration(
              hintText: 'Tìm vị trí, địa điểm, ngành nghề...',
              hintStyle:
              const TextStyle(color: Color(0xFF94A3B8), fontSize: 13.5),
              prefixIcon: const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(Icons.search_rounded, color: primaryColor, size: 22),
              ),
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                tooltip: 'Xóa',
                onPressed: _clearSearch,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 12,
                horizontal: 16,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: const BorderSide(color: primaryColor, width: 1.5),
              ),
            ),
          );
        },
      ),
    );
  }

  // =====================================================
  // QUICK FILTERS
  // =====================================================

  Widget _buildQuickFilters() {
    final nearMeLabel = _nearMeOnly && _maxDistanceKm != null
        ? 'Gần tôi • ${_maxDistanceKm!.toInt()}km'
        : 'Gần tôi';

    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        children: [
          _QuickFilterButton(
            icon: Icons.auto_awesome_rounded,
            label: _aiEnabled ? 'AI • Bật' : 'Gợi ý AI',
            selected: _aiEnabled,
            loading: _aiLoading,
            selectedColor: aiColor,
            iconColor: primaryColor,
            onTap: _toggleAi,
          ),
          const SizedBox(width: 8),
          _QuickFilterButton(
            icon: Icons.location_on_rounded,
            label: nearMeLabel,
            selected: _nearMeOnly,
            onTap: _toggleNearMe,
          ),
          const SizedBox(width: 8),
          _QuickFilterButton(
            icon: Icons.payments_outlined,
            label: _salaryQuickText,
            selected:
            _minSalary != null || _maxSalary != null || _salaryType != null,
            onTap: _showSalaryFilter,
          ),
          const SizedBox(width: 8),
          _QuickFilterButton(
            icon: Icons.tune_rounded,
            label: _activeFilterCount == 0
                ? 'Lọc'
                : 'Lọc ($_activeFilterCount)',
            selected: _activeFilterCount > 0,
            onTap: _showAdvancedFilter,
          ),
          const SizedBox(width: 8),
          _QuickFilterButton(
            icon: Icons.apartment_rounded,
            label: 'Nhà tuyển dụng',
            selected: false,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      EmployerListScreen(guestMode: widget.guestMode),
                ),
              );
            },
          ),
          if (_activeFilterCount > 0 || _nearMeOnly) ...[
            const SizedBox(width: 8),
            _QuickFilterButton(
              icon: Icons.restart_alt_rounded,
              label: 'Xóa lọc',
              selected: false,
              selectedColor: const Color(0xFFDC2626),
              onTap: _resetFilters,
            ),
          ],
        ],
      ),
    );
  }

  String get _salaryQuickText {
    final unitSuffix = switch (_salaryType) {
      'HOURLY' => '/giờ',
      'DAILY' => '/ngày',
      'SHIFT' => '/ca',
      'MONTHLY' => '/tháng',
      'FIXED' => ' trọn việc',
      _ => '',
    };

    if (_minSalary == null && _maxSalary == null) {
      if (_salaryType == 'FIXED') return 'Trọn việc';
      return unitSuffix.isEmpty ? 'Lương' : 'Lương$unitSuffix';
    }
    if (_minSalary != null && _maxSalary == null) {
      return '≥ ${_compactMoney(_minSalary!)}$unitSuffix';
    }
    if (_minSalary == null && _maxSalary != null) {
      return '≤ ${_compactMoney(_maxSalary!)}$unitSuffix';
    }
    return '${_compactMoney(_minSalary!)}-${_compactMoney(_maxSalary!)}$unitSuffix';
  }

  // =====================================================
  // JOB NAVIGATION
  // =====================================================

  Future<void> _openJob(Job job) async {
    final rec = _aiEnabled
        ? _recommendations.where((r) => r.job.id == job.id).firstOrNull
        : null;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobDetailScreen(
          job: job,
          guestMode: widget.guestMode,
          distanceKm: _distanceForJob(job),
          aiPercentage: rec?.percentage,
          aiReasons: rec?.reasons ?? const [],
        ),
      ),
    );

    if (!mounted) return;
    await _refreshAiSilently();
  }

  // =====================================================
  // HELPERS
  // =====================================================

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(message),
        ),
      );
  }

  String _friendlyError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;

      if (data is Map) {
        final message = data['message'];
        if (message is List) return message.join('\n');
        if (message != null) return message.toString();
      }

      if (data is String && data.isNotEmpty) {
        return data;
      }

      if (error.type == DioExceptionType.connectionError) {
        return 'Không thể kết nối tới máy chủ.';
      }

      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return 'Kết nối tới máy chủ quá thời gian.';
      }
    }

    return 'Không thể tải dữ liệu việc làm.';
  }

  double? _parseMoney(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  String _compactMoney(double value) {
    if (value >= 1000000) {
      final number = value / 1000000;
      return '${number.toStringAsFixed(number % 1 == 0 ? 0 : 1)}tr';
    }
    if (value >= 1000) {
      final number = value / 1000;
      return '${number.toStringAsFixed(number % 1 == 0 ? 0 : 1)}k';
    }
    return value.round().toString();
  }

  static String _mapText(Map<String, dynamic> map, String key) {
    return map[key]?.toString() ?? '';
  }

  static Widget _buildSheetHandle() {
    return Center(
      child: Container(
        width: 42,
        height: 5,
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          borderRadius: BorderRadius.circular(99),
        ),
      ),
    );
  }

  static ChoiceChip _choice({
    required String label,
    required String value,
    required String? current,
    required ValueChanged<String?> onSelected,
  }) {
    final selected = current == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(selected ? null : value),
    );
  }
}

// =======================================================
// ATMOSPHERIC SKY BACKDROP & CHOP MASCOT
// =======================================================

class _HomeAtmosphericBackdrop extends StatelessWidget {
  const _HomeAtmosphericBackdrop();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFD5E6FF),
            Color(0xFFE6F0FF),
            Color(0xFFF4F7FC),
          ],
          stops: [0.0, 0.58, 1.0],
        ),
      ),
      child: CustomPaint(
        painter: _SkylineBackdropPainter(),
      ),
    );
  }
}

class _SkylineBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final circlePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.36)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(Offset(size.width * 0.14, 52), 68, circlePaint);
    canvas.drawCircle(Offset(size.width * 0.88, 38), 54, circlePaint);

    final buildingPaint = Paint()
      ..color = const Color(0xFF93B8F8).withValues(alpha: 0.22)
      ..style = PaintingStyle.fill;

    final baseY = size.height * 0.56;
    final buildings = <Rect>[
      Rect.fromLTWH(size.width * 0.62, baseY - 26, 20, 26),
      Rect.fromLTWH(size.width * 0.68, baseY - 46, 26, 46),
      Rect.fromLTWH(size.width * 0.75, baseY - 34, 18, 34),
      Rect.fromLTWH(size.width * 0.80, baseY - 58, 28, 58),
      Rect.fromLTWH(size.width * 0.88, baseY - 40, 22, 40),
      Rect.fromLTWH(size.width * 0.94, baseY - 28, 24, 28),
    ];

    for (final rect in buildings) {
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        buildingPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ChopMascotBadge extends StatelessWidget {
  const _ChopMascotBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 32,
            height: 24,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2563EB), Color(0xFF4F46E5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                CircleAvatar(radius: 2.3, backgroundColor: Color(0xFF93C5FD)),
                CircleAvatar(radius: 2.3, backgroundColor: Color(0xFF93C5FD)),
              ],
            ),
          ),
          const Positioned(
            top: 4,
            child: Icon(
              Icons.bolt_rounded,
              size: 13,
              color: Color(0xFFF59E0B),
            ),
          ),
        ],
      ),
    );
  }
}

// =======================================================
// CONSTANTS
// =======================================================

const Map<String, String> _dayOptions = {
  'MONDAY': 'T2',
  'TUESDAY': 'T3',
  'WEDNESDAY': 'T4',
  'THURSDAY': 'T5',
  'FRIDAY': 'T6',
  'SATURDAY': 'T7',
  'SUNDAY': 'CN',
};

// =======================================================
// QUICK FILTER BUTTON
// =======================================================

class _QuickFilterButton extends StatelessWidget {
  const _QuickFilterButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.loading = false,
    this.selectedColor = const Color(0xFF2563EB),
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool loading;
  final Color selectedColor;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? selectedColor.withValues(alpha: 0.12) : Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: loading ? null : onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? selectedColor
                  : Colors.white.withValues(alpha: 0.9),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              if (loading)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: selectedColor,
                  ),
                )
              else
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? selectedColor
                      : (iconColor ?? const Color(0xFF334155)),
                ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? selectedColor : const Color(0xFF1E293B),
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
// SECTION & FILTER TITLES
// =======================================================

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
          ),
        ],
      ],
    );
  }
}

class _FilterSectionTitle extends StatelessWidget {
  const _FilterSectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

// =======================================================
// LOCATION PICKER MODELS & SHEETS
// =======================================================

class _FilterLocation {
  const _FilterLocation({
    this.latitude,
    this.longitude,
    this.address,
    this.radiusKm,
    this.isCurrentLocation = false,
  });

  final double? latitude;
  final double? longitude;
  final String? address;
  final double? radiusKm;
  final bool isCurrentLocation;
}

class _LocationHistoryEntry {
  const _LocationHistoryEntry({
    required this.label,
    this.address,
    this.latitude,
    this.longitude,
    this.radiusKm,
    this.isCurrentLocation = false,
  });

  final String label;
  final String? address;
  final double? latitude;
  final double? longitude;
  final double? radiusKm;
  final bool isCurrentLocation;
}

class _LocationPickerSheet extends StatefulWidget {
  const _LocationPickerSheet({
    required this.initialAddress,
    required this.initialLatitude,
    required this.initialLongitude,
    required this.initialRadiusKm,
    required this.history,
    required this.onGetCurrentPosition,
    required this.onPickOnMap,
    this.initialIsCurrentLocation = false,
  });

  final String initialAddress;
  final double? initialLatitude;
  final double? initialLongitude;
  final double initialRadiusKm;
  final bool initialIsCurrentLocation;
  final List<_LocationHistoryEntry> history;
  final Future<Position?> Function() onGetCurrentPosition;
  final Future<LatLng?> Function() onPickOnMap;

  @override
  State<_LocationPickerSheet> createState() => _LocationPickerSheetState();
}

class _LocationPickerSheetState extends State<_LocationPickerSheet> {
  late final TextEditingController _addressController;
  bool _gettingLocation = false;
  late bool _isCurrentLocation;
  double? _latitude;
  double? _longitude;
  late double _radiusKm;

  @override
  void initState() {
    super.initState();
    _addressController = TextEditingController(text: widget.initialAddress);
    _latitude = widget.initialLatitude;
    _longitude = widget.initialLongitude;
    _radiusKm = widget.initialRadiusKm;
    _isCurrentLocation = widget.initialIsCurrentLocation;
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentLocation() async {
    if (_gettingLocation) return;
    setState(() => _gettingLocation = true);
    try {
      final position = await widget.onGetCurrentPosition();
      if (!mounted || position == null) return;
      setState(() {
        _latitude = position.latitude;
        _longitude = position.longitude;
        _isCurrentLocation = true;
        _addressController.clear();
      });
    } finally {
      if (mounted) setState(() => _gettingLocation = false);
    }
  }

  Future<void> _chooseOnMap() async {
    final point = await widget.onPickOnMap();
    if (!mounted || point == null) return;
    setState(() {
      _latitude = point.latitude;
      _longitude = point.longitude;
      _isCurrentLocation = false;
      _addressController.clear();
    });
  }

  void _apply() {
    final address = _addressController.text.trim();
    if (address.isEmpty && (_latitude == null || _longitude == null)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Chọn GPS, điểm trên bản đồ hoặc nhập địa chỉ.'),
          ),
        );
      return;
    }
    Navigator.pop(
      context,
      _FilterLocation(
        address: address.isEmpty ? null : address,
        latitude: _latitude,
        longitude: _longitude,
        radiusKm: _latitude != null && _longitude != null ? _radiusKm : null,
        isCurrentLocation: _isCurrentLocation,
      ),
    );
  }

  void _selectHistory(_LocationHistoryEntry entry) {
    setState(() {
      _addressController.text = entry.address ?? '';
      _latitude = entry.latitude;
      _longitude = entry.longitude;
      _radiusKm = entry.radiusKm ?? _radiusKm;
      _isCurrentLocation = entry.isCurrentLocation;
    });
  }

  @override
  Widget build(BuildContext context) {
    final hasCoordinates = _latitude != null && _longitude != null;
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.9,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboardInset),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Chọn vị trí làm việc',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                children: [
                  TextField(
                    controller: _addressController,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) {
                      if (_latitude != null || _longitude != null) {
                        setState(() {
                          _latitude = null;
                          _longitude = null;
                          _isCurrentLocation = false;
                        });
                      }
                    },
                    onSubmitted: (_) => _apply(),
                    decoration: InputDecoration(
                      hintText: 'Nhập địa chỉ, quận/huyện hoặc tỉnh/thành',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: IconButton(
                        tooltip: 'Dùng vị trí hiện tại',
                        onPressed:
                        _gettingLocation ? null : _useCurrentLocation,
                        icon: _gettingLocation
                            ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                          ),
                        )
                            : const Icon(Icons.my_location_rounded),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _chooseOnMap,
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Chọn vị trí trên bản đồ'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      alignment: Alignment.centerLeft,
                    ),
                  ),
                  if (hasCoordinates) ...[
                    const SizedBox(height: 8),
                    Text(
                      _isCurrentLocation
                          ? 'Đang dùng vị trí hiện tại'
                          : 'Đã chọn điểm trên bản đồ',
                      style: const TextStyle(
                        color: Color(0xFF15803D),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (widget.history.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'Tìm kiếm gần đây',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...widget.history.map(
                          (entry) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(
                          Icons.history_rounded,
                          color: Color(0xFF64748B),
                        ),
                        title: Text(
                          entry.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(
                          Icons.north_west_rounded,
                          size: 18,
                        ),
                        onTap: () => _selectHistory(entry),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Bán kính tìm việc',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        hasCoordinates
                            ? '${_radiusKm.toInt()} km'
                            : 'Chọn GPS/bản đồ',
                        style: TextStyle(
                          color: hasCoordinates
                              ? const Color(0xFF2563EB)
                              : Colors.grey.shade600,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [5, 10, 15, 20].map((radius) {
                      return ChoiceChip(
                        label: Text('$radius km'),
                        selected: _radiusKm == radius.toDouble(),
                        onSelected: hasCoordinates
                            ? (_) =>
                            setState(() => _radiusKm = radius.toDouble())
                            : null,
                      );
                    }).toList(),
                  ),
                  if (!hasCoordinates)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Bán kính cần tọa độ GPS hoặc điểm đã chọn trên bản đồ.',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 14,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: FilledButton(
                  onPressed: _apply,
                  child: const Text('Áp dụng vị trí'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocationFilterCard extends StatelessWidget {
  const _LocationFilterCard({
    required this.location,
    required this.latitude,
    required this.longitude,
    required this.radiusKm,
    required this.onChoose,
    required this.onClear,
  });

  final String location;
  final double? latitude;
  final double? longitude;
  final double? radiusKm;
  final VoidCallback onChoose;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final address = location.trim();
    final hasCoordinates = latitude != null && longitude != null;
    final hasLocation = address.isNotEmpty || hasCoordinates;
    final detail = address.isNotEmpty
        ? address
        : hasCoordinates
        ? '${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)}'
        : 'Chưa chọn vị trí';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFF2563EB),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hasCoordinates
                          ? radiusKm == null
                          ? 'Có thể dùng để sắp xếp theo khoảng cách'
                          : 'Tìm trong bán kính ${radiusKm!.toInt()} km'
                          : address.isNotEmpty
                          ? 'Tìm theo tên địa chỉ/khu vực'
                          : 'Chọn GPS, bản đồ hoặc nhập địa chỉ',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: onChoose,
                  icon: const Icon(Icons.edit_location_alt_outlined),
                  label: Text(hasLocation ? 'Đổi vị trí' : 'Chọn vị trí'),
                ),
              ),
              if (hasLocation) ...[
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Xóa vị trí',
                  onPressed: onClear,
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// =======================================================
// SPACIOUS JOB CARD (ALL JOBS LIST)
// =======================================================

class _JobCard extends StatelessWidget {
  const _JobCard({
    required this.job,
    required this.onTap,
    required this.isSaved,
    required this.saving,
    required this.onToggleSaved,
    this.aiPercentage,
  });

  final Job job;
  final VoidCallback onTap;
  final int? aiPercentage;
  final bool isSaved;
  final bool saving;
  final VoidCallback onToggleSaved;

  String _cleanAddress(String? raw) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) return 'Chưa cập nhật địa điểm';
    return text.replaceFirst(
      RegExp(r',?\s*Việt Nam$', caseSensitive: false),
      '',
    );
  }

  @override
  Widget build(BuildContext context) {
    final addressText = _cleanAddress(job.location);
    final hasDistance = job.distanceKm != null;
    final scheduleText = job.compactScheduleText;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0F172A).withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CompanyLogo(
                    imageUrl: job.employerAvatarUrl,
                    name: job.employerName,
                    icon: _categoryIcon(job.categoryName),
                    size: 56,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                job.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                  height: 1.28,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 28,
                              height: 28,
                              child: IconButton(
                                tooltip: isSaved ? 'Bỏ lưu' : 'Lưu công việc',
                                onPressed: saving ? null : onToggleSaved,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                icon: saving
                                    ? const SizedBox(
                                  width: 15,
                                  height: 15,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                    : Icon(
                                  isSaved
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                  color: isSaved
                                      ? const Color(0xFF2563EB)
                                      : const Color(0xFF64748B),
                                  size: 22,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                job.employerName ?? 'Nhà tuyển dụng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (job.employerVerified) ...[
                              const SizedBox(width: 5),
                              const Icon(
                                Icons.verified_rounded,
                                color: Color(0xFF2563EB),
                                size: 15,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 9),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: hasDistance
                                  ? const Color(0xFF2563EB)
                                  : const Color(0xFF64748B),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                addressText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF334155),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (hasDistance) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '${job.distanceKm!.toStringAsFixed(1)} km',
                                  style: const TextStyle(
                                    color: Color(0xFF2563EB),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.monetization_on_outlined,
                              size: 16,
                              color: Color(0xFF16A34A),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                job.salaryText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF15803D),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (job.postedAgoText.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            job.postedAgoText,
                            style: const TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(
                height: 1,
                thickness: 1,
                color: Color(0xFFF1F5F9),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (aiPercentage != null)
                    _AiMatchPill(percentage: aiPercentage!),
                  _CardBottomTag(
                    text: job.cvText,
                    backgroundColor: job.cvRequired
                        ? const Color(0xFFFEF3C7)
                        : const Color(0xFFEFF6FF),
                    textColor: job.cvRequired
                        ? const Color(0xFFB45309)
                        : const Color(0xFF1D4ED8),
                  ),
                  if (scheduleText.isNotEmpty)
                    _CardBottomTag(
                      icon: Icons.schedule_rounded,
                      text: scheduleText,
                      backgroundColor: const Color(0xFFF8FAFC),
                      textColor: const Color(0xFF475569),
                      borderColor: const Color(0xFFE2E8F0),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _categoryIcon(String? category) {
    final value = category?.toLowerCase() ?? '';

    if (value.contains('ăn') ||
        value.contains('phục vụ') ||
        value.contains('f&b')) {
      return Icons.restaurant_rounded;
    }
    if (value.contains('bán')) return Icons.storefront_rounded;
    if (value.contains('giáo') || value.contains('gia sư')) {
      return Icons.school_rounded;
    }
    if (value.contains('giao') || value.contains('vận chuyển')) {
      return Icons.delivery_dining_rounded;
    }
    if (value.contains('sự kiện')) return Icons.celebration_rounded;
    if (value.contains('it') || value.contains('công nghệ')) {
      return Icons.computer_rounded;
    }

    return Icons.work_rounded;
  }
}

class _CardBottomTag extends StatelessWidget {
  const _CardBottomTag({
    required this.text,
    required this.backgroundColor,
    required this.textColor,
    this.borderColor,
    this.icon,
  });

  final String text;
  final Color backgroundColor;
  final Color textColor;
  final Color? borderColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: textColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =======================================================
// AI SPOTLIGHT CARD (TOP 5)
// =======================================================

class _AiJobCard extends StatelessWidget {
  const _AiJobCard({
    required this.recommendation,
    required this.onTap,
    required this.isSaved,
    required this.saving,
    required this.onToggleSaved,
    this.distanceKm,
  });

  final JobRecommendation recommendation;
  final VoidCallback onTap;
  final bool isSaved;
  final bool saving;
  final VoidCallback onToggleSaved;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final job = recommendation.job;
    final scheduleText = job.compactScheduleText;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: const Color(0xFF7C3AED).withValues(alpha: 0.28),
            ),
            gradient: LinearGradient(
              colors: [
                Colors.white,
                const Color(0xFF7C3AED).withValues(alpha: 0.04),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF7C3AED).withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CompanyLogo(
                    imageUrl: job.employerAvatarUrl,
                    name: job.employerName,
                    icon: _JobCard._categoryIcon(job.categoryName),
                    size: 46,
                    showAiBadge: true,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          job.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                job.employerName ?? 'Nhà tuyển dụng',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            if (job.employerVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                color: Color(0xFF2563EB),
                                size: 14,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _AiMatchPill(
                        percentage: recommendation.percentage,
                        emphasize: true,
                      ),
                      const SizedBox(width: 2),
                      SizedBox(
                        width: 28,
                        height: 28,
                        child: IconButton(
                          tooltip: isSaved ? 'Bỏ lưu' : 'Lưu công việc',
                          onPressed: saving ? null : onToggleSaved,
                          padding: EdgeInsets.zero,
                          icon: saving
                              ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                              : Icon(
                            isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            size: 19,
                            color: isSaved
                                ? const Color(0xFF7C3AED)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _JobInfoRow(
                icon: Icons.payments_outlined,
                text: job.salaryText,
                highlighted: true,
              ),
              const SizedBox(height: 4),
              _JobLocationRow(
                location: job.location,
                distanceKm: distanceKm ?? job.distanceKm,
              ),
              if (scheduleText.isNotEmpty) ...[
                const SizedBox(height: 4),
                _JobInfoRow(
                  icon: Icons.schedule_rounded,
                  text: scheduleText,
                ),
              ],
              const Spacer(),
              if (recommendation.reasons.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: recommendation.reasons
                      .take(2)
                      .map((reason) => _JobTag(text: reason, ai: true))
                      .toList(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AiMatchPill extends StatelessWidget {
  const _AiMatchPill({required this.percentage, this.emphasize = false});

  final int percentage;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final isHigh = percentage >= 80;
    final bgColor = emphasize || isHigh
        ? const Color(0xFF7C3AED)
        : const Color(0xFF7C3AED).withValues(alpha: 0.1);
    final fgColor = emphasize || isHigh ? Colors.white : const Color(0xFF7C3AED);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome_rounded, size: 11.5, color: fgColor),
          const SizedBox(width: 3),
          Text(
            '$percentage%',
            style: TextStyle(
              color: fgColor,
              fontWeight: FontWeight.w800,
              fontSize: 11.5,
            ),
          ),
        ],
      ),
    );
  }
}

// =======================================================
// LOCATION + PINNED DISTANCE ROW
// =======================================================

class _JobLocationRow extends StatelessWidget {
  const _JobLocationRow({
    this.location,
    this.distanceKm,
  });

  final String? location;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final cleanAddress = (location?.trim() ?? '').replaceFirst(
      RegExp(r',?\s*Việt Nam$', caseSensitive: false),
      '',
    );
    final hasAddress = cleanAddress.isNotEmpty;
    final hasDistance = distanceKm != null;
    final distanceLabel =
    hasDistance ? '${distanceKm!.toStringAsFixed(1)} km' : null;

    return Row(
      children: [
        Icon(
          Icons.location_on_outlined,
          size: 15,
          color: hasDistance ? const Color(0xFF2563EB) : Colors.grey.shade500,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            hasAddress
                ? cleanAddress
                : (distanceLabel ?? 'Chưa cập nhật địa điểm'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 12.5,
            ),
          ),
        ),
        if (hasDistance && hasAddress) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.near_me_rounded,
                  size: 10,
                  color: Color(0xFF2563EB),
                ),
                const SizedBox(width: 3),
                Text(
                  distanceLabel!,
                  style: const TextStyle(
                    color: Color(0xFF2563EB),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// =======================================================
// COMPANY LOGO
// =======================================================

class _CompanyLogo extends StatelessWidget {
  const _CompanyLogo({
    required this.icon,
    this.imageUrl,
    this.name,
    this.size = 56,
    this.showAiBadge = false,
  });

  final IconData icon;
  final String? imageUrl;
  final String? name;
  final double size;
  final bool showAiBadge;

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = ApiConstants.resolveUrl(imageUrl?.trim());
    final Widget avatar = resolvedUrl != null && resolvedUrl.isNotEmpty
        ? Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
        color: Colors.white,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12.8),
        child: Image.network(
          resolvedUrl,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _fallback(),
        ),
      ),
    )
        : _fallback();

    if (!showAiBadge) return avatar;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        avatar,
        Positioned(
          right: -3,
          bottom: -3,
          child: Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFF9333EA)],
              ),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 1.5),
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Colors.white,
              size: 10,
            ),
          ),
        ),
      ],
    );
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.business_center_rounded,
        color: const Color(0xFF2563EB),
        size: size * 0.5,
      ),
    );
  }
}

// =======================================================
// INFO ROW & TAG
// =======================================================

class _JobInfoRow extends StatelessWidget {
  const _JobInfoRow({
    required this.icon,
    required this.text,
    this.highlighted = false,
  });

  final IconData icon;
  final String text;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 15,
          color: highlighted ? const Color(0xFF16A34A) : Colors.grey.shade500,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: highlighted
                  ? const Color(0xFF15803D)
                  : Colors.grey.shade600,
              fontSize: 12.5,
              fontWeight: highlighted ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}

class _JobTag extends StatelessWidget {
  const _JobTag({required this.text, this.ai = false});

  final String text;
  final bool ai;

  @override
  Widget build(BuildContext context) {
    final color = ai ? const Color(0xFF7C3AED) : const Color(0xFF2563EB);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// =======================================================
// NOTIFICATION & STATES
// =======================================================

class _NotificationButton extends StatelessWidget {
  const _NotificationButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 1,
      shadowColor: const Color(0xFF0F172A).withValues(alpha: 0.08),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              const Center(
                child: Icon(
                  Icons.notifications_none_rounded,
                  size: 22,
                  color: Color(0xFF1E293B),
                ),
              ),
              if (count > 0)
                Positioned(
                  right: -2,
                  top: -3,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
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
        ),
      ),
    );
  }
}

class _LoadingBox extends StatelessWidget {
  const _LoadingBox();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(35),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Center(child: CircularProgressIndicator()),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({
    required this.icon,
    required this.title,
    required this.description,
    this.actionText,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          if (actionText != null && onAction != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(onPressed: onAction, child: Text(actionText!)),
          ],
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 40,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    );
  }
}
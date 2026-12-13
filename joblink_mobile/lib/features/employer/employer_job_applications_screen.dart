
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;

import '../../services/cv_assistant_service.dart';
import '../../services/employer_application_service.dart';
import '../../widgets/app_avatar.dart';
import 'applicant_cv_viewer_screen.dart';
import 'employer_application_detail_screen.dart';

class EmployerJobApplicationsScreen extends StatefulWidget {
  const EmployerJobApplicationsScreen({
    super.key,
    required this.jobId,
    required this.jobTitle,
  });

  final String jobId;
  final String jobTitle;

  @override
  State<EmployerJobApplicationsScreen> createState() =>
      _EmployerJobApplicationsScreenState();
}

class _EmployerJobApplicationsScreenState
    extends State<EmployerJobApplicationsScreen> {
  static const Color _background = Color(0xFFF6F8FC);

  final EmployerApplicationService _service = EmployerApplicationService();
  final CvAssistantService _cvAssistant = CvAssistantService();
  final TextEditingController _searchCtrl = TextEditingController();

  List<Map<String, dynamic>> _applications = [];

  String _statusFilter = 'ALL';
  String _searchQuery = '';

  bool _loading = true;
  bool _exporting = false;
  String? _error;

  String get _starCacheKey => 'starred_applications_${widget.jobId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // =====================================================
  // TẢI DANH SÁCH ỨNG VIÊN
  // =====================================================

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final rawApplications =
      await _service.getJobApplications(widget.jobId);

      final applications = rawApplications
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      final prefs = await SharedPreferences.getInstance();

      final cachedStarIds =
      (prefs.getStringList(_starCacheKey) ?? <String>[]).toSet();

      for (final app in applications) {
        final id = app['id']?.toString() ?? '';

        if (app['isStarred'] == null && cachedStarIds.contains(id)) {
          app['isStarred'] = true;
        }
      }

      if (!mounted) return;

      setState(() {
        _applications = applications;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = 'Không thể tải danh sách ứng viên';
      });

      debugPrint('Load employer applications failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // =====================================================
  // LƯU TRẠNG THÁI ĐÁNH DẤU
  // =====================================================

  Future<void> _syncStarCache() async {
    final prefs = await SharedPreferences.getInstance();

    final starredIds = _applications
        .where((app) => app['isStarred'] == true)
        .map((app) => app['id']?.toString() ?? '')
        .where((id) => id.isNotEmpty)
        .toList();

    await prefs.setStringList(_starCacheKey, starredIds);
  }

  Future<void> _toggleStar(Map<String, dynamic> application) async {
    final id = application['id']?.toString();

    if (id == null || id.isEmpty) return;

    final previous = application['isStarred'] == true;
    final next = !previous;

    setState(() {
      application['isStarred'] = next;
    });

    await _syncStarCache();

    try {
      await _service.toggleApplicationStar(
        applicationId: id,
        isStarred: next,
      );
    } on DioException catch (e) {
      // Backend chưa hỗ trợ API đánh dấu thì giữ trạng thái cục bộ.
      if (e.response?.statusCode != 404 && mounted) {
        setState(() {
          application['isStarred'] = previous;
        });

        await _syncStarCache();
        _showSnack('Không thể cập nhật đánh dấu');
      }
    } catch (e) {
      debugPrint('Toggle star error: $e');
    }
  }

  // =====================================================
  // CẬP NHẬT TRẠNG THÁI ỨNG VIÊN
  // =====================================================

  Future<void> _updateStatusFromViewer(
      Map<String, dynamic> application,
      String newStatus,
      ) async {
    final id = application['id']?.toString();

    if (id == null || id.isEmpty) return;

    final previous = application['status']?.toString() ?? 'APPLIED';

    setState(() {
      application['status'] = newStatus;
    });

    try {
      await _service.updateApplicationStatus(
        applicationId: id,
        status: newStatus,
      );

      if (!mounted) return;

      _showSnack(
        newStatus == 'ACCEPTED'
            ? 'Đã chấp nhận ứng viên'
            : 'Đã cập nhật trạng thái hồ sơ',
      );
    } on DioException catch (e) {
      if (!mounted) return;

      setState(() {
        application['status'] = previous;
      });

      final data = e.response?.data;
      final msg = data is Map ? data['message']?.toString() : null;

      _showSnack(msg ?? 'Cập nhật trạng thái thất bại');
    } catch (e) {
      if (!mounted) return;

      setState(() {
        application['status'] = previous;
      });

      _showSnack('Cập nhật trạng thái thất bại');
      debugPrint('Update application status error: $e');
    }
  }

  // =====================================================
  // XỬ LÝ CV
  // =====================================================

  bool _hasCv(Map<String, dynamic> application) {
    final cv = _asMap(application['cv']);

    return (application['cvId'] != null &&
        application['cvId'].toString().trim().isNotEmpty) ||
        (cv != null &&
            ((cv['fileUrl'] ?? cv['url'])?.toString().trim().isNotEmpty ??
                false)) ||
        (application['cvUrl'] != null &&
            application['cvUrl'].toString().trim().isNotEmpty);
  }

  Future<void> _openExternalCvFallback(
      Map<String, dynamic> application,
      ) async {
    final cv = _asMap(application['cv']);

    final cvId = (application['cvId'] ?? cv?['id'])?.toString();

    final cvUrl =
    (cv?['fileUrl'] ?? cv?['url'] ?? application['cvUrl'])?.toString();

    final cvName = cv?['fileName']?.toString();

    try {
      await _cvAssistant.openCv(
        cvId: cvId,
        fileName: cvName,
        directUrl: cvUrl,
      );
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _openApplicantCv(
      Map<String, dynamic> application,
      ) async {
    final cvApps = _filteredApplications.where(_hasCv).toList();

    if (cvApps.isEmpty) {
      _showSnack('Ứng viên chưa đính kèm CV');
      return;
    }

    final targetId = application['id']?.toString();

    final initialIndex = cvApps.indexWhere(
          (item) => item['id']?.toString() == targetId,
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ApplicantCvViewerScreen(
          applications: cvApps,
          initialIndex: initialIndex >= 0 ? initialIndex : 0,
          resolveFileUrl: _service.resolveFileUrl,
          onToggleStar: _toggleStar,
          onUpdateStatus: _updateStatusFromViewer,
          onOpenExternalFallback: _openExternalCvFallback,
        ),
      ),
    );

    if (mounted) {
      setState(() {});
    }
  }

  // =====================================================
  // XUẤT EXCEL
  // =====================================================

  void _showExportBottomSheet() {
    final starredList = _applications
        .where((app) => app['isStarred'] == true)
        .toList();

    final currentFiltered = _filteredApplications;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(22),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Xuất danh sách ứng viên (Excel)',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Chọn nhóm dữ liệu bạn muốn xuất ra file .xlsx:',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 14),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _sheetIcon(
                  Icons.groups_rounded,
                  const Color(0xFF2563EB),
                ),
                title: Text(
                  'Tất cả ứng viên (${_applications.length})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Xuất toàn bộ hồ sơ đã ứng tuyển'),
                onTap: () {
                  Navigator.pop(ctx);
                  _exportApplicationsToExcel(
                    _applications,
                    suffix: 'tat_ca',
                  );
                },
              ),

              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _sheetIcon(
                  Icons.star_rounded,
                  const Color(0xFFD97706),
                ),
                title: Text(
                  'Ứng viên đã đánh dấu (${starredList.length})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Chỉ xuất các hồ sơ đã gắn sao ưu tiên',
                ),
                enabled: starredList.isNotEmpty,
                onTap: () {
                  Navigator.pop(ctx);
                  _exportApplicationsToExcel(
                    starredList,
                    suffix: 'da_danh_dau',
                  );
                },
              ),

              if (_statusFilter != 'ALL' || _searchQuery.isNotEmpty)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: _sheetIcon(
                    Icons.filter_list_rounded,
                    const Color(0xFF16A34A),
                  ),
                  title: Text(
                    'Danh sách đang lọc (${currentFiltered.length})',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: const Text(
                    'Xuất đúng danh sách hiển thị hiện tại',
                  ),
                  enabled: currentFiltered.isNotEmpty,
                  onTap: () {
                    Navigator.pop(ctx);
                    _exportApplicationsToExcel(
                      currentFiltered,
                      suffix: 'dang_loc',
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheetIcon(IconData icon, Color color) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: color),
    );
  }

  Future<void> _exportApplicationsToExcel(
      List<Map<String, dynamic>> list, {
        required String suffix,
      }) async {
    if (list.isEmpty) {
      _showSnack('Không có dữ liệu ứng viên để xuất');
      return;
    }

    if (_exporting) return;

    setState(() {
      _exporting = true;
    });

    try {
      final workbook = xlsio.Workbook();
      final sheet = workbook.worksheets[0];

      sheet.name = 'Ung_Vien';

      const headers = [
        'STT',
        'Họ và tên',
        'Số điện thoại',
        'Email',
        'Đánh dấu',
        'Trạng thái',
        'Chi nhánh đăng ký',
        'Ca đăng ký',
        'Khoảng cách (km)',
        'Điểm AI (%)',
        'Ngày nộp',
        'Link CV',
        'Lời nhắn',
      ];

      final headerStyle = workbook.styles.add('HeaderStyle');

      headerStyle.bold = true;
      headerStyle.fontColor = '#FFFFFF';
      headerStyle.backColor = '#2563EB';
      headerStyle.hAlign = xlsio.HAlignType.center;
      headerStyle.vAlign = xlsio.VAlignType.center;

      for (int col = 0; col < headers.length; col++) {
        sheet.getRangeByIndex(1, col + 1).setText(headers[col]);
      }

      final headerRange = sheet.getRangeByIndex(
        1,
        1,
        1,
        headers.length,
      );

      headerRange.cellStyle = headerStyle;
      headerRange.rowHeight = 24;

      for (int i = 0; i < list.length; i++) {
        final app = list[i];
        final row = i + 2;

        final worker = _asMap(app['worker']);
        final user = _asMap(worker?['user']);
        final match = _asMap(app['candidateMatch']);
        final cv = _asMap(app['cv']);

        final name = _CandidateCard._firstText([
          worker?['fullName'],
          worker?['name'],
          user?['email'],
        ]) ??
            'Ứng viên';

        final phone = _CandidateCard._text(worker?['phone']) ?? '';
        final email = _CandidateCard._text(user?['email']) ?? '';

        final isStarred = app['isStarred'] == true;

        final statusText = _statusLabel(
          _CandidateCard._text(app['status']) ?? 'APPLIED',
        );

        final branches =
        _CandidateCard._extractBranchLabels(app).join(', ');

        final shifts =
        _CandidateCard._extractShiftLabels(app).join(', ');

        final distance = _CandidateCard._distanceKm(app, match);
        final aiScore = _CandidateCard._matchScore(match);

        final appliedDate = _formatDate(
          (app['appliedAt'] ?? app['createdAt'])?.toString(),
        );

        final rawCvUrl =
        (cv?['fileUrl'] ?? cv?['url'] ?? app['cvUrl'])
            ?.toString()
            .trim();

        final fullCvUrl = rawCvUrl != null && rawCvUrl.isNotEmpty
            ? _service.resolveFileUrl(rawCvUrl)
            : '';

        final note = _CandidateCard._text(app['note']) ?? '';

        sheet.getRangeByIndex(row, 1).setNumber((i + 1).toDouble());
        sheet.getRangeByIndex(row, 2).setText(name);
        sheet.getRangeByIndex(row, 3).setText(phone);
        sheet.getRangeByIndex(row, 4).setText(email);

        sheet.getRangeByIndex(row, 5).setText(
          isStarred ? 'Đã đánh dấu' : '',
        );

        sheet.getRangeByIndex(row, 6).setText(statusText);
        sheet.getRangeByIndex(row, 7).setText(branches);
        sheet.getRangeByIndex(row, 8).setText(shifts);

        sheet.getRangeByIndex(row, 9).setText(
          distance != null ? distance.toStringAsFixed(1) : '',
        );

        sheet.getRangeByIndex(row, 10).setText(
          aiScore != null ? '${aiScore.toStringAsFixed(0)}%' : '',
        );

        sheet.getRangeByIndex(row, 11).setText(appliedDate);
        sheet.getRangeByIndex(row, 12).setText(fullCvUrl);
        sheet.getRangeByIndex(row, 13).setText(note);
      }

      for (int col = 1; col <= headers.length; col++) {
        sheet.autoFitColumn(col);
      }

      final bytes = workbook.saveAsStream();
      workbook.dispose();

      final tempDir = await getTemporaryDirectory();

      final safeTitle = widget.jobTitle
          .replaceAll(RegExp(r'[^\w\s-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), '_');

      final fileName =
          'UngVien_${safeTitle.isEmpty ? widget.jobId : safeTitle}_$suffix.xlsx';

      final file = File('${tempDir.path}/$fileName');

      await file.writeAsBytes(bytes, flush: true);

      if (!mounted) return;

      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              file.path,
              mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          subject: 'Danh sách ứng viên - ${widget.jobTitle}',
        ),
      );
    } catch (e) {
      debugPrint('Export Excel error: $e');
      _showSnack('Xuất file Excel thất bại, vui lòng thử lại');
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
        });
      }
    }
  }

  // =====================================================
  // LỌC DANH SÁCH ỨNG VIÊN
  // =====================================================

  List<Map<String, dynamic>> get _acceptedApplications {
    return _applications
        .where((app) => app['status'] == 'ACCEPTED')
        .toList();
  }

  List<Map<String, dynamic>> get _filteredApplications {
    return _applications.where((app) {
      final matchesStatus = switch (_statusFilter) {
        'ALL' => true,
        'STARRED' => app['isStarred'] == true,
        _ => (app['status']?.toString() ?? 'APPLIED') == _statusFilter,
      };

      if (!matchesStatus) return false;

      if (_searchQuery.isEmpty) return true;

      final q = _searchQuery.toLowerCase();

      final worker = _asMap(app['worker']);
      final user = _asMap(worker?['user']);

      final name = (
          worker?['fullName'] ??
              worker?['name'] ??
              ''
      ).toString().toLowerCase();

      final email = (user?['email'] ?? '').toString().toLowerCase();
      final phone = (worker?['phone'] ?? '').toString().toLowerCase();

      final branches = _CandidateCard
          ._extractBranchLabels(app)
          .join(' ')
          .toLowerCase();

      return name.contains(q) ||
          email.contains(q) ||
          phone.contains(q) ||
          branches.contains(q);
    }).toList();
  }

  // =====================================================
  // TẠO NHÓM CHAT
  // =====================================================

  Future<void> _createGroupChat() async {
    final acceptedWorkers = _acceptedApplications;

    if (acceptedWorkers.isEmpty) return;

    final nameController = TextEditingController();
    String groupName = '';

    try {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Tạo nhóm làm việc'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bạn đang tạo nhóm chat cho ${acceptedWorkers.length} ứng viên đã được nhận.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Tên nhóm (Không bắt buộc)',
                  hintText: 'Ví dụ: Nhóm ca tối 18h',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A),
              ),
              child: const Text('Tạo nhóm'),
            ),
          ],
        ),
      );

      groupName = nameController.text.trim();

      if (confirm != true || !mounted) return;
    } finally {
      nameController.dispose();
    }

    final workerIds = acceptedWorkers
        .map((app) {
      final worker = _asMap(app['worker']);
      final user = _asMap(worker?['user']);

      return user?['id']?.toString() ?? '';
    })
        .where((id) => id.isNotEmpty)
        .toList();

    if (workerIds.isEmpty) {
      _showSnack('Không tìm thấy thông tin tài khoản ứng viên');
      return;
    }

    try {
      await _service.createSelectedGroup(
        jobId: widget.jobId,
        groupName: groupName,
        workerUserIds: workerIds,
      );

      if (!mounted) return;

      _showSnack(
        'Đã tạo nhóm làm việc thành công. Hãy kiểm tra mục Tin nhắn.',
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map ? data['message']?.toString() : null;

      _showSnack(msg ?? 'Lỗi khi tạo nhóm');
    } catch (e) {
      debugPrint('Create group error: $e');
      _showSnack('Không thể tạo nhóm');
    }
  }

  // =====================================================
  // TIỆN ÍCH
  // =====================================================

  void _showSnack(String msg) {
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

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return null;
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'REVIEWING':
        return 'Đang xem xét';
      case 'WAITLIST':
        return 'Hàng chờ';
      case 'ACCEPTED':
        return 'Đã nhận';
      case 'REJECTED':
        return 'Từ chối';
      case 'WITHDRAWN':
        return 'Đã rút đơn';
      default:
        return 'Mới nộp';
    }
  }

  String _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return '';

    final dt = DateTime.tryParse(raw)?.toLocal();

    if (dt == null) return raw;

    return '${dt.day.toString().padLeft(2, '0')}/'
        '${dt.month.toString().padLeft(2, '0')}/'
        '${dt.year}';
  }

  // =====================================================
  // GIAO DIỆN CHÍNH
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final acceptedCount = _acceptedApplications.length;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: const Color(0xFFE2E8F0),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Danh sách ứng viên',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              widget.jobTitle,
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
          if (_applications.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: TextButton.icon(
                onPressed: _exporting ? null : _showExportBottomSheet,
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFFECFDF5),
                  foregroundColor: const Color(0xFF15803D),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _exporting
                    ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                  ),
                )
                    : const Icon(
                  Icons.table_view_rounded,
                  size: 17,
                ),
                label: const Text(
                  'Xuất Excel',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
            icon: const Icon(
              Icons.refresh_rounded,
              size: 22,
              color: Color(0xFF334155),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      floatingActionButton: acceptedCount > 0
          ? FloatingActionButton.extended(
        onPressed: _createGroupChat,
        backgroundColor: const Color(0xFF16A34A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        icon: const Icon(
          Icons.group_add_rounded,
          color: Colors.white,
        ),
        label: Text(
          'Tạo nhóm ($acceptedCount)',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
      )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  // =====================================================
  // NỘI DUNG DANH SÁCH
  // =====================================================

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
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
        ],
      );
    }

    if (_applications.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(
                    Icons.person_search_outlined,
                    size: 30,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Chưa có ứng viên',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Các ứng viên nộp hồ sơ vào "${widget.jobTitle}" sẽ xuất hiện tại đây.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFF64748B),
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final starredCount =
        _applications.where((app) => app['isStarred'] == true).length;

    final newCount = _applications
        .where(
          (app) => (app['status']?.toString() ?? 'APPLIED') == 'APPLIED',
    )
        .length;

    final acceptedCount = _acceptedApplications.length;

    final visibleApplications = _filteredApplications;

    final filters = <(String, String, int, bool)>[
      ('ALL', 'Tất cả', _applications.length, false),
      ('STARRED', 'Đã đánh dấu', starredCount, true),
      ('APPLIED', 'Mới', newCount, false),
      (
      'WAITLIST',
      'Hàng chờ',
      _applications.where((a) => a['status'] == 'WAITLIST').length,
      false,
      ),
      ('ACCEPTED', 'Đã nhận', acceptedCount, false),
      (
      'REJECTED',
      'Từ chối',
      _applications.where((a) => a['status'] == 'REJECTED').length,
      false,
      ),
    ];

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
      itemCount: visibleApplications.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // TÌM KIẾM
              TextField(
                controller: _searchCtrl,
                onChanged: (val) {
                  setState(() {
                    _searchQuery = val.trim();
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Tìm theo tên, email, SĐT, chi nhánh...',
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: Color(0xFF64748B),
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();

                      setState(() {
                        _searchQuery = '';
                      });
                    },
                  )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                      color: Color(0xFFE2E8F0),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // THỐNG KÊ NHANH
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      'Tổng: ${_applications.length} ứng viên',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const Spacer(),
                    if (starredCount > 0) ...[
                      _MiniCounterPill(
                        label: '$starredCount đã đánh dấu',
                        bg: const Color(0xFFFEF3C7),
                        fg: const Color(0xFFD97706),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (newCount > 0) ...[
                      _MiniCounterPill(
                        label: '$newCount mới',
                        bg: const Color(0xFFEFF6FF),
                        fg: const Color(0xFF2563EB),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (acceptedCount > 0)
                      _MiniCounterPill(
                        label: '$acceptedCount đã nhận',
                        bg: const Color(0xFFECFDF5),
                        fg: const Color(0xFF16A34A),
                      ),
                  ],
                ),
              ),

              const SizedBox(height: 10),

              // BỘ LỌC
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: filters.map((item) {
                    final key = item.$1;
                    final label = item.$2;
                    final count = item.$3;
                    final isStarFilter = item.$4;
                    final selected = _statusFilter == key;

                    return Padding(
                      padding: const EdgeInsets.only(right: 7),
                      child: ChoiceChip(
                        avatar: isStarFilter
                            ? Icon(
                          Icons.star_rounded,
                          size: 16,
                          color: selected
                              ? const Color(0xFFD97706)
                              : const Color(0xFFF59E0B),
                        )
                            : null,
                        label: Text(
                          '$label ($count)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: selected
                                ? (isStarFilter
                                ? const Color(0xFFB45309)
                                : const Color(0xFF2563EB))
                                : const Color(0xFF475569),
                          ),
                        ),
                        selected: selected,
                        selectedColor: isStarFilter
                            ? const Color(0xFFFEF3C7)
                            : const Color(0xFFEFF6FF),
                        backgroundColor: Colors.white,
                        side: BorderSide(
                          color: selected
                              ? (isStarFilter
                              ? const Color(0xFFFCD34D)
                              : const Color(0xFF93C5FD))
                              : const Color(0xFFE2E8F0),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        onSelected: (_) {
                          setState(() {
                            _statusFilter = key;
                          });
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),

              if (visibleApplications.isEmpty) ...[
                const SizedBox(height: 24),
                Center(
                  child: Text(
                    'Không có ứng viên trong mục này.',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ],
          );
        }

        final application = visibleApplications[index - 1];
        final hasCv = _hasCv(application);

        return _CandidateCard(
          application: application,
          onToggleStar: () => _toggleStar(application),
          onViewCv: hasCv ? () => _openApplicantCv(application) : null,
          onTap: () async {
            final id = application['id']?.toString();

            if (id == null || id.isEmpty) return;

            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EmployerApplicationDetailScreen(
                  applicationId: id,
                ),
              ),
            );

            if (mounted) {
              await _load();
            }
          },
        );
      },
    );
  }
}

// =====================================================
// MINI COUNTER
// =====================================================

class _MiniCounterPill extends StatelessWidget {
  const _MiniCounterPill({
    required this.label,
    required this.bg,
    required this.fg,
  });

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

// =====================================================
// THẺ ỨNG VIÊN
// =====================================================

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.application,
    required this.onTap,
    required this.onToggleStar,
    this.onViewCv,
  });

  final Map<String, dynamic> application;
  final VoidCallback onTap;
  final VoidCallback onToggleStar;
  final VoidCallback? onViewCv;

  @override
  Widget build(BuildContext context) {
    final worker = _asMap(application['worker']);
    final user = _asMap(worker?['user']);
    final match = _asMap(application['candidateMatch']);

    final name = _firstText([
      worker?['fullName'],
      worker?['name'],
      user?['email'],
    ]) ??
        'Ứng viên';

    final avatarUrl = _text(worker?['avatarUrl']);
    final email = _text(user?['email']);

    final status = _text(application['status']) ?? 'APPLIED';
    final waitlistRank = application['waitlistRank'];

    final isStarred = application['isStarred'] == true;

    final isInstantBooked = application['isInstantBooked'] == true ||
        application['autoAccepted'] == true;

    final score = _matchScore(match);
    final distanceKm = _distanceKm(application, match);

    final shiftLabels = _extractShiftLabels(application);
    final branchLabels = _extractBranchLabels(application);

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
            border: Border.all(
              color: isStarred
                  ? const Color(0xFFFCD34D)
                  : const Color(0xFFE2E8F0),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // AVATAR + THÔNG TIN + SAO + TRẠNG THÁI
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppAvatar(
                    imageUrl: avatarUrl,
                    name: name,
                    radius: 22,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        if (email != null) ...[
                          const SizedBox(height: 2.5),
                          Text(
                            email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onToggleStar,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        isStarred
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        size: 22,
                        color: isStarred
                            ? const Color(0xFFF59E0B)
                            : const Color(0xFF94A3B8),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _StatusChip(
                    status: status,
                    waitlistRank: waitlistRank,
                  ),
                ],
              ),

              // CA LÀM + CHI NHÁNH
              if (shiftLabels.isNotEmpty || branchLabels.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...shiftLabels.map(
                          (label) => _SelectionTag(
                        icon: Icons.access_time_rounded,
                        text: label,
                        bg: const Color(0xFFF8FAFC),
                        fg: const Color(0xFF334155),
                      ),
                    ),
                    ...branchLabels.map(
                          (label) => _SelectionTag(
                        icon: Icons.storefront_rounded,
                        text: label,
                        bg: const Color(0xFFF0F9FF),
                        fg: const Color(0xFF0369A1),
                      ),
                    ),
                  ],
                ),
              ],

              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(
                  height: 1,
                  color: Color(0xFFF1F5F9),
                ),
              ),

              // ĐIỂM AI + KHOẢNG CÁCH + CV
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (isInstantBooked)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(8),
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
                                  'Chốt tự động',
                                  style: TextStyle(
                                    color: Color(0xFF15803D),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (score != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F3FF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.auto_awesome_rounded,
                                  size: 13.5,
                                  color: Color(0xFF7C3AED),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'AI: ${score.toStringAsFixed(0)}%',
                                  style: const TextStyle(
                                    color: Color(0xFF7C3AED),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (distanceKm != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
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
                                  size: 12.5,
                                  color: Color(0xFF2563EB),
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '${distanceKm.toStringAsFixed(1)} km',
                                  style: const TextStyle(
                                    color: Color(0xFF334155),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),

                        if (onViewCv != null)
                          InkWell(
                            onTap: onViewCv,
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.picture_as_pdf_outlined,
                                    size: 13.5,
                                    color: Color(0xFF2563EB),
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Xem CV',
                                    style: TextStyle(
                                      color: Color(0xFF2563EB),
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        if (!isInstantBooked &&
                            score == null &&
                            distanceKm == null &&
                            onViewCv == null)
                          const Text(
                            'Xem thông tin ứng tuyển',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Chi tiết',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                      SizedBox(width: 3),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: Color(0xFF2563EB),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =====================================================
  // XỬ LÝ DỮ LIỆU ỨNG VIÊN
  // =====================================================

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }

    return null;
  }

  static String? _text(dynamic value) {
    if (value == null) return null;

    final text = value.toString().trim();

    return text.isEmpty ? null : text;
  }

  static String? _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = _text(value);

      if (text != null) return text;
    }

    return null;
  }

  static double? _distanceKm(
      Map<String, dynamic> application,
      Map<String, dynamic>? match,
      ) {
    for (final raw in [
      application['distanceKm'],
      application['appliedDistanceKm'],
      match?['distanceKm'],
    ]) {
      if (raw is num) return raw.toDouble();

      final parsed = double.tryParse(raw?.toString() ?? '');

      if (parsed != null) return parsed;
    }

    return null;
  }

  static List<String> _extractShiftLabels(
      Map<String, dynamic> application,
      ) {
    final raw = application['selectedShifts'] ??
        application['applicationShifts'] ??
        application['shifts'];

    if (raw is! List) return const [];

    final labels = <String>[];

    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        labels.add(item.trim());
      } else if (item is Map) {
        final nested = _asMap(item['shift']) ?? _asMap(item);

        if (nested == null) continue;

        final label = _text(nested['label']) ?? _text(nested['name']);
        final start = _text(nested['startTime']);
        final end = _text(nested['endTime']);

        if (label != null) {
          labels.add(
            start != null && end != null
                ? '$label ($start-$end)'
                : label,
          );
        }
      }
    }

    return labels;
  }

  static List<String> _extractBranchLabels(
      Map<String, dynamic> application,
      ) {
    final raw = application['selectedBranches'] ??
        application['applicationBranches'] ??
        application['branches'];

    if (raw is! List) return const [];

    final labels = <String>[];

    for (final item in raw) {
      if (item is String && item.trim().isNotEmpty) {
        labels.add(item.trim());
      } else if (item is Map) {
        final nested = _asMap(item['branch']) ?? _asMap(item);

        if (nested == null) continue;

        final name = _text(nested['branchName']) ?? _text(nested['name']);

        if (name != null) {
          labels.add(name);
        }
      }
    }

    return labels;
  }

  static double? _matchScore(Map<String, dynamic>? match) {
    if (match == null) return null;

    for (final key in [
      'score',
      'matchingScore',
      'scoreMatching',
      'percentage',
      'matchPercentage',
    ]) {
      final value = match[key];

      if (value is num) {
        final score = value.toDouble();
        return score <= 1 ? score * 100 : score;
      }

      final parsed = double.tryParse(value?.toString() ?? '');

      if (parsed != null) {
        return parsed <= 1 ? parsed * 100 : parsed;
      }
    }

    return null;
  }
}

// =====================================================
// TAG CA LÀM / CHI NHÁNH
// =====================================================

class _SelectionTag extends StatelessWidget {
  const _SelectionTag({
    required this.icon,
    required this.text,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12.5,
            color: fg,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =====================================================
// CHIP TRẠNG THÁI
// =====================================================

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.status,
    this.waitlistRank,
  });

  final String status;
  final dynamic waitlistRank;

  @override
  Widget build(BuildContext context) {
    final data = _statusData(status, waitlistRank);

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: data.$2.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        data.$1,
        style: TextStyle(
          color: data.$2,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  (String, Color) _statusData(String status, dynamic rank) {
    switch (status) {
      case 'REVIEWING':
        return (
        'Đang xem',
        const Color(0xFFD97706),
        );

      case 'WAITLIST':
        return (
        rank != null ? 'Hàng chờ #$rank' : 'Hàng chờ',
        const Color(0xFF9333EA),
        );

      case 'ACCEPTED':
        return (
        'Đã nhận',
        const Color(0xFF16A34A),
        );

      case 'REJECTED':
        return (
        'Từ chối',
        const Color(0xFFDC2626),
        );

      case 'WITHDRAWN':
        return (
        'Đã rút',
        const Color(0xFF64748B),
        );

      default:
        return (
        'Mới',
        const Color(0xFF2563EB),
        );
    }
  }
}

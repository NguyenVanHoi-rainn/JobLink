import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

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
      final job = await _service.getMyJobById(
        widget.jobId,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _job = job;
      });
    } catch (error) {
      debugPrint(
        'Load employer job detail failed: $error',
      );

      if (!mounted) {
        return;
      }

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
        builder: (_) => EmployerEditJobScreen(
          jobId: widget.jobId,
        ),
      ),
    );

    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _openApplications() async {
    final job = _job;

    if (job == null) {
      return;
    }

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
      backgroundColor: const Color(0xFFF5F7FB),
      builder: (_) => _NearbyTalentsSheet(
        jobId: widget.jobId,
        jobTitle: job['title']?.toString() ?? 'Công việc',
        service: _service,
      ),
    );
  }

  Future<void> _runStatusAction() async {
    final job = _job;

    if (job == null || _processing) {
      return;
    }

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
        title: const Text(
          'Xác nhận',
        ),
        content: Text(
          message,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              false,
            ),
            child: const Text(
              'Hủy',
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              true,
            ),
            child: const Text(
              'Đồng ý',
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }

    setState(() {
      _processing = true;
    });

    try {
      if (status == 'DRAFT') {
        await _service.publishJob(
          widget.jobId,
        );

        _showMessage(
          'Đăng tin thành công',
        );
      } else if (status == 'PUBLISHED') {
        await _service.closeJob(
          widget.jobId,
        );

        _showMessage(
          'Đã đóng tin tuyển dụng',
        );
      } else if (status == 'CLOSED') {
        await _service.republishJob(
          widget.jobId,
        );

        _showMessage(
          'Đăng lại tin thành công',
        );
      }

      await _load();
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(
          error,
        ) ??
            'Không thể cập nhật trạng thái tin',
      );
    } finally {
      if (mounted) {
        setState(() {
          _processing = false;
        });
      }
    }
  }

  String? _dioMessage(
      DioException error,
      ) {
    final data = error.response?.data;

    if (data is Map) {
      final message = data['message'];

      if (message is List) {
        return message.join(
          ', ',
        );
      }

      return message?.toString();
    }

    return null;
  }

  void _showMessage(
      String message,
      ) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            message,
          ),
        ),
      );
  }

  @override
  Widget build(
      BuildContext context,
      ) {
    final job = _job;

    return Scaffold(
      backgroundColor: const Color(
        0xFFF5F7FB,
      ),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Chi tiết tin',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (job != null && job['status']?.toString() != 'HIDDEN')
            IconButton(
              tooltip: 'Sửa tin',
              onPressed: _edit,
              icon: const Icon(
                Icons.edit_outlined,
              ),
            ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(
            24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 48,
                color: Colors.redAccent,
              ),
              const SizedBox(
                height: 12,
              ),
              Text(
                _error!,
              ),
              const SizedBox(
                height: 14,
              ),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(
                  Icons.refresh_rounded,
                ),
                label: const Text(
                  'Thử lại',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final job = _job;

    if (job == null) {
      return const Center(
        child: Text(
          'Không tìm thấy tin tuyển dụng',
        ),
      );
    }

    final status = job['status']?.toString() ?? 'DRAFT';

    final category = _asMap(
      job['category'],
    );

    final count = _asMap(
      job['_count'],
    );

    final applicantCount = int.tryParse(
      count?['applications']?.toString() ?? '0',
    ) ??
        0;

    final jobSkills = job['jobSkills'];

    final skills = <String>[];

    if (jobSkills is List) {
      for (final item in jobSkills) {
        if (item is! Map) {
          continue;
        }

        final map = Map<String, dynamic>.from(
          item,
        );

        final skill = _asMap(
          map['skill'],
        );

        final name = skill?['name']?.toString();

        if (name != null && name.isNotEmpty) {
          skills.add(
            name,
          );
        }
      }
    }

    final deadline = _formatDateTime(
      job['deadline'],
    );

    final statusData = _statusData(
      status,
    );

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          18,
          18,
          18,
          30,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(
              18,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(
                20,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: _primary.withValues(
                          alpha: 0.09,
                        ),
                        borderRadius: BorderRadius.circular(
                          16,
                        ),
                      ),
                      child: const Icon(
                        Icons.work_rounded,
                        color: _primary,
                      ),
                    ),
                    const SizedBox(
                      width: 13,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job['title']?.toString() ?? 'Tin tuyển dụng',
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(
                            height: 5,
                          ),
                          Text(
                            category?['name']?.toString() ??
                                'Chưa có danh mục',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(
                  height: 15,
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusData.$2.withValues(
                      alpha: 0.10,
                    ),
                    borderRadius: BorderRadius.circular(
                      10,
                    ),
                  ),
                  child: Text(
                    statusData.$1,
                    style: TextStyle(
                      color: statusData.$2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(
            height: 14,
          ),

          _section(
            title: 'Thông tin',
            children: [
              _infoRow(
                Icons.payments_outlined,
                'Mức lương',
                '${_formatMoney(job['salary'])} VNĐ',
              ),
              _infoRow(
                Icons.location_on_outlined,
                'Địa điểm',
                job['location']?.toString() ?? 'Chưa cập nhật',
              ),
              _infoRow(
                Icons.description_outlined,
                'Mô tả',
                job['description']?.toString() ?? '',
              ),
              _infoRow(
                Icons.description_rounded,
                'CV',
                job['cvRequired'] == true ? 'Bắt buộc' : 'Không bắt buộc',
              ),
              _infoRow(
                Icons.event_outlined,
                'Hạn ứng tuyển',
                deadline ?? 'Không đặt hạn',
              ),
            ],
          ),

          if (skills.isNotEmpty) ...[
            const SizedBox(
              height: 14,
            ),
            _section(
              title: 'Kỹ năng yêu cầu',
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: skills
                      .map(
                        (skill) => Chip(
                      label: Text(
                        skill,
                      ),
                    ),
                  )
                      .toList(),
                ),
              ],
            ),
          ],

          const SizedBox(
            height: 14,
          ),

          Container(
            padding: const EdgeInsets.all(
              17,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(
                20,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.groups_outlined,
                  color: _primary,
                ),
                const SizedBox(
                  width: 10,
                ),
                Expanded(
                  child: Text(
                    '$applicantCount ứng viên đã ứng tuyển',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton(
                  onPressed: _openApplications,
                  child: const Text(
                    'Xem',
                  ),
                ),
              ],
            ),
          ),

          if (status == 'PUBLISHED') ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(17),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFF93C5FD)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _primary,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(
                      Icons.radar_rounded,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Quét ứng viên quanh đây',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1E3A8A),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Tìm ứng viên phù hợp gần nơi làm việc & gửi lời mời 1 chạm.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.blueGrey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _openNearbyTalents,
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                    ),
                    child: const Text('Quét ngay'),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(
            height: 20,
          ),

          if (status == 'DRAFT' || status == 'PUBLISHED' || status == 'CLOSED')
            FilledButton.icon(
              onPressed: _processing ? null : _runStatusAction,
              style: FilledButton.styleFrom(
                minimumSize: const Size(
                  0,
                  54,
                ),
                backgroundColor:
                status == 'PUBLISHED' ? const Color(0xFFDC2626) : _primary,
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
              ),
              label: Text(
                status == 'DRAFT'
                    ? 'Đăng tin'
                    : status == 'PUBLISHED'
                    ? 'Đóng tin'
                    : 'Đăng lại',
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
      padding: const EdgeInsets.all(
        17,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          20,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(
            height: 14,
          ),
          ...children,
        ],
      ),
    );
  }

  Widget _infoRow(
      IconData icon,
      String label,
      String value,
      ) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 20,
            color: const Color(
              0xFF64748B,
            ),
          ),
          const SizedBox(
            width: 10,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(
                  height: 3,
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Map<String, dynamic>? _asMap(
      dynamic value,
      ) {
    if (value is Map) {
      return Map<String, dynamic>.from(
        value,
      );
    }

    return null;
  }

  String? _formatDateTime(
      dynamic value,
      ) {
    if (value == null) {
      return null;
    }

    final date = DateTime.tryParse(
      value.toString(),
    )?.toLocal();

    if (date == null) {
      return null;
    }

    String two(
        int value,
        ) {
      return value.toString().padLeft(
        2,
        '0',
      );
    }

    return '${two(date.day)}/${two(date.month)}/${date.year}';
  }

  String _formatMoney(
      dynamic value,
      ) {
    final number = double.tryParse(
      value?.toString() ?? '',
    );

    if (number == null) {
      return value?.toString() ?? '0';
    }

    final text = number.round().toString();

    final buffer = StringBuffer();

    for (var i = 0; i < text.length; i++) {
      final remaining = text.length - i;

      buffer.write(
        text[i],
      );

      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write(
          '.',
        );
      }
    }

    return buffer.toString();
  }

  (String, Color) _statusData(
      String status,
      ) {
    switch (status) {
      case 'PUBLISHED':
        return (
        'Đang đăng',
        const Color(
          0xFF16A34A,
        ),
        );

      case 'CLOSED':
        return (
        'Đã đóng',
        Colors.grey,
        );

      case 'HIDDEN':
        return (
        'Admin đã ẩn',
        const Color(
          0xFFDC2626,
        ),
        );

      default:
        return (
        'Bản nháp',
        const Color(
          0xFFF59E0B,
        ),
        );
    }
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
          .toList()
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

    final message = await showDialog<String>(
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
            onPressed: () => Navigator.pop(dialogContext, msgController.text),
            icon: const Icon(Icons.send_rounded, size: 17),
            label: const Text('Gửi lời mời'),
          ),
        ],
      ),
    );
    msgController.dispose();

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
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
            child: Row(
              children: [
                const Icon(Icons.radar_rounded, color: _primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Ứng viên phù hợp quanh đây',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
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
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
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
                  'Chưa tìm thấy ứng viên nào khớp bộ lọc hiện tại.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ),
            )
                : ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
              itemCount: _talents.length,
              separatorBuilder: (_, _) =>
              const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final worker = _talents[index];
                final workerId = worker['id']?.toString() ?? '';
                return _TalentCard(
                  worker: worker,
                  invited: _invitedWorkerIds.contains(workerId),
                  inviting:
                  _invitingWorkerIds.contains(workerId),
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
    required this.onInvite,
  });

  final Map<String, dynamic> worker;
  final bool invited;
  final bool inviting;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final fullName = worker['fullName']?.toString() ?? 'Ứng viên';
    final avatarUrl = worker['avatarUrl']?.toString();
    final bio = worker['bio']?.toString().trim() ?? '';
    final distanceKm = (worker['distanceKm'] as num?)?.toDouble();
    final reliability = (worker['reliabilityScore'] as num?)?.round() ?? 100;
    final scheduleMatched = worker['scheduleMatched'] == true;

    final rawSkills = worker['workerSkills'];
    final skills = rawSkills is List
        ? rawSkills
        .whereType()
        .map((s) => s['name']?.toString() ?? '')
        .where((name) => name.isNotEmpty)
        .toList()
        : <String>[];

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade200),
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
                    Text(
                      fullName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (distanceKm != null)
                          _Badge(
                            text: '~${distanceKm.toStringAsFixed(1)} km',
                            bg: const Color(0xFFEFF6FF),
                            fg: const Color(0xFF1D4ED8),
                          ),
                        _Badge(
                          text: 'Uy tín $reliability%',
                          bg: const Color(0xFFDCFCE7),
                          fg: const Color(0xFF15803D),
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
            const SizedBox(height: 9),
            Text(
              bio,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
            ),
          ],
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: skills
                  .take(5)
                  .map(
                    (skill) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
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
                    ),
                  ),
                ),
              )
                  .toList(),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: invited
                ? OutlinedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.check_circle_rounded, size: 18),
              label: const Text('Đã gửi lời mời'),
            )
                : FilledButton.icon(
              onPressed: inviting ? null : onInvite,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
              ),
              icon: inviting
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Mời nhận việc'),
            ),
          ),
        ],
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
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/cv_assistant_service.dart';
import '../../services/employer_application_service.dart';
import '../../widgets/app_avatar.dart';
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

  List<Map<String, dynamic>> _applications = [];

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final applications = await _service.getJobApplications(
        widget.jobId,
      );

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

  Future<void> _openApplicantCv(Map<String, dynamic> application) async {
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
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(e.toString().replaceFirst('Exception: ', '')),
          ),
        );
    }
  }

  // =====================================================
  // UC11: TẠO NHÓM CHAT (SELECTED GROUP)
  // =====================================================
  List<Map<String, dynamic>> get _acceptedApplications {
    return _applications.where((app) => app['status'] == 'ACCEPTED').toList();
  }

  Future<void> _createGroupChat() async {
    final acceptedWorkers = _acceptedApplications;
    if (acceptedWorkers.isEmpty) return;

    final nameController = TextEditingController();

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

    if (confirm != true || !mounted) return;

    final workerIds = acceptedWorkers
        .map((app) {
      final worker = _asMap(app['worker']);
      final user = _asMap(worker?['user']);
      return user?['id']?.toString() ?? '';
    })
        .where((id) => id.isNotEmpty)
        .toList();

    if (workerIds.isEmpty) return;

    try {
      await _service.createSelectedGroup(
        jobId: widget.jobId,
        groupName: nameController.text,
        workerUserIds: workerIds,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            'Đã tạo nhóm làm việc thành công. Hãy kiểm tra mục Tin nhắn.',
          ),
        ),
      );
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = (data is Map) ? data['message']?.toString() : null;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(msg ?? 'Lỗi khi tạo nhóm'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text('Không thể tạo nhóm'),
        ),
      );
    }
  }

  // =====================================================
  // HÀM HELPER ASMAP TRONG STATE
  // =====================================================
  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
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
      floatingActionButton: _acceptedApplications.isNotEmpty
          ? FloatingActionButton.extended(
        onPressed: _createGroupChat,
        backgroundColor: const Color(0xFF16A34A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        icon: const Icon(Icons.group_add_rounded, color: Colors.white),
        label: Text(
          'Tạo nhóm (${_acceptedApplications.length})',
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
              border: Border.all(color: const Color(0xFFE2E8F0)),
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
              border: Border.all(color: const Color(0xFFE2E8F0)),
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

    final newCount = _applications
        .where((app) => (app['status']?.toString() ?? 'APPLIED') == 'APPLIED')
        .length;
    final acceptedCount = _acceptedApplications.length;

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
      itemCount: _applications.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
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
          );
        }

        final application = _applications[index - 1];
        final cv = _asMap(application['cv']);
        final hasCv = (application['cvId'] != null &&
            application['cvId'].toString().trim().isNotEmpty) ||
            (cv != null &&
                ((cv['fileUrl'] ?? cv['url'])?.toString().trim().isNotEmpty ??
                    false)) ||
            (application['cvUrl'] != null &&
                application['cvUrl'].toString().trim().isNotEmpty);

        return _CandidateCard(
          application: application,
          onViewCv: hasCv ? () => _openApplicantCv(application) : null,
          onTap: () async {
            final id = application['id']?.toString();

            if (id == null || id.isEmpty) {
              return;
            }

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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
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

class _CandidateCard extends StatelessWidget {
  const _CandidateCard({
    required this.application,
    required this.onTap,
    this.onViewCv,
  });

  final Map<String, dynamic> application;
  final VoidCallback onTap;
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
    final score = _matchScore(match);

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
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // TOP ROW: AVATAR + NAME/EMAIL + STATUS CHIP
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
                  const SizedBox(width: 8),
                  _StatusChip(status: status),
                ],
              ),

              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: Color(0xFFF1F5F9)),
              ),

              // BOTTOM ROW: AI SCORE + VIEW CV + DETAIL LINK
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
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
                        if (score == null && onViewCv == null)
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

  static Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  static String? _text(dynamic value) {
    if (value == null) {
      return null;
    }
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static String? _firstText(List<dynamic> values) {
    for (final value in values) {
      final text = _text(value);
      if (text != null) {
        return text;
      }
    }
    return null;
  }

  static double? _matchScore(Map<String, dynamic>? match) {
    if (match == null) {
      return null;
    }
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.status,
  });

  final String status;

  @override
  Widget build(BuildContext context) {
    final data = _statusData(status);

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

  (String, Color) _statusData(String status) {
    switch (status) {
      case 'REVIEWING':
        return ('Đang xem', const Color(0xFFD97706));
      case 'ACCEPTED':
        return ('Đã nhận', const Color(0xFF16A34A));
      case 'REJECTED':
        return ('Từ chối', const Color(0xFFDC2626));
      case 'WITHDRAWN':
        return ('Đã rút', const Color(0xFF64748B));
      default:
        return ('Mới', const Color(0xFF2563EB));
    }
  }
}
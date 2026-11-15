import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/job.dart';
import '../../services/job_service.dart';
import '../../services/worker_profile_service.dart';
import '../../services/auth_service.dart';
import '../auth/auth_prompt.dart';

class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({super.key, required this.job, this.guestMode = false});

  final Job job;
  final bool guestMode;

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  static const primaryColor = Color(0xFF2563EB);

  final JobService _jobService = JobService();
  final WorkerProfileService _workerProfileService = WorkerProfileService();

  bool _loadingState = true;
  bool _applying = false;
  bool _saving = false;
  bool _uploadingCv = false;

  bool _isSaved = false;
  bool _alreadyApplied = false;
  bool _loadingSimilarJobs = false;
  String? _similarJobsError;

  List<Map<String, dynamic>> _cvs = [];
  List<Job> _similarJobs = [];

  Job get job => widget.job;

  @override
  void initState() {
    super.initState();
    _loadState();
    _loadSimilarJobs();
  }

  Future<void> _loadSimilarJobs() async {
    final categoryId = job.categoryId;
    if (categoryId == null || categoryId.isEmpty) return;

    setState(() {
      _loadingSimilarJobs = true;
      _similarJobsError = null;
    });

    try {
      final result = await _jobService.searchJobs(
        categoryId: categoryId,
        limit: 6,
      );
      if (!mounted) return;
      setState(() {
        _similarJobs = result.items
            .where((candidate) => candidate.id != job.id)
            .take(5)
            .toList();
      });
    } on DioException catch (error) {
      if (!mounted) return;
      setState(() {
        _similarJobsError = _dioMessage(
          error,
          'Không thể tải công việc tương tự.',
        );
      });
    } finally {
      if (mounted) setState(() => _loadingSimilarJobs = false);
    }
  }

  Future<void> _loadState() async {
    if (widget.guestMode) {
      if (mounted) setState(() => _loadingState = false);
      return;
    }

    try {
      final saved = await _jobService.isJobSaved(job.id);
      final applied = await _jobService.hasApplied(job.id);

      List<Map<String, dynamic>> cvs = [];
      if (job.cvRequired) {
        cvs = await _jobService.getMyCvs();
      }

      if (!mounted) return;

      setState(() {
        _isSaved = saved;
        _alreadyApplied = applied;
        _cvs = cvs;
      });
    } catch (_) {
    } finally {
      if (mounted) {
        setState(() => _loadingState = false);
      }
    }
  }

  Future<void> _toggleSaved() async {
    if (_saving) return;
    if (!await _requireAuthentication('lưu công việc yêu thích')) return;

    FocusManager.instance.primaryFocus?.unfocus();

    setState(() => _saving = true);

    try {
      if (_isSaved) {
        await _jobService.unsaveJob(job.id);
      } else {
        await _jobService.saveJob(job.id);
      }

      if (!mounted) return;

      setState(() => _isSaved = !_isSaved);
      _showMessage(_isSaved ? 'Đã lưu công việc' : 'Đã bỏ lưu công việc');
    } on DioException catch (e) {
      _showMessage(
        _dioMessage(e, 'Không thể cập nhật việc đã lưu'),
        error: true,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _selectCv() async {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chọn CV ứng tuyển',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                if (_cvs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Bạn chưa tải CV lên hồ sơ.'),
                  ),
                ..._cvs.map((cv) {
                  final id = cv['id']?.toString();
                  final name = cv['fileName']?.toString() ?? 'CV';

                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.picture_as_pdf_outlined,
                        color: primaryColor,
                      ),
                    ),
                    title: Text(name),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: id == null ? null : () => Navigator.pop(context, id),
                  );
                }),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.upload_file_rounded,
                    color: primaryColor,
                  ),
                  title: const Text('Tải CV mới lên'),
                  onTap: () => Navigator.pop(context, '__UPLOAD_CV__'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<String?> _uploadCv() async {
    if (_uploadingCv) return null;

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (file == null) return null;

    final path = file.path;
    if (path == null) {
      _showMessage('Không thể đọc file CV đã chọn.', error: true);
      return null;
    }

    final fileSize = file.lengthSync() ?? await file.length();
    if (fileSize == null || fileSize > 5 * 1024 * 1024) {
      _showMessage('CV không được vượt quá 5 MB.', error: true);
      return null;
    }

    if (!mounted) return null;
    setState(() => _uploadingCv = true);
    try {
      await _workerProfileService.uploadCv(path, file.name);
      final cvs = await _jobService.getMyCvs();
      if (!mounted) return null;
      setState(() => _cvs = cvs);
      final uploaded = cvs.where(
        (cv) => cv['fileName']?.toString() == file.name,
      );
      final cvId = uploaded.isNotEmpty
          ? uploaded.first['id']?.toString()
          : cvs.isNotEmpty
          ? cvs.first['id']?.toString()
          : null;
      if (cvId == null) {
        _showMessage(
          'CV đã tải lên nhưng không tìm thấy trong hồ sơ.',
          error: true,
        );
      }
      return cvId;
    } on DioException catch (error) {
      if (mounted) {
        _showMessage(_dioMessage(error, 'Không thể tải CV lên.'), error: true);
      }
      return null;
    } catch (error) {
      debugPrint('CV upload failed: $error');
      if (mounted) {
        _showMessage('Không thể tải CV lên. Vui lòng thử lại.', error: true);
      }
      return null;
    } finally {
      if (mounted) setState(() => _uploadingCv = false);
    }
  }

  Future<void> _apply() async {
    if (_applying || _uploadingCv || _alreadyApplied) return;
    if (!await _requireAuthentication('ứng tuyển công việc')) return;

    FocusManager.instance.primaryFocus?.unfocus();

    String? cvId;

    if (job.cvRequired) {
      final selectedCv = await _selectCv();
      if (!mounted) return;
      if (selectedCv == '__UPLOAD_CV__') {
        cvId = await _uploadCv();
      } else {
        cvId = selectedCv;
      }
      if (cvId == null || !mounted) return;
    }

    setState(() => _applying = true);

    try {
      await _jobService.applyToJob(jobId: job.id, cvId: cvId);

      if (!mounted) return;

      setState(() => _alreadyApplied = true);
      _showMessage('Ứng tuyển thành công!');
    } on DioException catch (e) {
      _showMessage(_dioMessage(e, 'Ứng tuyển thất bại'), error: true);
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  Future<bool> _requireAuthentication(String action) async {
    if (!widget.guestMode && await AuthService().hasToken()) {
      return true;
    }
    if (mounted) {
      await AuthPrompt.show(context, action: action);
    }
    return false;
  }

  String _dioMessage(DioException e, String fallback) {
    final data = e.response?.data;
    if (data is Map) {
      final raw = data['message'];
      if (raw is List) return raw.join('\n');
      if (raw != null) return raw.toString();
    }
    return fallback;
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? Colors.red.shade700 : null,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          tooltip: 'Đóng',
          onPressed: () => Navigator.maybePop(context),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              job.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            Text(
              job.employerName ?? 'Nhà tuyển dụng',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _saving ? null : _toggleSaved,
            icon: _saving
                ? const SizedBox(
                    width: 21,
                    height: 21,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    _isSaved
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                    color: _isSaved ? primaryColor : null,
                  ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _HeaderCard(job: job),
            const SizedBox(height: 18),

            _SectionCard(
              title: 'Thông tin chung',
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.payments_outlined,
                    label: 'Mức lương',
                    value: job.salaryText,
                  ),
                  _DetailRow(
                    icon: Icons.location_on_outlined,
                    label: 'Địa điểm',
                    value: job.location ?? 'Chưa cập nhật',
                  ),
                  _DetailRow(
                    icon: Icons.schedule_rounded,
                    label: 'Lịch làm',
                    value: job.scheduleText,
                  ),
                  if (job.categoryName != null)
                    _DetailRow(
                      icon: Icons.work_outline_rounded,
                      label: 'Lĩnh vực',
                      value: job.categoryName!,
                    ),
                  _DetailRow(
                    icon: Icons.calendar_month_outlined,
                    label: 'Hạn ứng tuyển',
                    value: job.deadlineText,
                  ),
                  _DetailRow(
                    icon: Icons.description_outlined,
                    label: 'CV',
                    value: job.cvRequired ? 'Bắt buộc' : 'Không bắt buộc',
                    last: true,
                  ),
                ],
              ),
            ),

            // Bản đồ OpenStreetMap hiển thị khi có tọa độ
            if (job.hasCoordinates) ...[
              const SizedBox(height: 18),
              _SectionCard(
                title: 'Nơi làm việc',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        height: 190,
                        width: double.infinity,
                        child: FlutterMap(
                          options: MapOptions(
                            initialCenter: LatLng(
                              job.latitude!,
                              job.longitude!,
                            ),
                            initialZoom: 15.0,
                            interactionOptions: const InteractionOptions(
                              flags: InteractiveFlag.none,
                            ),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                                  'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName:
                                  'com.joblink.joblink_mobile',
                            ),
                            MarkerLayer(
                              markers: [
                                Marker(
                                  point: LatLng(job.latitude!, job.longitude!),
                                  width: 40,
                                  height: 40,
                                  child: const Icon(
                                    Icons.location_on_rounded,
                                    size: 38,
                                    color: Colors.red,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            job.locationDistanceText,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final uri = Uri.parse(
                              'https://www.google.com/maps/search/?api=1&query=${job.latitude},${job.longitude}',
                            );
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(
                                uri,
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          },
                          icon: const Icon(Icons.directions_outlined, size: 18),
                          label: const Text('Chỉ đường'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 18),

            _SectionCard(
              title: 'Mô tả công việc',
              child: Text(
                job.description?.trim().isNotEmpty == true
                    ? job.description!
                    : 'Nhà tuyển dụng chưa cập nhật mô tả.',
                style: TextStyle(color: Colors.grey.shade700, height: 1.6),
              ),
            ),

            if (job.skills.isNotEmpty) ...[
              const SizedBox(height: 18),
              _SectionCard(
                title: 'Yêu cầu công việc',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: job.skills
                      .map((skill) => _SkillChip(text: skill))
                      .toList(),
                ),
              ),
            ],

            if (job.employerName?.isNotEmpty == true) ...[
              const SizedBox(height: 18),
              _SectionCard(
                title: 'Nhà tuyển dụng',
                child: Row(
                  children: [
                    _EmployerLogo(job: job),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.employerName!,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            job.employerVerificationLabel ??
                                (job.employerType == 'INDIVIDUAL'
                                    ? 'Cá nhân / Hộ gia đình'
                                    : 'Nhà tuyển dụng'),
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (job.employerVerified)
                      const Icon(
                        Icons.verified_rounded,
                        color: Color(0xFF2563EB),
                      ),
                  ],
                ),
              ),
            ],
            if (_loadingSimilarJobs ||
                _similarJobsError != null ||
                _similarJobs.isNotEmpty) ...[
              const SizedBox(height: 18),
              _SectionCard(
                title: 'Công việc tương tự',
                child: _loadingSimilarJobs
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    : _similarJobsError != null
                    ? Row(
                        children: [
                          Expanded(
                            child: Text(
                              _similarJobsError!,
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tải lại',
                            onPressed: _loadSimilarJobs,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      )
                    : SizedBox(
                        height: 136,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _similarJobs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: 10),
                          itemBuilder: (context, index) {
                            final similarJob = _similarJobs[index];
                            return SizedBox(
                              width: 235,
                              child: _SimilarJobCard(
                                job: similarJob,
                                onTap: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          JobDetailScreen(
                                            job: similarJob,
                                            guestMode: widget.guestMode,
                                          ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 18,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed:
                  _loadingState || _applying || _uploadingCv || _alreadyApplied
                  ? null
                  : _apply,
              style: FilledButton.styleFrom(
                backgroundColor: primaryColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              icon: _applying || _uploadingCv
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      _alreadyApplied
                          ? Icons.check_circle_outline_rounded
                          : Icons.send_rounded,
                    ),
              label: Text(
                _alreadyApplied
                    ? 'Đã ứng tuyển'
                    : job.cvRequired
                    ? _uploadingCv
                          ? 'Đang tải CV...'
                          : 'Chọn CV và ứng tuyển'
                    : 'Ứng tuyển ngay',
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
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EmployerLogo(job: job),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.employerName ?? 'Nhà tuyển dụng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    if (job.employerVerified) ...[
                      const SizedBox(height: 4),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            color: Color(0xFF2563EB),
                            size: 15,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Đã xác thực',
                            style: TextStyle(
                              color: Color(0xFF2563EB),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (job.employerType != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        job.employerType == 'INDIVIDUAL'
                            ? 'Cá nhân / Hộ gia đình'
                            : 'Doanh nghiệp / Cửa hàng',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 17),
          Text(
            job.title,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              if (job.postedAgoText.isNotEmpty) ...[
                Icon(
                  Icons.schedule_rounded,
                  size: 14,
                  color: Colors.grey.shade500,
                ),
                const SizedBox(width: 4),
                Text(
                  job.postedAgoText,
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
                const SizedBox(width: 12),
              ],
              Icon(
                Icons.people_outline_rounded,
                size: 15,
                color: Colors.grey.shade500,
              ),
              const SizedBox(width: 4),
              Text(
                '${job.applicationCount} ứng viên',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
            ],
          ),
          if (job.employerIsVip ||
              job.employerVerificationLabel != null ||
              job.cvRequired) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                if (job.employerIsVip)
                  const _DetailBadge(
                    label: 'Nhà tuyển dụng uy tín',
                    icon: Icons.verified_rounded,
                    color: Color(0xFF15803D),
                  )
                else if (job.employerVerificationLabel != null)
                  _DetailBadge(
                    label: job.employerVerificationLabel!,
                    icon: Icons.verified_user_outlined,
                    color: const Color(0xFF15803D),
                  ),
                if (job.cvRequired)
                  const _DetailBadge(
                    label: 'Yêu cầu CV',
                    icon: Icons.description_outlined,
                    color: Color(0xFF1D4ED8),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 15),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F3FF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MỨC LƯƠNG',
                  style: TextStyle(
                    color: Color(0xFF7C3AED),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  job.salaryText,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF6D28D9),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.location_on_outlined,
                size: 18,
                color: Colors.grey.shade600,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  job.location ?? 'Chưa cập nhật địa điểm',
                  style: TextStyle(color: Colors.grey.shade700, height: 1.35),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmployerLogo extends StatelessWidget {
  const _EmployerLogo({required this.job});

  final Job job;

  @override
  Widget build(BuildContext context) {
    final imageUrl = job.employerLogoUrl;
    if (imageUrl != null && imageUrl.trim().isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          imageUrl,
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _fallback(),
        ),
      );
    }

    return _fallback();
  }

  Widget _fallback() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(
        Icons.business_center_rounded,
        color: Color(0xFF2563EB),
        size: 26,
      ),
    );
  }
}

class _SimilarJobCard extends StatelessWidget {
  const _SimilarJobCard({required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE8EDF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                job.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                job.employerName ?? 'Nhà tuyển dụng',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 11.5),
              ),
              const SizedBox(height: 4),
              Text(
                job.salaryText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF6D28D9),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 15),
          child,
        ],
      ),
    );
  }
}

class _DetailBadge extends StatelessWidget {
  const _DetailBadge({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 15),
      child: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 20, color: const Color(0xFF2563EB)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SkillChip extends StatelessWidget {
  const _SkillChip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF2563EB),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

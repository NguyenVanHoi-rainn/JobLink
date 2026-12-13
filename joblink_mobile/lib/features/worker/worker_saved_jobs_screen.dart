import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../models/job.dart';
import '../../services/job_service.dart';
import 'job_detail_screen.dart';

class WorkerSavedJobsScreen extends StatefulWidget {
  const WorkerSavedJobsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<WorkerSavedJobsScreen> createState() => _WorkerSavedJobsScreenState();
}

class _WorkerSavedJobsScreenState extends State<WorkerSavedJobsScreen> {
  static const Color _primary = Color(0xFF2563EB);

  final JobService _service = JobService();

  List<Map<String, dynamic>> _savedRecords = [];
  final Set<String> _unsavingJobIds = {};
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSavedJobs();
  }

  Future<void> _loadSavedJobs() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final records = await _service.getSavedJobs();
      if (!mounted) return;
      setState(() {
        _savedRecords = records;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _dioMessage(e) ?? 'Không thể tải danh sách việc làm đã lưu';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Đã xảy ra lỗi khi tải dữ liệu';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _unsaveJob(String jobId) async {
    if (!_unsavingJobIds.add(jobId)) return;
    setState(() {});

    try {
      await _service.unsaveJob(jobId);

      if (!mounted) return;
      setState(() {
        _savedRecords.removeWhere((record) {
          final rawJob = record['job'];
          final id = rawJob is Map
              ? rawJob['id']?.toString()
              : record['id']?.toString();
          return id == jobId;
        });
      });

      _showMessage('Đã bỏ lưu công việc');
    } on DioException catch (e) {
      _showMessage(_dioMessage(e) ?? 'Không thể bỏ lưu lúc này');
    } catch (_) {
      _showMessage('Lỗi khi bỏ lưu công việc');
    } finally {
      _unsavingJobIds.remove(jobId);
      if (mounted) setState(() {});
    }
  }

  void _showMessage(String msg) {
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

  String? _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final msg = data['message'];
      if (msg is List) return msg.join(', ');
      return msg?.toString();
    }
    return null;
  }

  String _cleanAddress(String? raw) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) return '';
    return text.replaceFirst(
      RegExp(r',?\s*Việt Nam$', caseSensitive: false),
      '',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.embedded) {
      return ColoredBox(color: const Color(0xFFF5F7FB), child: _buildBody());
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text(
          'Việc làm đã lưu',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(_error!),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _loadSavedJobs,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }

    if (_savedRecords.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.favorite_border_rounded,
                  size: 40,
                  color: Colors.red,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Chưa lưu việc làm nào',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Các công việc bạn quan tâm và lưu lại sẽ được hiển thị tại đây.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: _primary,
      onRefresh: _loadSavedJobs,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _savedRecords.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final record = _savedRecords[index];
          final rawJob = record['job'] is Map
              ? Map<String, dynamic>.from(record['job'] as Map)
              : record;
          final parsedJob = Job.fromJson(rawJob);

          if (parsedJob.id.isEmpty) return const SizedBox.shrink();

          final cleanLocation = _cleanAddress(parsedJob.location);
          final distanceKm = parsedJob.distanceKm;
          final scheduleText = parsedJob.compactScheduleText;
          final isUnsaving = _unsavingJobIds.contains(parsedJob.id);

          return Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => JobDetailScreen(
                      job: parsedJob,
                      distanceKm: distanceKm,
                    ),
                  ),
                );
                if (mounted) _loadSavedJobs();
              },
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0A0F172A),
                      blurRadius: 12,
                      offset: Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SavedJobLogo(job: parsedJob),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                parsedJob.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15.5,
                                  color: Color(0xFF0F172A),
                                  height: 1.25,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      parsedJob.employerName ?? 'Nhà tuyển dụng',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xFF64748B),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  if (parsedJob.employerVerified) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 15,
                                      color: _primary,
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                parsedJob.salaryText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Color(0xFF15803D),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (cleanLocation.isNotEmpty ||
                                  distanceKm != null) ...[
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 14,
                                      color: distanceKm != null
                                          ? _primary
                                          : const Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        cleanLocation.isNotEmpty
                                            ? cleanLocation
                                            : 'Cách bạn ${distanceKm!.toStringAsFixed(1)} km',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Color(0xFF475569),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    if (distanceKm != null &&
                                        cleanLocation.isNotEmpty) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEFF6FF),
                                          borderRadius:
                                          BorderRadius.circular(7),
                                          border: Border.all(
                                            color: const Color(0xFFDBEAFE),
                                          ),
                                        ),
                                        child: Text(
                                          '${distanceKm.toStringAsFixed(1)} km',
                                          style: const TextStyle(
                                            color: _primary,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bỏ lưu',
                          onPressed: isUnsaving
                              ? null
                              : () => _unsaveJob(parsedJob.id),
                          icon: isUnsaving
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                              : const Icon(
                            Icons.favorite_rounded,
                            color: Colors.red,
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
                      spacing: 7,
                      runSpacing: 6,
                      children: [
                        if (parsedJob.isInstantBook && !parsedJob.isFull)
                          const _SavedJobTag(
                            icon: Icons.bolt_rounded,
                            text: 'Chốt tự động',
                            backgroundColor: Color(0xFFECFDF5),
                            textColor: Color(0xFF15803D),
                            borderColor: Color(0xFFA7F3D0),
                          ),
                        _SavedJobTag(
                          icon: Icons.groups_rounded,
                          text: parsedJob.isFull
                              ? 'Đủ chỉ tiêu'
                              : parsedJob.headcountSummaryText,
                          backgroundColor: parsedJob.isFull
                              ? const Color(0xFFFEF3C7)
                              : const Color(0xFFF0F9FF),
                          textColor: parsedJob.isFull
                              ? const Color(0xFFB45309)
                              : const Color(0xFF0369A1),
                        ),
                        if (parsedJob.shifts.length > 1)
                          _SavedJobTag(
                            icon: Icons.layers_outlined,
                            text: '${parsedJob.shifts.length} ca làm',
                            backgroundColor: const Color(0xFFF5F3FF),
                            textColor: const Color(0xFF6D28D9),
                          ),
                        if (parsedJob.branches.length > 1)
                          _SavedJobTag(
                            icon: Icons.storefront_outlined,
                            text: '${parsedJob.branches.length} cơ sở',
                            backgroundColor: const Color(0xFFF5F3FF),
                            textColor: const Color(0xFF6D28D9),
                          ),
                        _SavedJobTag(
                          text: parsedJob.cvText,
                          backgroundColor: parsedJob.cvRequired
                              ? const Color(0xFFFEF3C7)
                              : const Color(0xFFEFF6FF),
                          textColor: parsedJob.cvRequired
                              ? const Color(0xFFB45309)
                              : const Color(0xFF1D4ED8),
                        ),
                        if (scheduleText.isNotEmpty)
                          _SavedJobTag(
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
        },
      ),
    );
  }
}

class _SavedJobLogo extends StatelessWidget {
  const _SavedJobLogo({required this.job});

  final Job job;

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
    final imageUrl = job.employerAvatarUrl?.trim() ?? '';
    if (imageUrl.isNotEmpty) {
      return Container(
        width: 52,
        height: 52,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          color: Colors.white,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.network(
            imageUrl,
            width: 52,
            height: 52,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallback(),
          ),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    final initials = _initials(job.employerName);
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      alignment: Alignment.center,
      child: initials.isNotEmpty
          ? Text(
        initials,
        style: const TextStyle(
          color: Color(0xFF1D4ED8),
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      )
          : const Icon(
        Icons.work_rounded,
        color: Color(0xFF2563EB),
        size: 24,
      ),
    );
  }
}

class _SavedJobTag extends StatelessWidget {
  const _SavedJobTag({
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
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: textColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
import 'dart:async';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/employer_directory.dart';
import '../../models/job.dart';
import '../../services/auth_service.dart';
import '../../services/job_service.dart';
import '../../services/worker_profile_service.dart';
import '../auth/auth_prompt.dart';
import 'employer_detail_screen.dart';

class JobDetailScreen extends StatefulWidget {
  const JobDetailScreen({
    super.key,
    required this.job,
    this.guestMode = false,
    this.distanceKm,
    this.aiPercentage,
    this.aiReasons = const [],
  });

  final Job job;
  final bool guestMode;
  final double? distanceKm;
  final int? aiPercentage;
  final List<String> aiReasons;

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
  String? _appliedStatus;
  bool _loadingSimilarJobs = false;
  String? _similarJobsError;

  final Set<String> _savedSimilarJobIds = {};
  final Set<String> _savingSimilarJobIds = {};

  List<Map<String, dynamic>> _cvs = [];
  List<Job> _similarJobs = [];

  Job get job => widget.job;
  double? get _effectiveDistanceKm => widget.distanceKm ?? job.distanceKm;
  bool get _canOpenEmployerProfile =>
      job.employerId != null && job.employerId!.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadState();
    _loadSimilarJobs();
  }

  void _openEmployerProfile() {
    final employerId = job.employerId?.trim();
    if (employerId == null || employerId.isEmpty) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => EmployerDetailScreen(
          employerId: employerId,
          guestMode: widget.guestMode,
          initialSummary: EmployerSummary(
            id: employerId,
            companyName: job.employerName ?? 'Nhà tuyển dụng',
            employerType: job.employerType,
            logoUrl: job.employerAvatarUrl,
            verificationStatus:
            job.employerVerified ? 'VERIFIED' : 'UNVERIFIED',
            isVip: false,
            verificationLabel: null,
          ),
        ),
      ),
    );
  }

  Future<void> _loadSimilarJobs() async {
    setState(() {
      _loadingSimilarJobs = true;
      _similarJobsError = null;
    });

    try {
      final categoryId = job.categoryId;
      var result = await _jobService.searchJobs(
        categoryId: (categoryId != null && categoryId.isNotEmpty)
            ? categoryId
            : null,
        limit: 6,
      );

      var filtered = result.items
          .where((candidate) => candidate.id != job.id)
          .take(5)
          .toList();

      if (filtered.isEmpty && categoryId != null && categoryId.isNotEmpty) {
        result = await _jobService.searchJobs(limit: 6);
        filtered = result.items
            .where((candidate) => candidate.id != job.id)
            .take(5)
            .toList();
      }

      if (!mounted) return;
      setState(() {
        _similarJobs = filtered;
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
      final savedRecords = await _jobService.getSavedJobs();

      final savedIds = <String>{};
      for (final record in savedRecords) {
        final rawJob = record['job'];
        final id = rawJob is Map
            ? rawJob['id']?.toString()
            : record['id']?.toString();
        if (id != null && id.isNotEmpty) {
          savedIds.add(id);
        }
      }

      List<Map<String, dynamic>> cvs = [];
      if (job.cvRequired) {
        final rawCvs = await _jobService.getMyCvs();
        cvs = rawCvs
            .whereType()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }

      if (!mounted) return;

      setState(() {
        _isSaved = saved;
        _alreadyApplied = applied;
        _savedSimilarJobIds
          ..clear()
          ..addAll(savedIds);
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

  Future<void> _toggleSimilarSaved(Job targetJob) async {
    if (!await _requireAuthentication('lưu công việc yêu thích')) return;
    if (!_savingSimilarJobIds.add(targetJob.id)) return;
    setState(() {});

    try {
      if (_savedSimilarJobIds.contains(targetJob.id)) {
        await _jobService.unsaveJob(targetJob.id);
        _savedSimilarJobIds.remove(targetJob.id);
      } else {
        await _jobService.saveJob(targetJob.id);
        _savedSimilarJobIds.add(targetJob.id);
      }

      if (!mounted) return;
      setState(() {});
      _showMessage(
        _savedSimilarJobIds.contains(targetJob.id)
            ? 'Đã lưu công việc'
            : 'Đã bỏ lưu công việc',
      );
    } on DioException catch (e) {
      _showMessage(
        _dioMessage(e, 'Không thể cập nhật việc đã lưu'),
        error: true,
      );
    } finally {
      _savingSimilarJobIds.remove(targetJob.id);
      if (mounted) setState(() {});
    }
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

    final fileSize = await File(path).length();
    if (fileSize > 5 * 1024 * 1024) {
      _showMessage('CV không được vượt quá 5 MB.', error: true);
      return null;
    }

    if (!mounted) return null;
    setState(() => _uploadingCv = true);
    try {
      await _workerProfileService.uploadCv(path, file.name);
      final rawCvs = await _jobService.getMyCvs();
      final cvs = rawCvs
          .whereType()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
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

  Future<Position?> _tryGetCurrentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 4),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<_ApplySheetResult?> _openQuickApplySheet() async {
    final hasShifts = job.shifts.isNotEmpty;
    final hasBranches = job.branches.isNotEmpty;
    final isFixedPackage = job.shiftSelectionMode == 'FIXED_PACKAGE';

    final selectedShiftIds = <String>{};
    if (hasShifts) {
      if (isFixedPackage) {
        selectedShiftIds.addAll(job.shifts.map((s) => s.id));
      } else {
        final targetCount = job.minShiftsPerWeek.clamp(1, job.shifts.length);
        final availableShifts = job.shifts
            .where((s) => s.acceptedCount < s.headcount)
            .map((s) => s.id);
        selectedShiftIds.addAll(availableShifts.take(targetCount));
        if (selectedShiftIds.length < targetCount) {
          for (final s in job.shifts) {
            if (selectedShiftIds.length >= targetCount) break;
            selectedShiftIds.add(s.id);
          }
        }
      }
    }

    final selectedBranchIds = <String>{
      if (hasBranches) job.branches.first.id,
    };

    String? selectedCvId =
    _cvs.isNotEmpty ? _cvs.first['id']?.toString() : null;
    var sheetUploadingCv = false;
    final noteController = TextEditingController();

    final result = await showModalBottomSheet<_ApplySheetResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              job.isFull
                                  ? 'Đăng ký hàng chờ dự bị'
                                  : (job.isInstantBook
                                  ? 'Chốt suất làm việc ngay'
                                  : 'Xác nhận ứng tuyển'),
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          if (job.isInstantBook && !job.isFull)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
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
                                    size: 14,
                                    color: Color(0xFF16A34A),
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Duyệt tự động',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF15803D),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        job.isFull
                            ? 'Vị trí đã tạm đủ người. Hệ thống sẽ xếp bạn vào hàng chờ và tự động báo khi có suất trống.'
                            : (job.isInstantBook
                            ? 'Đạt điều kiện GPS & uy tín sẽ được nhận việc ngay lập tức.'
                            : 'Chọn ca làm và chi nhánh thuận tiện nhất để nhà tuyển dụng duyệt nhanh.'),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade600,
                          height: 1.4,
                        ),
                      ),
                      if (hasShifts) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            const Text(
                              'Chọn ca làm việc',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              isFixedPackage
                                  ? 'Bắt buộc trọn gói'
                                  : 'Tối thiểu ${job.minShiftsPerWeek} ca (${selectedShiftIds.length} đã chọn)',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: primaryColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...job.shifts.map((shift) {
                          final checked = selectedShiftIds.contains(shift.id);
                          final remaining =
                          (shift.headcount - shift.acceptedCount)
                              .clamp(0, shift.headcount);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: isFixedPackage
                                  ? null
                                  : () {
                                setSheetState(() {
                                  if (checked) {
                                    if (selectedShiftIds.length >
                                        job.minShiftsPerWeek) {
                                      selectedShiftIds.remove(shift.id);
                                    }
                                  } else {
                                    selectedShiftIds.add(shift.id);
                                  }
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: checked
                                      ? const Color(0xFFEFF6FF)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: checked
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      checked
                                          ? Icons.check_box_rounded
                                          : Icons.check_box_outline_blank_rounded,
                                      size: 20,
                                      color: checked
                                          ? primaryColor
                                          : const Color(0xFF94A3B8),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${shift.label}${shift.dayText.isNotEmpty ? ' (${shift.dayText})' : ''}',
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            shift.timeRangeText,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: remaining > 0
                                            ? const Color(0xFFECFDF5)
                                            : const Color(0xFFFEF3C7),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        remaining > 0
                                            ? 'Còn $remaining/${shift.headcount}'
                                            : 'Chờ suất',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: remaining > 0
                                              ? const Color(0xFF15803D)
                                              : const Color(0xFFB45309),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                      if (hasBranches) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            const Text(
                              'Chọn chi nhánh ưu tiên',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              'Tối đa 3 cơ sở (${selectedBranchIds.length}/3)',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ...job.branches.map((branch) {
                          final checked = selectedBranchIds.contains(branch.id);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                setSheetState(() {
                                  if (checked) {
                                    if (selectedBranchIds.length > 1) {
                                      selectedBranchIds.remove(branch.id);
                                    }
                                  } else if (selectedBranchIds.length < 3) {
                                    selectedBranchIds.add(branch.id);
                                  }
                                });
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: checked
                                      ? const Color(0xFFEFF6FF)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: checked
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      checked
                                          ? Icons.radio_button_checked_rounded
                                          : Icons.radio_button_off_rounded,
                                      size: 20,
                                      color: checked
                                          ? primaryColor
                                          : const Color(0xFF94A3B8),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            branch.branchName,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (branch.address.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              branch.address,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${branch.acceptedCount}/${branch.headcount} suất',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF475569),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                      if (job.cvRequired) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'CV đính kèm (Bắt buộc)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (_cvs.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'Bạn chưa có CV. Nhấn "Tải CV PDF mới" bên dưới để bổ sung ngay.',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          )
                        else
                          ..._cvs.map((cv) {
                            final id = cv['id']?.toString();
                            final name = cv['fileName']?.toString() ?? 'CV';
                            final isChosen = id != null && id == selectedCvId;
                            return ListTile(
                              dense: true,
                              contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              tileColor: isChosen
                                  ? const Color(0xFFEFF6FF)
                                  : Colors.transparent,
                              leading: const Icon(
                                Icons.picture_as_pdf_outlined,
                                color: primaryColor,
                              ),
                              title: Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              trailing: Icon(
                                isChosen
                                    ? Icons.check_circle_rounded
                                    : Icons.circle_outlined,
                                color: isChosen ? primaryColor : Colors.grey,
                              ),
                              onTap: id == null
                                  ? null
                                  : () => setSheetState(() => selectedCvId = id),
                            );
                          }),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: sheetUploadingCv
                                ? null
                                : () async {
                              setSheetState(() => sheetUploadingCv = true);
                              final newId = await _uploadCv();
                              if (ctx.mounted) {
                                setSheetState(() {
                                  sheetUploadingCv = false;
                                  if (newId != null) {
                                    selectedCvId = newId;
                                  }
                                });
                              }
                            },
                            icon: sheetUploadingCv
                                ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                                : const Icon(Icons.upload_file_rounded, size: 18),
                            label: Text(
                              sheetUploadingCv
                                  ? 'Đang tải CV...'
                                  : 'Tải CV PDF mới',
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      TextField(
                        controller: noteController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: 'Lời nhắn nhanh (không bắt buộc)',
                          hintText:
                          'VD: Em ở gần chi nhánh, có thể đi làm ngay hôm nay',
                          filled: true,
                          fillColor: const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                            const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                            const BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: sheetUploadingCv ||
                              (job.cvRequired &&
                                  (selectedCvId == null ||
                                      selectedCvId!.isEmpty))
                              ? null
                              : () {
                            Navigator.pop(
                              sheetContext,
                              _ApplySheetResult(
                                cvId: selectedCvId,
                                note: noteController.text.trim(),
                                selectedShiftIds:
                                selectedShiftIds.toList(),
                                selectedBranchIds:
                                selectedBranchIds.toList(),
                              ),
                            );
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: job.isFull
                                ? const Color(0xFFD97706)
                                : primaryColor,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: Icon(
                            job.isInstantBook && !job.isFull
                                ? Icons.bolt_rounded
                                : Icons.send_rounded,
                          ),
                          label: Text(
                            job.isFull
                                ? 'Xác nhận vào hàng chờ'
                                : (job.isInstantBook
                                ? 'Chốt suất ngay'
                                : 'Gửi hồ sơ ứng tuyển'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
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

    WidgetsBinding.instance.addPostFrameCallback((_) {
      noteController.dispose();
    });
    return result;
  }

  Future<void> _apply() async {
    if (_applying || _uploadingCv || _alreadyApplied) return;
    if (!await _requireAuthentication('ứng tuyển công việc')) return;

    FocusManager.instance.primaryFocus?.unfocus();

    final sheetResult = await _openQuickApplySheet();
    if (sheetResult == null || !mounted) return;

    setState(() => _applying = true);

    try {
      final position = await _tryGetCurrentPosition();
      final created = await _jobService.applyToJob(
        jobId: job.id,
        cvId: sheetResult.cvId,
        note: sheetResult.note,
        selectedShiftIds: sheetResult.selectedShiftIds,
        selectedBranchIds: sheetResult.selectedBranchIds,
        currentLat: position?.latitude,
        currentLng: position?.longitude,
      );

      if (!mounted) return;

      final resultStatus = created['status']?.toString() ?? 'APPLIED';
      final waitlistRank = created['waitlistRank'];

      setState(() {
        _alreadyApplied = true;
        _appliedStatus = resultStatus;
      });

      if (resultStatus == 'ACCEPTED') {
        _showMessage(
          'Chúc mừng! Bạn đã chốt suất thành công (Instant Book). Hãy kiểm tra mục Hoạt động để xác nhận ca làm.',
        );
      } else if (resultStatus == 'WAITLIST') {
        _showMessage(
          'Bạn đã vào hàng chờ dự bị${waitlistRank != null ? ' (#$waitlistRank)' : ''}. Hệ thống sẽ báo ngay khi có suất trống!',
        );
      } else {
        _showMessage('Ứng tuyển thành công!');
      }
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

  String _employerRoleLabel() {
    return job.employerType == 'INDIVIDUAL'
        ? 'Cá nhân / Hộ gia đình'
        : 'Doanh nghiệp / Cửa hàng';
  }

  Widget _buildGeneralInfoCard() {
    final hasCategory = job.categoryName?.trim().isNotEmpty == true;
    final hasSkills = job.skills.isNotEmpty;
    final scheduleValue = job.compactScheduleText.isNotEmpty
        ? job.compactScheduleText
        : job.scheduleText;

    final rows = <Widget>[
      _DetailRow(
        icon: Icons.groups_outlined,
        label: 'Chỉ tiêu tuyển',
        value: '${job.headcount} người (${job.headcountSummaryText})',
      ),
      _DetailRow(
        icon: job.isInstantBook
            ? Icons.bolt_rounded
            : Icons.fact_check_outlined,
        label: 'Hình thức nhận',
        value: job.hireModeText,
      ),
      if (job.maxRadiusKm != null)
        _DetailRow(
          icon: Icons.radar_rounded,
          label: 'Phạm vi GPS',
          value:
          'Ưu tiên ứng viên trong bán kính ${job.maxRadiusKm!.toStringAsFixed(0)} km',
        ),
      if (hasCategory)
        _DetailRow(
          icon: Icons.category_outlined,
          label: 'Lĩnh vực',
          value: job.categoryName!.trim(),
        ),
      if (hasSkills)
        _DetailRow(
          icon: Icons.psychology_outlined,
          label: 'Kỹ năng',
          customValue: Wrap(
            spacing: 7,
            runSpacing: 7,
            children: job.skills.map((skill) => _SkillChip(text: skill)).toList(),
          ),
        ),
      _DetailRow(
        icon: Icons.schedule_rounded,
        label: 'Lịch làm',
        value: scheduleValue,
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
    ];

    return _SectionCard(
      title: 'Thông tin chung',
      child: Column(children: rows),
    );
  }

  Widget _buildShiftsCard() {
    final isFixedPackage = job.shiftSelectionMode == 'FIXED_PACKAGE';
    return _SectionCard(
      title: 'Khung ca làm việc (${job.shifts.length} ca)',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              isFixedPackage
                  ? 'Nhận trọn gói toàn bộ các ca làm việc bên dưới'
                  : 'Tự chọn ca linh hoạt (tối thiểu ${job.minShiftsPerWeek} ca/tuần)',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1D4ED8),
              ),
            ),
          ),
          ...job.shifts.asMap().entries.map((entry) {
            final isLast = entry.key == job.shifts.length - 1;
            final shift = entry.value;
            final remaining = (shift.headcount - shift.acceptedCount)
                .clamp(0, shift.headcount);
            return Container(
              margin: EdgeInsets.only(bottom: isLast ? 0 : 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: primaryColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.access_time_filled_rounded,
                      size: 19,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${shift.label}${shift.dayText.isNotEmpty ? ' • ${shift.dayText}' : ''}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          shift.timeRangeText,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: remaining > 0
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      remaining > 0
                          ? 'Còn $remaining/${shift.headcount} suất'
                          : 'Đủ suất (Chờ)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: remaining > 0
                            ? const Color(0xFF15803D)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildBranchesCard() {
    return _SectionCard(
      title: 'Cơ sở / Chi nhánh tuyển dụng (${job.branches.length})',
      child: Column(
        children: job.branches.asMap().entries.map((entry) {
          final isLast = entry.key == job.branches.length - 1;
          final branch = entry.value;
          return Container(
            margin: EdgeInsets.only(bottom: isLast ? 0 : 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.storefront_rounded,
                    size: 19,
                    color: primaryColor,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        branch.branchName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      if (branch.address.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          branch.address,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.grey.shade600,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${branch.acceptedCount}/${branch.headcount} suất',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: primaryColor,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final distanceKm = _effectiveDistanceKm;
    final hasRequirementsText = job.requirements?.trim().isNotEmpty == true;
    final hasBranchMarkers = job.branches.any(
          (b) => b.latitude != 0 && b.longitude != 0,
    );
    final showMap = job.hasCoordinates || hasBranchMarkers;

    final mapCenter = job.hasCoordinates
        ? LatLng(job.latitude!, job.longitude!)
        : (hasBranchMarkers
        ? LatLng(
      job.branches.first.latitude,
      job.branches.first.longitude,
    )
        : const LatLng(10.7769, 106.7009));

    final markers = <Marker>[
      if (hasBranchMarkers)
        ...job.branches
            .where((b) => b.latitude != 0 && b.longitude != 0)
            .map(
              (b) => Marker(
            point: LatLng(b.latitude, b.longitude),
            width: 40,
            height: 40,
            child: const Icon(
              Icons.location_on_rounded,
              size: 38,
              color: Colors.red,
            ),
          ),
        )
      else if (job.hasCoordinates)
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
    ];

    final applyButtonText = _alreadyApplied
        ? (_appliedStatus == 'ACCEPTED'
        ? 'Đã chốt suất thành công'
        : (_appliedStatus == 'WAITLIST'
        ? 'Đã vào hàng chờ dự bị'
        : 'Đã ứng tuyển'))
        : job.isFull
        ? 'Đăng ký hàng chờ dự bị'
        : job.isInstantBook
        ? (_uploadingCv ? 'Đang tải CV...' : 'Chốt suất làm việc ngay')
        : job.cvRequired
        ? (_uploadingCv ? 'Đang tải CV...' : 'Chọn CV và ứng tuyển')
        : 'Ứng tuyển ngay';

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
            _HeaderCard(
              job: job,
              distanceKm: distanceKm,
              aiPercentage: widget.aiPercentage,
              onTapEmployer:
              _canOpenEmployerProfile ? _openEmployerProfile : null,
            ),
            if (widget.aiPercentage != null &&
                widget.aiReasons.isNotEmpty) ...[
              const SizedBox(height: 16),
              _AiReasonsCard(
                percentage: widget.aiPercentage!,
                reasons: widget.aiReasons,
              ),
            ],
            if (job.shifts.isNotEmpty) ...[
              const SizedBox(height: 18),
              _buildShiftsCard(),
            ],
            if (job.branches.isNotEmpty) ...[
              const SizedBox(height: 18),
              _buildBranchesCard(),
            ],
            const SizedBox(height: 18),
            _SectionCard(
              title: 'Mô tả công việc',
              child: Text(
                job.description?.trim().isNotEmpty == true
                    ? job.description!.trim()
                    : 'Nhà tuyển dụng chưa cập nhật mô tả.',
                style: TextStyle(color: Colors.grey.shade700, height: 1.6),
              ),
            ),
            if (hasRequirementsText) ...[
              const SizedBox(height: 18),
              _SectionCard(
                title: 'Yêu cầu công việc',
                child: Text(
                  job.requirements!.trim(),
                  style: TextStyle(
                    color: Colors.grey.shade700,
                    height: 1.6,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            _buildGeneralInfoCard(),
            if (showMap) ...[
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
                            initialCenter: mapCenter,
                            initialZoom:
                            hasBranchMarkers && job.branches.length > 1
                                ? 12.5
                                : 15.0,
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
                            MarkerLayer(markers: markers),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                job.location?.trim().isNotEmpty == true
                                    ? job.location!
                                    : 'Tọa độ địa điểm làm việc',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (distanceKm != null) ...[
                                const SizedBox(height: 6),
                                _DistanceBadge(
                                  distanceKm: distanceKm,
                                  prefix: 'Cách bạn ',
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () async {
                            final uri = Uri.parse(
                              'https://www.google.com/maps/search/?api=1&query=${mapCenter.latitude},${mapCenter.longitude}',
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
            if (job.employerName?.isNotEmpty == true) ...[
              const SizedBox(height: 18),
              _SectionCard(
                title: 'Nhà tuyển dụng',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _canOpenEmployerProfile ? _openEmployerProfile : null,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        _EmployerLogo(job: job, size: 54),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      job.employerName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (job.employerVerified) ...[
                                    const SizedBox(width: 5),
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 17,
                                      color: Color(0xFF2563EB),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _employerRoleLabel(),
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 12.5,
                                ),
                              ),
                              if (_canOpenEmployerProfile) ...[
                                const SizedBox(height: 5),
                                const Text(
                                  'Xem hồ sơ & đánh giá uy tín',
                                  style: TextStyle(
                                    color: Color(0xFF2563EB),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (_canOpenEmployerProfile)
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFF2563EB),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
            if (_loadingSimilarJobs ||
                _similarJobsError != null ||
                _similarJobs.isNotEmpty) ...[
              const SizedBox(height: 22),
              const Text(
                'Công việc tương tự',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 12),
              if (_loadingSimilarJobs)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Center(child: CircularProgressIndicator()),
                )
              else if (_similarJobsError != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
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
                  ),
                )
              else
                ..._similarJobs.map(
                      (similarJob) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _SimilarJobCard(
                      job: similarJob,
                      isSaved: _savedSimilarJobIds.contains(similarJob.id),
                      saving: _savingSimilarJobIds.contains(similarJob.id),
                      onToggleSaved: () => _toggleSimilarSaved(similarJob),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => JobDetailScreen(
                              job: similarJob,
                              guestMode: widget.guestMode,
                            ),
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
                backgroundColor: job.isFull && !_alreadyApplied
                    ? const Color(0xFFD97706)
                    : primaryColor,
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
                    : (job.isInstantBook && !job.isFull
                    ? Icons.bolt_rounded
                    : Icons.send_rounded),
              ),
              label: Text(
                applyButtonText,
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

class _ApplySheetResult {
  const _ApplySheetResult({
    this.cvId,
    this.note,
    this.selectedShiftIds = const [],
    this.selectedBranchIds = const [],
  });

  final String? cvId;
  final String? note;
  final List<String> selectedShiftIds;
  final List<String> selectedBranchIds;
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.job,
    this.distanceKm,
    this.aiPercentage,
    this.onTapEmployer,
  });

  final Job job;
  final double? distanceKm;
  final int? aiPercentage;
  final VoidCallback? onTapEmployer;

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
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: onTapEmployer,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _EmployerLogo(job: job, size: 54),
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
                ),
              ),
              if (aiPercentage != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C3AED),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.auto_awesome_rounded,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Phù hợp $aiPercentage%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _DetailBadge(
                label: job.isFull
                    ? 'Đủ chỉ tiêu (${job.acceptedCount}/${job.headcount})'
                    : job.headcountSummaryText,
                icon: Icons.groups_rounded,
                color: job.isFull
                    ? const Color(0xFFD97706)
                    : const Color(0xFF0284C7),
              ),
              if (job.isInstantBook)
                const _DetailBadge(
                  label: 'Chốt suất tự động',
                  icon: Icons.bolt_rounded,
                  color: Color(0xFF16A34A),
                ),
              if (job.cvRequired)
                const _DetailBadge(
                  label: 'Yêu cầu CV',
                  icon: Icons.description_outlined,
                  color: Color(0xFF1D4ED8),
                ),
            ],
          ),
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
                color: distanceKm != null
                    ? const Color(0xFF2563EB)
                    : Colors.grey.shade600,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  job.location?.trim().isNotEmpty == true
                      ? job.location!
                      : 'Chưa cập nhật địa điểm',
                  style: TextStyle(color: Colors.grey.shade700, height: 1.35),
                ),
              ),
              if (distanceKm != null) ...[
                const SizedBox(width: 8),
                _DistanceBadge(distanceKm: distanceKm!),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _AiReasonsCard extends StatelessWidget {
  const _AiReasonsCard({
    required this.percentage,
    required this.reasons,
  });

  final int percentage;
  final List<String> reasons;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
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
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: Color(0xFF7C3AED),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Vì sao AI gợi ý công việc này ($percentage%)',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF5B21B6),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: reasons
                .map(
                  (reason) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF7C3AED).withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  reason,
                  style: const TextStyle(
                    color: Color(0xFF6D28D9),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class _DistanceBadge extends StatelessWidget {
  const _DistanceBadge({
    required this.distanceKm,
    this.prefix = '',
  });

  final double distanceKm;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.near_me_rounded,
            size: 11.5,
            color: Color(0xFF2563EB),
          ),
          const SizedBox(width: 3),
          Text(
            '$prefix${distanceKm.toStringAsFixed(1)} km',
            style: const TextStyle(
              color: Color(0xFF2563EB),
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmployerLogo extends StatelessWidget {
  const _EmployerLogo({
    required this.job,
    this.size = 56,
  });

  final Job job;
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

  @override
  Widget build(BuildContext context) {
    final imageUrl = job.employerAvatarUrl?.trim() ?? '';
    if (imageUrl.isNotEmpty) {
      return Container(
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
            imageUrl,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => _fallback(),
          ),
        ),
      );
    }

    return _fallback();
  }

  Widget _fallback() {
    final initials = _initials(job.employerName);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      alignment: Alignment.center,
      child: initials.isNotEmpty
          ? Text(
        initials,
        style: TextStyle(
          color: const Color(0xFF1D4ED8),
          fontSize: size * 0.34,
          fontWeight: FontWeight.w800,
        ),
      )
          : Icon(
        _categoryIcon(job.categoryName),
        color: const Color(0xFF2563EB),
        size: size * 0.46,
      ),
    );
  }
}

class _SimilarJobCard extends StatelessWidget {
  const _SimilarJobCard({
    required this.job,
    required this.onTap,
    required this.isSaved,
    required this.saving,
    required this.onToggleSaved,
  });

  final Job job;
  final VoidCallback onTap;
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
                  _EmployerLogo(job: job, size: 56),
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
                  if (job.isInstantBook)
                    const _CardBottomTag(
                      icon: Icons.bolt_rounded,
                      text: 'Chốt tự động',
                      backgroundColor: Color(0xFFECFDF5),
                      textColor: Color(0xFF15803D),
                      borderColor: Color(0xFFA7F3D0),
                    ),
                  _CardBottomTag(
                    icon: Icons.groups_rounded,
                    text: job.headcountSummaryText,
                    backgroundColor: const Color(0xFFF0F9FF),
                    textColor: const Color(0xFF0369A1),
                  ),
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
    this.value,
    this.customValue,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? customValue;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                const SizedBox(height: 3),
                if (customValue != null)
                  customValue!
                else if (value != null)
                  Text(
                    value!,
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
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: const Color(0xFF2563EB).withValues(alpha: 0.16),
        ),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFF1D4ED8),
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';
import '../../models/worker_profile.dart';
import '../../services/cv_assistant_service.dart';
import '../../services/worker_profile_service.dart';
import '../../widgets/avatar_crop_dialog.dart';
import '../auth/auth_prompt.dart';
import 'cv_assistant_sheets.dart';

class WorkerProfileScreen extends StatefulWidget {
  const WorkerProfileScreen({
    super.key,
    this.guestMode = false,
    this.onSwitchToEmployer,
  });

  final bool guestMode;
  final VoidCallback? onSwitchToEmployer;

  @override
  State<WorkerProfileScreen> createState() => _WorkerProfileScreenState();
}

class _WorkerProfileScreenState extends State<WorkerProfileScreen> {
  static const Color primaryColor = Color(0xFF2563EB);
  static const Color _primary = Color(0xFF2563EB);
  static const Color aiColor = Color(0xFF7C3AED);

  final WorkerProfileService _service = WorkerProfileService();
  final CvAssistantService _cvAssistant = CvAssistantService();

  final TextEditingController _fullNameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _bioController = TextEditingController();
  final TextEditingController _searchAreaController = TextEditingController();
  final TextEditingController _salaryController = TextEditingController();

  WorkerProfile? _profile;

  List<WorkerOption> _categories = [];
  List<WorkerOption> _skills = [];

  final Set<String> _selectedCategoryIds = {};
  final Set<String> _selectedSkillIds = {};
  final Map<String, _EditableAvailability> _availability = {};

  String? _preferredSalaryType;
  int? _maxDistanceKm;

  bool _loading = true;
  bool _saving = false;
  bool _isEditing = false;
  bool _uploadingCv = false;
  bool _uploadingAvatar = false;
  bool _togglingAvailable = false;

  String? _error;

  @override
  void initState() {
    super.initState();

    if (!widget.guestMode) {
      _loadData();
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _bioController.dispose();
    _searchAreaController.dispose();
    _salaryController.dispose();

    super.dispose();
  }

  Future<void> _loadData({bool preserveEdits = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _service.getMyProfile(),
        _service.getCategories(),
        _service.getSkills(),
      ]);

      if (!mounted) {
        return;
      }

      final profile = results[0] as WorkerProfile;
      final categories = results[1] as List<WorkerOption>;
      final skills = results[2] as List<WorkerOption>;

      if (!preserveEdits) {
        _applyProfile(profile);
      }

      setState(() {
        _profile = profile;
        _categories = categories;
        _skills = skills;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _error = _friendlyError(e);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _applyProfile(WorkerProfile profile) {
    _fullNameController.text = profile.fullName ?? '';
    _phoneController.text = profile.phone ?? '';
    _bioController.text = profile.bio ?? '';
    _searchAreaController.text = profile.searchArea ?? '';

    _salaryController.text = profile.preferredMinSalary == null
        ? ''
        : profile.preferredMinSalary!.round().toString();

    _preferredSalaryType = profile.preferredSalaryType;
    _maxDistanceKm = profile.maxDistanceKm;

    _selectedSkillIds
      ..clear()
      ..addAll(profile.skills.map((item) => item.id));

    _selectedCategoryIds
      ..clear()
      ..addAll(profile.categories.map((item) => item.id));

    _availability.clear();

    for (final item in profile.availabilities) {
      _availability[item.dayOfWeek] = _EditableAvailability(
        dayOfWeek: item.dayOfWeek,
        startTime: _parseTime(item.startTime),
        endTime: _parseTime(item.endTime),
      );
    }
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }

    double? salary;
    final salaryText = _salaryController.text.replaceAll(RegExp(r'[^0-9]'), '');

    if (salaryText.isNotEmpty) {
      salary = double.tryParse(salaryText);

      if (salary == null) {
        _showMessage('Mức lương không hợp lệ');
        return;
      }

      if (_preferredSalaryType == null) {
        _showMessage('Hãy chọn đơn vị lương');
        return;
      }
    }

    for (final item in _availability.values) {
      final start = item.startTime.hour * 60 + item.startTime.minute;
      final end = item.endTime.hour * 60 + item.endTime.minute;

      if (start == end) {
        _showMessage('Giờ bắt đầu và kết thúc không được giống nhau');
        return;
      }
    }

    setState(() {
      _saving = true;
    });

    try {
      final updated = await _service.updateMyProfile(
        fullName: _fullNameController.text,
        phone: _phoneController.text,
        bio: _bioController.text,
        searchArea: _searchAreaController.text,
        preferredMinSalary: salary,
        preferredSalaryType: salary == null ? null : _preferredSalaryType,
        maxDistanceKm: _maxDistanceKm,
        skillIds: _selectedSkillIds.toList(),
        categoryIds: _selectedCategoryIds.toList(),
        availabilities: _availability.values
            .map(
              (item) => {
            'dayOfWeek': item.dayOfWeek,
            'startTime': _formatTime(item.startTime),
            'endTime': _formatTime(item.endTime),
          },
        )
            .toList(),
      );

      if (!mounted) {
        return;
      }

      _applyProfile(updated);

      setState(() {
        _profile = updated;
        _isEditing = false;
      });

      _showMessage(
        updated.aiProfile.ready
            ? 'Đã lưu hồ sơ. AI đã sẵn sàng.'
            : 'Đã lưu hồ sơ.',
      );
    } catch (e) {
      _showMessage(_friendlyError(e));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  void _cancelEditing() {
    final profile = _profile;
    if (profile != null) {
      _applyProfile(profile);
    }
    setState(() {
      _isEditing = false;
    });
  }

  Future<void> _toggleAvailableNow(bool value) async {
    if (_togglingAvailable || _profile == null) return;

    setState(() => _togglingAvailable = true);
    try {
      final updated = await _service.toggleAvailableNow(value);
      if (!mounted) return;
      setState(() {
        _profile = updated;
      });
      _showMessage(
        value
            ? 'Đã bật: Nhà tuyển dụng quanh đây có thể tìm thấy và mời bạn nhận việc.'
            : 'Đã tắt: Hồ sơ của bạn sẽ không hiển thị trong mục tìm ứng viên.',
      );
    } catch (e) {
      if (mounted) _showMessage(_friendlyError(e));
    } finally {
      if (mounted) setState(() => _togglingAvailable = false);
    }
  }

  Future<void> _uploadCv() async {
    if (_uploadingCv) return;

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (file == null) return;

    final filePath = file.path;
    if (filePath == null) {
      _showMessage('Không thể đọc file CV đã chọn.');
      return;
    }

    final fileSize = file.lengthSync() ?? await file.length();
    if (fileSize == null) {
      _showMessage('Không thể xác định dung lượng file CV.');
      return;
    }
    if (fileSize > 5 * 1024 * 1024) {
      _showMessage('CV không được vượt quá 5 MB.');
      return;
    }

    setState(() => _uploadingCv = true);
    try {
      await _service.uploadCv(filePath, file.name);
      await _loadData(preserveEdits: _isEditing);
      if (mounted) _showMessage('Đã tải CV lên thành công.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _uploadingCv = false);
    }
  }

  Future<void> _deleteCv(WorkerCv cv) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa CV?'),
        content: Text('Bạn có chắc muốn xóa "${cv.fileName}" khỏi hồ sơ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Xóa CV'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.deleteCv(cv.id);
      await _loadData(preserveEdits: _isEditing);
      if (mounted) _showMessage('Đã xóa CV.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error));
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_uploadingAvatar) return;

    final file = await FilePicker.pickFile(
      type: FileType.image,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return;

    final filePath = file.path;
    if (filePath == null) {
      _showMessage('Không thể đọc file ảnh đã chọn.');
      return;
    }

    final rawBytes = await File(filePath).readAsBytes();
    if (!mounted) return;

    final croppedPath = await AvatarCropScreen.open(
      context,
      imageBytes: rawBytes,
    );
    if (croppedPath == null || !mounted) return;

    final croppedSize = await File(croppedPath).length();
    if (croppedSize > 5 * 1024 * 1024) {
      _showMessage('Ảnh avatar không được vượt quá 5 MB.');
      return;
    }

    setState(() => _uploadingAvatar = true);
    try {
      final updated = await _service.uploadAvatar(croppedPath, 'avatar.png');
      if (!mounted) return;
      _applyProfile(updated);
      setState(() {
        _profile = updated;
      });
      _showMessage('Đã cập nhật avatar.');
    } catch (error) {
      if (mounted) _showMessage(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _openMultiSelectSheet({
    required String title,
    required String subtitle,
    required List<WorkerOption> options,
    required Set<String> targetSet,
    required bool showSearch,
  }) async {
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MultiSelectSheet(
        title: title,
        subtitle: subtitle,
        options: options,
        initialSelectedIds: targetSet,
        showSearch: showSearch,
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      targetSet
        ..clear()
        ..addAll(result);
    });
  }

  List<WorkerOption> _resolveSelectedOptions(
      List<WorkerOption> allOptions,
      List<WorkerOption> profileFallback,
      Set<String> selectedIds,
      ) {
    final map = <String, WorkerOption>{};
    for (final item in profileFallback) {
      map[item.id] = item;
    }
    for (final item in allOptions) {
      map[item.id] = item;
    }

    final resolved = <WorkerOption>[];
    for (final id in selectedIds) {
      final option = map[id];
      if (option != null) {
        resolved.add(option);
      }
    }
    return resolved;
  }

  (TimeOfDay, TimeOfDay) _referenceAvailabilityTime() {
    for (final day in _days.keys) {
      final existing = _availability[day];
      if (existing != null) {
        return (existing.startTime, existing.endTime);
      }
    }
    return (
    const TimeOfDay(hour: 8, minute: 0),
    const TimeOfDay(hour: 17, minute: 0),
    );
  }

  void _applyAvailabilityPreset(Iterable<String> dayKeys) {
    final ref = _referenceAvailabilityTime();
    setState(() {
      final updated = <String, _EditableAvailability>{};
      for (final day in dayKeys) {
        final existing = _availability[day];
        updated[day] = _EditableAvailability(
          dayOfWeek: day,
          startTime: existing?.startTime ?? ref.$1,
          endTime: existing?.endTime ?? ref.$2,
        );
      }
      _availability
        ..clear()
        ..addAll(updated);
    });
  }

  void _syncAllAvailabilityTimes() {
    final enabledKeys = _days.keys.where(_availability.containsKey).toList();
    if (enabledKeys.length < 2) return;

    final first = _availability[enabledKeys.first]!;
    setState(() {
      for (final key in enabledKeys.skip(1)) {
        _availability[key]!.startTime = first.startTime;
        _availability[key]!.endTime = first.endTime;
      }
    });
    _showMessage(
      'Đã đồng bộ ${_formatTime(first.startTime)} - ${_formatTime(first.endTime)} cho tất cả ngày đã chọn.',
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.guestMode) {
      return _buildGuestAccount();
    }

    return SafeArea(
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FB),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _buildError()
            : _buildContent(),
      ),
    );
  }

  Widget _buildContent() {
    final profile = _profile;

    if (profile == null) {
      return _buildError();
    }

    return RefreshIndicator(
      onRefresh: _isEditing ? () async {} : _loadData,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 120),
        children: [
          _buildHeader(profile),
          const SizedBox(height: 16),
          _buildAvailableNowCard(profile),
          const SizedBox(height: 18),
          if (widget.onSwitchToEmployer != null) ...[
            _buildSwitchToEmployerButton(),
            const SizedBox(height: 18),
          ],
          _buildAiCard(profile),
          const SizedBox(height: 20),
          if (_isEditing) ...[
            _ProfileSection(
              title: 'Thông tin cá nhân',
              icon: Icons.person_outline_rounded,
              child: Column(
                children: [
                  TextField(
                    controller: _fullNameController,
                    decoration: const InputDecoration(
                      labelText: 'Họ và tên',
                      prefixIcon: Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Số điện thoại',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _bioController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Giới thiệu bản thân',
                      hintText: 'Ví dụ: Sinh viên, có kinh nghiệm bán hàng...',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _buildCompactPickerSection(
              title: 'Lĩnh vực quan tâm',
              subtitle: 'AI dùng để ưu tiên loại việc phù hợp.',
              icon: Icons.grid_view_rounded,
              emptyText: 'Chưa chọn lĩnh vực nào.',
              selectedOptions: _resolveSelectedOptions(
                _categories,
                profile.categories,
                _selectedCategoryIds,
              ),
              onPick: () => _openMultiSelectSheet(
                title: 'Chọn lĩnh vực quan tâm',
                subtitle: 'Chọn một hoặc nhiều lĩnh vực bạn muốn làm.',
                options: _categories,
                targetSet: _selectedCategoryIds,
                showSearch: _categories.length > 8,
              ),
              onRemove: (id) {
                setState(() => _selectedCategoryIds.remove(id));
              },
            ),
            const SizedBox(height: 14),
            _buildCompactPickerSection(
              title: 'Kỹ năng',
              subtitle: 'Chọn những kỹ năng bạn thực sự có.',
              icon: Icons.psychology_outlined,
              emptyText: 'Chưa chọn kỹ năng nào.',
              selectedOptions: _resolveSelectedOptions(
                _skills,
                profile.skills,
                _selectedSkillIds,
              ),
              onPick: () => _openMultiSelectSheet(
                title: 'Chọn kỹ năng',
                subtitle: 'Tìm và chạm để thêm kỹ năng vào hồ sơ.',
                options: _skills,
                targetSet: _selectedSkillIds,
                showSearch: true,
              ),
              onRemove: (id) {
                setState(() => _selectedSkillIds.remove(id));
              },
            ),
            const SizedBox(height: 14),
            _ProfileSection(
              title: 'Khu vực muốn làm',
              icon: Icons.location_on_outlined,
              subtitle:
              'Bạn có thể nhập quận, thành phố hoặc khu vực mong muốn.',
              child: Column(
                children: [
                  TextField(
                    controller: _searchAreaController,
                    decoration: const InputDecoration(
                      labelText: 'Khu vực tìm việc',
                      hintText: 'Ví dụ: Thủ Dầu Một, Bình Dương',
                      prefixIcon: Icon(Icons.map_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<int>(
                    initialValue: _maxDistanceKm,
                    decoration: const InputDecoration(
                      labelText: 'Khoảng cách mong muốn',
                      prefixIcon: Icon(Icons.near_me_outlined),
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Trong 1 km')),
                      DropdownMenuItem(value: 3, child: Text('Trong 3 km')),
                      DropdownMenuItem(value: 5, child: Text('Trong 5 km')),
                      DropdownMenuItem(value: 10, child: Text('Trong 10 km')),
                      DropdownMenuItem(value: 20, child: Text('Trong 20 km')),
                      DropdownMenuItem(value: 50, child: Text('Trong 50 km')),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _maxDistanceKm = value;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: Colors.grey.shade500,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Lọc chính xác theo km sẽ dùng tọa độ khi tích hợp Google Maps/GPS.',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 11.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _ProfileSection(
              title: 'Mức lương mong muốn',
              icon: Icons.payments_outlined,
              child: Column(
                children: [
                  TextField(
                    controller: _salaryController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Mức tối thiểu',
                      hintText: 'Ví dụ: 30000',
                      prefixIcon: Icon(Icons.payments_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _preferredSalaryType,
                    decoration: const InputDecoration(
                      labelText: 'Đơn vị lương',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'HOURLY',
                        child: Text('Theo giờ'),
                      ),
                      DropdownMenuItem(
                        value: 'DAILY',
                        child: Text('Theo ngày'),
                      ),
                      DropdownMenuItem(value: 'SHIFT', child: Text('Theo ca')),
                      DropdownMenuItem(
                        value: 'MONTHLY',
                        child: Text('Theo tháng'),
                      ),
                      DropdownMenuItem(
                        value: 'FIXED',
                        child: Text('Trọn công việc'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _preferredSalaryType = value;
                      });
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _buildAvailabilitySection(),
            const SizedBox(height: 18),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.save_rounded),
                label: Text(_saving ? 'Đang lưu...' : 'Lưu hồ sơ'),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: _saving ? null : _cancelEditing,
              child: const Text('Hủy thay đổi'),
            ),
          ] else ...[
            _buildOverview(profile),
          ],
          const SizedBox(height: 18),
          _buildCvSection(profile),
        ],
      ),
    );
  }

  Widget _buildCompactPickerSection({
    required String title,
    required String subtitle,
    required IconData icon,
    required String emptyText,
    required List<WorkerOption> selectedOptions,
    required VoidCallback onPick,
    required ValueChanged<String> onRemove,
  }) {
    final count = selectedOptions.length;

    return _ProfileSection(
      title: count > 0 ? '$title ($count)' : title,
      subtitle: subtitle,
      icon: icon,
      contentSpacing: 12,
      trailing: FilledButton.tonalIcon(
        onPressed: onPick,
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: Icon(
          count > 0 ? Icons.tune_rounded : Icons.add_rounded,
          size: 16,
        ),
        label: Text(
          count > 0 ? 'Sửa' : 'Chọn',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
      child: selectedOptions.isEmpty
          ? Text(
        emptyText,
        style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
      )
          : Wrap(
        spacing: 6,
        runSpacing: 6,
        children: selectedOptions.map((item) {
          return InputChip(
            label: Text(
              item.name,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E3A8A),
              ),
            ),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: const Color(0xFFEFF6FF),
            side: const BorderSide(color: Color(0xFFBFDBFE)),
            deleteIcon: const Icon(Icons.close_rounded, size: 15),
            deleteIconColor: const Color(0xFF2563EB),
            onDeleted: () => onRemove(item.id),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAvailableNowCard(WorkerProfile profile) {
    final active = profile.isAvailableNow;
    final accent = active ? const Color(0xFF16A34A) : const Color(0xFF64748B);

    String subtitleText;
    if (active) {
      if (profile.availableUntil != null) {
        final localUntil = profile.availableUntil!.toLocal();
        final hh = localUntil.hour.toString().padLeft(2, '0');
        final mm = localUntil.minute.toString().padLeft(2, '0');
        subtitleText = 'Đang hiển thị tới $hh:$mm với nhà tuyển dụng quanh đây';
      } else {
        subtitleText =
        'Hồ sơ của bạn đang hiển thị với nhà tuyển dụng quanh đây';
      }
    } else {
      subtitleText =
      'Bật lên để nhà tuyển dụng quanh đây tìm thấy và mời nhận việc';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: active
              ? const Color(0xFF16A34A).withValues(alpha: 0.35)
              : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              active ? Icons.bolt_rounded : Icons.bedtime_outlined,
              color: accent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  active
                      ? 'Đang rảnh · Sẵn sàng nhận việc'
                      : 'Đang tắt tìm việc',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleText,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Switch(
            value: active,
            activeThumbColor: const Color(0xFF16A34A),
            onChanged: _togglingAvailable ? null : _toggleAvailableNow,
          ),
        ],
      ),
    );
  }

  Widget _buildGuestAccount() {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 40),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE7ECF3)),
            ),
            child: Column(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.09),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_outline_rounded,
                    color: primaryColor,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Bạn đang dùng JobLink với tư cách khách',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  'Bạn có thể duyệt và tìm việc ngay. Đăng nhập khi muốn ứng tuyển, lưu việc, chat hoặc quản lý hồ sơ.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade600, height: 1.45),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => AuthPrompt.show(
                      context,
                      action: 'tiếp tục với tài khoản Worker',
                    ),
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Đăng nhập / Đăng ký Worker'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _buildSwitchToEmployerButton(),
        ],
      ),
    );
  }

  Widget _buildSwitchToEmployerButton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE7ECF3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.storefront_outlined, color: primaryColor),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Bạn muốn tuyển dụng?',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Đăng nhập tài khoản Nhà tuyển dụng hoặc đăng ký tài khoản Employer mới.',
            style: TextStyle(color: Colors.grey.shade600, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onSwitchToEmployer ??
                      () => AuthPrompt.show(
                    context,
                    action: 'tiếp tục',
                    role: 'EMPLOYER',
                  ),
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text('Chuyển sang Nhà tuyển dụng'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverview(WorkerProfile profile) {
    final availability = profile.availabilities;
    final salary = profile.preferredMinSalary == null
        ? 'Chưa thiết lập'
        : '${profile.preferredMinSalary!.round()} đ ${_salaryTypeText(profile.preferredSalaryType)}';

    return Column(
      children: [
        _ProfileSection(
          title: 'Thông tin cá nhân',
          icon: Icons.person_outline_rounded,
          child: Column(
            children: [
              _SummaryRow(
                icon: Icons.badge_outlined,
                label: 'Họ và tên',
                value: _summaryText(profile.fullName),
              ),
              const SizedBox(height: 13),
              _SummaryRow(
                icon: Icons.email_outlined,
                label: 'Email',
                value: profile.email,
              ),
              const SizedBox(height: 13),
              _SummaryRow(
                icon: Icons.phone_outlined,
                label: 'Số điện thoại',
                value: _summaryText(profile.phone),
              ),
              if (profile.bio?.isNotEmpty == true) ...[
                const SizedBox(height: 13),
                _SummaryRow(
                  icon: Icons.notes_rounded,
                  label: 'Giới thiệu',
                  value: profile.bio!,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        _ProfileSection(
          title: 'Mong muốn công việc',
          icon: Icons.track_changes_rounded,
          child: Column(
            children: [
              _SummaryRow(
                icon: Icons.location_on_outlined,
                label: 'Khu vực',
                value: _summaryText(profile.searchArea),
              ),
              const SizedBox(height: 13),
              _SummaryRow(
                icon: Icons.near_me_outlined,
                label: 'Khoảng cách',
                value: profile.maxDistanceKm == null
                    ? 'Chưa thiết lập'
                    : 'Trong ${profile.maxDistanceKm} km',
              ),
              const SizedBox(height: 13),
              _SummaryRow(
                icon: Icons.payments_outlined,
                label: 'Mức lương tối thiểu',
                value: salary,
              ),
              const SizedBox(height: 16),
              _buildSummaryTags(
                'Lĩnh vực quan tâm',
                profile.categories.map((item) => item.name).toList(),
                Icons.grid_view_rounded,
              ),
              const SizedBox(height: 14),
              _buildSummaryTags(
                'Kỹ năng',
                profile.skills.map((item) => item.name).toList(),
                Icons.psychology_outlined,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _ProfileSection(
          title: 'Lịch rảnh',
          icon: Icons.calendar_month_outlined,
          subtitle: 'Nhà tuyển dụng có thể tham khảo khung giờ bạn có thể làm.',
          contentSpacing: 12,
          child: availability.isEmpty
              ? const _ProfileEmptyMessage(
            text:
            'Chưa thiết lập lịch rảnh. Nhấn “Sửa” để thêm ngày và giờ.',
          )
              : Column(
            children: availability.map((item) {
              final shortDay =
                  _dayShortLabels[item.dayOfWeek] ?? item.dayOfWeek;
              final fullDay = _days[item.dayOfWeek] ?? item.dayOfWeek;
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        shortDay,
                        style: const TextStyle(
                          color: Color(0xFF15803D),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        fullDay,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Text(
                      '${item.startTime} - ${item.endTime}',
                      style: const TextStyle(
                        color: Color(0xFF334155),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryTags(String title, List<String> values, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 17, color: const Color(0xFF64748B)),
            const SizedBox(width: 7),
            Text(
              title,
              style: const TextStyle(
                color: Color(0xFF475569),
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (values.isEmpty)
          const _ProfileEmptyMessage(text: 'Chưa thiết lập')
        else
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: values
                  .map(
                    (value) => Chip(
                  label: Text(
                    value,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: const Color(0xFFEFF6FF),
                  side: BorderSide.none,
                ),
              )
                  .toList(),
            ),
          ),
      ],
    );
  }

  String _summaryText(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? 'Chưa cập nhật' : text;
  }

  String _salaryTypeText(String? value) {
    switch (value) {
      case 'HOURLY':
        return '/giờ';
      case 'DAILY':
        return '/ngày';
      case 'SHIFT':
        return '/ca';
      case 'MONTHLY':
        return '/tháng';
      case 'FIXED':
        return '/công việc';
      default:
        return '';
    }
  }

  Widget _buildHeader(WorkerProfile profile) {
    final name = profile.fullName?.trim();
    final avatarUrl = ApiConstants.resolveUrl(profile.avatarUrl);

    return Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: primaryColor.withValues(alpha: 0.1),
              backgroundImage:
              avatarUrl != null ? NetworkImage(avatarUrl) : null,
              onBackgroundImageError: avatarUrl != null ? (_, _) {} : null,
              child: avatarUrl == null
                  ? const Icon(
                Icons.person_rounded,
                color: primaryColor,
                size: 32,
              )
                  : null,
            ),
            if (_isEditing)
              Positioned(
                right: -4,
                bottom: -4,
                child: GestureDetector(
                  onTap: _uploadingAvatar ? null : _pickAndUploadAvatar,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: _primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: _uploadingAvatar
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(
                      Icons.camera_alt_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null || name.isEmpty ? 'Hồ sơ Worker' : name,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                profile.email,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
              ),
            ],
          ),
        ),
        if (_isEditing)
          TextButton(
            onPressed: _saving ? null : _cancelEditing,
            child: const Text('Hủy'),
          )
        else
          FilledButton.tonalIcon(
            onPressed: () {
              setState(() {
                _isEditing = true;
              });
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Sửa'),
          ),
      ],
    );
  }

  Widget _buildAiCard(WorkerProfile profile) {
    final ai = profile.aiProfile;
    final ready = ai.ready;
    final color = ready ? const Color(0xFF16A34A) : aiColor;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  ready
                      ? Icons.check_circle_rounded
                      : Icons.auto_awesome_rounded,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ready ? 'AI đã sẵn sàng' : 'Hồ sơ AI',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ready
                          ? 'JobLink có thể dùng hồ sơ này để gợi ý việc làm.'
                          : 'Hoàn thiện thêm để nhận gợi ý chính xác hơn.',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${ai.completionPercent}%',
                style: TextStyle(
                  color: color,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: ai.completionPercent / 100,
              minHeight: 8,
              backgroundColor: color.withValues(alpha: 0.1),
              color: color,
            ),
          ),
          if (!ready && ai.missingFields.isNotEmpty) ...[
            const SizedBox(height: 15),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: ai.missingFields
                  .map((field) => _MissingTag(text: _missingFieldText(field)))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAvailabilitySection() {
    final enabledKeys = _days.keys.where(_availability.containsKey).toList();

    return _ProfileSection(
      title: enabledKeys.isNotEmpty
          ? 'Lịch rảnh (${enabledKeys.length} ngày)'
          : 'Lịch rảnh',
      icon: Icons.calendar_month_outlined,
      subtitle: 'Chạm thứ để bật/tắt, sau đó chỉnh khung giờ bên dưới.',
      contentSpacing: 13,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: _days.keys.map((day) {
              final selected = _availability.containsKey(day);
              final shortLabel = _dayShortLabels[day] ?? day;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2.5),
                  child: Material(
                    color: selected ? _primary : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        setState(() {
                          if (selected) {
                            _availability.remove(day);
                          } else {
                            final ref = _referenceAvailabilityTime();
                            _availability[day] = _EditableAvailability(
                              dayOfWeek: day,
                              startTime: ref.$1,
                              endTime: ref.$2,
                            );
                          }
                        });
                      },
                      child: Container(
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: selected
                                ? _primary
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Text(
                          shortLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: selected
                                ? Colors.white
                                : const Color(0xFF334155),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _PresetPillButton(
                  label: 'T2–T6',
                  onTap: () => _applyAvailabilityPreset(const [
                    'MONDAY',
                    'TUESDAY',
                    'WEDNESDAY',
                    'THURSDAY',
                    'FRIDAY',
                  ]),
                ),
                const SizedBox(width: 6),
                _PresetPillButton(
                  label: 'Cuối tuần',
                  onTap: () =>
                      _applyAvailabilityPreset(const ['SATURDAY', 'SUNDAY']),
                ),
                const SizedBox(width: 6),
                _PresetPillButton(
                  label: 'Cả tuần',
                  onTap: () => _applyAvailabilityPreset(_days.keys),
                ),
                if (enabledKeys.length >= 2) ...[
                  const SizedBox(width: 6),
                  _PresetPillButton(
                    label: 'Đồng bộ giờ',
                    icon: Icons.copy_all_rounded,
                    tint: _primary,
                    onTap: _syncAllAvailabilityTimes,
                  ),
                ],
                if (enabledKeys.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  _PresetPillButton(
                    label: 'Xóa hết',
                    tint: const Color(0xFFDC2626),
                    onTap: () => setState(_availability.clear),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (enabledKeys.isEmpty)
            Text(
              'Chưa chọn ngày rảnh nào.',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
            )
          else
            Column(
              children: enabledKeys.map((day) {
                final item = _availability[day]!;
                final shortLabel = _dayShortLabels[day] ?? day;

                return Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 30,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          shortLabel,
                          style: const TextStyle(
                            color: _primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _CompactTimePill(
                          time: item.startTime,
                          onTap: () async {
                            final selected = await showTimePicker(
                              context: context,
                              initialTime: item.startTime,
                            );
                            if (selected == null || !mounted) return;
                            setState(() => item.startTime = selected);
                          },
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '–',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: _CompactTimePill(
                          time: item.endTime,
                          onTap: () async {
                            final selected = await showTimePicker(
                              context: context,
                              initialTime: item.endTime,
                            );
                            if (selected == null || !mounted) return;
                            setState(() => item.endTime = selected);
                          },
                        ),
                      ),
                      const SizedBox(width: 2),
                      IconButton(
                        tooltip: 'Bỏ ngày này',
                        onPressed: () {
                          setState(() => _availability.remove(day));
                        },
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 30,
                          minHeight: 30,
                        ),
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 17,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Future<void> _openCvPreview(WorkerCv cv) async {
    try {
      await _cvAssistant.openCv(cvId: cv.id, fileName: cv.fileName);
    } catch (error) {
      if (mounted) {
        _showMessage(error.toString().replaceFirst('Exception: ', ''));
      }
    }
  }

  void _openCvAnalyzer(WorkerCv cv, WorkerProfile profile) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => CvAiAnalyzerSheet(
        cv: cv,
        profile: profile,
        allSkills: _skills,
        onApplySkills: (skillNames) async {
          final matchedIds = _skills
              .where(
                (s) => skillNames.any(
                  (name) => name.toLowerCase() == s.name.toLowerCase(),
            ),
          )
              .map((s) => s.id)
              .toSet();

          if (matchedIds.isEmpty) {
            _showMessage('Các kỹ năng này đã có trong hồ sơ của bạn.');
            return;
          }

          final mergedSkillIds = {..._selectedSkillIds, ...matchedIds}.toList();
          final updated = await _service.updateMyProfile(
            fullName: _fullNameController.text,
            phone: _phoneController.text,
            bio: _bioController.text,
            searchArea: _searchAreaController.text,
            preferredMinSalary: profile.preferredMinSalary,
            preferredSalaryType: profile.preferredSalaryType,
            maxDistanceKm: _maxDistanceKm,
            skillIds: mergedSkillIds,
            categoryIds: _selectedCategoryIds.toList(),
            availabilities: _availability.values
                .map(
                  (item) => {
                'dayOfWeek': item.dayOfWeek,
                'startTime': _formatTime(item.startTime),
                'endTime': _formatTime(item.endTime),
              },
            )
                .toList(),
          );
          if (!mounted) return;
          _applyProfile(updated);
          setState(() => _profile = updated);
          _showMessage('Đã đồng bộ kỹ năng từ CV vào hồ sơ AI!');
        },
      ),
    );
  }

  Widget _buildCvSection(WorkerProfile profile) {
    return _ProfileSection(
      title: 'CV & Phân tích AI',
      icon: Icons.description_outlined,
      subtitle:
      'Tải CV PDF lên để ứng tuyển, xem lại hoặc dùng AI phân tích kỹ năng.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (profile.cvs.isEmpty)
            const _ProfileEmptyMessage(
              text:
              'Bạn chưa có CV. Hãy tải file PDF (tối đa 5 MB) để ứng tuyển nhanh và dùng AI phân tích kỹ năng.',
            )
          else
            ...profile.cvs.map(
                  (cv) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openCvPreview(cv),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 6, 10),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            color: Color(0xFFEFF6FF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.picture_as_pdf_outlined,
                            color: Color(0xFF2563EB),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                cv.fileName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                cv.uploadedAt == null
                                    ? 'Chạm để xem CV'
                                    : '${_formatDate(cv.uploadedAt!)} • Chạm để xem',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'AI phân tích CV',
                          onPressed: () => _openCvAnalyzer(cv, profile),
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.auto_awesome_rounded,
                            color: Color(0xFF7C3AED),
                            size: 19,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Xem file CV',
                          onPressed: () => _openCvPreview(cv),
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.visibility_outlined,
                            color: Color(0xFF2563EB),
                            size: 19,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Xóa CV',
                          onPressed: () => _deleteCv(cv),
                          padding: const EdgeInsets.all(6),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.redAccent,
                            size: 19,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _uploadingCv ? null : _uploadCv,
            style: FilledButton.styleFrom(
              backgroundColor: _primary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            ),
            icon: _uploadingCv
                ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Icon(Icons.upload_file_rounded, size: 19),
            label: Text(
              _uploadingCv ? 'Đang tải CV lên...' : 'Tải CV PDF (tối đa 5 MB)',
            ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime value) {
    final date = value.toLocal();
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year}';
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 50,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 14),
            Text(
              _error ?? 'Không thể tải hồ sơ Worker.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }

  String _friendlyError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;

      if (data is Map) {
        final message = data['message'];

        if (message is List) {
          return message.join('\n');
        }

        if (message != null) {
          return message.toString();
        }
      }

      if (data is String && data.isNotEmpty) {
        return data;
      }

      if (error.type == DioExceptionType.connectionError) {
        return 'Không thể kết nối tới máy chủ.';
      }
    }

    return 'Không thể xử lý hồ sơ Worker.';
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  static TimeOfDay _parseTime(String value) {
    final parts = value.split(':');

    final hour = parts.isNotEmpty ? int.tryParse(parts[0]) ?? 8 : 8;

    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;

    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }

  static String _formatTime(TimeOfDay value) {
    return '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}';
  }

  static String _missingFieldText(String value) {
    switch (value) {
      case 'SKILLS':
        return 'Kỹ năng';
      case 'CATEGORIES':
        return 'Lĩnh vực';
      case 'LOCATION':
        return 'Khu vực';
      case 'SALARY':
        return 'Mức lương';
      case 'AVAILABILITY':
        return 'Lịch rảnh';
      default:
        return value;
    }
  }
}

class _MultiSelectSheet extends StatefulWidget {
  const _MultiSelectSheet({
    required this.title,
    required this.subtitle,
    required this.options,
    required this.initialSelectedIds,
    required this.showSearch,
  });

  final String title;
  final String subtitle;
  final List<WorkerOption> options;
  final Set<String> initialSelectedIds;
  final bool showSearch;

  @override
  State<_MultiSelectSheet> createState() => _MultiSelectSheetState();
}

class _MultiSelectSheetState extends State<_MultiSelectSheet> {
  final TextEditingController _searchController = TextEditingController();
  late final Set<String> _draft;
  String _query = '';
  bool _onlySelected = false;

  @override
  void initState() {
    super.initState();
    _draft = Set<String>.from(widget.initialSelectedIds);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<WorkerOption> get _filteredOptions {
    final keyword = _query.trim().toLowerCase();
    return widget.options.where((item) {
      if (_onlySelected && !_draft.contains(item.id)) return false;
      if (keyword.isNotEmpty && !item.name.toLowerCase().contains(keyword)) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredOptions;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_draft.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _draft.clear();
                              _onlySelected = false;
                            });
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text(
                            'Xóa hết',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (widget.showSearch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (value) => setState(() => _query = value),
                      decoration: InputDecoration(
                        hintText: 'Tìm nhanh...',
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _query.isNotEmpty
                            ? IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded, size: 18),
                        )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                if (_draft.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text('Tất cả (${widget.options.length})'),
                          selected: !_onlySelected,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) =>
                              setState(() => _onlySelected = false),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text('Đã chọn (${_draft.length})'),
                          selected: _onlySelected,
                          visualDensity: VisualDensity.compact,
                          onSelected: (_) =>
                              setState(() => _onlySelected = true),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                Flexible(
                  child: visible.isEmpty
                      ? Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      'Không tìm thấy mục phù hợp.',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  )
                      : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: visible.map((item) {
                          final selected = _draft.contains(item.id);
                          return FilterChip(
                            label: Text(item.name),
                            selected: selected,
                            visualDensity: VisualDensity.compact,
                            selectedColor: const Color(0xFFDBEAFE),
                            checkmarkColor: const Color(0xFF1D4ED8),
                            onSelected: (value) {
                              setState(() {
                                if (value) {
                                  _draft.add(item.id);
                                } else {
                                  _draft.remove(item.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0xFFF1F5F9)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Hủy'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: () => Navigator.pop(context, _draft),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                          ),
                          child: Text(
                            _draft.isEmpty
                                ? 'Xong'
                                : 'Áp dụng (${_draft.length})',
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
      ),
    );
  }
}

class _EditableAvailability {
  final String dayOfWeek;

  TimeOfDay startTime;
  TimeOfDay endTime;

  _EditableAvailability({
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
  });
}

const Map<String, String> _days = {
  'MONDAY': 'Thứ Hai',
  'TUESDAY': 'Thứ Ba',
  'WEDNESDAY': 'Thứ Tư',
  'THURSDAY': 'Thứ Năm',
  'FRIDAY': 'Thứ Sáu',
  'SATURDAY': 'Thứ Bảy',
  'SUNDAY': 'Chủ Nhật',
};

const Map<String, String> _dayShortLabels = {
  'MONDAY': 'T2',
  'TUESDAY': 'T3',
  'WEDNESDAY': 'T4',
  'THURSDAY': 'T5',
  'FRIDAY': 'T6',
  'SATURDAY': 'T7',
  'SUNDAY': 'CN',
};

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    required this.title,
    required this.icon,
    required this.child,
    this.subtitle,
    this.trailing,
    this.contentSpacing = 16,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget child;
  final Widget? trailing;
  final double contentSpacing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: const Color(0xFF2563EB)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 1.5),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
          SizedBox(height: contentSpacing),
          child,
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: const Color(0xFF64748B)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProfileEmptyMessage extends StatelessWidget {
  const _ProfileEmptyMessage({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFF64748B), height: 1.4),
      ),
    );
  }
}

class _CompactTimePill extends StatelessWidget {
  const _CompactTimePill({
    required this.time,
    required this.onTap,
  });

  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.schedule_rounded,
                size: 13.5,
                color: Color(0xFF64748B),
              ),
              const SizedBox(width: 4),
              Text(
                text,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetPillButton extends StatelessWidget {
  const _PresetPillButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.tint,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final color = tint ?? const Color(0xFF475569);

    return Material(
      color: tint != null
          ? tint!.withValues(alpha: 0.08)
          : const Color(0xFFF1F5F9),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13.5, color: color),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissingTag extends StatelessWidget {
  const _MissingTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF7C3AED).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '○ $text',
        style: const TextStyle(
          color: Color(0xFF7C3AED),
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
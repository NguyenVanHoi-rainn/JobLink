import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/employer_job_service.dart';
import 'employer_job_form_widgets.dart';
import 'job_draft_helper.dart';
import 'job_location_picker_screen.dart';

class EmployerEditJobScreen extends StatefulWidget {
  const EmployerEditJobScreen({super.key, required this.jobId});

  final String jobId;

  @override
  State<EmployerEditJobScreen> createState() => _EmployerEditJobScreenState();
}

class _EmployerEditJobScreenState extends State<EmployerEditJobScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

  final EmployerJobService _service = EmployerJobService();

  final _formKey = GlobalKey<FormState>();

  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _requirementsController = TextEditingController();
  final _salaryController = TextEditingController();
  final _locationController = TextEditingController();

  // Tọa độ vị trí
  double? _latitude;
  double? _longitude;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _skills = [];

  final Set<String> _selectedSkillIds = {};
  final Set<String> _selectedWorkDays = {};

  String? _categoryId;
  String? _originalCategoryId;

  String _status = 'DRAFT';

  String _salaryType = 'HOURLY';
  String _shiftType = 'FLEXIBLE';

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);

  bool _cvRequired = false;

  DateTime? _deadline;
  bool _deadlineCleared = false;

  bool _loading = true;
  bool _saving = false;

  String? _error;

  // =====================================================
  // INIT & DISPOSE
  // =====================================================

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _requirementsController.dispose();
    _salaryController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  // =====================================================
  // LOAD
  // =====================================================

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _service.getMyJobById(widget.jobId),
        _service.getCategories(),
        _service.getSkills(),
      ]);

      if (!mounted) {
        return;
      }

      final job = results[0] as Map<String, dynamic>;
      final categories = (results[1] as List)
          .whereType()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      final skills = (results[2] as List)
          .whereType()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      // =================================================
      // BASIC
      // =================================================

      _titleController.text = job['title']?.toString() ?? '';
      _descriptionController.text = job['description']?.toString() ?? '';
      _requirementsController.text = job['requirements']?.toString() ?? '';
      _salaryController.text = _numberText(job['salary']);
      _locationController.text = job['location']?.toString() ?? '';

      // Tọa độ
      _latitude = _toDouble(job['latitude']);
      _longitude = _toDouble(job['longitude']);

      // =================================================
      // CATEGORY
      // =================================================

      final category = _asMap(job['category']);

      _categoryId =
          job['categoryId']?.toString() ?? category?['id']?.toString();

      _originalCategoryId = _categoryId;

      if (_categoryId != null &&
          !categories.any((item) => item['id']?.toString() == _categoryId)) {
        if (category != null) {
          categories.add(category);
        }
      }

      // =================================================
      // STATUS
      // =================================================

      _status = job['status']?.toString() ?? 'DRAFT';

      // =================================================
      // SALARY TYPE
      // =================================================

      final salaryType = job['salaryType']?.toString();
      if (_salaryTypes.contains(salaryType)) {
        _salaryType = salaryType!;
      }

      // =================================================
      // SHIFT TYPE
      // =================================================

      final shiftType = job['shiftType']?.toString();
      if (_shiftTypes.contains(shiftType)) {
        _shiftType = shiftType!;
      }

      // =================================================
      // TIME
      // =================================================

      _startTime =
          _parseTime(job['startTime']) ?? const TimeOfDay(hour: 8, minute: 0);
      _endTime =
          _parseTime(job['endTime']) ?? const TimeOfDay(hour: 17, minute: 0);

      // =================================================
      // WORK DAYS
      // =================================================

      _selectedWorkDays.clear();
      final workDays = job['workDays'];
      if (workDays is List) {
        for (final day in workDays) {
          final value = day.toString();
          if (_days.containsKey(value)) {
            _selectedWorkDays.add(value);
          }
        }
      }

      // =================================================
      // CV
      // =================================================

      _cvRequired = job['cvRequired'] == true;

      // =================================================
      // DEADLINE
      // =================================================

      _deadline = null;
      _deadlineCleared = false;
      final deadlineRaw = job['deadline']?.toString();
      if (deadlineRaw != null && deadlineRaw.isNotEmpty) {
        _deadline = DateTime.tryParse(deadlineRaw)?.toLocal();
      }

      // =================================================
      // SKILLS
      // =================================================

      _selectedSkillIds.clear();
      final jobSkills = job['jobSkills'];
      if (jobSkills is List) {
        for (final item in jobSkills) {
          if (item is! Map) continue;
          final map = Map<String, dynamic>.from(item);
          final skill = _asMap(map['skill']);
          final id = map['skillId']?.toString() ?? skill?['id']?.toString();
          if (id != null && id.isNotEmpty) {
            _selectedSkillIds.add(id);
          }
        }
      }

      setState(() {
        _categories = categories;
        _skills = skills;
      });
    } catch (error) {
      debugPrint('Load edit job failed: $error');
      if (!mounted) return;
      setState(() {
        _error = 'Không thể tải thông tin tin tuyển dụng';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // =====================================================
  // DEADLINE
  // =====================================================

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));

    var initialDate = _deadline ?? tomorrow.add(const Duration(days: 6));
    final initialOnlyDate = DateTime(
      initialDate.year,
      initialDate.month,
      initialDate.day,
    );

    if (initialOnlyDate.isBefore(today)) {
      initialDate = tomorrow;
    }

    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime(
        initialDate.year,
        initialDate.month,
        initialDate.day,
      ),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );

    if (selected == null || !mounted) return;

    setState(() {
      _deadline = DateTime(
        selected.year,
        selected.month,
        selected.day,
        23,
        59,
        59,
      );
      _deadlineCleared = false;
    });
  }

  void _clearDeadline() {
    setState(() {
      _deadline = null;
      _deadlineCleared = true;
    });
  }

  // =====================================================
  // TIME
  // =====================================================

  Future<void> _pickStartTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _startTime = selected;
    });
  }

  Future<void> _pickEndTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (selected == null || !mounted) return;
    setState(() {
      _endTime = selected;
    });
  }

  Future<void> _suggestDraftText() async {
    final category = _categories
        .where((item) => item['id']?.toString() == _categoryId)
        .map((item) => item['name']?.toString() ?? '')
        .firstOrNull;
    final suggestion = JobDraftHelper.compose(
      title: _titleController.text,
      category: category ?? '',
      location: _locationController.text,
      salary: _salaryController.text,
      salaryType: _salaryType,
      shiftType: _shiftType,
      startTime: _formatTime(_startTime),
      endTime: _formatTime(_endTime),
      workDays: _orderedWorkDays().map((day) => _days[day] ?? day).toList(),
      skills: _skills
          .where((skill) => _selectedSkillIds.contains(skill['id']?.toString()))
          .map((skill) => skill['name']?.toString() ?? '')
          .toList(),
    );

    final useSuggestion = await showEmployerJobDraftPreview(
      context,
      suggestion,
    );
    if (useSuggestion && mounted) {
      _descriptionController.text = suggestion.description;
      _requirementsController.text = suggestion.requirements;
      FocusScope.of(context).unfocus();
    }
  }

  // =====================================================
  // SAVE
  // =====================================================

  Future<void> _save() async {
    if (_saving) return;

    if (!_formKey.currentState!.validate()) return;

    if (_categoryId == null || _categoryId!.isEmpty) {
      _showMessage('Vui lòng chọn danh mục');
      return;
    }

    final salary = _parseSalary(_salaryController.text);
    if (salary == null || salary <= 0) {
      _showMessage('Mức lương không hợp lệ');
      return;
    }

    if (_selectedWorkDays.isEmpty) {
      _showMessage('Vui lòng chọn ít nhất một ngày làm việc');
      return;
    }

    if (_startTime.hour == _endTime.hour &&
        _startTime.minute == _endTime.minute) {
      _showMessage('Giờ bắt đầu và giờ kết thúc không được giống nhau');
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      await _service.updateJob(
        jobId: widget.jobId,
        title: _titleController.text,
        description: _descriptionController.text,
        requirements: _requirementsController.text,
        categoryId: _categoryId != _originalCategoryId ? _categoryId : null,
        salary: salary,
        salaryType: _salaryType,
        location: _locationController.text,
        latitude: _latitude,
        longitude: _longitude,
        shiftType: _shiftType,
        startTime: _formatTime(_startTime),
        endTime: _formatTime(_endTime),
        workDays: _orderedWorkDays(),
        cvRequired: _cvRequired,
        deadline: _deadline,
        clearDeadline: _deadlineCleared,
        skillIds: _selectedSkillIds.toList(),
      );

      if (!mounted) return;

      _showMessage('Cập nhật tin tuyển dụng thành công');
      Navigator.pop(context, true);
    } on DioException catch (error) {
      _showMessage(_dioMessage(error) ?? 'Không thể cập nhật tin tuyển dụng');
    } catch (error) {
      debugPrint('Update job failed: $error');
      _showMessage('Không thể cập nhật tin tuyển dụng');
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final canEdit = !_loading && _error == null && _status != 'HIDDEN';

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
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sửa tin tuyển dụng',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              'Cập nhật nội dung, lịch làm & yêu cầu ứng tuyển',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
      body: _buildBody(),
      bottomNavigationBar: canEdit
          ? SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _saving
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.save_outlined, size: 19),
              label: const Text(
                'Lưu thay đổi',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      )
          : null,
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
        ),
      );
    }

    if (_status == 'HIDDEN') {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: const Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.visibility_off_outlined,
                  size: 44,
                  color: Color(0xFF64748B),
                ),
                SizedBox(height: 12),
                Text(
                  'Tin tuyển dụng đang bị Admin ẩn nên hiện tại không thể chỉnh sửa.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF334155),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _buildStatusCard(),
          const SizedBox(height: 12),

          // =================================================
          // BASIC
          // =================================================
          _section(
            title: 'Thông tin công việc',
            subtitle: 'Mô tả rõ vị trí và tiêu chí để ứng viên dễ nắm bắt.',
            children: [
              TextFormField(
                controller: _titleController,
                decoration: _inputDecoration(
                  label: 'Tên công việc *',
                  icon: Icons.work_outline_rounded,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập tên công việc';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                minLines: 4,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                decoration: _inputDecoration(
                  label: 'Mô tả công việc *',
                  icon: Icons.description_outlined,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập mô tả';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _requirementsController,
                minLines: 3,
                maxLines: 7,
                keyboardType: TextInputType.multiline,
                decoration: _inputDecoration(
                  label: 'Yêu cầu ứng tuyển (không bắt buộc)',
                  icon: Icons.checklist_rounded,
                  helper:
                  'Nêu kinh nghiệm, kỹ năng, chứng chỉ hoặc tiêu chí phù hợp.',
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton.icon(
                  onPressed: _suggestDraftText,
                  icon: const Icon(Icons.edit_note_rounded, size: 19),
                  label: const Text(
                    'Tạo gợi ý mô tả và yêu cầu',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primary,
                    backgroundColor: const Color(0xFFEFF6FF),
                    side: const BorderSide(color: Color(0xFFBFDBFE)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 7),
              const Text(
                'Gợi ý mẫu tạo tại thiết bị, không dùng AI. Bạn sẽ xem lại trước khi áp dụng và có thể chỉnh sửa trước khi lưu.',
                style: TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('cat_$_categoryId'),
                initialValue: _categoryId,
                isExpanded: true,
                decoration: _inputDecoration(
                  label: 'Danh mục *',
                  icon: Icons.category_outlined,
                ),
                items: _categories.where((item) => item['id'] != null).map((item) {
                  final id = item['id'].toString();
                  final name = item['name']?.toString() ?? 'Danh mục';
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(name, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (value) {
                  setState(() {
                    _categoryId = value;
                  });
                },
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Vui lòng chọn danh mục';
                  }
                  return null;
                },
              ),
            ],
          ),

          const SizedBox(height: 12),

          // =================================================
          // SALARY
          // =================================================
          _section(
            title: 'Mức lương',
            children: [
              TextFormField(
                controller: _salaryController,
                keyboardType: TextInputType.number,
                decoration: _inputDecoration(
                  label: 'Mức lương *',
                  icon: Icons.payments_outlined,
                  suffix: 'VNĐ',
                ),
                validator: (value) {
                  final salary = _parseSalary(value ?? '');
                  if (salary == null || salary <= 0) {
                    return 'Mức lương không hợp lệ';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('sal_$_salaryType'),
                initialValue: _salaryType,
                decoration: _inputDecoration(
                  label: 'Đơn vị lương *',
                  icon: Icons.price_change_outlined,
                ),
                items: const [
                  DropdownMenuItem(value: 'HOURLY', child: Text('Theo giờ')),
                  DropdownMenuItem(value: 'DAILY', child: Text('Theo ngày')),
                  DropdownMenuItem(value: 'SHIFT', child: Text('Theo ca')),
                  DropdownMenuItem(value: 'MONTHLY', child: Text('Theo tháng')),
                  DropdownMenuItem(
                    value: 'FIXED',
                    child: Text('Trọn công việc'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _salaryType = value;
                  });
                },
              ),
            ],
          ),

          const SizedBox(height: 12),

          // =================================================
          // LOCATION & MAP PICKER
          // =================================================
          _section(
            title: 'Địa điểm làm việc',
            children: [
              TextFormField(
                controller: _locationController,
                decoration: _inputDecoration(
                  label: 'Địa chỉ hiển thị (bằng chữ) *',
                  icon: Icons.location_on_outlined,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập địa điểm';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final result = await Navigator.push<JobLocationResult>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => JobLocationPickerScreen(
                          initialLatitude: _latitude,
                          initialLongitude: _longitude,
                        ),
                      ),
                    );
                    if (result != null) {
                      setState(() {
                        _latitude = result.latitude;
                        _longitude = result.longitude;
                      });
                    }
                  },
                  icon: Icon(
                    _latitude != null
                        ? Icons.check_circle_rounded
                        : Icons.map_outlined,
                    size: 18,
                    color: _latitude != null
                        ? const Color(0xFF16A34A)
                        : _primary,
                  ),
                  label: Text(
                    _latitude != null
                        ? 'Đã ghim vị trí (${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)})'
                        : 'Chọn vị trí trên bản đồ',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _latitude != null
                          ? const Color(0xFF15803D)
                          : _primary,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: _latitude != null
                        ? const Color(0xFFECFDF5)
                        : const Color(0xFFF8FAFC),
                    side: BorderSide(
                      color: _latitude != null
                          ? const Color(0xFFA7F3D0)
                          : const Color(0xFFE2E8F0),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // =================================================
          // SCHEDULE
          // =================================================
          _section(
            title: 'Ca và lịch làm việc',
            subtitle: 'Khung giờ áp dụng cho các ngày đã chọn.',
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey('shift_$_shiftType'),
                initialValue: _shiftType,
                decoration: _inputDecoration(
                  label: 'Ca làm *',
                  icon: Icons.schedule_outlined,
                ),
                items: const [
                  DropdownMenuItem(value: 'MORNING', child: Text('Ca sáng')),
                  DropdownMenuItem(
                    value: 'AFTERNOON',
                    child: Text('Ca chiều'),
                  ),
                  DropdownMenuItem(value: 'EVENING', child: Text('Ca tối')),
                  DropdownMenuItem(value: 'NIGHT', child: Text('Ca đêm')),
                  DropdownMenuItem(value: 'FLEXIBLE', child: Text('Linh hoạt')),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _shiftType = value;
                  });
                },
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _TimeSelector(
                      title: 'Giờ bắt đầu',
                      time: _startTime,
                      onTap: _pickStartTime,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _TimeSelector(
                      title: 'Giờ kết thúc',
                      time: _endTime,
                      onTap: _pickEndTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Ngày làm việc *',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _days.entries.map((entry) {
                  final selected = _selectedWorkDays.contains(entry.key);
                  return FilterChip(
                    label: Text(
                      entry.value,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: selected
                            ? _primary
                            : const Color(0xFF475569),
                      ),
                    ),
                    selected: selected,
                    selectedColor: const Color(0xFFEFF6FF),
                    backgroundColor: const Color(0xFFF8FAFC),
                    checkmarkColor: _primary,
                    side: BorderSide(
                      color: selected
                          ? const Color(0xFF93C5FD)
                          : const Color(0xFFE2E8F0),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (value) {
                      setState(() {
                        if (value) {
                          _selectedWorkDays.add(entry.key);
                        } else {
                          _selectedWorkDays.remove(entry.key);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // =================================================
          // APPLICATION REQUIREMENTS
          // =================================================
          _section(
            title: 'Yêu cầu ứng tuyển',
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Yêu cầu CV đính kèm',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                subtitle: const Text(
                  'Ứng viên bắt buộc chọn CV khi nộp hồ sơ',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
                value: _cvRequired,
                activeThumbColor: _primary,
                onChanged: (value) {
                  setState(() {
                    _cvRequired = value;
                  });
                },
              ),
              const Divider(height: 16, color: Color(0xFFF1F5F9)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.event_outlined,
                    size: 20,
                    color: Color(0xFF334155),
                  ),
                ),
                title: const Text(
                  'Hạn ứng tuyển',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                subtitle: Text(
                  _deadline == null ? 'Không đặt hạn' : _formatDate(_deadline!),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight:
                    _deadline != null ? FontWeight.w600 : FontWeight.w400,
                    color: _deadline != null
                        ? _primary
                        : const Color(0xFF64748B),
                  ),
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF94A3B8),
                ),
                onTap: _pickDeadline,
              ),
              if (_deadline != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _clearDeadline,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFDC2626),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text(
                      'Bỏ hạn ứng tuyển',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),

          // =================================================
          // SKILLS
          // =================================================
          _section(
            title: 'Kỹ năng ưu tiên',
            subtitle: 'Không bắt buộc',
            children: [
              if (_skills.isEmpty)
                const Text(
                  'Chưa có danh sách kỹ năng.',
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _skills.map((skill) {
                    final id = skill['id']?.toString();
                    final name = skill['name']?.toString() ?? 'Kỹ năng';
                    final selected =
                        id != null && _selectedSkillIds.contains(id);

                    return FilterChip(
                      selected: selected,
                      selectedColor: const Color(0xFFEFF6FF),
                      backgroundColor: const Color(0xFFF8FAFC),
                      checkmarkColor: _primary,
                      side: BorderSide(
                        color: selected
                            ? const Color(0xFF93C5FD)
                            : const Color(0xFFE2E8F0),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      label: Text(
                        name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? _primary
                              : const Color(0xFF334155),
                        ),
                      ),
                      onSelected: id == null
                          ? null
                          : (value) {
                        setState(() {
                          if (value) {
                            _selectedSkillIds.add(id);
                          } else {
                            _selectedSkillIds.remove(id);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // =====================================================
  // STATUS CARD
  // =====================================================

  Widget _buildStatusCard() {
    final (label, subtitle, icon, color) = switch (_status) {
      'PUBLISHED' => (
      'Đang tuyển',
      'Tin đang hiển thị công khai với ứng viên',
      Icons.public_rounded,
      const Color(0xFF16A34A),
      ),
      'CLOSED' => (
      'Đã đóng',
      'Tin đã ngừng nhận hồ sơ ứng tuyển mới',
      Icons.lock_outline_rounded,
      const Color(0xFFD97706),
      ),
      _ => (
      'Bản nháp',
      'Tin chưa được đăng công khai',
      Icons.edit_note_rounded,
      const Color(0xFF475569),
      ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Trạng thái tin tuyển dụng',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // SECTION
  // =====================================================

  Widget _section({
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    return EmployerJobFormSection(
      title: title,
      subtitle: subtitle,
      children: children,
    );
  }

  // =====================================================
  // INPUT DECORATION
  // =====================================================

  InputDecoration _inputDecoration({
    required String label,
    required IconData icon,
    String? suffix,
    String? helper,
  }) {
    return employerJobInputDecoration(
      label: label,
      icon: icon,
      suffix: suffix,
      helper: helper,
    );
  }

  // =====================================================
  // API ERROR
  // =====================================================

  String? _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is List) {
        return message.join(', ');
      }
      return message?.toString();
    }
    return null;
  }

  // =====================================================
  // MESSAGE
  // =====================================================

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  double? _parseSalary(String value) {
    final normalized = value
        .trim()
        .replaceAll(',', '')
        .replaceAll('.', '')
        .replaceAll(' ', '');
    return double.tryParse(normalized);
  }

  String _numberText(dynamic value) {
    final number = double.tryParse(value?.toString() ?? '');
    if (number == null) return '';
    if (number == number.roundToDouble()) {
      return number.round().toString();
    }
    return number.toString();
  }

  TimeOfDay? _parseTime(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;

    final date = DateTime.tryParse(text);
    if (date != null) {
      final utc = date.toUtc();
      return TimeOfDay(hour: utc.hour, minute: utc.minute);
    }

    final parts = text.split(':');
    if (parts.length >= 2) {
      final hour = int.tryParse(parts[0]);
      final minute = int.tryParse(parts[1]);
      if (hour != null &&
          minute != null &&
          hour >= 0 &&
          hour <= 23 &&
          minute >= 0 &&
          minute <= 59) {
        return TimeOfDay(hour: hour, minute: minute);
      }
    }
    return null;
  }

  String _formatTime(TimeOfDay value) {
    return '${value.hour.toString().padLeft(2, '0')}:'
        '${value.minute.toString().padLeft(2, '0')}';
  }

  List<String> _orderedWorkDays() {
    return _days.keys.where(_selectedWorkDays.contains).toList();
  }

  static String _formatDate(DateTime value) {
    String two(int number) {
      return number.toString().padLeft(2, '0');
    }

    return '${two(value.day)}/${two(value.month)}/${value.year}';
  }
}

// =======================================================
// TIME SELECTOR
// =======================================================

class _TimeSelector extends StatelessWidget {
  const _TimeSelector({
    required this.title,
    required this.time,
    required this.onTap,
  });

  final String title;
  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text =
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';

    return Material(
      color: const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    size: 16.5,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    text,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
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

// =======================================================
// CONSTANTS
// =======================================================

const Set<String> _salaryTypes = {
  'HOURLY',
  'DAILY',
  'SHIFT',
  'MONTHLY',
  'FIXED',
};

const Set<String> _shiftTypes = {
  'MORNING',
  'AFTERNOON',
  'EVENING',
  'NIGHT',
  'FLEXIBLE',
};

const Map<String, String> _days = {
  'MONDAY': 'T2',
  'TUESDAY': 'T3',
  'WEDNESDAY': 'T4',
  'THURSDAY': 'T5',
  'FRIDAY': 'T6',
  'SATURDAY': 'T7',
  'SUNDAY': 'CN',
};
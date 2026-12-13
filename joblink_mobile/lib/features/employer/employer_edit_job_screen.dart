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
  final _headcountController = TextEditingController(text: '1');
  final _descriptionController = TextEditingController();
  final _requirementsController = TextEditingController();
  final _salaryController = TextEditingController();
  final _locationController = TextEditingController();

  double? _latitude;
  double? _longitude;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _skills = [];

  final Set<String> _selectedSkillIds = {};
  final Set<String> _selectedWorkDays = {};

  final List<_EditShiftDraft> _shifts = [];
  final List<_EditBranchDraft> _branches = [];

  String? _categoryId;
  String? _originalCategoryId;

  String _status = 'DRAFT';

  String _salaryType = 'HOURLY';
  String _shiftType = 'FLEXIBLE';

  bool _isInstantBook = false;
  bool _autoCloseWhenFull = true;
  bool _requireReconfirm = false;
  double? _maxRadiusKm;
  double? _minReliabilityScore;
  String _shiftSelectionMode = 'FLEXIBLE';
  int _minShiftsPerWeek = 1;

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);

  bool _cvRequired = false;

  DateTime? _deadline;
  bool _deadlineCleared = false;

  bool _loading = true;
  bool _saving = false;

  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _headcountController.dispose();
    _descriptionController.dispose();
    _requirementsController.dispose();
    _salaryController.dispose();
    _locationController.dispose();
    super.dispose();
  }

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

      if (!mounted) return;

      final job = results[0] as Map<String, dynamic>;
      final categories = (results[1] as List)
          .whereType()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      final skills = (results[2] as List)
          .whereType()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      _titleController.text = job['title']?.toString() ?? '';
      _descriptionController.text = job['description']?.toString() ?? '';
      _requirementsController.text = job['requirements']?.toString() ?? '';
      _salaryController.text = _numberText(job['salary']);
      _locationController.text = job['location']?.toString() ?? '';

      final rawHeadcount = int.tryParse(job['headcount']?.toString() ?? '');
      _headcountController.text =
      (rawHeadcount != null && rawHeadcount >= 1) ? '$rawHeadcount' : '1';

      _latitude = _toDouble(job['latitude']);
      _longitude = _toDouble(job['longitude']);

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

      _status = job['status']?.toString() ?? 'DRAFT';

      final salaryType = job['salaryType']?.toString();
      if (_salaryTypes.contains(salaryType)) {
        _salaryType = salaryType!;
      }

      final shiftType = job['shiftType']?.toString();
      if (_shiftTypes.contains(shiftType)) {
        _shiftType = shiftType!;
      }

      _startTime =
          _parseTime(job['startTime']) ?? const TimeOfDay(hour: 8, minute: 0);
      _endTime =
          _parseTime(job['endTime']) ?? const TimeOfDay(hour: 17, minute: 0);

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

      _cvRequired = job['cvRequired'] == true;
      _isInstantBook = job['hireMode']?.toString() == 'INSTANT_BOOK' ||
          job['isInstantBook'] == true;
      if (job['autoCloseWhenFull'] is bool) {
        _autoCloseWhenFull = job['autoCloseWhenFull'] as bool;
      }
      if (job['requireReconfirm'] is bool) {
        _requireReconfirm = job['requireReconfirm'] as bool;
      }
      _maxRadiusKm = _toDouble(job['maxRadiusKm']);
      _minReliabilityScore = _toDouble(job['minReliabilityScore']);

      final selMode = job['shiftSelectionMode']?.toString();
      if (selMode == 'FIXED_PACKAGE' || selMode == 'FLEXIBLE') {
        _shiftSelectionMode = selMode!;
      }
      final minShifts =
      int.tryParse(job['minShiftsPerWeek']?.toString() ?? '');
      if (minShifts != null && minShifts >= 1) {
        _minShiftsPerWeek = minShifts;
      }

      _deadline = null;
      _deadlineCleared = false;
      final deadlineRaw = job['deadline']?.toString();
      if (deadlineRaw != null && deadlineRaw.isNotEmpty) {
        _deadline = DateTime.tryParse(deadlineRaw)?.toLocal();
      }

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

      _shifts.clear();
      final rawShifts = job['shifts'];
      if (rawShifts is List) {
        for (final item in rawShifts) {
          if (item is Map) {
            final parsed = _EditShiftDraft.fromMap(
              Map<String, dynamic>.from(item),
              _parseTime,
            );
            if (parsed != null) _shifts.add(parsed);
          }
        }
      }

      _branches.clear();
      final rawBranches = job['branches'];
      if (rawBranches is List) {
        for (final item in rawBranches) {
          if (item is Map) {
            final parsed = _EditBranchDraft.fromMap(
              Map<String, dynamic>.from(item),
            );
            if (parsed != null) _branches.add(parsed);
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

  Future<void> _openShiftEditor({_EditShiftDraft? existing, int? index}) async {
    final labelCtrl = TextEditingController(
      text: existing?.label ?? 'Ca ${_shifts.length + 1}',
    );
    final hcCtrl = TextEditingController(
      text: (existing?.headcount ?? 1).toString(),
    );
    var start = existing?.startTime ?? _startTime;
    var end = existing?.endTime ?? _endTime;
    final days = <String>{
      ...(existing?.workDays ??
          (_selectedWorkDays.isNotEmpty
              ? _selectedWorkDays
              : const [
            'MONDAY',
            'TUESDAY',
            'WEDNESDAY',
            'THURSDAY',
            'FRIDAY',
          ])),
    };

    try {
      final saved = await showModalBottomSheet<_EditShiftDraft>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetCtx) {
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
                        Text(
                          existing == null
                              ? 'Thêm ca làm việc'
                              : 'Sửa ca làm việc',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: labelCtrl,
                          decoration: _inputDecoration(
                            label: 'Tên ca (VD: Ca sáng, Ca tối) *',
                            icon: Icons.label_outline_rounded,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: hcCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _inputDecoration(
                            label: 'Chỉ tiêu ca này *',
                            icon: Icons.groups_outlined,
                            suffix: 'người',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _TimeSelector(
                                title: 'Bắt đầu',
                                time: start,
                                onTap: () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime: start,
                                  );
                                  if (picked != null) {
                                    setSheetState(() => start = picked);
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _TimeSelector(
                                title: 'Kết thúc',
                                time: end,
                                onTap: () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime: end,
                                  );
                                  if (picked != null) {
                                    setSheetState(() => end = picked);
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Ngày áp dụng',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 7,
                          runSpacing: 7,
                          children: _days.entries.map((entry) {
                            final selected = days.contains(entry.key);
                            return FilterChip(
                              label: Text(entry.value),
                              selected: selected,
                              selectedColor: const Color(0xFFEFF6FF),
                              checkmarkColor: _primary,
                              onSelected: (val) {
                                setSheetState(() {
                                  if (val) {
                                    days.add(entry.key);
                                  } else if (days.length > 1) {
                                    days.remove(entry.key);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              final name = labelCtrl.text.trim();
                              final hc = int.tryParse(hcCtrl.text.trim()) ?? 1;
                              if (name.isEmpty) return;
                              if (start.hour == end.hour &&
                                  start.minute == end.minute) {
                                return;
                              }
                              Navigator.pop(
                                sheetCtx,
                                _EditShiftDraft(
                                  id: existing?.id,
                                  label: name,
                                  startTime: start,
                                  endTime: end,
                                  workDays: _days.keys
                                      .where(days.contains)
                                      .toList(),
                                  headcount: hc < 1 ? 1 : hc,
                                ),
                              );
                            },
                            child: const Text(
                              'Lưu khung ca',
                              style: TextStyle(fontWeight: FontWeight.w700),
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

      if (saved != null && mounted) {
        setState(() {
          if (index != null) {
            _shifts[index] = saved;
          } else {
            _shifts.add(saved);
          }
          if (_minShiftsPerWeek > _shifts.length) {
            _minShiftsPerWeek = _shifts.length;
          }
        });
      }
    } finally {
      labelCtrl.dispose();
      hcCtrl.dispose();
    }
  }

  Future<void> _openBranchEditor({
    _EditBranchDraft? existing,
    int? index,
  }) async {
    final nameCtrl = TextEditingController(
      text: existing?.branchName ?? 'Cơ sở ${_branches.length + 1}',
    );
    final addrCtrl = TextEditingController(
      text: existing?.address ?? _locationController.text.trim(),
    );
    final hcCtrl = TextEditingController(
      text: (existing?.headcount ?? 1).toString(),
    );
    double? lat = existing?.latitude ?? _latitude;
    double? lng = existing?.longitude ?? _longitude;

    try {
      final saved = await showModalBottomSheet<_EditBranchDraft>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetCtx) {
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
                        Text(
                          existing == null
                              ? 'Thêm chi nhánh / cơ sở'
                              : 'Sửa chi nhánh / cơ sở',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: nameCtrl,
                          decoration: _inputDecoration(
                            label: 'Tên chi nhánh (VD: CN Quận 1) *',
                            icon: Icons.storefront_rounded,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: addrCtrl,
                          decoration: _inputDecoration(
                            label: 'Địa chỉ chi tiết *',
                            icon: Icons.location_on_outlined,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: hcCtrl,
                          keyboardType: TextInputType.number,
                          decoration: _inputDecoration(
                            label: 'Chỉ tiêu cơ sở này *',
                            icon: Icons.groups_outlined,
                            suffix: 'người',
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked =
                              await Navigator.push<JobLocationResult>(
                                ctx,
                                MaterialPageRoute(
                                  builder: (_) => JobLocationPickerScreen(
                                    initialLatitude: lat,
                                    initialLongitude: lng,
                                  ),
                                ),
                              );
                              if (picked != null) {
                                setSheetState(() {
                                  lat = picked.latitude;
                                  lng = picked.longitude;
                                });
                              }
                            },
                            icon: Icon(
                              lat != null
                                  ? Icons.check_circle_rounded
                                  : Icons.map_outlined,
                              size: 18,
                              color: lat != null
                                  ? const Color(0xFF16A34A)
                                  : _primary,
                            ),
                            label: Text(
                              lat != null
                                  ? 'Tọa độ: (${lat!.toStringAsFixed(4)}, ${lng!.toStringAsFixed(4)})'
                                  : 'Ghim tọa độ chi nhánh (bắt buộc cho GPS)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: lat != null
                                    ? const Color(0xFF15803D)
                                    : _primary,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: lat != null
                                  ? const Color(0xFFECFDF5)
                                  : const Color(0xFFF8FAFC),
                              side: BorderSide(
                                color: lat != null
                                    ? const Color(0xFFA7F3D0)
                                    : const Color(0xFFE2E8F0),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: _primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              final bName = nameCtrl.text.trim();
                              final addr = addrCtrl.text.trim();
                              final hc = int.tryParse(hcCtrl.text.trim()) ?? 1;
                              if (bName.isEmpty || addr.isEmpty) return;
                              Navigator.pop(
                                sheetCtx,
                                _EditBranchDraft(
                                  id: existing?.id,
                                  branchName: bName,
                                  address: addr,
                                  latitude: lat ?? 0,
                                  longitude: lng ?? 0,
                                  headcount: hc < 1 ? 1 : hc,
                                ),
                              );
                            },
                            child: const Text(
                              'Lưu chi nhánh',
                              style: TextStyle(fontWeight: FontWeight.w700),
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

      if (saved != null && mounted) {
        setState(() {
          if (index != null) {
            _branches[index] = saved;
          } else {
            _branches.add(saved);
          }
        });
      }
    } finally {
      nameCtrl.dispose();
      addrCtrl.dispose();
      hcCtrl.dispose();
    }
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

    if (_selectedWorkDays.isEmpty && _shifts.isEmpty) {
      _showMessage('Vui lòng chọn ít nhất một ngày làm việc');
      return;
    }

    if (_startTime.hour == _endTime.hour &&
        _startTime.minute == _endTime.minute) {
      _showMessage('Giờ bắt đầu và giờ kết thúc không được giống nhau');
      return;
    }

    final headcount = int.tryParse(_headcountController.text.trim()) ?? 1;
    final effectiveWorkDays = _selectedWorkDays.isNotEmpty
        ? _orderedWorkDays()
        : _days.keys
        .where((d) => _shifts.any((s) => s.workDays.contains(d)))
        .toList();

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
        workDays: effectiveWorkDays,
        cvRequired: _cvRequired,
        deadline: _deadline,
        clearDeadline: _deadlineCleared,
        skillIds: _selectedSkillIds.toList(),
        headcount: headcount < 1 ? 1 : headcount,
        hireMode: _isInstantBook ? 'INSTANT_BOOK' : 'MANUAL',
        autoCloseWhenFull: _autoCloseWhenFull,
        requireReconfirm: _requireReconfirm,
        maxRadiusKm: _maxRadiusKm,
        minReliabilityScore: _minReliabilityScore,
        shiftSelectionMode:
        _shifts.isNotEmpty ? _shiftSelectionMode : null,
        minShiftsPerWeek:
        _shifts.isNotEmpty && _shiftSelectionMode == 'FLEXIBLE'
            ? _minShiftsPerWeek
            : null,
        shifts: _shifts.map((s) => s.toJson()).toList(),
        branches: _branches.map((b) => b.toJson()).toList(),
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
                controller: _headcountController,
                keyboardType: TextInputType.number,
                decoration: _inputDecoration(
                  label: 'Số lượng cần tuyển *',
                  icon: Icons.people_outline_rounded,
                  suffix: 'người',
                ),
                validator: (value) {
                  final n = int.tryParse((value ?? '').trim());
                  if (n == null || n < 1) {
                    return 'Số lượng tối thiểu là 1 người';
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
          _buildInstantBookSection(),
          const SizedBox(height: 12),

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

          _section(
            title: 'Địa điểm làm việc chính',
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
          _buildMultiBranchSection(),
          const SizedBox(height: 12),

          _section(
            title: 'Ca và lịch làm việc mặc định',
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
          _buildMultiShiftSection(),
          const SizedBox(height: 12),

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

  Widget _buildInstantBookSection() {
    const radiusOptions = <double?>[null, 2, 5, 10, 15, 25];
    const reliabilityOptions = <double?>[null, 70, 80, 90];

    return _section(
      title: 'Chế độ nhận việc & GPS',
      subtitle: 'Tự động chốt suất khi ứng viên đạt khoảng cách và độ uy tín.',
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _isInstantBook
                  ? const Color(0xFFECFDF5)
                  : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.bolt_rounded,
              color: _isInstantBook
                  ? const Color(0xFF16A34A)
                  : const Color(0xFF64748B),
            ),
          ),
          title: const Text(
            'Chốt suất tự động (Instant Book)',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: const Text(
            'Ứng viên đủ điều kiện được nhận ngay không cần duyệt tay',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
          ),
          value: _isInstantBook,
          activeThumbColor: const Color(0xFF16A34A),
          onChanged: (value) {
            setState(() {
              _isInstantBook = value;
              if (value && _maxRadiusKm == null) {
                _maxRadiusKm = 10;
              }
            });
          },
        ),
        const Divider(height: 16, color: Color(0xFFF1F5F9)),
        const Text(
          'Bán kính ưu tiên GPS',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: radiusOptions.map((radius) {
            final selected = _maxRadiusKm == radius;
            final label = radius == null
                ? 'Không giới hạn'
                : 'Trong ${radius.toStringAsFixed(0)} km';
            return ChoiceChip(
              label: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? _primary : const Color(0xFF475569),
                ),
              ),
              selected: selected,
              selectedColor: const Color(0xFFEFF6FF),
              backgroundColor: const Color(0xFFF8FAFC),
              side: BorderSide(
                color: selected
                    ? const Color(0xFF93C5FD)
                    : const Color(0xFFE2E8F0),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              onSelected: (_) => setState(() => _maxRadiusKm = radius),
            );
          }).toList(),
        ),
        if (_isInstantBook) ...[
          const SizedBox(height: 14),
          const Text(
            'Điểm uy tín tối thiểu để chốt tự động',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: reliabilityOptions.map((score) {
              final selected = _minReliabilityScore == score;
              final label = score == null
                  ? 'Mặc định'
                  : 'Từ ${score.toStringAsFixed(0)} điểm';
              return ChoiceChip(
                label: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? _primary : const Color(0xFF475569),
                  ),
                ),
                selected: selected,
                selectedColor: const Color(0xFFEFF6FF),
                backgroundColor: const Color(0xFFF8FAFC),
                side: BorderSide(
                  color: selected
                      ? const Color(0xFF93C5FD)
                      : const Color(0xFFE2E8F0),
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                onSelected: (_) =>
                    setState(() => _minReliabilityScore = score),
              );
            }).toList(),
          ),
        ],
        const Divider(height: 20, color: Color(0xFFF1F5F9)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Tự động đóng tin khi đủ người',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: const Text(
            'Chuyển ứng viên đến sau vào hàng chờ dự bị',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
          ),
          value: _autoCloseWhenFull,
          activeThumbColor: _primary,
          onChanged: (value) => setState(() => _autoCloseWhenFull = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Yêu cầu xác nhận lại trước ca làm',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: const Text(
            'Nhắc ứng viên xác nhận chắc chắn đi làm trước giờ bắt đầu',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
          ),
          value: _requireReconfirm,
          activeThumbColor: _primary,
          onChanged: (value) => setState(() => _requireReconfirm = value),
        ),
      ],
    );
  }

  Widget _buildMultiShiftSection() {
    return _section(
      title: 'Khung ca làm việc (${_shifts.length} ca)',
      subtitle:
      'Không bắt buộc. Thêm nhiều ca nếu bạn tuyển theo từng khung giờ riêng.',
      children: [
        if (_shifts.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            key: ValueKey('shift_mode_$_shiftSelectionMode'),
            initialValue: _shiftSelectionMode,
            decoration: _inputDecoration(
              label: 'Hình thức đăng ký ca',
              icon: Icons.tune_rounded,
            ),
            items: const [
              DropdownMenuItem(
                value: 'FLEXIBLE',
                child: Text('Ứng viên tự chọn ca phù hợp'),
              ),
              DropdownMenuItem(
                value: 'FIXED_PACKAGE',
                child: Text('Bắt buộc nhận trọn gói tất cả ca'),
              ),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _shiftSelectionMode = val);
            },
          ),
          if (_shiftSelectionMode == 'FLEXIBLE' && _shifts.length > 1) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Số ca tối thiểu ứng viên phải chọn',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _minShiftsPerWeek > 1
                        ? () => setState(() => _minShiftsPerWeek--)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline_rounded),
                    color: _primary,
                  ),
                  Text(
                    '$_minShiftsPerWeek',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  IconButton(
                    onPressed: _minShiftsPerWeek < _shifts.length
                        ? () => setState(() => _minShiftsPerWeek++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline_rounded),
                    color: _primary,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          ..._shifts.asMap().entries.map((entry) {
            final idx = entry.key;
            final shift = entry.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${shift.label} • ${shift.headcount} người',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_formatTime(shift.startTime)} - ${_formatTime(shift.endTime)} (${shift.daySummary})',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sửa ca',
                    onPressed: () =>
                        _openShiftEditor(existing: shift, index: idx),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    color: _primary,
                  ),
                  IconButton(
                    tooltip: 'Xóa ca',
                    onPressed: () {
                      setState(() {
                        _shifts.removeAt(idx);
                        if (_minShiftsPerWeek > _shifts.length &&
                            _shifts.isNotEmpty) {
                          _minShiftsPerWeek = _shifts.length;
                        }
                      });
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    color: const Color(0xFFDC2626),
                  ),
                ],
              ),
            );
          }),
        ],
        SizedBox(
          width: double.infinity,
          height: 42,
          child: OutlinedButton.icon(
            onPressed: () => _openShiftEditor(),
            icon: const Icon(Icons.add_rounded, size: 19),
            label: const Text(
              'Thêm khung ca làm việc',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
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
      ],
    );
  }

  Widget _buildMultiBranchSection() {
    return _section(
      title: 'Cơ sở / Chi nhánh (${_branches.length})',
      subtitle:
      'Không bắt buộc. Thêm các cơ sở nếu tuyển cùng lúc tại nhiều địa điểm.',
      children: [
        if (_branches.isNotEmpty) ...[
          ..._branches.asMap().entries.map((entry) {
            final idx = entry.key;
            final branch = entry.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${branch.branchName} • ${branch.headcount} suất',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          branch.address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sửa chi nhánh',
                    onPressed: () =>
                        _openBranchEditor(existing: branch, index: idx),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    color: _primary,
                  ),
                  IconButton(
                    tooltip: 'Xóa chi nhánh',
                    onPressed: () => setState(() => _branches.removeAt(idx)),
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    color: const Color(0xFFDC2626),
                  ),
                ],
              ),
            );
          }),
        ],
        SizedBox(
          width: double.infinity,
          height: 42,
          child: OutlinedButton.icon(
            onPressed: () => _openBranchEditor(),
            icon: const Icon(Icons.add_business_outlined, size: 19),
            label: const Text(
              'Thêm chi nhánh / cơ sở',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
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
      ],
    );
  }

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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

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

class _EditShiftDraft {
  const _EditShiftDraft({
    this.id,
    required this.label,
    required this.startTime,
    required this.endTime,
    required this.workDays,
    required this.headcount,
  });

  final String? id;
  final String label;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final List<String> workDays;
  final int headcount;

  String get daySummary => workDays.map((d) => _days[d] ?? d).join(', ');

  Map<String, dynamic> toJson() => {
    if (id != null && id!.isNotEmpty) 'id': id,
    'label': label,
    'startTime':
    '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}',
    'endTime':
    '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}',
    'workDays': workDays,
    'headcount': headcount,
  };

  static _EditShiftDraft? fromMap(
      Map<String, dynamic> map,
      TimeOfDay? Function(dynamic) parseTime,
      ) {
    final label = map['label']?.toString().trim() ?? '';
    if (label.isEmpty) return null;

    final rawDays = map['workDays'] ?? map['days'];
    final days = rawDays is List
        ? rawDays
        .map((e) => e.toString())
        .where((d) => _days.containsKey(d))
        .toList()
        : <String>['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];

    return _EditShiftDraft(
      id: map['id']?.toString(),
      label: label,
      startTime:
      parseTime(map['startTime']) ?? const TimeOfDay(hour: 8, minute: 0),
      endTime:
      parseTime(map['endTime']) ?? const TimeOfDay(hour: 12, minute: 0),
      workDays: days,
      headcount: (int.tryParse(map['headcount']?.toString() ?? '') ?? 1)
          .clamp(1, 999),
    );
  }
}

class _EditBranchDraft {
  const _EditBranchDraft({
    this.id,
    required this.branchName,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.headcount,
  });

  final String? id;
  final String branchName;
  final String address;
  final double latitude;
  final double longitude;
  final int headcount;

  Map<String, dynamic> toJson() => {
    if (id != null && id!.isNotEmpty) 'id': id,
    'branchName': branchName,
    'address': address,
    if (latitude != 0) 'latitude': latitude,
    if (longitude != 0) 'longitude': longitude,
    'headcount': headcount,
  };

  static _EditBranchDraft? fromMap(Map<String, dynamic> map) {
    final name = map['branchName']?.toString().trim() ?? '';
    final addr = map['address']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    return _EditBranchDraft(
      id: map['id']?.toString(),
      branchName: name,
      address: addr,
      latitude: (map['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (map['longitude'] as num?)?.toDouble() ?? 0,
      headcount: (int.tryParse(map['headcount']?.toString() ?? '') ?? 1)
          .clamp(1, 999),
    );
  }
}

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
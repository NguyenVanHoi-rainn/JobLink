import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/employer_job_service.dart';
import 'employer_job_form_widgets.dart';
import 'job_draft_helper.dart';
import 'job_location_picker_screen.dart';

class EmployerCreateJobScreen extends StatefulWidget {
  const EmployerCreateJobScreen({super.key, this.initialJob});

  final Map<String, dynamic>? initialJob;

  @override
  State<EmployerCreateJobScreen> createState() =>
      _EmployerCreateJobScreenState();
}

class _EmployerCreateJobScreenState extends State<EmployerCreateJobScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

  static const List<String> _quickSamplePrompts = [
    'Tuyển 2 pha chế ca tối 18h-22h lương 30k/h tại Quận 1',
    'Cần 3 phụ kho làm hành chính 8h-17h 350k/ngày tại Bình Thạnh',
    'Tuyển 1 thu ngân cuối tuần 9h-18h lương 28k/h',
  ];

  final _formKey = GlobalKey<FormState>();

  final TextEditingController _aiPromptController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _headcountController =
  TextEditingController(text: '1');
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _requirementsController =
  TextEditingController();
  final TextEditingController _salaryController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();

  final EmployerJobService _service = EmployerJobService();

  double? _latitude;
  double? _longitude;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _skills = [];

  final Set<String> _selectedSkillIds = {};
  final Set<String> _selectedWorkDays = {};

  final List<_ShiftDraft> _shifts = [];
  final List<_BranchDraft> _branches = [];

  String? _categoryId;
  String _salaryType = 'HOURLY';
  String _shiftType = 'FLEXIBLE';
  String? _workType;
  String? _payoutFrequency;
  String? _experienceLevel;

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

  bool _loadingMeta = true;
  bool _parsingAi = false;
  bool _submitting = false;
  String? _metaError;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  @override
  void dispose() {
    _aiPromptController.dispose();
    _titleController.dispose();
    _headcountController.dispose();
    _descriptionController.dispose();
    _requirementsController.dispose();
    _salaryController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    setState(() {
      _loadingMeta = true;
      _metaError = null;
    });

    try {
      final results = await Future.wait([
        _service.getCategories(),
        _service.getSkills(),
      ]);

      if (!mounted) return;

      final cats = results[0];
      final sks = results[1];
      String? defaultCatId =
      cats.isNotEmpty ? cats.first['id']?.toString() : null;

      final seed = widget.initialJob;
      if (seed != null) {
        _titleController.text = seed['title']?.toString() ?? '';
        _descriptionController.text = seed['description']?.toString() ?? '';
        _requirementsController.text = seed['requirements']?.toString() ?? '';
        _locationController.text = seed['location']?.toString() ?? '';

        final rawHeadcount = int.tryParse(seed['headcount']?.toString() ?? '');
        if (rawHeadcount != null && rawHeadcount >= 1) {
          _headcountController.text = rawHeadcount.toString();
        }

        final rawSalary = double.tryParse(seed['salary']?.toString() ?? '');
        if (rawSalary != null) {
          _salaryController.text = rawSalary.round().toString();
        }

        final catMap = seed['category'] as Map?;
        final seedCatId =
            seed['categoryId']?.toString() ?? catMap?['id']?.toString();
        if (seedCatId != null &&
            cats.any((c) => c['id']?.toString() == seedCatId)) {
          defaultCatId = seedCatId;
        }

        final sType = seed['salaryType']?.toString();
        if (sType != null) _salaryType = sType;

        final shType = seed['shiftType']?.toString();
        if (shType != null) _shiftType = shType;

        _cvRequired = seed['cvRequired'] == true;
        _isInstantBook = seed['hireMode']?.toString() == 'INSTANT_BOOK' ||
            seed['isInstantBook'] == true;
        if (seed['autoCloseWhenFull'] is bool) {
          _autoCloseWhenFull = seed['autoCloseWhenFull'] as bool;
        }
        if (seed['requireReconfirm'] is bool) {
          _requireReconfirm = seed['requireReconfirm'] as bool;
        }
        _maxRadiusKm = (seed['maxRadiusKm'] as num?)?.toDouble();
        _minReliabilityScore =
            (seed['minReliabilityScore'] as num?)?.toDouble();

        final selMode = seed['shiftSelectionMode']?.toString();
        if (selMode == 'FIXED_PACKAGE' || selMode == 'FLEXIBLE') {
          _shiftSelectionMode = selMode!;
        }
        final minShifts =
        int.tryParse(seed['minShiftsPerWeek']?.toString() ?? '');
        if (minShifts != null && minShifts >= 1) {
          _minShiftsPerWeek = minShifts;
        }

        _latitude = (seed['latitude'] as num?)?.toDouble();
        _longitude = (seed['longitude'] as num?)?.toDouble();

        final workDays = seed['workDays'];
        if (workDays is List) {
          for (final d in workDays) {
            if (_days.containsKey(d.toString())) {
              _selectedWorkDays.add(d.toString());
            }
          }
        }

        final jobSkills = seed['jobSkills'];
        if (jobSkills is List) {
          for (final item in jobSkills) {
            if (item is Map) {
              final sk = item['skill'] as Map?;
              final sid =
                  item['skillId']?.toString() ?? sk?['id']?.toString();
              if (sid != null && sid.isNotEmpty) _selectedSkillIds.add(sid);
            }
          }
        }

        final rawShifts = seed['shifts'];
        if (rawShifts is List) {
          for (final item in rawShifts) {
            if (item is Map) {
              final parsed =
              _ShiftDraft.fromMap(Map<String, dynamic>.from(item));
              if (parsed != null) _shifts.add(parsed);
            }
          }
        }

        final rawBranches = seed['branches'];
        if (rawBranches is List) {
          for (final item in rawBranches) {
            if (item is Map) {
              final parsed =
              _BranchDraft.fromMap(Map<String, dynamic>.from(item));
              if (parsed != null) _branches.add(parsed);
            }
          }
        }
      }

      setState(() {
        _categories = cats;
        _skills = sks;
        _categoryId = defaultCatId;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _metaError = 'Không thể tải danh mục và kỹ năng';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loadingMeta = false;
        });
      }
    }
  }

  Future<void> _runAiQuickFill() async {
    final prompt = _aiPromptController.text.trim();
    if (prompt.isEmpty) {
      _showMessage('Vui lòng nhập mô tả ngắn để AI tạo tin tuyển dụng');
      return;
    }
    if (_parsingAi) return;

    FocusScope.of(context).unfocus();
    setState(() => _parsingAi = true);

    try {
      final parsed = await _service.quickParseJob(prompt);
      if (!mounted) return;

      setState(() {
        final title = parsed['title']?.toString() ?? '';
        if (title.isNotEmpty) _titleController.text = title;

        final headcount = int.tryParse(parsed['headcount']?.toString() ?? '');
        if (headcount != null && headcount >= 1) {
          _headcountController.text = headcount.toString();
        }

        final description = parsed['description']?.toString() ?? '';
        if (description.isNotEmpty) _descriptionController.text = description;

        final requirements = parsed['requirements']?.toString() ?? '';
        if (requirements.isNotEmpty) {
          _requirementsController.text = requirements;
        }

        final salary = double.tryParse(parsed['salary']?.toString() ?? '');
        if (salary != null && salary > 0) {
          _salaryController.text = salary.round().toString();
        }

        final sType = parsed['salaryType']?.toString();
        if (sType != null &&
            const ['HOURLY', 'DAILY', 'SHIFT', 'MONTHLY', 'FIXED']
                .contains(sType)) {
          _salaryType = sType;
        }

        final shType = parsed['shiftType']?.toString();
        if (shType != null &&
            const ['MORNING', 'AFTERNOON', 'EVENING', 'NIGHT', 'FLEXIBLE']
                .contains(shType)) {
          _shiftType = shType;
        }

        final parsedStart = _parseTimeOfDay(parsed['startTime']?.toString());
        if (parsedStart != null) _startTime = parsedStart;

        final parsedEnd = _parseTimeOfDay(parsed['endTime']?.toString());
        if (parsedEnd != null) _endTime = parsedEnd;

        final workDays = parsed['workDays'];
        if (workDays is List && workDays.isNotEmpty) {
          _selectedWorkDays
            ..clear()
            ..addAll(
              workDays
                  .map((d) => d.toString())
                  .where((d) => _days.containsKey(d)),
            );
        }

        final locHint = parsed['locationHint']?.toString().trim();
        if (locHint != null && locHint.isNotEmpty) {
          _locationController.text = locHint;
        }

        final catId = parsed['categoryId']?.toString();
        if (catId != null &&
            _categories.any((c) => c['id']?.toString() == catId)) {
          _categoryId = catId;
        }

        final skillIds = parsed['skillIds'];
        if (skillIds is List) {
          final validIds = skillIds
              .map((id) => id.toString())
              .where(
                (id) => _skills.any((s) => s['id']?.toString() == id),
          )
              .toList();
          if (validIds.isNotEmpty) {
            _selectedSkillIds
              ..clear()
              ..addAll(validIds);
          }
        }

        if (parsed['hireMode']?.toString() == 'INSTANT_BOOK' ||
            parsed['isInstantBook'] == true) {
          _isInstantBook = true;
        }
        final parsedRadius = (parsed['maxRadiusKm'] as num?)?.toDouble();
        if (parsedRadius != null && parsedRadius > 0) {
          _maxRadiusKm = parsedRadius;
        }

        _workType = parsed['workType']?.toString();
        _payoutFrequency = parsed['payoutFrequency']?.toString();
        _experienceLevel = parsed['experienceLevel']?.toString();
      });

      _showMessage(
        'AI đã tự điền biểu mẫu! Hãy kiểm tra lại địa điểm và bấm Đăng tin.',
      );
    } on DioException catch (e) {
      _showMessage(_dioMessage(e) ?? 'Không thể phân tích nội dung bằng AI');
    } catch (_) {
      _showMessage('Không thể phân tích nội dung bằng AI');
    } finally {
      if (mounted) setState(() => _parsingAi = false);
    }
  }

  TimeOfDay? _parseTimeOfDay(String? raw) {
    if (raw == null || !raw.contains(':')) return null;
    final parts = raw.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h < 0 || h > 23 || m < 0 || m > 59) {
      return null;
    }
    return TimeOfDay(hour: h, minute: m);
  }

  Future<void> _pickStartTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (selected == null || !mounted) return;
    setState(() => _startTime = selected);
  }

  Future<void> _pickEndTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (selected == null || !mounted) return;
    setState(() => _endTime = selected);
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final tomorrow =
    DateTime(now.year, now.month, now.day).add(const Duration(days: 1));

    final selected = await showDatePicker(
      context: context,
      initialDate: _deadline ?? tomorrow.add(const Duration(days: 6)),
      firstDate: tomorrow,
      lastDate: tomorrow.add(const Duration(days: 365)),
    );

    if (selected == null || !mounted) return;

    setState(() {
      _deadline =
          DateTime(selected.year, selected.month, selected.day, 23, 59, 59);
    });
  }

  Future<void> _openShiftEditor({_ShiftDraft? existing, int? index}) async {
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
      final saved = await showModalBottomSheet<_ShiftDraft>(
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
                                _ShiftDraft(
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

  Future<void> _openBranchEditor({_BranchDraft? existing, int? index}) async {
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
      final saved = await showModalBottomSheet<_BranchDraft>(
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
                                _BranchDraft(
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

  Future<void> _submit({required bool publishAfterCreate}) async {
    if (_submitting) return;

    if (!_formKey.currentState!.validate()) return;

    if (_categoryId == null || _categoryId!.isEmpty) {
      _showMessage('Vui lòng chọn danh mục');
      return;
    }

    if (_selectedWorkDays.isEmpty && _shifts.isEmpty) {
      _showMessage('Vui lòng chọn ít nhất một ngày làm việc');
      return;
    }

    if (_startTime.hour == _endTime.hour &&
        _startTime.minute == _endTime.minute) {
      _showMessage('Giờ bắt đầu và kết thúc không được giống nhau');
      return;
    }

    final salary = double.tryParse(
      _salaryController.text.trim().replaceAll(',', '').replaceAll('.', ''),
    );

    if (salary == null || salary <= 0) {
      _showMessage('Mức lương không hợp lệ');
      return;
    }

    final headcount = int.tryParse(_headcountController.text.trim()) ?? 1;
    final effectiveWorkDays = _selectedWorkDays.isNotEmpty
        ? _orderedWorkDays()
        : _days.keys
        .where((d) => _shifts.any((s) => s.workDays.contains(d)))
        .toList();

    setState(() => _submitting = true);

    try {
      final created = await _service.createJob(
        title: _titleController.text,
        description: _descriptionController.text,
        requirements: _requirementsController.text,
        categoryId: _categoryId!,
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
        skillIds: _selectedSkillIds.toList(),
        headcount: headcount < 1 ? 1 : headcount,
        workType: _workType,
        payoutFrequency: _payoutFrequency,
        experienceLevel: _experienceLevel,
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
        shifts: _shifts.isNotEmpty
            ? _shifts.map((s) => s.toJson()).toList()
            : null,
        branches: _branches.isNotEmpty
            ? _branches.map((b) => b.toJson()).toList()
            : null,
      );

      if (publishAfterCreate) {
        final id = created['id']?.toString();
        if (id == null || id.isEmpty) {
          throw StateError('Backend không trả job id');
        }

        try {
          await _service.publishJob(id);
        } on DioException catch (e) {
          if (!mounted) return;

          await showDialog<void>(
            context: context,
            builder: (dialogContext) {
              return AlertDialog(
                title: const Text('Đã lưu bản nháp'),
                content: Text(
                  'Tin đã được tạo nhưng chưa thể đăng.\n\n'
                      '${_dioMessage(e) ?? 'Hãy kiểm tra trạng thái xác minh Employer.'}',
                ),
                actions: [
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _primary),
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('OK'),
                  ),
                ],
              );
            },
          );

          if (!mounted) return;
          Navigator.pop(context, true);
          return;
        }
      }

      if (!mounted) return;
      _showMessage(
        publishAfterCreate ? 'Đăng tin thành công' : 'Đã lưu bản nháp',
      );
      Navigator.pop(context, true);
    } on DioException catch (e) {
      _showMessage(_dioMessage(e) ?? 'Không thể tạo tin tuyển dụng');
    } catch (e) {
      debugPrint('Create job failed: $e');
      _showMessage('Không thể tạo tin tuyển dụng');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDuplicating = widget.initialJob != null;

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
              'Đăng tin tuyển dụng',
              style: TextStyle(
                fontSize: 17.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              isDuplicating
                  ? 'Tạo bản sao từ tin tuyển dụng có sẵn'
                  : 'Tạo tin mới hoặc dùng AI điền nhanh',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
      body: _loadingMeta
          ? const Center(child: CircularProgressIndicator())
          : _metaError != null
          ? _buildMetaError()
          : _buildForm(),
      bottomNavigationBar: (!_loadingMeta && _metaError == null)
          ? SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _submitting
                        ? null
                        : () => _submit(publishAfterCreate: false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF334155),
                      side: const BorderSide(color: Color(0xFFCBD5E1)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text(
                      'Lưu nháp',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: _submitting
                        ? null
                        : () => _submit(publishAfterCreate: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _submitting
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: const Text(
                      'Đăng tin ngay',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      )
          : null,
    );
  }

  Widget _buildMetaError() {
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
                _metaError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _loadMeta,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiQuickCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D4ED8), Color(0xFF2563EB)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.20),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Colors.amberAccent,
                  size: 18,
                ),
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Đăng tin siêu tốc 10 giây bằng AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            'Nhập 1 câu mô tả nhu cầu tuyển dụng, AI sẽ tự động điền chức danh, mức lương, ca làm và kỹ năng bên dưới.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 11),
          TextField(
            controller: _aiPromptController,
            enabled: !_parsingAi,
            minLines: 2,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13.5),
            decoration: InputDecoration(
              hintText:
              'VD: Tuyển 2 nhân viên phục vụ ca tối 18h-22h lương 28k/h tại Quận 1',
              hintStyle: const TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 12.5,
              ),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickSamplePrompts.map((sample) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ActionChip(
                    label: Text(
                      sample,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF1E3A8A),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    backgroundColor: Colors.white.withValues(alpha: 0.94),
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    onPressed: _parsingAi
                        ? null
                        : () {
                      _aiPromptController.text = sample;
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 42,
            child: FilledButton.icon(
              onPressed: _parsingAi ? null : _runAiQuickFill,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1D4ED8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _parsingAi
                  ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.bolt_rounded, size: 19),
              label: Text(
                _parsingAi ? 'AI đang phân tích...' : 'AI tự điền biểu mẫu',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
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

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _buildAiQuickCard(),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  color: _primary,
                  size: 20,
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Đăng tin trước, xác minh sau. Tài khoản chưa xác minh được đăng công khai tối đa 1 tin đang hoạt động; hoàn tất xác minh để tăng giới hạn và uy tín với ứng viên.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF1E3A8A),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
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
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                key: ValueKey('cat_$_categoryId'),
                initialValue: _categoryId,
                isExpanded: true,
                decoration: _inputDecoration(
                  label: 'Danh mục *',
                  icon: Icons.category_outlined,
                ),
                items: _categories
                    .where((item) => item['id'] != null)
                    .map(
                      (item) => DropdownMenuItem<String>(
                    value: item['id'].toString(),
                    child: Text(
                      item['name']?.toString() ?? 'Danh mục',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                    .toList(),
                onChanged: (value) => setState(() => _categoryId = value),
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
                keyboardType:
                const TextInputType.numberWithOptions(decimal: false),
                decoration: _inputDecoration(
                  label: 'Mức lương *',
                  icon: Icons.payments_outlined,
                  suffix: 'VNĐ',
                ),
                validator: (value) {
                  final text = (value ?? '')
                      .trim()
                      .replaceAll(',', '')
                      .replaceAll('.', '');
                  final number = double.tryParse(text);
                  if (number == null || number <= 0) {
                    return 'Vui lòng nhập mức lương hợp lệ';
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
                  if (value != null) setState(() => _salaryType = value);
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
                        ? 'Đã ghim: (${_latitude!.toStringAsFixed(4)}, ${_longitude!.toStringAsFixed(4)})'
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
                  if (value != null) setState(() => _shiftType = value);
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
                onChanged: (value) => setState(() => _cvRequired = value),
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
                  _deadline == null
                      ? 'Không giới hạn thời gian'
                      : _formatDate(_deadline!),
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
                    onPressed: () => setState(() => _deadline = null),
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
                  children: _skills.map((item) {
                    final id = item['id']?.toString();
                    final name = item['name']?.toString() ?? 'Kỹ năng';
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

  String? _dioMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final raw = data['message'];
      if (raw is List) return raw.join(', ');
      return raw?.toString();
    }
    return null;
  }

  void _showMessage(String message) {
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

  static String _formatDate(DateTime value) {
    return '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  }

  static String _formatTime(TimeOfDay value) {
    return '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  }

  List<String> _orderedWorkDays() {
    return _days.keys.where(_selectedWorkDays.contains).toList();
  }
}

class _ShiftDraft {
  const _ShiftDraft({
    required this.label,
    required this.startTime,
    required this.endTime,
    required this.workDays,
    required this.headcount,
  });

  final String label;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final List<String> workDays;
  final int headcount;

  String get daySummary => workDays.map((d) => _days[d] ?? d).join(', ');

  Map<String, dynamic> toJson() => {
    'label': label,
    'startTime':
    '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}',
    'endTime':
    '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}',
    'workDays': workDays,
    'headcount': headcount,
  };

  static _ShiftDraft? fromMap(Map<String, dynamic> map) {
    final label = map['label']?.toString().trim() ?? '';
    if (label.isEmpty) return null;

    TimeOfDay parse(String? raw, TimeOfDay fallback) {
      if (raw == null || !raw.contains(':')) return fallback;
      final parts = raw.split(':');
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h == null || m == null) return fallback;
      return TimeOfDay(hour: h.clamp(0, 23), minute: m.clamp(0, 59));
    }

    final rawDays = map['workDays'] ?? map['days'];
    final days = rawDays is List
        ? rawDays
        .map((e) => e.toString())
        .where((d) => _days.containsKey(d))
        .toList()
        : <String>['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];

    return _ShiftDraft(
      label: label,
      startTime: parse(
        map['startTime']?.toString(),
        const TimeOfDay(hour: 8, minute: 0),
      ),
      endTime: parse(
        map['endTime']?.toString(),
        const TimeOfDay(hour: 12, minute: 0),
      ),
      workDays: days,
      headcount: (int.tryParse(map['headcount']?.toString() ?? '') ?? 1)
          .clamp(1, 999),
    );
  }
}

class _BranchDraft {
  const _BranchDraft({
    required this.branchName,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.headcount,
  });

  final String branchName;
  final String address;
  final double latitude;
  final double longitude;
  final int headcount;

  Map<String, dynamic> toJson() => {
    'branchName': branchName,
    'address': address,
    if (latitude != 0) 'latitude': latitude,
    if (longitude != 0) 'longitude': longitude,
    'headcount': headcount,
  };

  static _BranchDraft? fromMap(Map<String, dynamic> map) {
    final name = map['branchName']?.toString().trim() ?? '';
    final addr = map['address']?.toString().trim() ?? '';
    if (name.isEmpty) return null;
    return _BranchDraft(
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
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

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

const Map<String, String> _days = {
  'MONDAY': 'T2',
  'TUESDAY': 'T3',
  'WEDNESDAY': 'T4',
  'THURSDAY': 'T5',
  'FRIDAY': 'T6',
  'SATURDAY': 'T7',
  'SUNDAY': 'CN',
};
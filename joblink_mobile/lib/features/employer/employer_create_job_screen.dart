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
  static const Color _navy = Color(0xFF0F172A);
  static const Color _background = Color(0xFFF6F8FC);

  static const List<_AiSamplePrompt> _quickSamples = [
    _AiSamplePrompt(
      label: 'Bán hàng',
      icon: Icons.storefront_rounded,
      prompt: 'Tuyển 2 nhân viên bán hàng ca sáng 8h-12h lương 28k/h tại Quận 1',
    ),
    _AiSamplePrompt(
      label: 'Pha chế',
      icon: Icons.local_cafe_rounded,
      prompt: 'Tuyển 2 pha chế ca tối 18h-22h lương 30k/h tại Quận 1',
    ),
    _AiSamplePrompt(
      label: 'Bốc xếp',
      icon: Icons.local_shipping_outlined,
      prompt: 'Cần 3 bốc xếp ca chiều lương 350k/ngày tại Bình Thạnh',
    ),
    _AiSamplePrompt(
      label: 'Thu ngân',
      icon: Icons.point_of_sale_rounded,
      prompt: 'Tuyển 1 thu ngân cuối tuần 9h-18h lương 28k/h tại Thủ Dầu Một',
    ),
    _AiSamplePrompt(
      label: 'Gia sư',
      icon: Icons.menu_book_rounded,
      prompt: 'Tuyển 1 gia sư ca tối 18h-20h lương 150k/buổi tại Quận 3',
    ),
    _AiSamplePrompt(
      label: 'Nhập liệu',
      icon: Icons.keyboard_alt_outlined,
      prompt: 'Tuyển 2 nhập liệu hành chính 8h-17h lương 30k/h tại Thủ Đức',
    ),
  ];

  static const Map<String, _ShiftTimeRange> _defaultShiftHours = {
    'MORNING': _ShiftTimeRange(
      start: TimeOfDay(hour: 8, minute: 0),
      end: TimeOfDay(hour: 12, minute: 0),
    ),
    'AFTERNOON': _ShiftTimeRange(
      start: TimeOfDay(hour: 13, minute: 0),
      end: TimeOfDay(hour: 17, minute: 0),
    ),
    'EVENING': _ShiftTimeRange(
      start: TimeOfDay(hour: 18, minute: 0),
      end: TimeOfDay(hour: 22, minute: 0),
    ),
    'NIGHT': _ShiftTimeRange(
      start: TimeOfDay(hour: 22, minute: 0),
      end: TimeOfDay(hour: 6, minute: 0),
    ),
    'FLEXIBLE': _ShiftTimeRange(
      start: TimeOfDay(hour: 8, minute: 0),
      end: TimeOfDay(hour: 17, minute: 0),
    ),
  };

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
  final TextEditingController _skillSearchController = TextEditingController();

  final ScrollController _skillsScrollController = ScrollController();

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
  String? _aiSummaryText;
  String? _activeSampleLabel;

  // Trạng thái đóng/mở cho các mục tùy chọn nâng cao
  bool _expandInstantBook = false;
  bool _expandBranches = false;
  bool _expandShifts = false;
  bool _expandApplicationRules = false;
  bool _expandSkills = false;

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
    _skillSearchController.dispose();
    _skillsScrollController.dispose();
    super.dispose();
  }

  void _onShiftTypeChanged(String value) {
    final preset = _defaultShiftHours[value];
    setState(() {
      _shiftType = value;
      if (preset != null) {
        _startTime = preset.start;
        _endTime = preset.end;
      }
    });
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
        if (shType != null) {
          _shiftType = shType;
          final preset = _defaultShiftHours[shType];
          if (preset != null) {
            _startTime = preset.start;
            _endTime = preset.end;
          }
        }

        final seedStart = _parseTimeOfDay(seed['startTime']?.toString());
        final seedEnd = _parseTimeOfDay(seed['endTime']?.toString());
        if (seedStart != null) _startTime = seedStart;
        if (seedEnd != null) _endTime = seedEnd;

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
        if (selMode != null &&
            (selMode == 'FIXED_PACKAGE' || selMode == 'FLEXIBLE')) {
          _shiftSelectionMode = selMode;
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

        // Tự động mở các thẻ có dữ liệu khi nhân bản tin
        _expandInstantBook = _isInstantBook || _maxRadiusKm != null;
        _expandBranches = _branches.isNotEmpty;
        _expandShifts = _shifts.isNotEmpty;
        _expandApplicationRules = _cvRequired || _deadline != null;
        _expandSkills = _selectedSkillIds.isNotEmpty;
      }

      setState(() {
        _categories = cats;
        _skills = sks;
        _categoryId = defaultCatId;
      });
    } catch (_) {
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
      Map<String, dynamic> parsed = {};
      try {
        parsed = await _service.quickParseJob(prompt);
      } on DioException {
        // Nếu backend AI lỗi mạng/timeout tạm thời vẫn phân tích cục bộ để người dùng dùng được ngay
        parsed = {};
      }
      if (!mounted) return;

      final fallback = _JobAiSanitizer.extractFallback(prompt);

      final rawTitle = parsed['title']?.toString() ?? '';
      // Ưu tiên trích xuất trực tiếp từ câu người dùng nhập để tránh backend đoán sai tên vị trí
      final cleanTitle = _JobAiSanitizer.sanitizeTitle(
        rawTitle: rawTitle,
        prompt: prompt,
      );

      final backendMismatched = _JobAiSanitizer.isBackendRoleMismatched(
        rawTitle: rawTitle,
        cleanTitle: cleanTitle,
      );

      final rawDescription = parsed['description']?.toString().trim() ?? '';
      final finalDescription = (backendMismatched ||
          _JobAiSanitizer.isLowQualityDescription(
            rawDescription,
            prompt: prompt,
          ))
          ? _JobAiSanitizer.buildDescription(cleanTitle)
          : rawDescription;

      final rawRequirements = parsed['requirements']?.toString().trim() ?? '';
      final finalRequirements = (backendMismatched ||
          _JobAiSanitizer.isLowQualityRequirements(
            rawRequirements,
            prompt: prompt,
          ))
          ? _JobAiSanitizer.buildRequirements(cleanTitle)
          : rawRequirements;

      final parsedHeadcount =
      int.tryParse(parsed['headcount']?.toString() ?? '');
      final finalHeadcount = fallback.headcount ??
          ((parsedHeadcount != null && parsedHeadcount >= 1)
              ? parsedHeadcount
              : null);

      final parsedSalary = double.tryParse(parsed['salary']?.toString() ?? '');
      final finalSalary = fallback.salary ??
          ((parsedSalary != null && parsedSalary > 0) ? parsedSalary : null);

      final rawSalaryType = parsed['salaryType']?.toString();
      const validSalaryTypes = [
        'HOURLY',
        'DAILY',
        'SHIFT',
        'MONTHLY',
        'FIXED',
      ];
      final finalSalaryType = fallback.salaryType ??
          ((rawSalaryType != null && validSalaryTypes.contains(rawSalaryType))
              ? rawSalaryType
              : null);

      final rawShiftType = parsed['shiftType']?.toString();
      const validShiftTypes = [
        'MORNING',
        'AFTERNOON',
        'EVENING',
        'NIGHT',
        'FLEXIBLE',
      ];
      final finalShiftType = fallback.shiftType ??
          ((rawShiftType != null && validShiftTypes.contains(rawShiftType))
              ? rawShiftType
              : null);

      final effectiveShiftType = finalShiftType ?? _shiftType;

      TimeOfDay? finalStart;
      TimeOfDay? finalEnd;
      if (fallback.startTime != null && fallback.endTime != null) {
        finalStart = fallback.startTime;
        finalEnd = fallback.endTime;
      } else {
        final backendStart = _parseTimeOfDay(parsed['startTime']?.toString());
        final backendEnd = _parseTimeOfDay(parsed['endTime']?.toString());
        final preset = _defaultShiftHours[effectiveShiftType];

        if (backendStart != null &&
            backendEnd != null &&
            _JobAiSanitizer.timeFitsShiftType(
              effectiveShiftType,
              backendStart,
              backendEnd,
            )) {
          finalStart = backendStart;
          finalEnd = backendEnd;
        } else if (preset != null) {
          finalStart = preset.start;
          finalEnd = preset.end;
        } else {
          finalStart = backendStart;
          finalEnd = backendEnd;
        }
      }

      final rawWorkDays = parsed['workDays'];
      final backendWorkDays = rawWorkDays is List
          ? rawWorkDays
          .map((d) => d.toString())
          .where((d) => _days.containsKey(d))
          .toList()
          : <String>[];
      final finalWorkDays =
      fallback.workDays.isNotEmpty ? fallback.workDays : backendWorkDays;

      final rawLocHint = parsed['locationHint']?.toString().trim() ?? '';
      final finalLocHint = fallback.locationHint?.isNotEmpty == true
          ? fallback.locationHint
          : (rawLocHint.isNotEmpty ? rawLocHint : null);

      final matchedCategoryId = _JobAiSanitizer.suggestCategoryId(
        cleanTitle: cleanTitle,
        categories: _categories,
      );
      final backendCatId = parsed['categoryId']?.toString();
      final validBackendCatId = backendCatId != null &&
          _categories.any((c) => c['id']?.toString() == backendCatId)
          ? backendCatId
          : null;
      final finalCategoryId = matchedCategoryId ??
          (!backendMismatched ? validBackendCatId : null);

      final localSkillIds = _JobAiSanitizer.matchSkillIdsFromText(
        prompt: '$cleanTitle $prompt',
        skills: _skills,
      );
      final backendSkillIds = parsed['skillIds'];
      final validBackendSkillIds = (!backendMismatched &&
          backendSkillIds is List)
          ? backendSkillIds
          .map((id) => id.toString())
          .where((id) => _skills.any((s) => s['id']?.toString() == id))
          .toList()
          : <String>[];
      final finalSkillIds = <String>{
        ...localSkillIds,
        ...validBackendSkillIds,
      }.toList();

      final summaryParts = <String>[];
      if (cleanTitle.isNotEmpty) summaryParts.add(cleanTitle);
      if (finalHeadcount != null) summaryParts.add('$finalHeadcount người');
      if (finalSalary != null && finalSalary > 0) {
        final unit = _salaryUnitShort(finalSalaryType ?? _salaryType);
        summaryParts.add('${_formatMoney(finalSalary)}$unit');
      }
      if (finalStart != null && finalEnd != null) {
        summaryParts.add(
          '${_formatTime(finalStart)}–${_formatTime(finalEnd)}',
        );
      }
      if (finalLocHint != null && finalLocHint.isNotEmpty) {
        summaryParts.add(finalLocHint);
      }

      setState(() {
        if (cleanTitle.isNotEmpty) _titleController.text = cleanTitle;
        if (finalHeadcount != null && finalHeadcount >= 1) {
          _headcountController.text = finalHeadcount.toString();
        }
        if (finalDescription.isNotEmpty) {
          _descriptionController.text = finalDescription;
        }
        if (finalRequirements.isNotEmpty) {
          _requirementsController.text = finalRequirements;
        }
        if (finalSalary != null && finalSalary > 0) {
          _salaryController.text = finalSalary.round().toString();
        }
        if (finalSalaryType != null) _salaryType = finalSalaryType;
        if (finalShiftType != null) _shiftType = finalShiftType;
        if (finalStart != null) _startTime = finalStart;
        if (finalEnd != null) _endTime = finalEnd;
        if (finalWorkDays.isNotEmpty) {
          _selectedWorkDays
            ..clear()
            ..addAll(finalWorkDays);
        }
        if (finalLocHint != null && finalLocHint.isNotEmpty) {
          _locationController.text = finalLocHint;
        }
        if (finalCategoryId != null) {
          _categoryId = finalCategoryId;
        }
        if (finalSkillIds.isNotEmpty) {
          _selectedSkillIds
            ..clear()
            ..addAll(finalSkillIds);
          _expandSkills = true;
        } else if (backendMismatched) {
          _selectedSkillIds.clear();
        }

        if (parsed['hireMode']?.toString() == 'INSTANT_BOOK' ||
            parsed['isInstantBook'] == true) {
          _isInstantBook = true;
          _expandInstantBook = true;
        }
        final parsedRadius = (parsed['maxRadiusKm'] as num?)?.toDouble();
        if (parsedRadius != null && parsedRadius > 0) {
          _maxRadiusKm = parsedRadius;
        }

        _workType = parsed['workType']?.toString();
        _payoutFrequency = parsed['payoutFrequency']?.toString();
        _experienceLevel = parsed['experienceLevel']?.toString();

        _aiSummaryText =
        summaryParts.isNotEmpty ? summaryParts.join(' • ') : null;
      });

      _showMessage(
        'AI đã tách thông tin và viết mô tả. Hãy kiểm tra lại địa điểm rồi đăng tin.',
      );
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

  void _stepHeadcount(int delta) {
    final current = int.tryParse(_headcountController.text.trim()) ?? 1;
    final next = (current + delta).clamp(1, 999).toInt();
    setState(() {
      _headcountController.text = next.toString();
    });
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
                            color: _navy,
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
                            color: _navy,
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
          _expandShifts = true;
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
                            color: _navy,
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
                                  : 'Ghim tọa độ chi nhánh (cho GPS)',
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
          _expandBranches = true;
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
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        requirements: _requirementsController.text.trim(),
        categoryId: _categoryId!,
        salary: salary,
        salaryType: _salaryType,
        location: _locationController.text.trim(),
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
        shiftSelectionMode: _shifts.isNotEmpty ? _shiftSelectionMode : null,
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
                color: _navy,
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
          decoration: BoxDecoration(
            color: Colors.white,
            border: const Border(
              top: BorderSide(color: Color(0xFFE2E8F0)),
            ),
            boxShadow: [
              BoxShadow(
                color: _navy.withValues(alpha: 0.05),
                blurRadius: 14,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            children: [
              SizedBox(
                width: 132,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _submitting
                      ? null
                      : () => _submit(publishAfterCreate: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF334155),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.save_outlined, size: 17),
                  label: const Text(
                    'Lưu nháp',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _submitting
                        ? null
                        : () => _submit(publishAfterCreate: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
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
                      maxLines: 1,
                      softWrap: false,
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
                  color: _navy,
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
          colors: [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF2563EB)],
          stops: [0.0, 0.55, 1.0],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E3A8A).withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFFFCD34D),
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'Đăng tin siêu tốc 10 giây bằng AI',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Nhập 1 câu ngắn, AI tự giữ đúng tên vị trí, tách số lượng, lương, ca làm và tự soạn mô tả công việc chuẩn.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _aiPromptController,
            builder: (context, value, _) {
              return TextField(
                controller: _aiPromptController,
                enabled: !_parsingAi,
                minLines: 2,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(
                  color: _navy,
                  fontSize: 13.5,
                  height: 1.35,
                ),
                onChanged: (_) {
                  if (_activeSampleLabel != null) {
                    setState(() => _activeSampleLabel = null);
                  }
                },
                decoration: InputDecoration(
                  hintText:
                  'VD: Tuyển 1 gia sư ca tối 18h-20h lương 150k/buổi tại Quận 3',
                  hintStyle: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12.5,
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.fromLTRB(13, 12, 8, 12),
                  suffixIcon: value.text.isNotEmpty
                      ? IconButton(
                    tooltip: 'Xóa',
                    onPressed: _parsingAi
                        ? null
                        : () {
                      _aiPromptController.clear();
                      setState(() {
                        _activeSampleLabel = null;
                        _aiSummaryText = null;
                      });
                    },
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Color(0xFF64748B),
                    ),
                  )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(13),
                    borderSide: BorderSide.none,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 10),
          Text(
            'Chọn nhanh mẫu:',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.78),
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 7),
          for (var i = 0; i < _quickSamples.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _buildSampleChip(_quickSamples[i])),
                const SizedBox(width: 8),
                Expanded(
                  child: (i + 1 < _quickSamples.length)
                      ? _buildSampleChip(_quickSamples[i + 1])
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 44,
            child: FilledButton.icon(
              onPressed: _parsingAi ? null : _runAiQuickFill,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1D4ED8),
                disabledBackgroundColor: Colors.white.withValues(alpha: 0.7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
              icon: _parsingAi
                  ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Color(0xFF1D4ED8),
                ),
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
          if (_aiSummaryText != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF059669).withValues(alpha: 0.24),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: const Color(0xFF6EE7B7).withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: Color(0xFF6EE7B7),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Đã tách: $_aiSummaryText',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSampleChip(_AiSamplePrompt sample) {
    final isSelected = _activeSampleLabel == sample.label;
    return Material(
      color: isSelected
          ? const Color(0xFFFCD34D)
          : Colors.white.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: _parsingAi
            ? null
            : () {
          _aiPromptController.text = sample.prompt;
          setState(() => _activeSampleLabel = sample.label);
        },
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFFFCD34D)
                  : Colors.white.withValues(alpha: 0.22),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                sample.icon,
                size: 15,
                color: isSelected ? _navy : Colors.white,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  sample.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? _navy : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKycNoticeBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.verified_user_outlined,
            color: _primary,
            size: 19,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: TextStyle(
                  fontSize: 12.3,
                  color: Color(0xFF475569),
                  height: 1.4,
                ),
                children: [
                  TextSpan(
                    text: 'Đăng tin trước, xác minh sau: ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF1E3A8A),
                    ),
                  ),
                  TextSpan(
                    text:
                    'tài khoản chưa xác minh KYC được đăng tối đa 1 tin công khai. Hoàn tất xác minh để mở giới hạn và tăng uy tín.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeadcountField() {
    final current = int.tryParse(_headcountController.text.trim()) ?? 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            controller: _headcountController,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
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
        ),
        const SizedBox(width: 8),
        _buildStepperButton(
          icon: Icons.remove_rounded,
          onTap: current > 1 ? () => _stepHeadcount(-1) : null,
        ),
        const SizedBox(width: 6),
        _buildStepperButton(
          icon: Icons.add_rounded,
          onTap: current < 999 ? () => _stepHeadcount(1) : null,
          isPrimary: true,
        ),
      ],
    );
  }

  Widget _buildStepperButton({
    required IconData icon,
    required VoidCallback? onTap,
    bool isPrimary = false,
  }) {
    final enabled = onTap != null;
    final bg = !enabled
        ? const Color(0xFFF1F5F9)
        : isPrimary
        ? const Color(0xFFEFF6FF)
        : Colors.white;
    final border = !enabled
        ? const Color(0xFFE2E8F0)
        : isPrimary
        ? const Color(0xFFBFDBFE)
        : const Color(0xFFCBD5E1);
    final fg = !enabled
        ? const Color(0xFF94A3B8)
        : isPrimary
        ? _primary
        : const Color(0xFF334155);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 46,
          height: 52,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Icon(icon, size: 20, color: fg),
        ),
      ),
    );
  }

  Widget _buildInstantBookSection() {
    const radiusOptions = <double?>[null, 2, 5, 10, 15, 25];
    const reliabilityOptions = <double?>[null, 70, 80, 90];

    final badgeText = _isInstantBook
        ? 'Bật${_maxRadiusKm != null ? ' • ${_maxRadiusKm!.toStringAsFixed(0)} km' : ''}'
        : (_maxRadiusKm != null
        ? 'Duyệt tay • ${_maxRadiusKm!.toStringAsFixed(0)} km'
        : 'Duyệt tay');

    return _CollapsibleFormSection(
      title: 'Chế độ nhận việc & GPS',
      subtitle: 'Tự động chốt suất theo khoảng cách và điểm uy tín.',
      icon: Icons.bolt_rounded,
      iconColor:
      _isInstantBook ? const Color(0xFF059669) : const Color(0xFF475569),
      iconBg:
      _isInstantBook ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
      badgeText: badgeText,
      badgeActive: _isInstantBook,
      badgeActiveColor: const Color(0xFF059669),
      badgeActiveBg: const Color(0xFFECFDF5),
      expanded: _expandInstantBook,
      onToggle: () => setState(() => _expandInstantBook = !_expandInstantBook),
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
              color: _navy,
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
            color: _navy,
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
              color: _navy,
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
                onSelected: (_) => setState(() => _minReliabilityScore = score),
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
              color: _navy,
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
              color: _navy,
            ),
          ),
          subtitle: const Text(
            'Nhắc ứng viên xác nhận đi làm trước giờ bắt đầu',
            style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
          ),
          value: _requireReconfirm,
          activeThumbColor: _primary,
          onChanged: (value) => setState(() => _requireReconfirm = value),
        ),
      ],
    );
  }

  Widget _buildMultiBranchSection() {
    return _CollapsibleFormSection(
      title: 'Cơ sở / Chi nhánh',
      subtitle: 'Thêm nếu tuyển cùng lúc tại nhiều địa điểm.',
      icon: Icons.store_mall_directory_outlined,
      iconColor:
      _branches.isNotEmpty ? _primary : const Color(0xFF475569),
      iconBg: _branches.isNotEmpty
          ? const Color(0xFFEFF6FF)
          : const Color(0xFFF1F5F9),
      badgeText:
      _branches.isEmpty ? 'Tùy chọn' : '${_branches.length} chi nhánh',
      badgeActive: _branches.isNotEmpty,
      expanded: _expandBranches,
      onToggle: () => setState(() => _expandBranches = !_expandBranches),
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
                            color: _navy,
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

  Widget _buildMultiShiftSection() {
    final badgeText = _shifts.isEmpty
        ? 'Tùy chọn'
        : '${_shifts.length} ca • ${_shiftSelectionMode == 'FIXED_PACKAGE' ? 'Trọn gói' : 'Linh hoạt'}';

    return _CollapsibleFormSection(
      title: 'Khung ca làm việc riêng',
      subtitle: 'Thêm nhiều ca nếu tuyển theo từng khung giờ tách biệt.',
      icon: Icons.view_timeline_outlined,
      iconColor: _shifts.isNotEmpty ? _primary : const Color(0xFF475569),
      iconBg:
      _shifts.isNotEmpty ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
      badgeText: badgeText,
      badgeActive: _shifts.isNotEmpty,
      expanded: _expandShifts,
      onToggle: () => setState(() => _expandShifts = !_expandShifts),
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
                            color: _navy,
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

  Widget _buildApplicationRulesSection() {
    final hasCustom = _cvRequired || _deadline != null;
    final parts = <String>[
      if (_cvRequired) 'Cần CV',
      if (_deadline != null) 'Hạn ${_formatDate(_deadline!)}',
    ];
    final badgeText = hasCustom ? parts.join(' • ') : 'Mặc định';

    return _CollapsibleFormSection(
      title: 'Hồ sơ CV & Hạn nộp',
      subtitle: 'Thiết lập yêu cầu đính kèm CV và ngày đóng nhận hồ sơ.',
      icon: Icons.rule_folder_outlined,
      iconColor: hasCustom ? _primary : const Color(0xFF475569),
      iconBg: hasCustom ? const Color(0xFFEFF6FF) : const Color(0xFFF1F5F9),
      badgeText: badgeText,
      badgeActive: hasCustom,
      expanded: _expandApplicationRules,
      onToggle: () =>
          setState(() => _expandApplicationRules = !_expandApplicationRules),
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Yêu cầu CV đính kèm',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: _navy,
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
              color: _navy,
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
              color: _deadline != null ? _primary : const Color(0xFF64748B),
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
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildPreferredSkillsSection() {
    final selectedCount = _selectedSkillIds.length;
    final query = _JobAiSanitizer.foldVietnamese(
      _skillSearchController.text.trim(),
    );
    final filteredSkills = query.isEmpty
        ? _skills
        : _skills.where((item) {
      final name = _JobAiSanitizer.foldVietnamese(
        item['name']?.toString() ?? '',
      );
      return name.contains(query);
    }).toList();

    return _CollapsibleFormSection(
      title: 'Kỹ năng ưu tiên',
      subtitle: 'Vuốt lên xuống trong khung để xem và chọn nhanh.',
      icon: Icons.workspace_premium_outlined,
      iconColor: selectedCount > 0 ? _primary : const Color(0xFF475569),
      iconBg: selectedCount > 0
          ? const Color(0xFFEFF6FF)
          : const Color(0xFFF1F5F9),
      badgeText: selectedCount > 0
          ? 'Đã chọn $selectedCount'
          : 'Tùy chọn (${_skills.length})',
      badgeActive: selectedCount > 0,
      expanded: _expandSkills,
      onToggle: () => setState(() => _expandSkills = !_expandSkills),
      children: [
        if (_skills.isEmpty)
          const Text(
            'Chưa có danh sách kỹ năng.',
            style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
          )
        else ...[
          Row(
            children: [
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: selectedCount > 0
                      ? const Color(0xFFEFF6FF)
                      : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  selectedCount > 0
                      ? 'Đã chọn $selectedCount / ${_skills.length}'
                      : 'Tổng cộng ${_skills.length} kỹ năng',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color:
                    selectedCount > 0 ? _primary : const Color(0xFF64748B),
                  ),
                ),
              ),
              const Spacer(),
              if (selectedCount > 0)
                TextButton.icon(
                  onPressed: () => setState(() => _selectedSkillIds.clear()),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFDC2626),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.clear_all_rounded, size: 16),
                  label: const Text(
                    'Bỏ chọn',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 9),
          if (_skills.length > 10) ...[
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _skillSearchController,
              builder: (context, value, _) {
                return TextField(
                  controller: _skillSearchController,
                  style: const TextStyle(fontSize: 13, color: _navy),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Tìm nhanh kỹ năng...',
                    hintStyle: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF94A3B8),
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: Color(0xFF64748B),
                    ),
                    suffixIcon: value.text.isNotEmpty
                        ? IconButton(
                      onPressed: () {
                        _skillSearchController.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded, size: 17),
                    )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: const BorderSide(color: _primary),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: filteredSkills.isEmpty
                ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 22, horizontal: 12),
              child: Text(
                'Không tìm thấy kỹ năng phù hợp.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF64748B),
                ),
              ),
            )
                : ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: 72,
                maxHeight: 200,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: Scrollbar(
                  controller: _skillsScrollController,
                  thumbVisibility: true,
                  radius: const Radius.circular(8),
                  child: SingleChildScrollView(
                    controller: _skillsScrollController,
                    primary: false,
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.all(10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: filteredSkills.map((item) {
                        final id = item['id']?.toString();
                        final name =
                            item['name']?.toString() ?? 'Kỹ năng';
                        final selected = id != null &&
                            _selectedSkillIds.contains(id);

                        return FilterChip(
                          selected: selected,
                          materialTapTargetSize:
                          MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          selectedColor: const Color(0xFFEFF6FF),
                          backgroundColor: Colors.white,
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
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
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
                  ),
                ),
              ),
            ),
          ),
        ],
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
          _buildKycNoticeBanner(),
          const SizedBox(height: 14),
          _section(
            title: 'Thông tin công việc',
            subtitle: 'Ghi ngắn gọn tên vị trí và mô tả nhiệm vụ chính.',
            children: [
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: _inputDecoration(
                  label: 'Tên công việc *',
                  icon: Icons.work_outline_rounded,
                  helper: 'VD: Gia sư, Bốc xếp, Nhập liệu, Bán hàng...',
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập tên công việc';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),
              _buildHeadcountField(),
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
              const SizedBox(height: 14),
              TextFormField(
                controller: _descriptionController,
                minLines: 4,
                maxLines: 8,
                keyboardType: TextInputType.multiline,
                decoration: _inputDecoration(
                  label: 'Mô tả công việc *',
                  icon: Icons.description_outlined,
                  helper: 'Không cần lặp lại số lượng, lương hay giờ làm.',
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
                  helper: 'Nêu kỹ năng, thái độ hoặc kinh nghiệm mong muốn.',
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
          ),
          const SizedBox(height: 12),
          _section(
            title: 'Mức lương & Địa điểm chính',
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 6,
                    child: TextFormField(
                      controller: _salaryController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: false,
                      ),
                      decoration: _inputDecoration(
                        label: 'Mức lương *',
                        icon: Icons.payments_outlined,
                        suffix: 'đ',
                      ),
                      validator: (value) {
                        final text = (value ?? '')
                            .trim()
                            .replaceAll(',', '')
                            .replaceAll('.', '');
                        final number = double.tryParse(text);
                        if (number == null || number <= 0) {
                          return 'Lương không hợp lệ';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('sal_$_salaryType'),
                      initialValue: _salaryType,
                      isExpanded: true,
                      decoration: _inputDecoration(
                        label: 'Đơn vị *',
                        icon: Icons.price_change_outlined,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'HOURLY', child: Text('Giờ')),
                        DropdownMenuItem(value: 'DAILY', child: Text('Ngày')),
                        DropdownMenuItem(value: 'SHIFT', child: Text('Ca')),
                        DropdownMenuItem(
                          value: 'MONTHLY',
                          child: Text('Tháng'),
                        ),
                        DropdownMenuItem(
                          value: 'FIXED',
                          child: Text('Trọn gói'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _salaryType = value);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _locationController,
                decoration: _inputDecoration(
                  label: 'Địa chỉ làm việc *',
                  icon: Icons.location_on_outlined,
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Vui lòng nhập địa điểm';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 11),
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
                        : 'Chọn vị trí trên bản đồ (GPS)',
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
                  helper:
                  'Đổi ca sẽ tự gợi ý giờ bắt đầu và kết thúc phù hợp.',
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
                  if (value != null) _onShiftTypeChanged(value);
                },
              ),
              const SizedBox(height: 12),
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
              const SizedBox(height: 14),
              const Text(
                'Ngày làm việc *',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 9),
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
                        color: selected ? _primary : const Color(0xFF475569),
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
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Row(
              children: [
                const Text(
                  'TÙY CHỌN NÂNG CAO',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: Color(0xFF64748B),
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Divider(height: 1, color: Color(0xFFCBD5E1)),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Không bắt buộc',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          _buildInstantBookSection(),
          const SizedBox(height: 10),
          _buildMultiBranchSection(),
          const SizedBox(height: 10),
          _buildMultiShiftSection(),
          const SizedBox(height: 10),
          _buildApplicationRulesSection(),
          const SizedBox(height: 10),
          _buildPreferredSkillsSection(),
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
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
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

  static String _formatMoney(double value) {
    final digits = value.round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      final remaining = digits.length - i;
      buffer.write(digits[i]);
      if (remaining > 1 && remaining % 3 == 1) {
        buffer.write('.');
      }
    }
    return '${buffer.toString()}đ';
  }

  static String _salaryUnitShort(String type) {
    switch (type) {
      case 'HOURLY':
        return '/giờ';
      case 'DAILY':
        return '/ngày';
      case 'SHIFT':
        return '/ca';
      case 'MONTHLY':
        return '/tháng';
      default:
        return ' trọn gói';
    }
  }

  List<String> _orderedWorkDays() {
    return _days.keys.where(_selectedWorkDays.contains).toList();
  }
}

class _ShiftTimeRange {
  const _ShiftTimeRange({required this.start, required this.end});

  final TimeOfDay start;
  final TimeOfDay end;
}

class _AiSamplePrompt {
  const _AiSamplePrompt({
    required this.label,
    required this.icon,
    required this.prompt,
  });

  final String label;
  final IconData icon;
  final String prompt;
}

class _CollapsibleFormSection extends StatelessWidget {
  const _CollapsibleFormSection({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.badgeText,
    required this.badgeActive,
    required this.expanded,
    required this.onToggle,
    required this.children,
    this.badgeActiveColor = const Color(0xFF2563EB),
    this.badgeActiveBg = const Color(0xFFEFF6FF),
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String badgeText;
  final bool badgeActive;
  final Color badgeActiveColor;
  final Color badgeActiveBg;
  final bool expanded;
  final VoidCallback onToggle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: expanded ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: onToggle,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, size: 20, color: iconColor),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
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
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeActive
                            ? badgeActiveBg
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        badgeText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: badgeActive
                              ? badgeActiveColor
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Color(0xFF64748B),
                        size: 22,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 14),
                  ...children,
                ],
              ),
            )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _ParsedFallback {
  const _ParsedFallback({
    this.headcount,
    this.salary,
    this.salaryType,
    this.shiftType,
    this.startTime,
    this.endTime,
    this.workDays = const [],
    this.locationHint,
  });

  final int? headcount;
  final double? salary;
  final String? salaryType;
  final String? shiftType;
  final TimeOfDay? startTime;
  final TimeOfDay? endTime;
  final List<String> workDays;
  final String? locationHint;
}

class _JobAiSanitizer {
  const _JobAiSanitizer._();

  static const Map<String, String> _roleAliases = {
    // Bán hàng - Kinh doanh - Tư vấn
    'tu van ban hang': 'Tư vấn bán hàng',
    'nhan vien kinh doanh': 'Nhân viên kinh doanh',
    'phat trien thi truong': 'Phát triển thị trường',
    'ban hang livestream': 'Bán hàng livestream',
    'phu ban hang': 'Phụ bán hàng',
    'ban hang': 'Bán hàng',
    'phu ban': 'Bán hàng',
    'chot don': 'Chốt đơn',
    'telesales': 'Telesale',
    'telesale': 'Telesale',
    'tu van vien': 'Tư vấn viên',
    'tu van': 'Tư vấn viên',
    'kinh doanh': 'Nhân viên kinh doanh',
    'livestream': 'Livestream',
    'merchandiser': 'Trưng bày hàng hóa',
    'trung bay': 'Trưng bày hàng hóa',
    'sales': 'Bán hàng',
    'sale': 'Bán hàng',

    // F&B - Nhà hàng - Quán cà phê
    'to truong nha hang': 'Tổ trưởng nhà hàng',
    'quan ly cua hang': 'Quản lý cửa hàng',
    'quan ly quan': 'Quản lý quán',
    'tho lam banh': 'Thợ làm bánh',
    'lam banh': 'Làm bánh',
    'tiep thuc': 'Tiếp thực',
    'bartender': 'Pha chế',
    'pha che': 'Pha chế',
    'barista': 'Pha chế',
    'thu ngan': 'Thu ngân',
    'chay ban': 'Phục vụ',
    'boi ban': 'Phục vụ',
    'phuc vu': 'Phục vụ',
    'phu bep': 'Phụ bếp',
    'bep chinh': 'Đầu bếp',
    'dau bep': 'Đầu bếp',
    'bep nong': 'Bếp nóng',
    'bep lanh': 'Bếp lạnh',
    'rua chen': 'Rửa chén',
    'rua bat': 'Rửa chén',

    // Kho vận - Bốc xếp - Giao nhận - Lao động
    'lao dong pho thong': 'Lao động phổ thông',
    'boc xep hang hoa': 'Bốc xếp',
    'boc xep': 'Bốc xếp',
    'boc vac': 'Bốc xếp',
    'phu kho': 'Phụ kho',
    'nhan vien kho': 'Nhân viên kho',
    'thu kho': 'Thủ kho',
    'kiem kho': 'Kiểm kho',
    'kho van': 'Kho vận',
    'soan hang': 'Soạn hàng',
    'dong goi': 'Đóng gói',
    'dong hang': 'Đóng gói',
    'dan tem': 'Dán tem',
    'xep hang': 'Xếp hàng',
    'lai xe nang': 'Lái xe nâng',
    'xe nang': 'Lái xe nâng',
    'lai xe tai': 'Tài xế xe tải',
    'giao hang': 'Giao hàng',
    'shipper': 'Giao hàng',
    'tai xe': 'Tài xế',
    'lai xe': 'Tài xế',
    'phu xe': 'Phụ xe',
    'lo xe': 'Phụ xe',
    'chuyen nha': 'Chuyển nhà',
    'chuyen tro': 'Chuyển nhà',

    // Giáo dục - Gia sư - Chăm sóc
    'giao vien mam non': 'Giáo viên mầm non',
    'giao vien': 'Giáo viên',
    'tro giang': 'Trợ giảng',
    'gia su': 'Gia sư',
    'day kem': 'Gia sư',
    'cham soc nguoi gia': 'Chăm sóc người già',
    'cham nguoi benh': 'Chăm sóc người bệnh',
    'trong tre': 'Trông trẻ',
    'giu tre': 'Trông trẻ',
    'cham be': 'Trông trẻ',
    'bao mau': 'Bảo mẫu',
    'giup viec theo gio': 'Giúp việc theo giờ',
    'giup viec nha': 'Giúp việc nhà',
    'giup viec': 'Giúp việc',

    // Văn phòng - Nhập liệu - CSKH - Hành chính
    'cham soc khach hang': 'Chăm sóc khách hàng',
    'nhan vien van phong': 'Nhân viên văn phòng',
    'truc tong dai': 'Trực tổng đài',
    'truc fanpage': 'Trực page',
    'truc page': 'Trực page',
    'truc inbox': 'Trực page',
    'rep inbox': 'Trực page',
    'truc tin nhan': 'Trực page',
    'nhap lieu': 'Nhập liệu',
    'go van ban': 'Nhập liệu',
    'danh may': 'Nhập liệu',
    'hanh chinh': 'Hành chính',
    'ke toan': 'Kế toán',
    'nhan su': 'Nhân sự',
    'tuyen dung': 'Tuyển dụng',
    'thu ky': 'Thư ký',
    'tro ly': 'Trợ lý',
    'le tan': 'Lễ tân',
    'thuc tap sinh': 'Thực tập sinh',
    'admin': 'Admin văn phòng',
    'cskh': 'Chăm sóc khách hàng',
    'hr': 'Nhân sự',

    // Marketing - Nội dung - Thiết kế - IT
    'sang tao noi dung': 'Sáng tạo nội dung',
    'thiet ke do hoa': 'Thiết kế đồ họa',
    'digital marketing': 'Digital Marketing',
    'chinh sua video': 'Dựng video',
    'edit video': 'Dựng video',
    'dung phim': 'Dựng video',
    'quay dung': 'Quay dựng video',
    'quay phim': 'Quay phim',
    'chup anh': 'Chụp ảnh',
    'nhiep anh': 'Nhiếp ảnh',
    'viet content': 'Viết content',
    'viet bai': 'Viết bài',
    'chay quang cao': 'Chạy quảng cáo',
    'social media': 'Quản trị mạng xã hội',
    'quan ly fanpage': 'Quản lý fanpage',
    'marketing': 'Marketing',
    'designer': 'Thiết kế đồ họa',
    'thiet ke': 'Thiết kế',
    'do hoa': 'Thiết kế đồ họa',
    'content': 'Viết content',
    'editor': 'Dựng video',
    'seeding': 'Seeding',
    'mau anh': 'Mẫu ảnh',
    'dien vien': 'Diễn viên',
    'kol': 'KOL',
    'koc': 'KOC',
    'lap trinh': 'Lập trình viên',
    'it support': 'IT Support',
    'ky thuat vien may tinh': 'Kỹ thuật viên máy tính',
    'test phan mem': 'Tester',
    'tester': 'Tester',
    'it': 'Nhân viên IT',

    // An ninh - Vệ sinh - Buồng phòng
    'bao ve': 'Bảo vệ',
    'giu xe': 'Giữ xe',
    'trong xe': 'Giữ xe',
    've si': 'Vệ sĩ',
    'buong phong': 'Buồng phòng',
    'don phong': 'Buồng phòng',
    'housekeeping': 'Buồng phòng',
    'tap vu': 'Tạp vụ',
    've sinh': 'Nhân viên vệ sinh',
    'lau don': 'Dọn dẹp',
    'don dep': 'Dọn dẹp',
    'giat ui': 'Giặt ủi',

    // Sự kiện - Tiếp thị
    'nhan su su kien': 'Nhân sự sự kiện',
    'le tan su kien': 'Lễ tân sự kiện',
    'setup su kien': 'Setup sự kiện',
    'chay su kien': 'Nhân sự sự kiện',
    'su kien': 'Nhân sự sự kiện',
    'phat to roi': 'Phát tờ rơi',
    'khao sat': 'Khảo sát thị trường',
    'hau can': 'Hậu cần',
    'pg': 'PG',
    'pb': 'PB',
    'mc': 'MC',

    // Kỹ thuật - Sản xuất - Xây dựng - Dịch vụ
    'cong nhan san xuat': 'Công nhân sản xuất',
    'cong nhan': 'Công nhân',
    'lap rap': 'Lắp ráp linh kiện',
    'tho may': 'Thợ may',
    'may mac': 'Thợ may',
    'tho dien nuoc': 'Thợ điện nước',
    'tho dien': 'Thợ điện',
    'dien lanh': 'Thợ điện lạnh',
    'tho han': 'Thợ hàn',
    'tho son': 'Thợ sơn',
    'tho moc': 'Thợ mộc',
    'phu ho': 'Phụ hồ',
    'xay dung': 'Thợ xây dựng',
    'co khi': 'Thợ cơ khí',
    'bao tri': 'Bảo trì',
    'sua chua': 'Kỹ thuật viên sửa chữa',
    'ky thuat vien': 'Kỹ thuật viên',
    'ky thuat': 'Kỹ thuật viên',
    'cham soc xe': 'Chăm sóc xe',
    'rua xe': 'Rửa xe',
    'sua xe': 'Thợ sửa xe',
    'tho phu': 'Thợ phụ',

    // Làm đẹp - Y tế - Thú cưng - Khác
    'cham soc thu cung': 'Chăm sóc thú cưng',
    'thu y': 'Thú y',
    'cham soc da': 'Chăm sóc da',
    'cat toc': 'Thợ cắt tóc',
    'tho toc': 'Thợ cắt tóc',
    'barber': 'Thợ cắt tóc',
    'goi dau': 'Nhân viên gội đầu',
    'lam mong': 'Thợ làm móng',
    'noi mi': 'Thợ nối mi',
    'trang diem': 'Trang điểm',
    'makeup': 'Trang điểm',
    'nail': 'Thợ nail',
    'spa': 'Nhân viên spa',
    'duoc si': 'Dược sĩ',
    'dieu duong': 'Điều dưỡng',
    'y ta': 'Y tá',
    'lam vuon': 'Làm vườn',
    'cay canh': 'Chăm sóc cây cảnh',
    'bien dich': 'Biên dịch viên',
    'phien dich': 'Phiên dịch viên',
    'dich thuat': 'Dịch thuật',
    'cong tac vien': 'Cộng tác viên',
    'ctv': 'Cộng tác viên',
  };

  static final List<MapEntry<String, String>> _sortedAliases =
  _roleAliases.entries.toList()
    ..sort((a, b) => b.key.length.compareTo(a.key.length));

  static const Map<String, List<String>> _categoryKeywordMap = {
    'gia su': ['gia su', 'giao duc', 'dao tao', 'giang day', 'day hoc'],
    'giao vien': ['giao duc', 'dao tao', 'gia su', 'giang day'],
    'tro giang': ['giao duc', 'dao tao', 'gia su', 'giang day'],
    'nhap lieu': ['van phong', 'hanh chinh', 'nhap lieu', 'du lieu', 'admin'],
    'hanh chinh': ['hanh chinh', 'van phong', 'admin'],
    'ke toan': ['ke toan', 'tai chinh', 'van phong'],
    'nhan su': ['nhan su', 'hanh chinh', 'van phong'],
    'boc xep': ['boc xep', 'kho', 'van tai', 'logistics', 'lao dong'],
    'kho': ['kho', 'van tai', 'logistics', 'giao nhan', 'lao dong'],
    'dong goi': ['kho', 'dong goi', 'lao dong', 'san xuat'],
    'soan hang': ['kho', 'van tai', 'lao dong'],
    'giao hang': ['giao hang', 'van tai', 'shipper', 'logistics'],
    'tai xe': ['tai xe', 'van tai', 'giao hang', 'logistics'],
    'phu xe': ['van tai', 'giao hang', 'logistics', 'lao dong'],
    'ban hang': ['ban hang', 'ban le', 'kinh doanh', 'thuong mai', 'cua hang'],
    'thu ngan': ['ban hang', 'ban le', 'thu ngan', 'f&b', 'nha hang'],
    'telesale': ['kinh doanh', 'ban hang', 'cskh', 'cham soc khach hang'],
    'kinh doanh': ['kinh doanh', 'ban hang', 'sales', 'thuong mai'],
    'pha che': ['f&b', 'pha che', 'ca phe', 'nha hang', 'am thuc', 'dich vu'],
    'phuc vu': ['f&b', 'phuc vu', 'nha hang', 'am thuc', 'khach san'],
    'bep': ['f&b', 'bep', 'nha hang', 'am thuc', 'khach san'],
    'rua chen': ['f&b', 'nha hang', 'am thuc', 'tap vu', 've sinh'],
    'bao ve': ['bao ve', 'an ninh', 'lao dong'],
    'giu xe': ['bao ve', 'an ninh', 'dich vu'],
    'tap vu': ['tap vu', 've sinh', 'giup viec', 'dich vu'],
    've sinh': ['ve sinh', 'tap vu', 'giup viec', 'dich vu'],
    'buong phong': ['khach san', 'nha hang', 've sinh', 'tap vu', 'dich vu'],
    'giup viec': ['giup viec', 've sinh', 'gia dinh', 'cham soc'],
    'trong tre': ['cham soc', 'giup viec', 'giao duc', 'gia dinh'],
    'cham soc': ['cham soc', 'y te', 'suc khoe', 'dich vu'],
    'su kien': ['su kien', 'event', 'tiep thi', 'marketing', 'pg'],
    'phat to roi': ['su kien', 'tiep thi', 'marketing', 'lao dong'],
    'pg': ['su kien', 'event', 'tiep thi', 'marketing'],
    'pb': ['su kien', 'event', 'tiep thi', 'marketing'],
    'truc page': ['cskh', 'cham soc khach hang', 'marketing', 'ban hang'],
    'cskh': ['cskh', 'cham soc khach hang', 'dich vu', 'van phong'],
    'marketing': ['marketing', 'truyen thong', 'noi dung', 'quang cao'],
    'content': ['marketing', 'noi dung', 'truyen thong', 'sang tao'],
    'thiet ke': ['thiet ke', 'sang tao', 'do hoa', 'marketing'],
    'video': ['sang tao', 'media', 'marketing', 'truyen thong'],
    'lap trinh': ['it', 'cong nghe', 'phan mem', 'ky thuat'],
    'tester': ['it', 'cong nghe', 'phan mem'],
    'it': ['it', 'cong nghe', 'phan mem', 'ky thuat'],
    'cong nhan': ['san xuat', 'cong nhan', 'lao dong', 'ky thuat'],
    'tho ': ['ky thuat', 'xay dung', 'san xuat', 'sua chua', 'lao dong'],
    'ky thuat': ['ky thuat', 'bao tri', 'sua chua', 'san xuat'],
    'spa': ['lam dep', 'spa', 'suc khoe', 'dich vu'],
    'nail': ['lam dep', 'spa', 'dich vu'],
    'toc': ['lam dep', 'spa', 'dich vu'],
    'duoc si': ['y te', 'duoc', 'suc khoe'],
    'dieu duong': ['y te', 'suc khoe'],
    'y ta': ['y te', 'suc khoe'],
  };

  static String foldVietnamese(String input) {
    var s = input.toLowerCase();
    s = s.replaceAll(RegExp(r'[àáạảãâầấậẩẫăằắặẳẵ]'), 'a');
    s = s.replaceAll(RegExp(r'[èéẹẻẽêềếệểễ]'), 'e');
    s = s.replaceAll(RegExp(r'[ìíịỉĩ]'), 'i');
    s = s.replaceAll(RegExp(r'[òóọỏõôồốộổỗơờớợởỡ]'), 'o');
    s = s.replaceAll(RegExp(r'[ùúụủũưừứựửữ]'), 'u');
    s = s.replaceAll(RegExp(r'[ỳýỵỷỹ]'), 'y');
    s = s.replaceAll(RegExp(r'đ'), 'd');
    return s;
  }

  static bool timeFitsShiftType(
      String shiftType,
      TimeOfDay start,
      TimeOfDay end,
      ) {
    switch (shiftType) {
      case 'MORNING':
        return start.hour >= 5 &&
            start.hour < 12 &&
            end.hour <= 13 &&
            end.hour > start.hour;
      case 'AFTERNOON':
        return start.hour >= 12 &&
            start.hour < 18 &&
            end.hour <= 19 &&
            end.hour > start.hour;
      case 'EVENING':
        return start.hour >= 16 &&
            start.hour < 22 &&
            (end.hour <= 23 && end.hour >= start.hour || end.hour == 0);
      case 'NIGHT':
        return start.hour >= 20 || start.hour <= 4;
      default:
        return true;
    }
  }

  static String sanitizeTitle({
    required String rawTitle,
    required String prompt,
  }) {
    // 1. Luôn ưu tiên tách từ chính câu người dùng nhập (tránh backend đoán sai)
    final roleClause = _extractRoleClause(prompt);

    final fromPromptClause = _matchCanonicalRole(roleClause);
    if (fromPromptClause != null) return fromPromptClause;

    final cleanedPrompt = _stripNoise(roleClause);
    if (cleanedPrompt.isNotEmpty &&
        !_isGenericNoise(cleanedPrompt) &&
        cleanedPrompt.split(' ').length <= 5) {
      return _capitalize(cleanedPrompt);
    }

    // 2. Thử khớp trên toàn bộ prompt nếu đoạn đầu chưa bắt được
    final fromFullPrompt = _matchCanonicalRole(prompt);
    if (fromFullPrompt != null) return fromFullPrompt;

    if (cleanedPrompt.isNotEmpty && !_isGenericNoise(cleanedPrompt)) {
      return _capitalize(cleanedPrompt.split(' ').take(4).join(' '));
    }

    // 3. Cuối cùng mới dùng title từ backend khi prompt không đủ nghĩa
    final fromRaw = _matchCanonicalRole(rawTitle);
    if (fromRaw != null) return fromRaw;

    final cleanedRaw = _stripNoise(rawTitle);
    if (cleanedRaw.isNotEmpty && !_isGenericNoise(cleanedRaw)) {
      return _capitalize(cleanedRaw.split(' ').take(4).join(' '));
    }

    return rawTitle.trim();
  }

  static bool isBackendRoleMismatched({
    required String rawTitle,
    required String cleanTitle,
  }) {
    final rawFolded = foldVietnamese(rawTitle).trim();
    final cleanFolded = foldVietnamese(cleanTitle).trim();
    if (rawFolded.isEmpty || cleanFolded.isEmpty) return true;
    if (rawFolded == cleanFolded) return false;
    if (rawFolded.contains(cleanFolded) || cleanFolded.contains(rawFolded)) {
      return false;
    }
    final rawCanonical = _matchCanonicalRole(rawTitle);
    if (rawCanonical != null && foldVietnamese(rawCanonical) == cleanFolded) {
      return false;
    }
    final rawTokens = rawFolded
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 2)
        .toSet();
    final cleanTokens = cleanFolded
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 2)
        .toSet();
    if (cleanTokens.isEmpty) return false;
    return rawTokens.intersection(cleanTokens).isEmpty;
  }

  static String? suggestCategoryId({
    required String cleanTitle,
    required List<Map<String, dynamic>> categories,
  }) {
    if (categories.isEmpty || cleanTitle.trim().isEmpty) return null;
    final roleFolded = foldVietnamese(cleanTitle);

    // Ưu tiên khớp trực tiếp tên danh mục có chứa tên vị trí hoặc ngược lại
    for (final cat in categories) {
      final id = cat['id']?.toString();
      final name = foldVietnamese(cat['name']?.toString() ?? '').trim();
      if (id == null || name.isEmpty) continue;
      if (name == roleFolded ||
          (name.length >= 3 && roleFolded.contains(name)) ||
          (roleFolded.length >= 3 && name.contains(roleFolded))) {
        return id;
      }
    }

    // Khớp qua bảng từ khóa ngành nghề
    for (final entry in _categoryKeywordMap.entries) {
      if (!roleFolded.contains(entry.key)) continue;
      for (final kw in entry.value) {
        for (final cat in categories) {
          final id = cat['id']?.toString();
          final name = foldVietnamese(cat['name']?.toString() ?? '');
          if (id != null && name.contains(kw)) {
            return id;
          }
        }
      }
    }
    return null;
  }

  static List<String> matchSkillIdsFromText({
    required String prompt,
    required List<Map<String, dynamic>> skills,
  }) {
    final foldedPrompt = foldVietnamese(prompt);
    final matched = <String>[];
    for (final skill in skills) {
      final id = skill['id']?.toString();
      final name = foldVietnamese(skill['name']?.toString() ?? '').trim();
      if (id == null || name.length < 3) continue;
      final pattern = RegExp(
        r'(?:^|[^a-z0-9])' + RegExp.escape(name) + r'(?:$|[^a-z0-9])',
      );
      if (pattern.hasMatch(foldedPrompt)) {
        matched.add(id);
      }
    }
    return matched;
  }

  static String? _matchCanonicalRole(String text) {
    final folded = foldVietnamese(text).trim();
    if (folded.isEmpty) return null;

    for (final entry in _sortedAliases) {
      final pattern = RegExp(
        r'(?:^|[^a-z0-9])' + RegExp.escape(entry.key) + r'(?:$|[^a-z0-9])',
      );
      if (pattern.hasMatch(folded)) {
        return entry.value;
      }
    }
    return null;
  }

  static String _extractRoleClause(String text) {
    var result = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (result.isEmpty) return '';

    // Cắt tại các mốc thời gian, lương, địa điểm, yêu cầu phụ phía sau (giữ nguyên độ dài chuỗi gốc khi dò bằng bản không dấu)
    final folded = foldVietnamese(result);
    final cutMatch = RegExp(
      r'(?:^|\s)(?:'
      r'ca\s+(?:sang|chieu|toi|dem|gay|linh\s+hoat|hanh\s+chinh|full|part)|'
      r'buoi\s+(?:sang|chieu|toi|dem)|'
      r'hanh\s+chinh|cuoi\s+tuan|'
      r'ban\s+thoi\s+gian|toan\s+thoi\s+gian|part[\s-]?time|full[\s-]?time|'
      r'luong|muc\s+luong|thu\s+nhap|tra\s+luong|'
      r'tai|o|khu\s+vuc|kv|quan|huyen|phuong|tinh|tp\.|tp\s|'
      r'binh\s+duong|ho\s+chi\s+minh|ha\s+noi|da\s+nang|thu\s+duc|binh\s+thanh|go\s+vap|tan\s+binh|di\s+an|thuan\s+an|thu\s+dau\s+mot|'
      r'yeu\s+cau|uu\s+tien|quyen\s+loi|mo\s+ta|khong\s+can|khong\s+yeu\s+cau|co\s+kinh\s+nghiem|biet\s+|'
      r'lam\s+viec\s+(?:tai|o|tu|theo|vao|ca)|lam\s+online|online|tai\s+nha|'
      r'tu\s+thu|thu\s+[2-7]|t[2-7]\s*[-–]|chu\s+nhat|hang\s+ngay|moi\s+ngay|ca\s+tuan|di\s+lam\s+ngay|nhan\s+ngay|lam\s+ngay|thoi\s+gian|gio\s+lam|'
      r'\d{1,2}\s*[h:]\s*\d{0,2}\s*(?:-|–|den|toi)|'
      r'\d+(?:[.,]\d+)?\s*(?:k|tr|trieu|d|vnd|nghin|ngan)(?:\s*/|\s|$)'
      r')(?=\s|$|[,.;:])',
    ).firstMatch(folded);

    if (cutMatch != null && cutMatch.start > 0) {
      result = result.substring(0, cutMatch.start);
    }

    // Bỏ mệnh đề sau dấu phẩy, chấm phẩy nếu phần đầu đã đủ nghĩa
    final punctMatch = RegExp(r'[,;|\n]').firstMatch(result);
    if (punctMatch != null && punctMatch.start >= 3) {
      result = result.substring(0, punctMatch.start);
    }

    return result.trim();
  }

  static String _stripNoise(String text) {
    var result = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (result.isEmpty) return '';

    // Bỏ tiền tố động từ tuyển dụng + số lượng + từ đệm
    result = result.replaceAll(
      RegExp(
        r'^(?:đang\s+)?(?:cần\s+tuyển|tuyển\s+dụng|đăng\s+tuyển|tuyển\s+gấp|cần\s+gấp|tìm\s+gấp|cần\s+thuê|tìm\s+người|tìm\s+bạn|tuyển|cần|tìm|thuê)\s*',
        caseSensitive: false,
      ),
      '',
    );
    result = result.replaceAll(
      RegExp(r'^gấp\s+', caseSensitive: false),
      '',
    );
    result = result.replaceAll(
      RegExp(r'^\d{1,3}\s*(?:bạn|người|suất|ứng\s+viên)?\s*', caseSensitive: false),
      '',
    );

    // Chỉ bỏ từ chỉ giới tính/đối tượng nếu phía sau vẫn còn tên vị trí
    final afterFiller = result.replaceAll(
      RegExp(
        r'^(?:nhân\s+viên|chuyên\s+viên|nv|nam/nữ|nam|nữ|bạn|người|anh/chị|sinh\s+viên|sv)\s+',
        caseSensitive: false,
      ),
      '',
    );
    if (afterFiller.trim().length >= 3) {
      result = afterFiller;
    }

    // Dọn ký tự câu thừa
    result = result.replaceAll(RegExp(r'^[,.;:\-–—]+|[,.;:\-–—]+$'), '');
    result = result.replaceAll(RegExp(r'\s+'), ' ').trim();
    return result;
  }

  static bool _isGenericNoise(String text) {
    final f = foldVietnamese(text).trim();
    return f.isEmpty ||
        f.length < 2 ||
        const {
          'nhan vien',
          'nguoi',
          'ban',
          'ung vien',
          'gap',
          'viec lam',
          'cong viec',
        }.contains(f);
  }

  static String _capitalize(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }

  static _ParsedFallback extractFallback(String prompt) {
    final folded = foldVietnamese(prompt);

    int? headcount;
    final hcMatch = RegExp(
      r'(?:tuyen|can|tim|thue)\s*(?:gap\s*)?(\d{1,3})\b|(\d{1,3})\s*(?:ban|nhan\s+vien|nv|nguoi|suat|gia\s+su|tho)\b',
    ).firstMatch(folded);
    if (hcMatch != null) {
      final raw = hcMatch.group(1) ?? hcMatch.group(2);
      final n = int.tryParse(raw ?? '');
      if (n != null && n >= 1 && n <= 999) headcount = n;
    }

    double? salary;
    String? salaryType;
    final kMatch = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*k\s*(?:/|moi\s*)?(h|gio|ngay|ca|buoi|thang)?(?=\s|$|[,.;:])',
    ).firstMatch(folded);
    if (kMatch != null) {
      final numVal =
      double.tryParse((kMatch.group(1) ?? '').replaceAll(',', '.'));
      if (numVal != null && numVal > 0) {
        salary = numVal * 1000;
        final u = kMatch.group(2) ?? '';
        if (u == 'ngay') {
          salaryType = 'DAILY';
        } else if (u == 'ca' || u == 'buoi') {
          salaryType = 'SHIFT';
        } else if (u == 'thang') {
          salaryType = 'MONTHLY';
        } else {
          salaryType = 'HOURLY';
        }
      }
    } else {
      final trMatch = RegExp(
        r'(\d+(?:[.,]\d+)?)\s*(?:tr|trieu)(?=\s|$|[,.;:/])',
      ).firstMatch(folded);
      if (trMatch != null) {
        final numVal =
        double.tryParse((trMatch.group(1) ?? '').replaceAll(',', '.'));
        if (numVal != null && numVal > 0) {
          salary = numVal * 1000000;
          salaryType = 'MONTHLY';
        }
      } else {
        final vndMatch = RegExp(
          r'(\d{1,3}(?:[.,]\d{3})+|\d{5,9})\s*(?:d|vnd)\s*(?:/|moi\s*)?(h|gio|ngay|ca|buoi|thang)?(?=\s|$|[,.;:])',
        ).firstMatch(folded);
        if (vndMatch != null) {
          final digits = (vndMatch.group(1) ?? '')
              .replaceAll('.', '')
              .replaceAll(',', '');
          final numVal = double.tryParse(digits);
          if (numVal != null && numVal > 0) {
            salary = numVal;
            final u = vndMatch.group(2) ?? '';
            if (u == 'ngay') {
              salaryType = 'DAILY';
            } else if (u == 'ca' || u == 'buoi') {
              salaryType = 'SHIFT';
            } else if (u == 'thang') {
              salaryType = 'MONTHLY';
            } else if (u == 'h' || u == 'gio') {
              salaryType = 'HOURLY';
            } else {
              salaryType = numVal >= 1000000 ? 'MONTHLY' : 'DAILY';
            }
          }
        }
      }
    }

    String? shiftType;
    if (folded.contains('ca dem') || folded.contains('buoi dem')) {
      shiftType = 'NIGHT';
    } else if (folded.contains('ca toi') || folded.contains('buoi toi')) {
      shiftType = 'EVENING';
    } else if (folded.contains('ca chieu') || folded.contains('buoi chieu')) {
      shiftType = 'AFTERNOON';
    } else if (folded.contains('ca sang') || folded.contains('buoi sang')) {
      shiftType = 'MORNING';
    } else if (folded.contains('linh hoat')) {
      shiftType = 'FLEXIBLE';
    }

    TimeOfDay? startTime;
    TimeOfDay? endTime;
    final timeMatch = RegExp(
      r'(\d{1,2})\s*[h:]\s*(\d{2})?\s*(?:-|–|den|toi)\s*(\d{1,2})(?:\s*[h:]\s*(\d{2})?)?',
    ).firstMatch(folded);
    if (timeMatch != null) {
      final h1 = int.tryParse(timeMatch.group(1) ?? '');
      final m1 = int.tryParse(timeMatch.group(2) ?? '0') ?? 0;
      var h2 = int.tryParse(timeMatch.group(3) ?? '');
      final m2 = int.tryParse(timeMatch.group(4) ?? '0') ?? 0;
      if (h2 == 24) h2 = 0;
      if (h1 != null &&
          h2 != null &&
          h1 >= 0 &&
          h1 <= 23 &&
          h2 >= 0 &&
          h2 <= 23) {
        startTime = TimeOfDay(hour: h1, minute: m1.clamp(0, 59).toInt());
        endTime = TimeOfDay(hour: h2, minute: m2.clamp(0, 59).toInt());
        if (shiftType == null) {
          if (h1 >= 22 || h1 < 5 || h2 <= 6 || (h2 < h1 && h2 != 0)) {
            shiftType = 'NIGHT';
          } else if (h1 >= 5 && h1 < 12 && h2 <= 13 && h2 > h1) {
            shiftType = 'MORNING';
          } else if (h1 >= 12 && h1 < 17 && h2 <= 19 && h2 > h1) {
            shiftType = 'AFTERNOON';
          } else if (h1 >= 17 && h1 < 22) {
            shiftType = 'EVENING';
          } else {
            shiftType = 'FLEXIBLE';
          }
        }
      }
    }

    var workDays = <String>[];
    if (folded.contains('cuoi tuan')) {
      workDays = ['SATURDAY', 'SUNDAY'];
    } else if (folded.contains('hanh chinh') ||
        folded.contains('t2-t6') ||
        folded.contains('thu 2 den thu 6')) {
      workDays = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];
    } else if (folded.contains('t2-t7') || folded.contains('thu 2 den thu 7')) {
      workDays = [
        'MONDAY',
        'TUESDAY',
        'WEDNESDAY',
        'THURSDAY',
        'FRIDAY',
        'SATURDAY',
      ];
    } else if (folded.contains('ca tuan') ||
        folded.contains('hang ngay') ||
        folded.contains('moi ngay')) {
      workDays = _days.keys.toList();
    } else if (folded.contains('2 4 6') || folded.contains('2-4-6')) {
      workDays = ['MONDAY', 'WEDNESDAY', 'FRIDAY'];
    } else if (folded.contains('3 5 7') || folded.contains('3-5-7')) {
      workDays = ['TUESDAY', 'THURSDAY', 'SATURDAY'];
    } else if (folded.contains('chu nhat')) {
      workDays = ['SUNDAY'];
    }

    String? locationHint;
    final locMatch = RegExp(
      r'(?:^|\s)(?:tại|ở|khu\s+vực|kv)\s+([^,.;\n]+)',
      caseSensitive: false,
    ).firstMatch(prompt);
    if (locMatch != null) {
      var candidate = (locMatch.group(1) ?? '').trim();
      final candFolded = foldVietnamese(candidate);
      final tailMatch = RegExp(
        r'(?:^|\s)(?:luong|ca\s+|tu\s+\d+h|yeu\s+cau|uu\s+tien|khong\s+can)',
      ).firstMatch(candFolded);
      if (tailMatch != null && tailMatch.start > 0) {
        candidate = candidate.substring(0, tailMatch.start);
      }
      if (candidate.trim().isNotEmpty &&
          foldVietnamese(candidate.trim()) != 'nha') {
        locationHint = candidate.trim();
      }
    }

    return _ParsedFallback(
      headcount: headcount,
      salary: salary,
      salaryType: salaryType,
      shiftType: shiftType,
      startTime: startTime,
      endTime: endTime,
      workDays: workDays,
      locationHint: locationHint,
    );
  }

  static bool isLowQualityDescription(
      String desc, {
        required String prompt,
      }) {
    final trimmed = desc.trim();
    if (trimmed.length < 55) return true;

    final foldedDesc = foldVietnamese(trimmed);
    final foldedPrompt = foldVietnamese(prompt.trim());

    if (foldedPrompt.isNotEmpty && foldedDesc.contains(foldedPrompt)) {
      return true;
    }

    if (RegExp(r'^(tuyen|can|tim)\s+\d+').hasMatch(foldedDesc)) {
      return true;
    }

    final repeatsMeta = RegExp(
      r'(so\s+luong\s*:|muc\s+luong\s*:|dia\s+diem\s*:|thoi\s+gian\s+lam\s*:|\d+\s*k\s*/\s*(h|gio|ngay|ca|buoi)|\d{2,3}[.,]\d{3}\s*(d|vnd))',
    ).hasMatch(foldedDesc);
    if (repeatsMeta) return true;

    final promptTokens = foldedPrompt
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 2)
        .toSet();
    final descTokens = foldedDesc
        .split(RegExp(r'[^a-z0-9]+'))
        .where((t) => t.length >= 2)
        .toSet();
    if (promptTokens.isNotEmpty && descTokens.isNotEmpty) {
      final overlap = promptTokens.intersection(descTokens).length;
      if (overlap / promptTokens.length >= 0.7 && descTokens.length <= 24) {
        return true;
      }
    }

    return false;
  }

  static bool isLowQualityRequirements(
      String req, {
        required String prompt,
      }) {
    final trimmed = req.trim();
    if (trimmed.length < 20) return true;

    final foldedReq = foldVietnamese(trimmed);
    final foldedPrompt = foldVietnamese(prompt.trim());
    if (foldedPrompt.isNotEmpty && foldedReq.contains(foldedPrompt)) {
      return true;
    }

    return RegExp(
      r'(so\s+luong\s*:|muc\s+luong\s*:|\d+\s*k\s*/\s*(h|gio|ngay|ca|buoi))',
    ).hasMatch(foldedReq);
  }

  static String buildDescription(String cleanTitle) {
    final role = foldVietnamese(cleanTitle);

    if (role.contains('gia su') || role.contains('day kem')) {
      return '• Giảng dạy, ôn tập và hệ thống kiến thức theo chương trình học của học viên.\n'
          '• Hướng dẫn làm bài tập, giải đáp thắc mắc và rèn luyện phương pháp tự học hiệu quả.\n'
          '• Chuẩn bị giáo án, tài liệu luyện tập phù hợp với trình độ và mục tiêu từng buổi.\n'
          '• Theo dõi tiến bộ và trao đổi định kỳ với phụ huynh về tình hình học tập.';
    }

    if (role.contains('tro giang') || role.contains('giao vien')) {
      return '• Hỗ trợ giảng dạy, chuẩn bị học cụ, tài liệu và ổn định lớp học trước mỗi buổi.\n'
          '• Kèm sát học viên yếu, chấm bài tập và giải đáp câu hỏi phát sinh trong giờ học.\n'
          '• Điểm danh, ghi nhận tình hình chuyên cần và phản hồi tiến độ cho giáo viên chính.\n'
          '• Đảm bảo không khí học tập tích cực, thân thiện và hiệu quả.';
    }

    if (role.contains('nhap lieu') ||
        role.contains('go van ban') ||
        role.contains('danh may')) {
      return '• Nhập liệu, cập nhật và số hóa thông tin chứng từ, hóa đơn hoặc danh sách khách hàng lên hệ thống/Excel.\n'
          '• Kiểm tra, đối chiếu và chuẩn hóa dữ liệu nhằm hạn chế sai sót hoặc trùng lặp.\n'
          '• Sắp xếp, lưu trữ file dữ liệu khoa học và bảo mật thông tin nội bộ.\n'
          '• Hoàn thành định mức công việc đúng tiến độ và báo cáo kết quả cho quản lý.';
    }

    if (role.contains('boc xep') || role.contains('boc vac')) {
      return '• Bốc xếp, lên xuống hàng hóa từ xe tải/container vào kho và ngược lại.\n'
          '• Phân loại, sắp xếp các kiện hàng gọn gàng lên pallet hoặc vị trí quy định.\n'
          '• Phối hợp kiểm đếm số lượng thùng/kiện cùng thủ kho và tài xế giao nhận.\n'
          '• Tuân thủ hướng dẫn nâng hạ hàng hóa và quy định an toàn lao động tại kho.';
    }

    if (role.contains('ban hang') || role.contains('phu ban')) {
      return '• Đón tiếp, tư vấn sản phẩm và hỗ trợ khách hàng lựa chọn phù hợp tại cửa hàng.\n'
          '• Sắp xếp, trưng bày hàng hóa gọn gàng, kiểm tra hạn sử dụng và bổ sung kệ hàng.\n'
          '• Hỗ trợ đóng gói sản phẩm, kiểm kê cuối ca và bàn giao đầy đủ cho ca tiếp theo.\n'
          '• Giữ gìn khu vực quầy bán sạch sẽ, ngăn nắp theo tiêu chuẩn của cửa hàng.';
    }

    if (role.contains('pha che')) {
      return '• Chuẩn bị nguyên liệu, sơ chế topping và kiểm tra chất lượng trước giờ mở bán.\n'
          '• Pha chế các món đồ uống đúng công thức, định lượng và đảm bảo tốc độ ra món.\n'
          '• Vận hành, vệ sinh máy pha chế, dụng cụ quầy bar và bảo quản nguyên liệu đúng cách.\n'
          '• Kiểm kê tồn kho nguyên vật liệu cuối ca và bàn giao khu vực làm việc sạch sẽ.';
    }

    if (role.contains('phu kho') ||
        role.contains('kho') ||
        role.contains('dong goi') ||
        role.contains('soan hang')) {
      return '• Thực hiện phân loại, soạn đơn, đóng gói và sắp xếp hàng hóa vào đúng vị trí kệ kho.\n'
          '• Dán nhãn mã hàng và kiểm đếm số lượng hàng xuất/nhập theo phiếu.\n'
          '• Phối hợp với bộ phận giao nhận để bàn giao đơn hàng đúng tiến độ.\n'
          '• Đảm bảo khu vực kho luôn gọn gàng, tuân thủ quy định an toàn lao động.';
    }

    if (role.contains('thu ngan')) {
      return '• Tiếp nhận hóa đơn, quét mã sản phẩm và thực hiện thanh toán chính xác (tiền mặt, thẻ, chuyển khoản).\n'
          '• Thông báo các chương trình ưu đãi, tích điểm thành viên và hỗ trợ xuất hóa đơn cho khách.\n'
          '• Kiểm đếm quỹ tiền, đối chiếu doanh thu trên máy POS và lập báo cáo giao ca.\n'
          '• Phối hợp với các bộ phận liên quan để giải quyết nhanh thắc mắc của khách tại quầy.';
    }

    if (role.contains('phuc vu')) {
      return '• Đón tiếp khách, sắp xếp bàn ghế, gửi thực đơn và ghi nhận gọi món chính xác.\n'
          '• Bưng bê món ăn/đồ uống, hỗ trợ thêm dụng cụ và chăm sóc khách trong suốt bữa ăn.\n'
          '• Thu dọn, vệ sinh bàn sau khi khách rời đi và giữ không gian quán gọn gàng.\n'
          '• Phối hợp nhịp nhàng với quầy bếp/bar để phục vụ khách nhanh chóng và chu đáo.';
    }

    if (role.contains('giao hang') || role.contains('shipper')) {
      return '• Nhận hàng tại điểm tập kết, kiểm tra thông tin đơn và đảm bảo hàng nguyên vẹn.\n'
          '• Vận chuyển, giao hàng đúng địa chỉ và đúng khung giờ cam kết với khách.\n'
          '• Liên hệ khách hàng lịch sự, hỗ trợ thu hộ (COD) và đối soát tiền mặt cuối ngày.\n'
          '• Cập nhật trạng thái giao hàng kịp thời trên hệ thống hoặc báo ngay khi phát sinh sự cố.';
    }

    if (role.contains('tai xe') || role.contains('lai xe')) {
      return '• Điều khiển phương tiện đưa đón hoặc vận chuyển hàng hóa đúng lộ trình và thời gian.\n'
          '• Kiểm tra tình trạng kỹ thuật, vệ sinh xe và giấy tờ đầy đủ trước khi xuất bến.\n'
          '• Tuân thủ nghiêm ngặt luật giao thông đường bộ và bảo quản an toàn hàng hóa/hành khách.\n'
          '• Bàn giao chứng từ, hóa đơn và báo cáo hành trình sau mỗi chuyến.';
    }

    if (role.contains('phu bep') || role.contains('bep')) {
      return '• Sơ chế nguyên liệu, chuẩn bị gia vị và dụng cụ nấu nướng theo hướng dẫn của bếp chính.\n'
          '• Hỗ trợ ra món, trình bày món ăn đúng tiêu chuẩn và đảm bảo tiến độ giờ cao điểm.\n'
          '• Bảo quản thực phẩm đúng nhiệt độ, kiểm tra chất lượng và hạn dùng nguyên liệu.\n'
          '• Vệ sinh khu vực bếp, dụng cụ chế biến và giữ gìn an toàn vệ sinh thực phẩm.';
    }

    if (role.contains('rua chen') || role.contains('rua bat')) {
      return '• Thu gom, phân loại và rửa sạch chén đĩa, ly tách, xoong nồi đúng quy trình vệ sinh.\n'
          '• Úp khô, sắp xếp dụng cụ về đúng vị trí kệ phục vụ bếp và quầy bar.\n'
          '• Giữ khu vực bồn rửa sạch sẽ, thoát nước tốt và thu gom rác theo quy định.\n'
          '• Kiểm tra, báo quản lý khi cần bổ sung nước rửa chén hoặc dụng cụ vệ sinh.';
    }

    if (role.contains('tap vu') ||
        role.contains('ve sinh') ||
        role.contains('don dep') ||
        role.contains('buong phong') ||
        role.contains('giup viec')) {
      return '• Lau dọn sàn nhà, cửa kính, bàn ghế và các khu vực được phân công sạch sẽ, gọn gàng.\n'
          '• Thu gom rác thải, thay túi rác và bổ sung vật dụng vệ sinh cần thiết.\n'
          '• Giặt giũ/sắp xếp đồ dùng (nếu có) và đảm bảo không gian luôn thông thoáng.\n'
          '• Báo cáo quản lý khi phát hiện hư hỏng hoặc thiếu vật tư vệ sinh.';
    }

    if (role.contains('bao ve') || role.contains('giu xe')) {
      return '• Giám sát an ninh, kiểm soát người và phương tiện ra vào tại khu vực được phân công.\n'
          '• Sắp xếp xe gọn gàng, phát thẻ xe và hướng dẫn khách hàng khi cần hỗ trợ.\n'
          '• Tuần tra định kỳ, kiểm tra hệ thống điện, cửa khóa và an toàn phòng cháy chữa cháy.\n'
          '• Ghi chép sổ giao ca và xử lý hoặc báo cáo ngay các tình huống bất thường.';
    }

    if (role.contains('truc page') ||
        role.contains('chot don') ||
        role.contains('cskh') ||
        role.contains('cham soc khach hang')) {
      return '• Trả lời tin nhắn, bình luận, tư vấn thông tin sản phẩm/dịch vụ cho khách hàng nhanh chóng.\n'
          '• Ghi nhận nhu cầu, lên đơn hàng hoặc đặt lịch hẹn chính xác trên hệ thống.\n'
          '• Tiếp nhận phản hồi, khiếu nại và phối hợp các bộ phận để hỗ trợ xử lý kịp thời.\n'
          '• Tổng hợp báo cáo số lượng tương tác, đơn hàng hoặc vấn đề thường gặp cuối ca.';
    }

    if (role.contains('telesale') || role.contains('tu van')) {
      return '• Liên hệ khách hàng theo danh sách có sẵn để giới thiệu sản phẩm/dịch vụ và ưu đãi.\n'
          '• Giải đáp thắc mắc rõ ràng, lắng nghe nhu cầu và ghi nhận thông tin lên hệ thống CRM.\n'
          '• Theo dõi, chăm sóc khách hàng tiềm năng để chốt đơn hoặc đặt lịch hẹn tư vấn.\n'
          '• Đạt chỉ tiêu cuộc gọi và báo cáo tiến độ công việc hằng ngày cho quản lý.';
    }

    if (role.contains('le tan')) {
      return '• Đón tiếp, hướng dẫn khách hàng hoặc đối tác và kết nối đúng bộ phận phụ trách.\n'
          '• Tiếp nhận cuộc gọi, tin nhắn đặt lịch và giải đáp thông tin cơ bản một cách chuyên nghiệp.\n'
          '• Quản lý sổ sách tiếp nhận, thư từ, bưu phẩm và giữ khu vực sảnh gọn gàng.\n'
          '• Phối hợp với các phòng ban trong công tác hỗ trợ sự kiện và chăm sóc khách hàng.';
    }

    if (role.contains('content') || role.contains('viet bai')) {
      return '• Lên ý tưởng và viết nội dung bài đăng Facebook, TikTok, website hoặc kịch bản ngắn.\n'
          '• Phối hợp bộ phận thiết kế/quay dựng để hoàn thiện ấn phẩm truyền thông đúng định hướng.\n'
          '• Chỉnh sửa nội dung theo góp ý, kiểm tra chính tả và tối ưu thông điệp thu hút người đọc.\n'
          '• Theo dõi hiệu quả bài viết và cập nhật xu hướng nội dung mới.';
    }

    if (role.contains('thiet ke') || role.contains('do hoa')) {
      return '• Thiết kế banner, poster, ấn phẩm mạng xã hội và tài liệu truyền thông theo bộ nhận diện.\n'
          '• Tiếp nhận yêu cầu từ quản lý/marketing, lên bản nháp và chỉnh sửa theo phản hồi.\n'
          '• Xuất file đúng kích thước, chất lượng chuẩn cho cả bản online lẫn in ấn.\n'
          '• Quản lý kho file thiết kế gọn gàng và đảm bảo bàn giao đúng thời hạn.';
    }

    if (role.contains('video') || role.contains('dung phim')) {
      return '• Cắt ghép, chỉnh màu, thêm phụ đề, hiệu ứng và âm thanh cho video ngắn (Reels, TikTok, YouTube).\n'
          '• Phối hợp quay dựng theo kịch bản và đảm bảo nhịp dựng hấp dẫn, đúng tinh thần thương hiệu.\n'
          '• Chỉnh sửa theo phản hồi và xuất video đúng tỷ lệ khung hình, chất lượng yêu cầu.\n'
          '• Sắp xếp, sao lưu footage và file dự án khoa học.';
    }

    if (role.contains('phat to roi')) {
      return '• Phát tờ rơi, giới thiệu chương trình ưu đãi đến đúng nhóm khách hàng tại khu vực được giao.\n'
          '• Giữ thái độ lịch sự, tươi cười và hướng dẫn ngắn gọn khi khách quan tâm hỏi thêm.\n'
          '• Đảm bảo số lượng ấn phẩm được phát đầy đủ, không xả rác bừa bãi tại điểm phát.\n'
          '• Chụp ảnh báo cáo vị trí và bàn giao số lượng tồn cuối ca cho quản lý.';
    }

    if (role.contains('su kien') ||
        role.contains('pg') ||
        role.contains('pb') ||
        role.contains('hau can')) {
      return '• Hỗ trợ chuẩn bị, lắp đặt khu vực sự kiện, bàn check-in và vật phẩm truyền thông.\n'
          '• Đón tiếp, hướng dẫn khách mời, phát quà/tài liệu và hỗ trợ điều phối chương trình.\n'
          '• Phối hợp linh hoạt với ekip để xử lý nhanh các tình huống phát sinh tại hiện trường.\n'
          '• Thu dọn, kiểm kê thiết bị và bàn giao vật tư đầy đủ sau khi kết thúc sự kiện.';
    }

    if (role.contains('cong nhan') ||
        role.contains('lap rap') ||
        role.contains('tho may')) {
      return '• Thực hiện thao tác sản xuất, lắp ráp hoặc gia công theo đúng quy trình kỹ thuật của chuyền.\n'
          '• Kiểm tra chất lượng sản phẩm cơ bản trước khi chuyển sang công đoạn kế tiếp.\n'
          '• Giữ gìn máy móc, dụng cụ và vệ sinh khu vực thao tác gọn gàng.\n'
          '• Tuân thủ nội quy xưởng và các quy định an toàn lao động.';
    }

    if (role.contains('trong tre') || role.contains('bao mau')) {
      return '• Trông coi, đảm bảo an toàn và hỗ trợ các hoạt động vui chơi, học tập nhẹ nhàng cho bé.\n'
          '• Hỗ trợ cho bé ăn uống, vệ sinh cá nhân và nghỉ ngơi theo đúng khung giờ của gia đình.\n'
          '• Dọn dẹp gọn gàng đồ chơi, khu vực sinh hoạt và chú ý quan sát sức khỏe của bé.\n'
          '• Trao đổi kịp thời với phụ huynh về sinh hoạt của bé trong ca làm.';
    }

    if (role.contains('ky thuat') ||
        role.contains('tho dien') ||
        role.contains('bao tri') ||
        role.contains('sua chua') ||
        role.contains('sua xe')) {
      return '• Kiểm tra, chẩn đoán sự cố và thực hiện sửa chữa/bảo trì thiết bị đúng quy trình kỹ thuật.\n'
          '• Lắp đặt, thay thế linh kiện và chạy thử nghiệm đảm bảo hoạt động ổn định trước khi bàn giao.\n'
          '• Ghi nhận tình trạng hư hỏng, vật tư đã sử dụng và báo cáo tiến độ cho quản lý.\n'
          '• Tuân thủ nghiêm các quy tắc an toàn điện, an toàn lao động tại nơi làm việc.';
    }

    return '• Thực hiện đầy đủ các nhiệm vụ chuyên môn của vị trí $cleanTitle theo hướng dẫn của quản lý.\n'
        '• Phối hợp tốt với đồng nghiệp trong ca để hoàn thành công việc đúng tiến độ.\n'
        '• Tuân thủ nội quy, tác phong làm việc và quy trình vận hành tại nơi làm việc.\n'
        '• Kiểm tra, bàn giao công việc và khu vực phụ trách gọn gàng khi kết thúc ca.';
  }

  static String buildRequirements(String cleanTitle) {
    final role = foldVietnamese(cleanTitle);

    if (role.contains('gia su') ||
        role.contains('day kem') ||
        role.contains('tro giang') ||
        role.contains('giao vien')) {
      return '• Nắm vững kiến thức môn giảng dạy, truyền đạt dễ hiểu và kiên nhẫn với học viên.\n'
          '• Đúng giờ, có trách nhiệm và chuẩn bị bài chu đáo trước mỗi buổi dạy.\n'
          '• Ưu tiên sinh viên sư phạm, giáo viên hoặc ứng viên đã từng dạy kèm.';
    }

    if (role.contains('nhap lieu') ||
        role.contains('go van ban') ||
        role.contains('danh may')) {
      return '• Đánh máy nhanh, chính xác, sử dụng cơ bản tốt Word/Excel hoặc Google Sheets.\n'
          '• Cẩn thận, tỉ mỉ với số liệu và giữ bảo mật thông tin dữ liệu.\n'
          '• Có trách nhiệm, hoàn thành đúng tiến độ công việc được giao.';
    }

    if (role.contains('boc xep') || role.contains('boc vac')) {
      return '• Sức khỏe tốt, chịu khó, trung thực và có tinh thần phối hợp trong đội nhóm.\n'
          '• Cẩn thận khi nâng hạ, không làm móp méo hay hư hại hàng hóa.\n'
          '• Đúng giờ, tuân thủ quy định an toàn lao động tại kho.';
    }

    if (role.contains('pha che')) {
      return '• Nhanh nhẹn, sạch sẽ, tỉ mỉ và tuân thủ đúng công thức pha chế.\n'
          '• Ưu tiên ứng viên đã từng làm quán cà phê hoặc trà sữa (chưa có kinh nghiệm sẽ được hướng dẫn).\n'
          '• Thái độ vui vẻ, đúng giờ và có tinh thần trách nhiệm với ca làm đã nhận.';
    }

    if (role.contains('phu kho') ||
        role.contains('kho') ||
        role.contains('dong goi')) {
      return '• Sức khỏe tốt, chịu khó, cẩn thận trong việc kiểm đếm và sắp xếp hàng hóa.\n'
          '• Trung thực, đúng giờ và tuân thủ quy định an toàn trong kho.\n'
          '• Ưu tiên ứng viên có kinh nghiệm làm kho vận hoặc đóng gói đơn hàng.';
    }

    if (role.contains('thu ngan')) {
      return '• Trung thực, cẩn thận với số liệu và thao tác tốt với máy tính/máy POS.\n'
          '• Giao tiếp lịch sự, bình tĩnh khi xử lý tình huống đông khách.\n'
          '• Ưu tiên ứng viên có kinh nghiệm thu ngân hoặc bán hàng.';
    }

    if (role.contains('giao hang') || role.contains('shipper')) {
      return '• Có xe máy cá nhân, bằng lái hợp lệ và sử dụng thành thạo điện thoại thông minh.\n'
          '• Thông thạo đường khu vực làm việc, giao tiếp lịch sự và đúng hẹn.\n'
          '• Trung thực, có trách nhiệm trong quá trình bảo quản hàng hóa và thu hộ.';
    }

    if (role.contains('tai xe') || role.contains('lai xe')) {
      return '• Có giấy phép lái xe phù hợp còn hạn sử dụng và lái xe cẩn thận, an toàn.\n'
          '• Thông thạo đường sá, đúng giờ và không sử dụng rượu bia khi lái xe.\n'
          '• Trung thực, có trách nhiệm với phương tiện và hàng hóa vận chuyển.';
    }

    if (role.contains('truc page') ||
        role.contains('cskh') ||
        role.contains('telesale')) {
      return '• Giao tiếp lịch sự, kiên nhẫn, gõ phím nhanh và xử lý tình huống khéo léo.\n'
          '• Sử dụng thành thạo điện thoại/máy tính và các ứng dụng nhắn tin.\n'
          '• Chăm chỉ, có trách nhiệm và ưu tiên ứng viên từng tư vấn khách hàng.';
    }

    if (role.contains('thiet ke') || role.contains('video')) {
      return '• Sử dụng tốt phần mềm chuyên môn phù hợp (Canva, Photoshop, Illustrator, CapCut/Premiere...).\n'
          '• Có gu thẩm mỹ tốt, chủ động tiếp thu góp ý và đảm bảo đúng deadline.\n'
          '• Ưu tiên ứng viên có sản phẩm mẫu/portfolio đính kèm.';
    }

    if (role.contains('trong tre') || role.contains('bao mau')) {
      return '• Yêu trẻ, kiên nhẫn, dịu dàng và luôn đặt sự an toàn của bé lên hàng đầu.\n'
          '• Sạch sẽ, trung thực, đúng giờ và có lý lịch rõ ràng.\n'
          '• Ưu tiên ứng viên đã từng trông trẻ hoặc có kinh nghiệm làm bảo mẫu.';
    }

    return '• Trung thực, đúng giờ, năng động và có tinh thần trách nhiệm trong công việc.\n'
        '• Giao tiếp thân thiện, sẵn sàng học hỏi và phối hợp tốt với đội nhóm.\n'
        '• Không yêu cầu kinh nghiệm dày dạn, sẽ được hướng dẫn khi nhận việc.';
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
      return TimeOfDay(
        hour: h.clamp(0, 23).toInt(),
        minute: m.clamp(0, 59).toInt(),
      );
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
          .clamp(1, 999)
          .toInt(),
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
          .clamp(1, 999)
          .toInt(),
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

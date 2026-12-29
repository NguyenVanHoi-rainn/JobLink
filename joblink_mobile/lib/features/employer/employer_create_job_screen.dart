import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../services/employer_job_service.dart';
import 'employer_job_form_widgets.dart';
import 'job_draft_helper.dart';
import 'job_location_picker_screen.dart';

// Bảng màu & kiểu dáng thống nhất toàn màn hình
const Color _kPrimary = Color(0xFF2563EB);
const Color _kPrimarySoft = Color(0xFFEFF6FF);
const Color _kPrimaryBorder = Color(0xFFBFDBFE);
const Color _kNavy = Color(0xFF0F172A);
const Color _kTextSecondary = Color(0xFF64748B);
const Color _kBorder = Color(0xFFE2E8F0);
const Color _kDivider = Color(0xFFF1F5F9);
const Color _kBackground = Color(0xFFF8FAFC);
const Color _kFieldFill = Color(0xFFF8FAFC);
const Color _kSuccess = Color(0xFF16A34A);
const Color _kSuccessText = Color(0xFF15803D);
const Color _kSuccessSoft = Color(0xFFECFDF5);
const Color _kSuccessBorder = Color(0xFFA7F3D0);
const Color _kDanger = Color(0xFFDC2626);
const Color _kWarningSoft = Color(0xFFFFFBEB);
const Color _kWarningBorder = Color(0xFFFDE68A);
const Color _kWarningText = Color(0xFF92400E);

const Map<String, String> _days = {
  'MONDAY': 'T2',
  'TUESDAY': 'T3',
  'WEDNESDAY': 'T4',
  'THURSDAY': 'T5',
  'FRIDAY': 'T6',
  'SATURDAY': 'T7',
  'SUNDAY': 'CN',
};

InputDecoration _cleanInputDecoration({
  required String label,
  required IconData icon,
  String? hint,
  String? suffix,
  String? helper,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixText: suffix,
    helperText: helper,
    helperMaxLines: 2,
    helperStyle: const TextStyle(fontSize: 12, color: _kTextSecondary),
    labelStyle: const TextStyle(
      fontSize: 14,
      color: _kTextSecondary,
      fontWeight: FontWeight.w500,
    ),
    floatingLabelStyle: const TextStyle(
      fontSize: 13,
      color: _kPrimary,
      fontWeight: FontWeight.w600,
    ),
    hintStyle: const TextStyle(fontSize: 13.5, color: Color(0xFF94A3B8)),
    prefixIcon: Icon(icon, size: 19, color: _kTextSecondary),
    filled: true,
    fillColor: _kFieldFill,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kBorder),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kBorder),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kPrimary, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kDanger),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _kDanger, width: 1.5),
    ),
  );
}

class EmployerCreateJobScreen extends StatefulWidget {
  const EmployerCreateJobScreen({super.key, this.initialJob});

  final Map<String, dynamic>? initialJob;

  @override
  State<EmployerCreateJobScreen> createState() =>
      _EmployerCreateJobScreenState();
}

class _EmployerCreateJobScreenState extends State<EmployerCreateJobScreen> {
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

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _headcountController =
  TextEditingController(text: '1');
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _requirementsController = TextEditingController();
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

  // Chế độ lịch: false = 1 lịch cố định, true = nhiều ca riêng
  bool _useMultiShift = false;
  // Mặc định trọn gói để tránh hiểu nhầm thành các ca rời nhau
  String _shiftSelectionMode = 'FIXED_PACKAGE';
  int _minShiftsPerWeek = 1;

  bool _isInstantBook = false;
  bool _autoCloseWhenFull = true;
  bool _requireReconfirm = false;
  double? _maxRadiusKm;
  double? _minReliabilityScore;

  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 17, minute: 0);

  bool _cvRequired = false;
  DateTime? _deadline;

  bool _loadingMeta = true;
  bool _parsingAi = false;
  bool _submitting = false;
  String? _metaError;
  String _lastAiPrompt = '';
  String? _aiSummaryText;

  bool get _hasMainCoords =>
      _latitude != null &&
          _longitude != null &&
          !(_latitude == 0 && _longitude == 0);

  @override
  void initState() {
    super.initState();
    _loadMeta();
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
        if (selMode == 'FIXED_PACKAGE' || selMode == 'FLEXIBLE') {
          _shiftSelectionMode = selMode!;
        }
        final minShifts =
        int.tryParse(seed['minShiftsPerWeek']?.toString() ?? '');
        if (minShifts != null && minShifts >= 1) {
          _minShiftsPerWeek = minShifts;
        }

        final rawLat = (seed['latitude'] as num?)?.toDouble();
        final rawLng = (seed['longitude'] as num?)?.toDouble();
        if (rawLat != null && rawLng != null && !(rawLat == 0 && rawLng == 0)) {
          _latitude = rawLat;
          _longitude = rawLng;
        }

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
              final sid = item['skillId']?.toString() ?? sk?['id']?.toString();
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
        _useMultiShift = _shifts.isNotEmpty;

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
    } catch (_) {
      if (!mounted) return;
      setState(() => _metaError = 'Không thể tải danh mục và kỹ năng');
    } finally {
      if (mounted) setState(() => _loadingMeta = false);
    }
  }

  Future<void> _openAiSheet() async {
    if (_parsingAi) return;
    FocusScope.of(context).unfocus();

    final prompt = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AiQuickFillSheet(
        initialPrompt: _lastAiPrompt,
        samples: _quickSamples,
      ),
    );

    if (!mounted || prompt == null) return;
    if (prompt.trim().isEmpty) {
      setState(() {
        _lastAiPrompt = '';
        _aiSummaryText = null;
      });
      return;
    }

    _lastAiPrompt = prompt.trim();
    await _runAiQuickFill(_lastAiPrompt);
  }

  Future<void> _runAiQuickFill(String prompt) async {
    if (prompt.isEmpty || _parsingAi) return;

    FocusScope.of(context).unfocus();
    setState(() => _parsingAi = true);

    try {
      Map<String, dynamic> parsed = {};
      try {
        parsed = await _service.quickParseJob(prompt);
      } on DioException {
        parsed = {};
      }
      if (!mounted) return;

      final fallback = _JobAiSanitizer.extractFallback(prompt);

      final rawTitle = parsed['title']?.toString() ?? '';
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
      final validBackendSkillIds =
      (!backendMismatched && backendSkillIds is List)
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
        summaryParts.add('${_formatTime(finalStart)}–${_formatTime(finalEnd)}');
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
          if (_shifts.isEmpty) _useMultiShift = false;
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
        } else if (backendMismatched) {
          _selectedSkillIds.clear();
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

        _aiSummaryText =
        summaryParts.isNotEmpty ? summaryParts.join(' • ') : null;
      });

      _showMessage(
        'AI đã điền thông tin. Hãy kiểm tra lại địa điểm và lịch làm rồi đăng tin.',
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
    setState(() => _headcountController.text = next.toString());
  }

  Future<void> _pickMainLocation() async {
    FocusScope.of(context).unfocus();
    final result = await Navigator.push<JobLocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => JobLocationPickerScreen(
          initialLatitude: _hasMainCoords ? _latitude : null,
          initialLongitude: _hasMainCoords ? _longitude : null,
        ),
      ),
    );
    if (!mounted || result == null) return;
    final valid = !(result.latitude == 0 && result.longitude == 0);
    setState(() {
      _latitude = valid ? result.latitude : null;
      _longitude = valid ? result.longitude : null;
    });
  }

  Future<void> _pickStartTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (!mounted || selected == null) return;
    setState(() => _startTime = selected);
  }

  Future<void> _pickEndTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (!mounted || selected == null) return;
    setState(() => _endTime = selected);
  }

  Future<void> _openShiftEditor({_ShiftDraft? existing, int? index}) async {
    FocusScope.of(context).unfocus();
    final saved = await showModalBottomSheet<_ShiftDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ShiftEditorSheet(
        existing: existing,
        nextIndex: _shifts.length + 1,
        defaultStartTime: _startTime,
        defaultEndTime: _endTime,
        defaultWorkDays: _selectedWorkDays.isNotEmpty
            ? _orderedWorkDays()
            : const [
          'MONDAY',
          'TUESDAY',
          'WEDNESDAY',
          'THURSDAY',
          'FRIDAY',
        ],
      ),
    );

    if (!mounted || saved == null) return;
    setState(() {
      if (index != null) {
        _shifts[index] = saved;
      } else {
        _shifts.add(saved);
      }
      if (_minShiftsPerWeek > _shifts.length) {
        _minShiftsPerWeek = _shifts.length;
      }
      _useMultiShift = true;
    });
  }

  Future<void> _openBranchEditor({_BranchDraft? existing, int? index}) async {
    FocusScope.of(context).unfocus();
    final saved = await showModalBottomSheet<_BranchDraft>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _BranchEditorSheet(
        existing: existing,
        nextIndex: _branches.length + 1,
        mainAddress: _locationController.text.trim(),
        mainLatitude: _hasMainCoords ? _latitude : null,
        mainLongitude: _hasMainCoords ? _longitude : null,
      ),
    );

    if (!mounted || saved == null) return;
    setState(() {
      if (index != null) {
        _branches[index] = saved;
      } else {
        _branches.add(saved);
      }
    });
  }

  Future<void> _openInstantBookSheet() async {
    FocusScope.of(context).unfocus();
    final config = await showModalBottomSheet<_InstantBookConfig>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _InstantBookSettingsSheet(
        initial: _InstantBookConfig(
          isInstantBook: _isInstantBook,
          maxRadiusKm: _maxRadiusKm,
          minReliabilityScore: _minReliabilityScore,
          autoCloseWhenFull: _autoCloseWhenFull,
          requireReconfirm: _requireReconfirm,
        ),
        hasMainPin: _hasMainCoords,
      ),
    );

    if (!mounted || config == null) return;
    setState(() {
      _isInstantBook = config.isInstantBook;
      _maxRadiusKm = config.maxRadiusKm;
      _minReliabilityScore = config.minReliabilityScore;
      _autoCloseWhenFull = config.autoCloseWhenFull;
      _requireReconfirm = config.requireReconfirm;
    });
  }

  Future<void> _openApplicationRulesSheet() async {
    FocusScope.of(context).unfocus();
    final config = await showModalBottomSheet<_ApplicationRulesConfig>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ApplicationRulesSheet(
        initialCvRequired: _cvRequired,
        initialDeadline: _deadline,
      ),
    );

    if (!mounted || config == null) return;
    setState(() {
      _cvRequired = config.cvRequired;
      _deadline = config.deadline;
    });
  }

  Future<void> _openSkillsSheet() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _SkillsPickerSheet(
        skills: _skills,
        initialSelectedIds: _selectedSkillIds,
      ),
    );

    if (!mounted || picked == null) return;
    setState(() {
      _selectedSkillIds
        ..clear()
        ..addAll(picked);
    });
  }

  Future<void> _suggestDraftText() async {
    final category = _categories
        .where((item) => item['id']?.toString() == _categoryId)
        .map((item) => item['name']?.toString() ?? '')
        .firstOrNull;

    final activeShifts = _useMultiShift ? _shifts : const <_ShiftDraft>[];
    final previewDays = activeShifts.isNotEmpty
        ? _days.keys
        .where((d) => activeShifts.any((s) => s.workDays.contains(d)))
        .map((d) => _days[d] ?? d)
        .toList()
        : _orderedWorkDays().map((day) => _days[day] ?? day).toList();
    final previewStart =
    activeShifts.isNotEmpty ? activeShifts.first.startTime : _startTime;
    final previewEnd =
    activeShifts.isNotEmpty ? activeShifts.first.endTime : _endTime;

    final suggestion = JobDraftHelper.compose(
      title: _titleController.text,
      category: category ?? '',
      location: _locationController.text,
      salary: _salaryController.text,
      salaryType: _salaryType,
      shiftType: _shiftType,
      startTime: _formatTime(previewStart),
      endTime: _formatTime(previewEnd),
      workDays: previewDays,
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
      _showMessage('Vui lòng chọn danh mục công việc');
      return;
    }

    final effectiveShifts = _useMultiShift ? _shifts : const <_ShiftDraft>[];

    if (_useMultiShift && effectiveShifts.isEmpty) {
      _showMessage(
        'Vui lòng thêm ít nhất 1 khung ca hoặc chuyển về "1 lịch cố định"',
      );
      return;
    }

    if (!_useMultiShift && _selectedWorkDays.isEmpty) {
      _showMessage('Vui lòng chọn ít nhất một ngày làm việc');
      return;
    }

    final effectiveStart = effectiveShifts.isNotEmpty
        ? effectiveShifts.first.startTime
        : _startTime;
    final effectiveEnd =
    effectiveShifts.isNotEmpty ? effectiveShifts.first.endTime : _endTime;

    if (effectiveStart.hour == effectiveEnd.hour &&
        effectiveStart.minute == effectiveEnd.minute) {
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
    final effectiveWorkDays = effectiveShifts.isNotEmpty
        ? _days.keys
        .where((d) => effectiveShifts.any((s) => s.workDays.contains(d)))
        .toList()
        : _orderedWorkDays();

    if (effectiveWorkDays.isEmpty) {
      _showMessage('Vui lòng chọn ít nhất một ngày làm việc');
      return;
    }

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
        latitude: _hasMainCoords ? _latitude : null,
        longitude: _hasMainCoords ? _longitude : null,
        shiftType: _shiftType,
        startTime: _formatTime(effectiveStart),
        endTime: _formatTime(effectiveEnd),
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
        effectiveShifts.isNotEmpty ? _shiftSelectionMode : null,
        minShiftsPerWeek:
        effectiveShifts.isNotEmpty && _shiftSelectionMode == 'FLEXIBLE'
            ? _minShiftsPerWeek.clamp(1, effectiveShifts.length).toInt()
            : null,
        shifts: effectiveShifts.isNotEmpty
            ? effectiveShifts.map((s) => s.toJson()).toList()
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                title: const Text('Đã lưu bản nháp'),
                content: Text(
                  'Tin đã được tạo nhưng chưa thể đăng.\n\n'
                      '${_dioMessage(e) ?? 'Hãy kiểm tra trạng thái xác minh Employer.'}',
                ),
                actions: [
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _kPrimary),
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
      backgroundColor: _kBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: _kBorder),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Đăng tin tuyển dụng',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _kNavy,
              ),
            ),
            if (isDuplicating)
              const Text(
                'Nhân bản từ tin có sẵn',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _kTextSecondary,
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
          ? _buildBottomBar()
          : null,
    );
  }

  Widget _buildBottomBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: _kBorder)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 1,
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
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
                  child: const Text(
                    'Lưu nháp',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: FilledButton(
                  onPressed: _submitting
                      ? null
                      : () => _submit(publishAfterCreate: true),
                  style: FilledButton.styleFrom(
                    backgroundColor: _kPrimary,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                      : const Text(
                    'Đăng tin ngay',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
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
            border: Border.all(color: _kBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 40,
                color: _kDanger,
              ),
              const SizedBox(height: 12),
              Text(
                _metaError!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: _kNavy,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _loadMeta,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _buildAiCompactBar(),
          const SizedBox(height: 10),
          _buildKycHintLine(),
          const SizedBox(height: 16),
          _buildJobInfoCard(),
          const SizedBox(height: 16),
          _buildSalaryAndLocationCard(),
          const SizedBox(height: 16),
          _buildScheduleCard(),
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Cài đặt thêm',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _kTextSecondary,
              ),
            ),
          ),
          _buildExtraSettingsCard(),
        ],
      ),
    );
  }

  Widget _buildAiCompactBar() {
    final hasResult = _aiSummaryText != null && _aiSummaryText!.isNotEmpty;
    return Material(
      color: hasResult ? _kSuccessSoft : _kPrimarySoft,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: _parsingAi ? null : _openAiSheet,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasResult ? _kSuccessBorder : _kPrimaryBorder,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _parsingAi
                    ? const Padding(
                  padding: EdgeInsets.all(8),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _kPrimary,
                  ),
                )
                    : Icon(
                  hasResult
                      ? Icons.check_circle_rounded
                      : Icons.auto_awesome_rounded,
                  size: 19,
                  color: hasResult ? _kSuccess : _kPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _parsingAi
                          ? 'AI đang phân tích...'
                          : (hasResult
                          ? 'AI đã tự điền biểu mẫu'
                          : 'Điền nhanh bằng AI'),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: hasResult ? _kSuccessText : _kPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      hasResult
                          ? _aiSummaryText!
                          : 'Nhập 1 câu ngắn để tự tách lương, ca và mô tả',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: hasResult
                            ? const Color(0xFF166534)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: hasResult ? _kSuccessText : _kPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKycHintLine() {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 15, color: _kTextSecondary),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Chưa xác minh KYC được đăng tối đa 1 tin công khai.',
              style: TextStyle(fontSize: 12, color: _kTextSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormCard({
    required String title,
    Widget? trailing,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _kNavy,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }

  Widget _buildJobInfoCard() {
    return _buildFormCard(
      title: 'Thông tin công việc',
      children: [
        TextFormField(
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 15, color: _kNavy),
          decoration: _cleanInputDecoration(
            label: 'Tên công việc *',
            icon: Icons.work_outline_rounded,
            hint: 'VD: Pha chế, Gia sư, Bán hàng...',
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Vui lòng nhập tên công việc';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        _buildHeadcountRow(),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          key: ValueKey('cat_$_categoryId'),
          initialValue: _categoryId,
          isExpanded: true,
          style: const TextStyle(fontSize: 15, color: _kNavy),
          decoration: _cleanInputDecoration(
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
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 14.5, color: _kNavy, height: 1.45),
          decoration: _cleanInputDecoration(
            label: 'Mô tả công việc *',
            icon: Icons.description_outlined,
            helper: 'Nêu nhiệm vụ chính, không cần lặp lại lương hay giờ làm.',
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Vui lòng nhập mô tả công việc';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _requirementsController,
          minLines: 2,
          maxLines: 6,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 14.5, color: _kNavy, height: 1.45),
          decoration: _cleanInputDecoration(
            label: 'Yêu cầu ứng tuyển (tùy chọn)',
            icon: Icons.checklist_rounded,
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _suggestDraftText,
            style: TextButton.styleFrom(
              foregroundColor: _kPrimary,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            icon: const Icon(Icons.edit_note_rounded, size: 18),
            label: const Text(
              'Gợi ý mô tả & yêu cầu',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeadcountRow() {
    final current = int.tryParse(_headcountController.text.trim()) ?? 1;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextFormField(
            controller: _headcountController,
            keyboardType: TextInputType.number,
            style: const TextStyle(fontSize: 15, color: _kNavy),
            onChanged: (_) => setState(() {}),
            decoration: _cleanInputDecoration(
              label: 'Số lượng cần tuyển *',
              icon: Icons.people_outline_rounded,
              suffix: 'người',
            ),
            validator: (value) {
              final n = int.tryParse((value ?? '').trim());
              if (n == null || n < 1) {
                return 'Tối thiểu 1 người';
              }
              return null;
            },
          ),
        ),
        const SizedBox(width: 8),
        Container(
          height: 50,
          decoration: BoxDecoration(
            color: _kFieldFill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _StepperIcon(
                icon: Icons.remove_rounded,
                onTap: current > 1 ? () => _stepHeadcount(-1) : null,
              ),
              Container(width: 1, height: 24, color: _kBorder),
              _StepperIcon(
                icon: Icons.add_rounded,
                onTap: current < 999 ? () => _stepHeadcount(1) : null,
                accent: true,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSalaryAndLocationCard() {
    return _buildFormCard(
      title: 'Lương & địa điểm',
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
                style: const TextStyle(fontSize: 15, color: _kNavy),
                decoration: _cleanInputDecoration(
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
                    return 'Không hợp lệ';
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
                style: const TextStyle(fontSize: 15, color: _kNavy),
                decoration: _cleanInputDecoration(
                  label: 'Đơn vị *',
                  icon: Icons.price_change_outlined,
                ),
                items: const [
                  DropdownMenuItem(value: 'HOURLY', child: Text('Giờ')),
                  DropdownMenuItem(value: 'DAILY', child: Text('Ngày')),
                  DropdownMenuItem(value: 'SHIFT', child: Text('Ca')),
                  DropdownMenuItem(value: 'MONTHLY', child: Text('Tháng')),
                  DropdownMenuItem(value: 'FIXED', child: Text('Trọn gói')),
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
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 15, color: _kNavy),
          decoration: _cleanInputDecoration(
            label: 'Địa chỉ làm việc chính *',
            icon: Icons.location_on_outlined,
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Vui lòng nhập địa chỉ làm việc';
            }
            return null;
          },
        ),
        const SizedBox(height: 10),
        _buildPinLocationTile(
          hasCoords: _hasMainCoords,
          latitude: _latitude,
          longitude: _longitude,
          emptyLabel: 'Ghim vị trí trên bản đồ (GPS)',
          onTap: _pickMainLocation,
          onClear: () => setState(() {
            _latitude = null;
            _longitude = null;
          }),
        ),
      ],
    );
  }

  Widget _buildPinLocationTile({
    required bool hasCoords,
    required double? latitude,
    required double? longitude,
    required String emptyLabel,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    return Material(
      color: hasCoords ? _kSuccessSoft : _kFieldFill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 44,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasCoords ? _kSuccessBorder : _kBorder,
            ),
          ),
          child: Row(
            children: [
              Icon(
                hasCoords ? Icons.check_circle_rounded : Icons.map_outlined,
                size: 18,
                color: hasCoords ? _kSuccess : _kPrimary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasCoords
                      ? 'Đã ghim (${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)})'
                      : emptyLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: hasCoords ? _kSuccessText : _kPrimary,
                  ),
                ),
              ),
              if (hasCoords)
                IconButton(
                  tooltip: 'Bỏ ghim',
                  onPressed: onClear,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: _kSuccessText,
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: _kTextSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScheduleCard() {
    return _buildFormCard(
      title: 'Lịch làm việc',
      children: [
        // Thanh chuyển 2 chế độ lịch rõ ràng
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: _kDivider,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _SegmentOption(
                label: '1 lịch cố định',
                selected: !_useMultiShift,
                onTap: () => setState(() => _useMultiShift = false),
              ),
              _SegmentOption(
                label: _shifts.isEmpty
                    ? 'Nhiều ca riêng'
                    : 'Nhiều ca (${_shifts.length})',
                selected: _useMultiShift,
                onTap: () => setState(() => _useMultiShift = true),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (!_useMultiShift) _buildSingleScheduleBody() else _buildMultiShiftBody(),
      ],
    );
  }

  Widget _buildSingleScheduleBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('shift_$_shiftType'),
          initialValue: _shiftType,
          isExpanded: true,
          style: const TextStyle(fontSize: 15, color: _kNavy),
          decoration: _cleanInputDecoration(
            label: 'Khung buổi *',
            icon: Icons.schedule_outlined,
          ),
          items: const [
            DropdownMenuItem(value: 'MORNING', child: Text('Ca sáng')),
            DropdownMenuItem(value: 'AFTERNOON', child: Text('Ca chiều')),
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
              child: _TimeBox(
                title: 'Bắt đầu',
                time: _startTime,
                onTap: _pickStartTime,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _TimeBox(
                title: 'Kết thúc',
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
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kNavy,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < _days.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: _DayToggleChip(
                  label: _days.values.elementAt(i),
                  selected: _selectedWorkDays.contains(_days.keys.elementAt(i)),
                  onTap: () {
                    final key = _days.keys.elementAt(i);
                    setState(() {
                      if (_selectedWorkDays.contains(key)) {
                        _selectedWorkDays.remove(key);
                      } else {
                        _selectedWorkDays.add(key);
                      }
                    });
                  },
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'Mỗi ứng viên được nhận sẽ làm tất cả các ngày đã chọn theo cùng khung giờ.',
          style: TextStyle(fontSize: 12, color: _kTextSecondary, height: 1.35),
        ),
      ],
    );
  }

  Widget _buildMultiShiftBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Cách nhận ca',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: _kNavy,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _ModeChoiceCard(
                title: 'Trọn gói',
                subtitle: '1 người làm hết các ca',
                selected: _shiftSelectionMode == 'FIXED_PACKAGE',
                onTap: () =>
                    setState(() => _shiftSelectionMode = 'FIXED_PACKAGE'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ModeChoiceCard(
                title: 'Chọn ca lẻ',
                subtitle: 'Ứng viên tự chọn ca',
                selected: _shiftSelectionMode == 'FLEXIBLE',
                onTap: () => setState(() => _shiftSelectionMode = 'FLEXIBLE'),
              ),
            ),
          ],
        ),
        if (_shiftSelectionMode == 'FLEXIBLE' && _shifts.length > 1) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: _kFieldFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kBorder),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Số ca tối thiểu ứng viên phải chọn',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: _kNavy,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _minShiftsPerWeek > 1
                      ? () => setState(() => _minShiftsPerWeek--)
                      : null,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  color: _kPrimary,
                ),
                Text(
                  '$_minShiftsPerWeek',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _kNavy,
                  ),
                ),
                IconButton(
                  onPressed: _minShiftsPerWeek < _shifts.length
                      ? () => setState(() => _minShiftsPerWeek++)
                      : null,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  color: _kPrimary,
                ),
              ],
            ),
          ),
        ],
        if (_shifts.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: _kFieldFill,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kBorder),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _shifts.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: _kBorder),
                  _buildShiftTile(_shifts[i], i),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton.icon(
            onPressed: () => _openShiftEditor(),
            icon: const Icon(Icons.add_rounded, size: 19),
            label: const Text(
              'Thêm khung ca',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _kPrimary,
              backgroundColor: _kPrimarySoft,
              side: const BorderSide(color: _kPrimaryBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShiftTile(_ShiftDraft shift, int index) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${shift.label} • ${shift.headcount} người',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _kNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatTime(shift.startTime)}–${_formatTime(shift.endTime)} (${shift.daySummary})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _kTextSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sửa ca',
            visualDensity: VisualDensity.compact,
            onPressed: () => _openShiftEditor(existing: shift, index: index),
            icon: const Icon(Icons.edit_outlined, size: 18, color: _kPrimary),
          ),
          IconButton(
            tooltip: 'Xóa ca',
            visualDensity: VisualDensity.compact,
            onPressed: () {
              setState(() {
                _shifts.removeAt(index);
                if (_shifts.isNotEmpty && _minShiftsPerWeek > _shifts.length) {
                  _minShiftsPerWeek = _shifts.length;
                }
              });
            },
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: _kDanger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtraSettingsCard() {
    final approvalValue = _isInstantBook
        ? 'Tự động${_maxRadiusKm != null ? ' • ${_maxRadiusKm!.toStringAsFixed(0)} km' : ''}'
        : (_maxRadiusKm != null
        ? 'Duyệt tay • ${_maxRadiusKm!.toStringAsFixed(0)} km'
        : 'Duyệt tay');

    final rulesParts = <String>[
      if (_cvRequired) 'Cần CV',
      if (_deadline != null) _formatDate(_deadline!),
    ];
    final rulesValue = rulesParts.isEmpty ? 'Mặc định' : rulesParts.join(' • ');

    final skillsValue = _selectedSkillIds.isEmpty
        ? 'Chưa chọn'
        : '${_selectedSkillIds.length} kỹ năng';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        children: [
          _SettingsRow(
            icon: Icons.bolt_rounded,
            title: 'Duyệt hồ sơ & lọc khoảng cách',
            value: approvalValue,
            valueActive: _isInstantBook || _maxRadiusKm != null,
            onTap: _openInstantBookSheet,
          ),
          const Divider(height: 1, indent: 54, color: _kDivider),
          _SettingsRow(
            icon: Icons.store_mall_directory_outlined,
            title: 'Cơ sở / Chi nhánh',
            value: _branches.isEmpty
                ? 'Thêm'
                : '${_branches.length} chi nhánh',
            valueActive: _branches.isNotEmpty,
            onTap: () => _openBranchEditor(),
          ),
          if (_branches.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Container(
                decoration: BoxDecoration(
                  color: _kFieldFill,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kBorder),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _branches.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: _kBorder),
                      _buildBranchTile(_branches[i], i),
                    ],
                  ],
                ),
              ),
            ),
          const Divider(height: 1, indent: 54, color: _kDivider),
          _SettingsRow(
            icon: Icons.rule_folder_outlined,
            title: 'Hồ sơ CV & hạn nộp',
            value: rulesValue,
            valueActive: rulesParts.isNotEmpty,
            onTap: _openApplicationRulesSheet,
          ),
          const Divider(height: 1, indent: 54, color: _kDivider),
          _SettingsRow(
            icon: Icons.workspace_premium_outlined,
            title: 'Kỹ năng ưu tiên',
            value: skillsValue,
            valueActive: _selectedSkillIds.isNotEmpty,
            onTap: _openSkillsSheet,
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildBranchTile(_BranchDraft branch, int index) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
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
                    fontWeight: FontWeight.w600,
                    color: _kNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  branch.address,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _kTextSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Sửa chi nhánh',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                _openBranchEditor(existing: branch, index: index),
            icon: const Icon(Icons.edit_outlined, size: 18, color: _kPrimary),
          ),
          IconButton(
            tooltip: 'Xóa chi nhánh',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(() => _branches.removeAt(index)),
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: _kDanger,
            ),
          ),
        ],
      ),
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

// =============================================================================
// Các widget giao diện nhỏ gọn, tái sử dụng
// =============================================================================

class _StepperIcon extends StatelessWidget {
  const _StepperIcon({
    required this.icon,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null
        ? const Color(0xFFCBD5E1)
        : (accent ? _kPrimary : const Color(0xFF334155));
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 42,
        height: 50,
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }
}

class _SegmentOption extends StatelessWidget {
  const _SegmentOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: selected
                ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ]
                : null,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? _kNavy : _kTextSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _DayToggleChip extends StatelessWidget {
  const _DayToggleChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _kPrimary : _kFieldFill,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: selected ? _kPrimary : _kBorder),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeChoiceCard extends StatelessWidget {
  const _ModeChoiceCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? _kPrimarySoft : _kFieldFill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? _kPrimary : _kBorder,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? _kPrimary : _kNavy,
                      ),
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 17,
                    color: selected ? _kPrimary : const Color(0xFF94A3B8),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: _kTextSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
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
      color: _kFieldFill,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        color: _kTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      text,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _kNavy,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.access_time_rounded,
                size: 18,
                color: _kPrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.valueActive,
    required this.onTap,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final String value;
  final bool valueActive;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: isLast
          ? const BorderRadius.vertical(bottom: Radius.circular(16))
          : BorderRadius.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: isLast
            ? const BorderRadius.vertical(bottom: Radius.circular(16))
            : BorderRadius.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 20, color: _kTextSecondary),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: _kNavy,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: valueActive ? FontWeight.w600 : FontWeight.w400,
                  color: valueActive ? _kPrimary : _kTextSecondary,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 19,
                color: Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// Bottom sheets (StatefulWidget riêng để quản lý controller đúng vòng đời)
// =============================================================================

class _AiQuickFillSheet extends StatefulWidget {
  const _AiQuickFillSheet({
    required this.initialPrompt,
    required this.samples,
  });

  final String initialPrompt;
  final List<_AiSamplePrompt> samples;

  @override
  State<_AiQuickFillSheet> createState() => _AiQuickFillSheetState();
}

class _AiQuickFillSheetState extends State<_AiQuickFillSheet> {
  late final TextEditingController _promptCtrl;
  String? _selectedSample;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _promptCtrl = TextEditingController(text: widget.initialPrompt);
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _promptCtrl.text.trim();
    if (text.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập mô tả ngắn hoặc chọn mẫu.');
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: _kPrimary, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'Điền nhanh bằng AI',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _kNavy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              const Text(
                'Nhập 1 câu ngắn, AI tự tách vị trí, số lượng, lương, ca làm và viết mô tả.',
                style: TextStyle(fontSize: 13, color: _kTextSecondary),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _promptCtrl,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 14.5, color: _kNavy),
                onChanged: (_) {
                  setState(() {
                    _selectedSample = null;
                    _errorText = null;
                  });
                },
                decoration: InputDecoration(
                  hintText:
                  'VD: Tuyển 1 gia sư ca tối 18h-20h lương 150k/buổi tại Quận 3',
                  hintStyle: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF94A3B8),
                  ),
                  filled: true,
                  fillColor: _kFieldFill,
                  contentPadding: const EdgeInsets.all(14),
                  suffixIcon: _promptCtrl.text.isNotEmpty
                      ? IconButton(
                    tooltip: 'Xóa',
                    onPressed: () {
                      _promptCtrl.clear();
                      setState(() {
                        _selectedSample = null;
                        _errorText = null;
                      });
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                  ),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _kDanger,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              const Text(
                'Mẫu nhanh',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _kTextSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: widget.samples.map((sample) {
                  final active = _selectedSample == sample.label;
                  return ChoiceChip(
                    selected: active,
                    showCheckmark: false,
                    avatar: Icon(
                      sample.icon,
                      size: 16,
                      color: active ? _kPrimary : _kTextSecondary,
                    ),
                    label: Text(
                      sample.label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: active ? _kPrimary : const Color(0xFF334155),
                      ),
                    ),
                    selectedColor: _kPrimarySoft,
                    backgroundColor: _kFieldFill,
                    side: BorderSide(color: active ? _kPrimary : _kBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (_) {
                      setState(() {
                        _promptCtrl.text = sample.prompt;
                        _selectedSample = sample.label;
                        _errorText = null;
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: _kPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.bolt_rounded, size: 19),
                  label: const Text(
                    'AI tự điền biểu mẫu',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShiftEditorSheet extends StatefulWidget {
  const _ShiftEditorSheet({
    this.existing,
    required this.nextIndex,
    required this.defaultStartTime,
    required this.defaultEndTime,
    required this.defaultWorkDays,
  });

  final _ShiftDraft? existing;
  final int nextIndex;
  final TimeOfDay defaultStartTime;
  final TimeOfDay defaultEndTime;
  final List<String> defaultWorkDays;

  @override
  State<_ShiftEditorSheet> createState() => _ShiftEditorSheetState();
}

class _ShiftEditorSheetState extends State<_ShiftEditorSheet> {
  late final TextEditingController _labelCtrl;
  late final TextEditingController _hcCtrl;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late final Set<String> _selectedDays;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _labelCtrl = TextEditingController(
      text: existing?.label ?? 'Ca ${widget.nextIndex}',
    );
    _hcCtrl = TextEditingController(
      text: (existing?.headcount ?? 1).toString(),
    );
    _start = existing?.startTime ?? widget.defaultStartTime;
    _end = existing?.endTime ?? widget.defaultEndTime;
    _selectedDays = {...(existing?.workDays ?? widget.defaultWorkDays)};
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _hcCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final picked = await showTimePicker(context: context, initialTime: _start);
    if (!mounted || picked == null) return;
    setState(() {
      _start = picked;
      _errorText = null;
    });
  }

  Future<void> _pickEnd() async {
    final picked = await showTimePicker(context: context, initialTime: _end);
    if (!mounted || picked == null) return;
    setState(() {
      _end = picked;
      _errorText = null;
    });
  }

  void _save() {
    final name = _labelCtrl.text.trim();
    final hc = int.tryParse(_hcCtrl.text.trim()) ?? 0;

    if (name.isEmpty) {
      setState(() => _errorText = 'Vui lòng nhập tên ca làm việc.');
      return;
    }
    if (hc < 1) {
      setState(() => _errorText = 'Chỉ tiêu ca tối thiểu là 1 người.');
      return;
    }
    if (_start.hour == _end.hour && _start.minute == _end.minute) {
      setState(() => _errorText = 'Giờ bắt đầu và kết thúc không được trùng.');
      return;
    }
    if (_selectedDays.isEmpty) {
      setState(() => _errorText = 'Vui lòng chọn ít nhất 1 ngày áp dụng.');
      return;
    }

    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      _ShiftDraft(
        label: name,
        startTime: _start,
        endTime: _end,
        workDays: _days.keys.where(_selectedDays.contains).toList(),
        headcount: hc,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null
                    ? 'Thêm khung ca làm việc'
                    : 'Sửa khung ca làm việc',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _kNavy,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _labelCtrl,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 15, color: _kNavy),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: _cleanInputDecoration(
                  label: 'Tên ca (VD: Ca sáng T7) *',
                  icon: Icons.label_outline_rounded,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _hcCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 15, color: _kNavy),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: _cleanInputDecoration(
                  label: 'Chỉ tiêu ca này *',
                  icon: Icons.groups_outlined,
                  suffix: 'người',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _TimeBox(
                      title: 'Bắt đầu',
                      time: _start,
                      onTap: _pickStart,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TimeBox(
                      title: 'Kết thúc',
                      time: _end,
                      onTap: _pickEnd,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Text(
                'Ngày áp dụng',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kNavy,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (var i = 0; i < _days.length; i++) ...[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(
                      child: _DayToggleChip(
                        label: _days.values.elementAt(i),
                        selected:
                        _selectedDays.contains(_days.keys.elementAt(i)),
                        onTap: () {
                          final key = _days.keys.elementAt(i);
                          setState(() {
                            if (_selectedDays.contains(key)) {
                              if (_selectedDays.length > 1) {
                                _selectedDays.remove(key);
                              }
                            } else {
                              _selectedDays.add(key);
                            }
                            _errorText = null;
                          });
                        },
                      ),
                    ),
                  ],
                ],
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _kDanger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _save,
                  child: Text(
                    widget.existing == null ? 'Thêm khung ca' : 'Lưu thay đổi',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BranchEditorSheet extends StatefulWidget {
  const _BranchEditorSheet({
    this.existing,
    required this.nextIndex,
    required this.mainAddress,
    this.mainLatitude,
    this.mainLongitude,
  });

  final _BranchDraft? existing;
  final int nextIndex;
  final String mainAddress;
  final double? mainLatitude;
  final double? mainLongitude;

  @override
  State<_BranchEditorSheet> createState() => _BranchEditorSheetState();
}

class _BranchEditorSheetState extends State<_BranchEditorSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _hcCtrl;

  double? _lat;
  double? _lng;
  String? _errorText;

  bool get _hasCoords =>
      _lat != null && _lng != null && !(_lat == 0 && _lng == 0);

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _nameCtrl = TextEditingController(
      text: existing?.branchName ?? 'Cơ sở ${widget.nextIndex}',
    );
    // Thêm mới luôn để trống địa chỉ và tọa độ
    _addrCtrl = TextEditingController(text: existing?.address ?? '');
    _hcCtrl = TextEditingController(
      text: (existing?.headcount ?? 1).toString(),
    );
    _lat = existing?.hasCoordinates == true ? existing!.latitude : null;
    _lng = existing?.hasCoordinates == true ? existing!.longitude : null;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addrCtrl.dispose();
    _hcCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLocation() async {
    FocusScope.of(context).unfocus();
    final picked = await Navigator.push<JobLocationResult>(
      context,
      MaterialPageRoute(
        builder: (_) => JobLocationPickerScreen(
          initialLatitude: _hasCoords ? _lat : null,
          initialLongitude: _hasCoords ? _lng : null,
        ),
      ),
    );
    if (!mounted || picked == null) return;
    final valid = !(picked.latitude == 0 && picked.longitude == 0);
    setState(() {
      _lat = valid ? picked.latitude : null;
      _lng = valid ? picked.longitude : null;
    });
  }

  void _save() {
    final bName = _nameCtrl.text.trim();
    final addr = _addrCtrl.text.trim();
    final hc = int.tryParse(_hcCtrl.text.trim()) ?? 0;

    if (bName.isEmpty || addr.isEmpty) {
      setState(() {
        _errorText = 'Vui lòng nhập đầy đủ tên chi nhánh và địa chỉ chi tiết.';
      });
      return;
    }
    if (hc < 1) {
      setState(() => _errorText = 'Chỉ tiêu cơ sở tối thiểu là 1 người.');
      return;
    }

    FocusScope.of(context).unfocus();
    Navigator.pop(
      context,
      _BranchDraft(
        branchName: bName,
        address: addr,
        latitude: _hasCoords ? _lat : null,
        longitude: _hasCoords ? _lng : null,
        headcount: hc,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null
                    ? 'Thêm chi nhánh / cơ sở'
                    : 'Sửa chi nhánh / cơ sở',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _kNavy,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 15, color: _kNavy),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: _cleanInputDecoration(
                  label: 'Tên chi nhánh (VD: CN Quận 1) *',
                  icon: Icons.storefront_rounded,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _addrCtrl,
                textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(fontSize: 15, color: _kNavy),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: _cleanInputDecoration(
                  label: 'Địa chỉ chi tiết *',
                  icon: Icons.location_on_outlined,
                  hint: 'Nhập địa chỉ riêng của chi nhánh',
                ),
              ),
              if (widget.mainAddress.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: _kPrimary,
                    ),
                    onPressed: () {
                      setState(() {
                        _addrCtrl.text = widget.mainAddress;
                        _lat = widget.mainLatitude;
                        _lng = widget.mainLongitude;
                        _errorText = null;
                      });
                    },
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: const Text(
                      'Dùng địa chỉ chính',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              TextField(
                controller: _hcCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 15, color: _kNavy),
                onChanged: (_) {
                  if (_errorText != null) setState(() => _errorText = null);
                },
                decoration: _cleanInputDecoration(
                  label: 'Chỉ tiêu cơ sở này *',
                  icon: Icons.groups_outlined,
                  suffix: 'người',
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: _hasCoords ? _kSuccessSoft : _kFieldFill,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _pickLocation,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.only(left: 12, right: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _hasCoords ? _kSuccessBorder : _kBorder,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _hasCoords
                              ? Icons.check_circle_rounded
                              : Icons.map_outlined,
                          size: 18,
                          color: _hasCoords ? _kSuccess : _kPrimary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _hasCoords
                                ? 'Đã ghim (${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)})'
                                : 'Ghim tọa độ chi nhánh (tùy chọn)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _hasCoords ? _kSuccessText : _kPrimary,
                            ),
                          ),
                        ),
                        if (_hasCoords)
                          IconButton(
                            tooltip: 'Bỏ ghim',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() {
                              _lat = null;
                              _lng = null;
                            }),
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: _kSuccessText,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: _kDanger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _save,
                  child: Text(
                    widget.existing == null ? 'Thêm chi nhánh' : 'Lưu thay đổi',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstantBookConfig {
  const _InstantBookConfig({
    required this.isInstantBook,
    required this.maxRadiusKm,
    required this.minReliabilityScore,
    required this.autoCloseWhenFull,
    required this.requireReconfirm,
  });

  final bool isInstantBook;
  final double? maxRadiusKm;
  final double? minReliabilityScore;
  final bool autoCloseWhenFull;
  final bool requireReconfirm;
}

class _InstantBookSettingsSheet extends StatefulWidget {
  const _InstantBookSettingsSheet({
    required this.initial,
    required this.hasMainPin,
  });

  final _InstantBookConfig initial;
  final bool hasMainPin;

  @override
  State<_InstantBookSettingsSheet> createState() =>
      _InstantBookSettingsSheetState();
}

class _InstantBookSettingsSheetState extends State<_InstantBookSettingsSheet> {
  static const List<double?> _radiusOptions = [null, 2, 5, 10, 15, 25];
  static const List<double?> _reliabilityOptions = [null, 70, 80, 90];

  late bool _isInstantBook;
  late double? _maxRadiusKm;
  late double? _minReliabilityScore;
  late bool _autoCloseWhenFull;
  late bool _requireReconfirm;

  @override
  void initState() {
    super.initState();
    _isInstantBook = widget.initial.isInstantBook;
    _maxRadiusKm = widget.initial.maxRadiusKm;
    _minReliabilityScore = widget.initial.minReliabilityScore;
    _autoCloseWhenFull = widget.initial.autoCloseWhenFull;
    _requireReconfirm = widget.initial.requireReconfirm;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Duyệt hồ sơ & lọc khoảng cách',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: _kNavy,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Tùy chọn này dùng để lọc ứng viên trước khi nhận việc, không phải chấm công GPS.',
                style: TextStyle(fontSize: 12.5, color: _kTextSecondary),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Tự động nhận người (Instant Book)',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: _kNavy,
                  ),
                ),
                subtitle: const Text(
                  'Tắt nếu muốn tự duyệt hồ sơ. Bật nếu cần tuyển gấp, đủ điều kiện là vào làm ngay.',
                  style: TextStyle(fontSize: 12.5, color: _kTextSecondary),
                ),
                value: _isInstantBook,
                activeThumbColor: _kSuccess,
                onChanged: (value) {
                  setState(() {
                    _isInstantBook = value;
                    if (value && _maxRadiusKm == null) {
                      _maxRadiusKm = 10;
                    }
                  });
                },
              ),
              const Divider(height: 16, color: _kDivider),
              const Text(
                'Giới hạn khoảng cách ứng viên',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kNavy,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _radiusOptions.map((radius) {
                  final selected = _maxRadiusKm == radius;
                  final label = radius == null
                      ? 'Không giới hạn'
                      : '${radius.toStringAsFixed(0)} km';
                  return ChoiceChip(
                    label: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: selected ? _kPrimary : const Color(0xFF475569),
                      ),
                    ),
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: _kPrimarySoft,
                    backgroundColor: _kFieldFill,
                    side: BorderSide(color: selected ? _kPrimary : _kBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    onSelected: (_) => setState(() => _maxRadiusKm = radius),
                  );
                }).toList(),
              ),
              if (_maxRadiusKm != null && !widget.hasMainPin) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _kWarningSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kWarningBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 18,
                        color: _kWarningText,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hãy ghim vị trí bản đồ ở mục Địa điểm chính để lọc khoảng cách chính xác.',
                          style: TextStyle(fontSize: 12, color: _kWarningText),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_isInstantBook) ...[
                const SizedBox(height: 14),
                const Text(
                  'Điểm uy tín tối thiểu',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _kNavy,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _reliabilityOptions.map((score) {
                    final selected = _minReliabilityScore == score;
                    final label = score == null
                        ? 'Mặc định'
                        : 'Từ ${score.toStringAsFixed(0)}đ';
                    return ChoiceChip(
                      label: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: selected ? _kPrimary : const Color(0xFF475569),
                        ),
                      ),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: _kPrimarySoft,
                      backgroundColor: _kFieldFill,
                      side: BorderSide(color: selected ? _kPrimary : _kBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      onSelected: (_) =>
                          setState(() => _minReliabilityScore = score),
                    );
                  }).toList(),
                ),
              ],
              const Divider(height: 20, color: _kDivider),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Tự động đóng tin khi đủ người',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: _kNavy,
                  ),
                ),
                subtitle: const Text(
                  'Người nộp sau chuyển vào danh sách dự bị.',
                  style: TextStyle(fontSize: 12.5, color: _kTextSecondary),
                ),
                value: _autoCloseWhenFull,
                activeThumbColor: _kPrimary,
                onChanged: (value) =>
                    setState(() => _autoCloseWhenFull = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Nhắc xác nhận lại trước ca làm',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: _kNavy,
                  ),
                ),
                subtitle: const Text(
                  'Hạn chế ứng viên hủy kèo sát giờ.',
                  style: TextStyle(fontSize: 12.5, color: _kTextSecondary),
                ),
                value: _requireReconfirm,
                activeThumbColor: _kPrimary,
                onChanged: (value) => setState(() => _requireReconfirm = value),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _kPrimary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: () {
                    Navigator.pop(
                      context,
                      _InstantBookConfig(
                        isInstantBook: _isInstantBook,
                        maxRadiusKm: _maxRadiusKm,
                        minReliabilityScore: _minReliabilityScore,
                        autoCloseWhenFull: _autoCloseWhenFull,
                        requireReconfirm: _requireReconfirm,
                      ),
                    );
                  },
                  child: const Text(
                    'Áp dụng',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ApplicationRulesConfig {
  const _ApplicationRulesConfig({
    required this.cvRequired,
    required this.deadline,
  });

  final bool cvRequired;
  final DateTime? deadline;
}

class _ApplicationRulesSheet extends StatefulWidget {
  const _ApplicationRulesSheet({
    required this.initialCvRequired,
    required this.initialDeadline,
  });

  final bool initialCvRequired;
  final DateTime? initialDeadline;

  @override
  State<_ApplicationRulesSheet> createState() => _ApplicationRulesSheetState();
}

class _ApplicationRulesSheetState extends State<_ApplicationRulesSheet> {
  late bool _cvRequired;
  DateTime? _deadline;

  @override
  void initState() {
    super.initState();
    _cvRequired = widget.initialCvRequired;
    _deadline = widget.initialDeadline;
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
    if (!mounted || selected == null) return;
    setState(() {
      _deadline =
          DateTime(selected.year, selected.month, selected.day, 23, 59, 59);
    });
  }

  @override
  Widget build(BuildContext context) {
    final deadlineText = _deadline == null
        ? 'Không giới hạn'
        : '${_deadline!.day.toString().padLeft(2, '0')}/${_deadline!.month.toString().padLeft(2, '0')}/${_deadline!.year}';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hồ sơ CV & hạn nộp',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: _kNavy,
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Bắt buộc đính kèm CV',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: _kNavy,
                ),
              ),
              subtitle: const Text(
                'Ứng viên phải chọn CV khi nộp hồ sơ.',
                style: TextStyle(fontSize: 12.5, color: _kTextSecondary),
              ),
              value: _cvRequired,
              activeThumbColor: _kPrimary,
              onChanged: (value) => setState(() => _cvRequired = value),
            ),
            const Divider(height: 12, color: _kDivider),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined, color: _kTextSecondary),
              title: const Text(
                'Hạn ứng tuyển',
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w500,
                  color: _kNavy,
                ),
              ),
              subtitle: Text(
                deadlineText,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                  _deadline != null ? FontWeight.w600 : FontWeight.w400,
                  color: _deadline != null ? _kPrimary : _kTextSecondary,
                ),
              ),
              trailing: _deadline != null
                  ? IconButton(
                tooltip: 'Bỏ hạn',
                onPressed: () => setState(() => _deadline = null),
                icon: const Icon(Icons.close_rounded, color: _kDanger),
              )
                  : const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF94A3B8),
              ),
              onTap: _pickDeadline,
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _kPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(
                  context,
                  _ApplicationRulesConfig(
                    cvRequired: _cvRequired,
                    deadline: _deadline,
                  ),
                ),
                child: const Text(
                  'Áp dụng',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkillsPickerSheet extends StatefulWidget {
  const _SkillsPickerSheet({
    required this.skills,
    required this.initialSelectedIds,
  });

  final List<Map<String, dynamic>> skills;
  final Set<String> initialSelectedIds;

  @override
  State<_SkillsPickerSheet> createState() => _SkillsPickerSheetState();
}

class _SkillsPickerSheetState extends State<_SkillsPickerSheet> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  late final Set<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    _selectedIds = {...widget.initialSelectedIds};
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final query = _JobAiSanitizer.foldVietnamese(_searchCtrl.text.trim());
    final filtered = query.isEmpty
        ? widget.skills
        : widget.skills.where((item) {
      final name = _JobAiSanitizer.foldVietnamese(
        item['name']?.toString() ?? '',
      );
      return name.contains(query);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Kỹ năng ưu tiên',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _kNavy,
                    ),
                  ),
                ),
                if (_selectedIds.isNotEmpty)
                  TextButton(
                    onPressed: () => setState(() => _selectedIds.clear()),
                    style: TextButton.styleFrom(
                      foregroundColor: _kDanger,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Bỏ chọn hết'),
                  ),
              ],
            ),
            if (widget.skills.length > 8) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _searchCtrl,
                style: const TextStyle(fontSize: 14, color: _kNavy),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Tìm kỹ năng...',
                  hintStyle: const TextStyle(
                    fontSize: 13.5,
                    color: Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 19,
                    color: _kTextSecondary,
                  ),
                  suffixIcon: _searchCtrl.text.isNotEmpty
                      ? IconButton(
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  )
                      : null,
                  isDense: true,
                  filled: true,
                  fillColor: _kFieldFill,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 11,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kBorder),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: _kPrimary, width: 1.5),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 80, maxHeight: 300),
              child: widget.skills.isEmpty
                  ? const Center(
                child: Text(
                  'Chưa có danh sách kỹ năng.',
                  style: TextStyle(fontSize: 13, color: _kTextSecondary),
                ),
              )
                  : filtered.isEmpty
                  ? const Center(
                child: Text(
                  'Không tìm thấy kỹ năng phù hợp.',
                  style: TextStyle(
                    fontSize: 13,
                    color: _kTextSecondary,
                  ),
                ),
              )
                  : Scrollbar(
                controller: _scrollCtrl,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scrollCtrl,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: filtered.map((item) {
                      final id = item['id']?.toString();
                      final name =
                          item['name']?.toString() ?? 'Kỹ năng';
                      final selected =
                          id != null && _selectedIds.contains(id);

                      return FilterChip(
                        selected: selected,
                        selectedColor: _kPrimarySoft,
                        backgroundColor: _kFieldFill,
                        checkmarkColor: _kPrimary,
                        side: BorderSide(
                          color: selected ? _kPrimary : _kBorder,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        label: Text(
                          name,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? _kPrimary
                                : const Color(0xFF334155),
                          ),
                        ),
                        onSelected: id == null
                            ? null
                            : (value) {
                          setState(() {
                            if (value) {
                              _selectedIds.add(id);
                            } else {
                              _selectedIds.remove(id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _kPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => Navigator.pop(context, _selectedIds),
                child: Text(
                  _selectedIds.isEmpty
                      ? 'Xong'
                      : 'Xong (đã chọn ${_selectedIds.length})',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// Models & Bộ phân tích AI cục bộ
// =============================================================================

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
    this.latitude,
    this.longitude,
    required this.headcount,
  });

  final String branchName;
  final String address;
  final double? latitude;
  final double? longitude;
  final int headcount;

  bool get hasCoordinates =>
      latitude != null &&
          longitude != null &&
          !(latitude == 0 && longitude == 0);

  Map<String, dynamic> toJson() => {
    'branchName': branchName,
    'address': address,
    if (hasCoordinates) 'latitude': latitude,
    if (hasCoordinates) 'longitude': longitude,
    'headcount': headcount,
  };

  static _BranchDraft? fromMap(Map<String, dynamic> map) {
    final name = map['branchName']?.toString().trim() ?? '';
    final addr = map['address']?.toString().trim() ?? '';
    if (name.isEmpty) return null;

    final rawLat = (map['latitude'] as num?)?.toDouble();
    final rawLng = (map['longitude'] as num?)?.toDouble();
    final hasCoords =
        rawLat != null && rawLng != null && !(rawLat == 0 && rawLng == 0);

    return _BranchDraft(
      branchName: name,
      address: addr,
      latitude: hasCoords ? rawLat : null,
      longitude: hasCoords ? rawLng : null,
      headcount: (int.tryParse(map['headcount']?.toString() ?? '') ?? 1)
          .clamp(1, 999)
          .toInt(),
    );
  }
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
    final roleClause = _extractRoleClause(prompt);

    final fromPromptClause = _matchCanonicalRole(roleClause);
    if (fromPromptClause != null) return fromPromptClause;

    final cleanedPrompt = _stripNoise(roleClause);
    if (cleanedPrompt.isNotEmpty &&
        !_isGenericNoise(cleanedPrompt) &&
        cleanedPrompt.split(' ').length <= 5) {
      return _capitalize(cleanedPrompt);
    }

    final fromFullPrompt = _matchCanonicalRole(prompt);
    if (fromFullPrompt != null) return fromFullPrompt;

    if (cleanedPrompt.isNotEmpty && !_isGenericNoise(cleanedPrompt)) {
      return _capitalize(cleanedPrompt.split(' ').take(4).join(' '));
    }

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

    final punctMatch = RegExp(r'[,;|\n]').firstMatch(result);
    if (punctMatch != null && punctMatch.start >= 3) {
      result = result.substring(0, punctMatch.start);
    }

    return result.trim();
  }

  static String _stripNoise(String text) {
    var result = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (result.isEmpty) return '';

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
      RegExp(
        r'^\d{1,3}\s*(?:bạn|người|suất|ứng\s+viên)?\s*',
        caseSensitive: false,
      ),
      '',
    );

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
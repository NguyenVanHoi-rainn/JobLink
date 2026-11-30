import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../models/worker_profile.dart';
import '../../services/cv_assistant_service.dart';

const Map<String, String> _dayLabels = {
  'MONDAY': 'T2',
  'TUESDAY': 'T3',
  'WEDNESDAY': 'T4',
  'THURSDAY': 'T5',
  'FRIDAY': 'T6',
  'SATURDAY': 'T7',
  'SUNDAY': 'CN',
};

// ============================================================================
// 1. TRÌNH TẠO CV TỰ ĐỘNG TỪ HỒ SƠ WORKER (CV BUILDER)
// ============================================================================

class CvBuilderSheet extends StatefulWidget {
  const CvBuilderSheet({
    super.key,
    required this.profile,
    required this.onGenerated,
  });

  final WorkerProfile profile;
  final Future<void> Function() onGenerated;

  @override
  State<CvBuilderSheet> createState() => _CvBuilderSheetState();
}

class _CvBuilderSheetState extends State<CvBuilderSheet> {
  final CvAssistantService _cvService = CvAssistantService();

  late final TextEditingController _targetRoleController;
  late final TextEditingController _objectiveController;
  late final TextEditingController _experienceController;

  String _selectedTemplate = 'MODERN_BLUE';
  bool _generating = false;

  @override
  void initState() {
    super.initState();
    final firstCategory = widget.profile.categories.isNotEmpty
        ? widget.profile.categories.first.name
        : 'Nhân viên bán thời gian / Theo ca';

    _targetRoleController = TextEditingController(text: firstCategory);
    _objectiveController = TextEditingController(
      text: widget.profile.bio?.trim().isNotEmpty == true
          ? widget.profile.bio!.trim()
          : 'Nhiệt tình, đúng giờ, ham học hỏi và có tinh thần trách nhiệm cao. Mong muốn tìm công việc phù hợp với lịch rảnh để gắn bó lâu dài.',
    );
    _experienceController = TextEditingController(
      text:
      '• Thành thạo các kỹ năng cơ bản, phối hợp tốt với đồng nghiệp.\n• Sẵn sàng nhận ca linh hoạt và tuân thủ nội quy nơi làm việc.',
    );
  }

  @override
  void dispose() {
    _targetRoleController.dispose();
    _objectiveController.dispose();
    _experienceController.dispose();
    super.dispose();
  }

  Color get _accentColor {
    switch (_selectedTemplate) {
      case 'DYNAMIC_ORANGE':
        return const Color(0xFFEA580C);
      case 'MINIMAL_SLATE':
        return const Color(0xFF0F172A);
      default:
        return const Color(0xFF2563EB);
    }
  }

  Future<void> _submitGenerate() async {
    if (_generating) return;
    final role = _targetRoleController.text.trim();
    if (role.isEmpty) {
      _showSnack('Vui lòng nhập vị trí ứng tuyển mong muốn.');
      return;
    }

    setState(() => _generating = true);
    try {
      await _cvService.generateCvFromProfile(
        profile: widget.profile,
        templateId: _selectedTemplate,
        targetRole: role,
        objective: _objectiveController.text,
        experienceNote: _experienceController.text,
        skills: widget.profile.skills.map((s) => s.name).toList(),
      );

      await widget.onGenerated();
      if (!mounted) return;
      Navigator.pop(context);
      _showSnack('Đã tạo và lưu CV PDF tự động vào hồ sơ!');
    } on DioException catch (e) {
      if (!mounted) return;
      final raw = e.response?.data is Map ? e.response?.data['message'] : null;
      final msg = raw is List
          ? raw.join('\n')
          : (raw?.toString() ?? 'Không thể tạo CV tự động. Vui lòng thử lại.');
      _showSnack(msg, error: true);
    } catch (_) {
      if (!mounted) return;
      _showSnack('Không thể tạo CV tự động. Vui lòng thử lại.', error: true);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  void _showSnack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? Colors.red.shade700 : null,
          content: Text(text),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final displayName = (profile.fullName?.trim().isNotEmpty == true)
        ? profile.fullName!.trim()
        : 'Ứng viên JobLink';
    final skills = profile.skills.map((s) => s.name).toList();
    final scheduleSummary = profile.availabilities.isEmpty
        ? 'Linh hoạt theo sắp xếp'
        : profile.availabilities
        .map(
          (a) =>
      '${_dayLabels[a.dayOfWeek] ?? a.dayOfWeek} (${a.startTime}-${a.endTime})',
    )
        .join(', ');

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      minChildSize: 0.65,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF8FAFC),
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
                child: Row(
                  children: [
                    Icon(Icons.auto_fix_high_rounded, color: _accentColor),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Tạo CV tự động từ hồ sơ',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  children: [
                    const Text(
                      '1. Chọn phong cách mẫu CV',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _TemplateChip(
                          label: 'Hiện đại (Xanh)',
                          color: const Color(0xFF2563EB),
                          selected: _selectedTemplate == 'MODERN_BLUE',
                          onTap: () => setState(
                                () => _selectedTemplate = 'MODERN_BLUE',
                          ),
                        ),
                        _TemplateChip(
                          label: 'Năng động (Cam)',
                          color: const Color(0xFFEA580C),
                          selected: _selectedTemplate == 'DYNAMIC_ORANGE',
                          onTap: () => setState(
                                () => _selectedTemplate = 'DYNAMIC_ORANGE',
                          ),
                        ),
                        _TemplateChip(
                          label: 'Tối giản (Đen)',
                          color: const Color(0xFF0F172A),
                          selected: _selectedTemplate == 'MINIMAL_SLATE',
                          onTap: () => setState(
                                () => _selectedTemplate = 'MINIMAL_SLATE',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _targetRoleController,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Vị trí ứng tuyển *',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _objectiveController,
                      maxLines: 3,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Mục tiêu nghề nghiệp',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _experienceController,
                      maxLines: 3,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Kinh nghiệm & Điểm nổi bật',
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      '2. Bản xem trước CV PDF',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _accentColor.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: _accentColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  displayName.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _accentColor,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  _targetRoleController.text.trim().isEmpty
                                      ? 'Vị trí ứng tuyển'
                                      : _targetRoleController.text.trim(),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Email: ${profile.email}'
                                      '${(profile.phone?.isNotEmpty == true) ? ' • SĐT: ${profile.phone}' : ''}'
                                      '${(profile.searchArea?.isNotEmpty == true) ? '\nKhu vực: ${profile.searchArea}' : ''}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.grey.shade700,
                                    height: 1.35,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          _PreviewSection(
                            title: 'MỤC TIÊU NGHỀ NGHIỆP',
                            accentColor: _accentColor,
                            content: _objectiveController.text.trim(),
                          ),
                          const SizedBox(height: 10),
                          _PreviewSection(
                            title: 'KINH NGHIỆM & THẾ MẠNH',
                            accentColor: _accentColor,
                            content: _experienceController.text.trim(),
                          ),
                          const SizedBox(height: 10),
                          _PreviewSection(
                            title: 'KỸ NĂNG',
                            accentColor: _accentColor,
                            content: skills.isEmpty
                                ? 'Chưa cập nhật kỹ năng trong hồ sơ'
                                : skills.join(' • '),
                          ),
                          const SizedBox(height: 10),
                          _PreviewSection(
                            title: 'THỜI GIAN CÓ THỂ LÀM VIỆC',
                            accentColor: _accentColor,
                            content: scheduleSummary,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed: _generating ? null : _submitGenerate,
                      style: FilledButton.styleFrom(
                        backgroundColor: _accentColor,
                      ),
                      icon: _generating
                          ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Icon(Icons.picture_as_pdf_rounded),
                      label: Text(
                        _generating
                            ? 'Đang tạo file CV PDF...'
                            : 'Xuất & Lưu CV PDF vào hồ sơ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TemplateChip extends StatelessWidget {
  const _TemplateChip({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: color.withValues(alpha: 0.14),
      labelStyle: TextStyle(
        color: selected ? color : Colors.black87,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class _PreviewSection extends StatelessWidget {
  const _PreviewSection({
    required this.title,
    required this.accentColor,
    required this.content,
  });

  final String title;
  final Color accentColor;
  final String content;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: accentColor,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          content.isEmpty ? '—' : content,
          style: const TextStyle(fontSize: 12.5, height: 1.4),
        ),
      ],
    );
  }
}

// ============================================================================
// 2. AI PHÂN TÍCH & GỢI Ý CHỈNH SỬA CV
// ============================================================================

class CvAiAnalyzerSheet extends StatefulWidget {
  const CvAiAnalyzerSheet({
    super.key,
    required this.cv,
    required this.profile,
    required this.allSkills,
    required this.onApplySkills,
  });

  final WorkerCv cv;
  final WorkerProfile profile;
  final List<WorkerOption> allSkills;
  final Future<void> Function(List<String> skillNames) onApplySkills;

  @override
  State<CvAiAnalyzerSheet> createState() => _CvAiAnalyzerSheetState();
}

class _CvAiAnalyzerSheetState extends State<CvAiAnalyzerSheet> {
  final CvAssistantService _cvService = CvAssistantService();
  final Set<String> _selectedNewSkills = {};

  CvAnalysisResult? _result;
  bool _loading = true;
  bool _applyingSkills = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _runAnalysis();
  }

  Future<void> _runAnalysis() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _cvService.analyzeCv(
        cv: widget.cv,
        profile: widget.profile,
        allSkills: widget.allSkills,
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _selectedNewSkills
          ..clear()
          ..addAll(res.detectedSkills);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Không thể phân tích CV lúc này.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _syncSelectedSkills() async {
    if (_selectedNewSkills.isEmpty || _applyingSkills) return;
    setState(() => _applyingSkills = true);
    try {
      await widget.onApplySkills(_selectedNewSkills.toList());
      if (!mounted) return;
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _applyingSkills = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: _loading
            ? const Padding(
          padding: EdgeInsets.symmetric(vertical: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Color(0xFF7C3AED)),
              SizedBox(height: 14),
              Text(
                'AI đang đọc và đánh giá CV của bạn...',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        )
            : _error != null
            ? Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _runAnalysis,
              child: const Text('Thử lại'),
            ),
          ],
        )
            : _buildResultBody(_result!),
      ),
    );
  }

  Widget _buildResultBody(CvAnalysisResult res) {
    final scoreColor = res.score >= 80
        ? const Color(0xFF16A34A)
        : res.score >= 60
        ? const Color(0xFF7C3AED)
        : const Color(0xFFEA580C);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                color: Color(0xFF7C3AED),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI Đánh giá: ${widget.cv.fileName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scoreColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: scoreColor,
                  child: Text(
                    '${res.score}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    res.summary,
                    style: const TextStyle(fontSize: 13, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          if (res.strengths.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Điểm mạnh',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 6),
            ...res.strengths.map(
                  (item) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      size: 16,
                      color: Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(item, style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (res.improvements.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Gợi ý cải thiện',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 6),
            ...res.improvements.map(
                  (item) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.tips_and_updates_outlined,
                      size: 16,
                      color: Color(0xFFEA580C),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(item, style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (res.detectedSkills.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Kỹ năng AI gợi ý đồng bộ vào hồ sơ',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: res.detectedSkills.map((skillName) {
                final selected = _selectedNewSkills.contains(skillName);
                return FilterChip(
                  label: Text(skillName),
                  selected: selected,
                  onSelected: (val) {
                    setState(() {
                      if (val) {
                        _selectedNewSkills.add(skillName);
                      } else {
                        _selectedNewSkills.remove(skillName);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _selectedNewSkills.isEmpty || _applyingSkills
                    ? null
                    : _syncSelectedSkills,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF7C3AED),
                ),
                icon: const Icon(Icons.sync_rounded),
                label: Text(
                  _applyingSkills
                      ? 'Đang đồng bộ...'
                      : 'Thêm ${_selectedNewSkills.length} kỹ năng vào hồ sơ AI',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
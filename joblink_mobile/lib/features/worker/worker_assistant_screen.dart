import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';
import '../../models/job.dart';
import '../../services/job_service.dart';
import 'job_detail_screen.dart';

class WorkerAssistantScreen extends StatefulWidget {
  const WorkerAssistantScreen({super.key, this.guestMode = false});

  final bool guestMode;

  @override
  State<WorkerAssistantScreen> createState() => _WorkerAssistantScreenState();
}

class _WorkerAssistantScreenState extends State<WorkerAssistantScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _background = Color(0xFFF4F7FC);
  static const _suggestions = [
    'Việc làm bán thời gian',
    'Phục vụ ca tối ở TP. Hồ Chí Minh',
    'Việc không cần CV lương từ 30k/h',
    'Mẹo phỏng vấn việc part-time',
  ];

  static const Map<String, String> _shiftLabels = {
    'MORNING': 'Ca sáng',
    'AFTERNOON': 'Ca chiều',
    'EVENING': 'Ca tối',
    'NIGHT': 'Ca đêm',
    'FLEXIBLE': 'Giờ linh hoạt',
  };

  static const Map<String, String> _salarySuffix = {
    'HOURLY': '/giờ',
    'DAILY': '/ngày',
    'SHIFT': '/ca',
    'MONTHLY': '/tháng',
    'FIXED': ' trọn việc',
  };

  static const Map<String, String> _dayLabels = {
    'MONDAY': 'T2',
    'TUESDAY': 'T3',
    'WEDNESDAY': 'T4',
    'THURSDAY': 'T5',
    'FRIDAY': 'T6',
    'SATURDAY': 'T7',
    'SUNDAY': 'CN',
  };

  final JobService _jobService = JobService();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_AssistantTurn> _turns = [];

  Map<String, dynamic> _currentFilters = {};
  JobSearchResult? _latestResult;
  int _requestSerial = 0;
  bool _sending = false;

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _submit([String? suggestion]) async {
    final text = (suggestion ?? _inputController.text).trim();
    if (text.isEmpty || _sending) return;

    // Lấy tối đa 6 lượt hoàn tất gần nhất TRƯỚC khi thêm câu hỏi hiện tại
    final priorTurns = _turns
        .where((t) => !t.loading && !t.isError && t.answer.isNotEmpty)
        .toList();
    final recentTurns = priorTurns.length > 6
        ? priorTurns.sublist(priorTurns.length - 6)
        : priorTurns;
    final history = recentTurns
        .expand(
          (t) => [
        {'role': 'user', 'content': t.question},
        {'role': 'assistant', 'content': t.answer},
      ],
    )
        .toList();

    _inputController.clear();
    final turn = _AssistantTurn(question: text);
    final serial = ++_requestSerial;

    setState(() {
      _turns.add(turn);
      _sending = true;
      _latestResult = null;
    });
    _scrollToLatest();

    try {
      final data = await _jobService.askAssistant(
        message: text,
        history: history,
        currentFilters: Map<String, dynamic>.from(_currentFilters),
      );

      if (!mounted || serial != _requestSerial) return;

      final intent = data['intent']?.toString() ?? 'SEARCH_JOBS';
      final rawAnswer = data['answer']?.toString().trim();
      final relaxedSearch = data['relaxedSearch'] == true;
      debugPrint(
        'Chớp response: intent=$intent, usedLlm=${data['usedLlm']}, '
            'provider=${data['llmProvider']}, relaxed=$relaxedSearch',
      );

      JobSearchResult? result;
      List<String> filterLabels = const [];

      if (intent == 'SEARCH_JOBS') {
        final rawResult = data['result'];
        final rawMap =
        rawResult is Map ? Map<String, dynamic>.from(rawResult) : null;
        final rawItemsValue = rawMap?['items'];
        final rawItems = rawItemsValue is List ? rawItemsValue : const [];
        final items = rawItems
            .whereType()
            .map((item) => Job.fromJson(Map<String, dynamic>.from(item)))
            .where((job) => job.id.isNotEmpty)
            .toList();
        final page = _asInt(rawMap?['page']) ?? 1;
        final limit = _asInt(rawMap?['limit']) ?? 30;
        final total = _asInt(rawMap?['total']) ?? items.length;
        final totalPages = _asInt(rawMap?['totalPages']) ??
            (total == 0 ? 0 : (total / (limit <= 0 ? 1 : limit)).ceil());

        if (items.isNotEmpty) {
          result = JobSearchResult(
            items: items,
            page: page,
            limit: limit,
            total: total,
            totalPages: totalPages,
          );
        }

        if (data['appliedFilters'] is Map) {
          _currentFilters = Map<String, dynamic>.from(
            data['appliedFilters'] as Map,
          );
          filterLabels = _formatFilterLabels(_currentFilters);
        }
      }

      setState(() {
        turn.answer = (rawAnswer != null && rawAnswer.isNotEmpty)
            ? rawAnswer
            : 'Chớp đã kiểm tra xong.';
        turn.result = result;
        turn.filterLabels = filterLabels;
        turn.relaxedSearch = relaxedSearch;
        turn.loading = false;
        _latestResult = result;
        _sending = false;
      });
    } catch (e) {
      debugPrint('Lỗi gọi trợ lý Chớp: $e');
      if (!mounted || serial != _requestSerial) return;

      setState(() {
        turn.answer = _friendlyError(e);
        turn.isError = true;
        turn.loading = false;
        _sending = false;
      });
    }

    _scrollToLatest();
  }

  void _resetConversation() {
    FocusScope.of(context).unfocus();
    _inputController.clear();
    setState(() {
      _requestSerial++;
      _turns.clear();
      _latestResult = null;
      _currentFilters = {};
      _sending = false;
    });
  }

  void _clearRememberedFilters() {
    setState(() {
      _currentFilters = {};
    });
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _openJob(Job job) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JobDetailScreen(
          job: job,
          guestMode: widget.guestMode,
          distanceKm: job.distanceKm,
        ),
      ),
    );
  }

  void _showAllResults() {
    final result = _latestResult;
    if (result == null || result.items.isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _background,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.8,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${result.total} việc làm phù hợp',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: result.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, index) => _JobResultTile(
                    job: result.items[index],
                    onTap: () {
                      final job = result.items[index];
                      Navigator.pop(sheetContext);
                      _openJob(job);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _friendlyError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final message = data['message'];
        if (message is List && message.isNotEmpty) return message.join('\n');
        if (message != null && message.toString().trim().isNotEmpty) {
          return message.toString();
        }
      }
      if (error.type == DioExceptionType.connectionError) {
        return 'Không thể kết nối tới máy chủ. Bạn kiểm tra mạng rồi thử lại nhé.';
      }
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return 'Chớp phản hồi quá thời gian. Bạn thử gửi lại câu hỏi nhé.';
      }
    }
    return 'Mình chưa thể tải kết quả việc làm lúc này. Bạn thử lại sau nhé.';
  }

  List<String> _formatFilterLabels(Map<String, dynamic> filters) {
    final labels = <String>[];

    final keyword = filters['keyword']?.toString().trim();
    if (keyword != null && keyword.isNotEmpty) {
      labels.add('Từ khóa: $keyword');
    }

    final categoryName = filters['categoryName']?.toString().trim();
    if (categoryName != null && categoryName.isNotEmpty) {
      labels.add(categoryName);
    }

    final location = filters['location']?.toString().trim();
    if (location != null && location.isNotEmpty) {
      labels.add('Tại: $location');
    }

    final employerType = filters['employerType']?.toString();
    if (employerType == 'COMPANY') {
      labels.add('Doanh nghiệp');
    } else if (employerType == 'INDIVIDUAL') {
      labels.add('Cá nhân / Hộ GĐ');
    }

    final shiftType = filters['shiftType']?.toString();
    final shiftLabel = shiftType != null ? _shiftLabels[shiftType] : null;
    if (shiftLabel != null) {
      labels.add(shiftLabel);
    }

    final rawDays = filters['workDays'];
    if (rawDays is List && rawDays.isNotEmpty) {
      final days = rawDays
          .map((d) => _dayLabels[d.toString().toUpperCase()] ?? '')
          .where((d) => d.isNotEmpty)
          .toList();
      if (days.isNotEmpty) {
        labels.add('Ngày: ${days.join(', ')}');
      }
    }

    final minSalary = _asDouble(filters['minSalary']);
    final maxSalary = _asDouble(filters['maxSalary']);
    final salaryType = filters['salaryType']?.toString();
    final suffix = salaryType != null ? (_salarySuffix[salaryType] ?? '') : '';

    if (minSalary != null && maxSalary != null) {
      labels.add(
        'Lương: ${_compactMoney(minSalary)}-${_compactMoney(maxSalary)}$suffix',
      );
    } else if (minSalary != null) {
      labels.add('Lương ≥ ${_compactMoney(minSalary)}$suffix');
    } else if (maxSalary != null) {
      labels.add('Lương ≤ ${_compactMoney(maxSalary)}$suffix');
    }

    final cvRequired = filters['cvRequired'];
    if (cvRequired == false) {
      labels.add('Không cần CV');
    } else if (cvRequired == true) {
      labels.add('Yêu cầu CV');
    }

    final maxDistanceKm = _asDouble(filters['maxDistanceKm']);
    if (maxDistanceKm != null) {
      final text = maxDistanceKm % 1 == 0
          ? maxDistanceKm.toInt().toString()
          : maxDistanceKm.toStringAsFixed(1);
      labels.add('Trong $text km');
    }

    final sort = filters['sort']?.toString();
    if (sort == 'SALARY_DESC') {
      labels.add('Lương cao nhất');
    } else if (sort == 'SALARY_ASC') {
      labels.add('Lương thấp → cao');
    } else if (sort == 'DISTANCE') {
      labels.add('Gần nhất');
    }

    return labels;
  }

  double? _asDouble(Object? value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  int? _asInt(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  String _compactMoney(double value) {
    if (value >= 1000000) {
      final number = value / 1000000;
      return '${number.toStringAsFixed(number % 1 == 0 ? 0 : 1)}tr';
    }
    if (value >= 1000) {
      final number = value / 1000;
      return '${number.toStringAsFixed(number % 1 == 0 ? 0 : 1)}k';
    }
    return value.round().toString();
  }

  @override
  Widget build(BuildContext context) {
    final activeFilterLabels = _formatFilterLabels(_currentFilters);

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        titleSpacing: 4,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tìm việc cùng Chớp',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              'Trợ lý tìm việc JobLink',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ],
        ),
        actions: [
          if (_turns.isNotEmpty || _currentFilters.isNotEmpty)
            IconButton(
              tooltip: 'Cuộc trò chuyện mới',
              onPressed: _resetConversation,
              icon: const Icon(Icons.refresh_rounded),
            ),
          IconButton(
            tooltip: 'Thông tin trợ lý',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Chớp hỗ trợ gì?'),
                content: const Text(
                  'Chớp giúp bạn tìm công việc từ dữ liệu thật trên JobLink '
                      'theo vị trí, khu vực, ca làm, mức lương hoặc yêu cầu CV, '
                      'có thể hiểu câu hỏi điều chỉnh nối tiếp và tư vấn nhanh '
                      'mẹo hồ sơ/phỏng vấn. Chớp không trả lời chủ đề ngoài việc làm.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Đã hiểu'),
                  ),
                ],
              ),
            ),
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _turns.isEmpty
                ? _buildWelcome()
                : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(0, 18, 0, 20),
              itemCount: _turns.length,
              itemBuilder: (context, index) => _buildTurn(_turns[index]),
            ),
          ),
          if (activeFilterLabels.isNotEmpty)
            _buildActiveFiltersBar(activeFilterLabels),
          if (_latestResult != null) _buildPinnedResults(_latestResult!),
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildWelcome() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: _primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.waving_hand_rounded,
            color: _primary,
            size: 30,
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Chào bạn, mình là Chớp!',
          style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Mô tả nhu cầu bằng tiếng Việt tự nhiên (vị trí, khu vực, ca làm, '
              'mức lương, không cần CV...) hoặc hỏi nối tiếp để lọc lại kết quả.',
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: Colors.grey.shade700,
          ),
        ),
        const SizedBox(height: 24),
        const Text(
          'Bạn có thể hỏi',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        ..._suggestions.map(
              (suggestion) => Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: _SuggestionChip(
              label: suggestion,
              onTap: () => _submit(suggestion),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTurn(_AssistantTurn turn) {
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardListHeight =
        164.0 + (textScale > 1.0 ? (textScale - 1.0) * 100.0 : 0.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 310),
                padding:
                const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
                decoration: BoxDecoration(
                  color: _primary,
                  borderRadius: BorderRadius.circular(18).copyWith(
                    bottomRight: const Radius.circular(5),
                  ),
                ),
                child: Text(
                  turn.question,
                  style: const TextStyle(color: Colors.white, height: 1.4),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(0xFFE7EEFF),
                  child: Icon(Icons.bolt_rounded, color: _primary, size: 19),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18).copyWith(
                        topLeft: const Radius.circular(5),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color:
                          const Color(0xFF0F172A).withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (turn.loading)
                          const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: _primary,
                                ),
                              ),
                              SizedBox(width: 9),
                              Flexible(
                                child: Text(
                                  'Chớp đang phân tích và tìm việc…',
                                  style: TextStyle(fontSize: 14, height: 1.4),
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            turn.answer,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: turn.isError
                                  ? const Color(0xFFB91C1C)
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                        if (!turn.loading && turn.relaxedSearch) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF3C7),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0xFFFDE68A),
                              ),
                            ),
                            child: const Text(
                              'Đã nới lỏng điều kiện để gợi ý việc gần nhất',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFB45309),
                              ),
                            ),
                          ),
                        ],
                        if (!turn.loading && turn.filterLabels.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: turn.filterLabels
                                .map((label) => _FilterBadge(label: label))
                                .toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Tách carousel thẻ job ra ngoài bong bóng trắng để nổi bật và cuộn rộng hơn
          if (turn.result case final result? when result.items.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: cardListHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                itemCount: result.items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) => _JobResultCard(
                  job: result.items[index],
                  onTap: () => _openJob(result.items[index]),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveFiltersBar(List<String> labels) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFF),
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            const Icon(Icons.filter_alt_outlined, size: 16, color: _primary),
            const SizedBox(width: 6),
            for (final label in labels) ...[
              _FilterBadge(label: label),
              const SizedBox(width: 6),
            ],
            TextButton.icon(
              onPressed: _sending ? null : _clearRememberedFilters,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.close_rounded, size: 14),
              label: const Text(
                'Xóa bộ lọc',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPinnedResults(JobSearchResult result) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
      ),
      child: Row(
        children: [
          const Icon(Icons.work_outline_rounded, color: _primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '${result.total} kết quả phù hợp',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          FilledButton(
            onPressed: result.items.isEmpty ? null : _showAllResults,
            style: FilledButton.styleFrom(
              backgroundColor: _primary,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: const Text('Xem tất cả'),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        color: Colors.white,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _inputController,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  hintText: 'Hỏi Chớp về công việc hoặc mẹo CV…',
                  filled: true,
                  fillColor: _background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _sending ? null : _submit,
              tooltip: 'Gửi câu hỏi',
              style: IconButton.styleFrom(
                backgroundColor: _primary,
                disabledBackgroundColor: _primary.withValues(alpha: 0.45),
              ),
              icon: const Icon(Icons.send_rounded, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _AssistantTurn {
  _AssistantTurn({required this.question});

  final String question;
  String answer = '';
  JobSearchResult? result;
  List<String> filterLabels = const [];
  bool relaxedSearch = false;
  bool isError = false;
  bool loading = true;
}

class _FilterBadge extends StatelessWidget {
  const _FilterBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF1D4ED8),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              const Icon(
                Icons.search_rounded,
                size: 19,
                color: Color(0xFF2563EB),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(label)),
              const Icon(Icons.arrow_forward_rounded, size: 17),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompanyMiniLogo extends StatelessWidget {
  const _CompanyMiniLogo({
    this.imageUrl,
    this.size = 42,
  });

  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = ApiConstants.resolveUrl(imageUrl?.trim());
    if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          color: Colors.white,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            resolvedUrl,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _fallback(),
          ),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.business_center_rounded,
        color: const Color(0xFF2563EB),
        size: size * 0.52,
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(7),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11.5, color: textColor),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PinnedLocationRow extends StatelessWidget {
  const _PinnedLocationRow({
    required this.location,
    this.distanceKm,
  });

  final String? location;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final cleanAddress = (location?.trim() ?? '').replaceFirst(
      RegExp(r',?\s*Việt Nam$', caseSensitive: false),
      '',
    );
    final hasAddress = cleanAddress.isNotEmpty;
    final hasDistance = distanceKm != null;
    final distanceLabel =
    hasDistance ? '${distanceKm!.toStringAsFixed(1)} km' : null;

    return Row(
      children: [
        Icon(
          Icons.location_on_outlined,
          size: 14.5,
          color:
          hasDistance ? const Color(0xFF2563EB) : const Color(0xFF64748B),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            hasAddress
                ? cleanAddress
                : (distanceLabel ?? 'Chưa cập nhật địa điểm'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF475569),
            ),
          ),
        ),
        if (hasDistance && hasAddress) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: Text(
              distanceLabel!,
              style: const TextStyle(
                color: Color(0xFF2563EB),
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _JobResultCard extends StatelessWidget {
  const _JobResultCard({required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheduleText = job.compactScheduleText;

    return SizedBox(
      width: 264,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _CompanyMiniLogo(
                        imageUrl: job.employerAvatarUrl,
                        size: 42,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              job.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    job.employerName ?? 'Nhà tuyển dụng',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                                if (job.employerVerified) ...[
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.verified_rounded,
                                    color: Color(0xFF2563EB),
                                    size: 14,
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.monetization_on_outlined,
                        size: 15,
                        color: Color(0xFF16A34A),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          job.salaryText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF15803D),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  _PinnedLocationRow(
                    location: job.location,
                    distanceKm: job.distanceKm,
                  ),
                  const SizedBox(height: 9),
                  Row(
                    children: [
                      _MiniTag(
                        text: job.cvText,
                        backgroundColor: job.cvRequired
                            ? const Color(0xFFFEF3C7)
                            : const Color(0xFFEFF6FF),
                        textColor: job.cvRequired
                            ? const Color(0xFFB45309)
                            : const Color(0xFF1D4ED8),
                      ),
                      if (scheduleText.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Flexible(
                          child: _MiniTag(
                            icon: Icons.schedule_rounded,
                            text: scheduleText,
                            backgroundColor: const Color(0xFFF8FAFC),
                            textColor: const Color(0xFF475569),
                            borderColor: const Color(0xFFE2E8F0),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JobResultTile extends StatelessWidget {
  const _JobResultTile({required this.job, required this.onTap});

  final Job job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheduleText = job.compactScheduleText;

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _CompanyMiniLogo(
                      imageUrl: job.employerAvatarUrl,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            job.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  job.employerName ?? 'Nhà tuyển dụng',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              if (job.employerVerified) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Color(0xFF2563EB),
                                  size: 14,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(
                      Icons.monetization_on_outlined,
                      size: 15.5,
                      color: Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        job.salaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF15803D),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                _PinnedLocationRow(
                  location: job.location,
                  distanceKm: job.distanceKm,
                ),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _MiniTag(
                      text: job.cvText,
                      backgroundColor: job.cvRequired
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFEFF6FF),
                      textColor: job.cvRequired
                          ? const Color(0xFFB45309)
                          : const Color(0xFF1D4ED8),
                    ),
                    if (scheduleText.isNotEmpty)
                      _MiniTag(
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
      ),
    );
  }
}
import 'package:flutter/material.dart';

import '../../models/job.dart';
import '../../services/job_service.dart';
import 'job_detail_screen.dart';
import 'worker_assistant_query.dart';

class WorkerAssistantScreen extends StatefulWidget {
  const WorkerAssistantScreen({super.key, this.guestMode = false});

  final bool guestMode;

  @override
  State<WorkerAssistantScreen> createState() => _WorkerAssistantScreenState();
}

class _WorkerAssistantScreenState extends State<WorkerAssistantScreen> {
  static const _primary = Color(0xFF2563EB);
  static const _suggestions = [
    'Việc làm bán thời gian',
    'Việc làm phục vụ ở TP. Hồ Chí Minh',
    'Công việc cho sinh viên',
    'Việc làm theo ca',
  ];

  final JobService _jobService = JobService();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_AssistantTurn> _turns = [];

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

    _inputController.clear();
    final turn = _AssistantTurn(question: text);
    final serial = ++_requestSerial;
    setState(() {
      _turns.add(turn);
      _sending = true;
      _latestResult = null;
    });
    _scrollToLatest();

    final query = WorkerAssistantQuery.parse(text);
    if (query == null) {
      setState(() {
        turn.answer =
        'Chớp chỉ hỗ trợ tìm việc từ dữ liệu trên JobLink. Bạn có thể hỏi về vị trí, khu vực, ca làm hoặc mức lương nhé!';
        turn.loading = false;
        _sending = false;
      });
      _scrollToLatest();
      return;
    }

    try {
      final result = await _jobService.searchJobs(
        keyword: query.keyword,
        location: query.location,
        page: 1,
        limit: 50,
      );
      if (!mounted) return;
      setState(() {
        turn.result = result;
        turn.answer = result.total == 0
            ? 'Mình chưa tìm thấy việc phù hợp với yêu cầu này. Bạn thử đổi từ khóa hoặc khu vực nhé.'
            : 'Mình tìm thấy ${result.total} công việc phù hợp trên JobLink:';
        turn.loading = false;
        if (serial == _requestSerial) _latestResult = result;
        _sending = serial == _requestSerial ? false : _sending;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        turn.answer =
        'Mình chưa thể tải kết quả việc làm lúc này. Bạn thử lại sau nhé.';
        turn.loading = false;
        if (serial == _requestSerial) _sending = false;
      });
    }
    _scrollToLatest();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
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
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * 0.78,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${result.total} việc làm phù hợp',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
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
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  itemCount: result.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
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
          IconButton(
            tooltip: 'Thông tin trợ lý',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Chớp hỗ trợ gì?'),
                content: const Text(
                  'Chớp giúp bạn tìm công việc bằng dữ liệu việc làm hiện có trên JobLink. '
                      'Chớp không trả lời chủ đề ngoài việc làm.',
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
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
              itemCount: _turns.length,
              itemBuilder: (context, index) => _buildTurn(_turns[index]),
            ),
          ),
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
          'Mình có thể giúp bạn tìm việc theo vị trí, khu vực, ca làm và mức lương. Chọn gợi ý hoặc nhập câu hỏi nhé.',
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 310),
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: BoxDecoration(
                color: _primary,
                borderRadius: BorderRadius.circular(
                  18,
                ).copyWith(bottomRight: const Radius.circular(5)),
              ),
              child: Text(
                turn.question,
                style: const TextStyle(color: Colors.white, height: 1.4),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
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
                    borderRadius: BorderRadius.circular(
                      18,
                    ).copyWith(topLeft: const Radius.circular(5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        turn.loading
                            ? 'Chớp đang tìm việc phù hợp…'
                            : turn.answer,
                        style: const TextStyle(fontSize: 14, height: 1.45),
                      ),
                      if (turn.result case final result?
                      when result.items.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          height: 164,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: result.items.length,
                            separatorBuilder: (_, _) =>
                            const SizedBox(width: 10),
                            itemBuilder: (context, index) => _JobResultCard(
                              job: result.items[index],
                              onTap: () => _openJob(result.items[index]),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPinnedResults(JobSearchResult result) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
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
                  hintText: 'Hỏi Chớp về công việc…',
                  filled: true,
                  fillColor: const Color(0xFFF5F7FB),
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
  bool loading = true;
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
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

class _PinnedLocationRow extends StatelessWidget {
  const _PinnedLocationRow({
    required this.location,
    this.distanceKm,
  });

  final String? location;
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final cleanAddress = location?.trim() ?? '';
    final hasAddress = cleanAddress.isNotEmpty;
    final hasDistance = distanceKm != null;
    final distanceLabel =
    hasDistance ? '${distanceKm!.toStringAsFixed(1)} km' : null;

    return Row(
      children: [
        Icon(
          Icons.location_on_outlined,
          size: 14,
          color: hasDistance ? const Color(0xFF2563EB) : Colors.grey.shade600,
        ),
        const SizedBox(width: 3),
        Expanded(
          child: Text(
            hasAddress
                ? cleanAddress
                : (distanceLabel ?? 'Chưa cập nhật địa điểm'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade700,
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
    return SizedBox(
      width: 245,
      child: Material(
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  job.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 5),
                Text(
                  job.employerName ?? 'Nhà tuyển dụng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const Spacer(),
                Text(
                  job.salaryText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF2563EB),
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                _PinnedLocationRow(
                  location: job.location,
                  distanceKm: job.distanceKm,
                ),
              ],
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
    return Material(
      color: const Color(0xFFF8FAFF),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                job.title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                job.employerName ?? 'Nhà tuyển dụng',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700),
              ),
              const SizedBox(height: 7),
              Text(
                job.salaryText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFF2563EB),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              _PinnedLocationRow(
                location: job.location,
                distanceKm: job.distanceKm,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
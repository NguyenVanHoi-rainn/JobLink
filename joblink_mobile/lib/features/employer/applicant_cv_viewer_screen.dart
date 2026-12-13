import 'package:flutter/material.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

class ApplicantCvViewerScreen extends StatefulWidget {
  const ApplicantCvViewerScreen({
    super.key,
    required this.applications,
    required this.initialIndex,
    required this.resolveFileUrl,
    required this.onToggleStar,
    this.onUpdateStatus,
    this.onOpenExternalFallback,
  });

  final List<Map<String, dynamic>> applications;
  final int initialIndex;
  final String Function(String rawUrl) resolveFileUrl;
  final Future<void> Function(Map<String, dynamic> application) onToggleStar;
  final Future<void> Function(
      Map<String, dynamic> application,
      String newStatus,
      )? onUpdateStatus;
  final Future<void> Function(Map<String, dynamic> application)?
  onOpenExternalFallback;

  @override
  State<ApplicantCvViewerScreen> createState() =>
      _ApplicantCvViewerScreenState();
}

class _ApplicantCvViewerScreenState extends State<ApplicantCvViewerScreen> {
  static const Color _primary = Color(0xFF2563EB);

  late int _currentIndex;
  String? _loadError;
  bool _updatingStatus = false;

  Map<String, dynamic> get _current => widget.applications[_currentIndex];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.applications.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, widget.applications.length - 1);
  }

  void _goTo(int index) {
    if (index < 0 || index >= widget.applications.length) return;
    setState(() {
      _currentIndex = index;
      _loadError = null;
    });
  }

  Future<void> _handleToggleStar() async {
    await widget.onToggleStar(_current);
    if (mounted) setState(() {});
  }

  Future<void> _handleStatusChange(String newStatus) async {
    if (widget.onUpdateStatus == null || _updatingStatus) return;

    setState(() => _updatingStatus = true);
    try {
      await widget.onUpdateStatus!(_current, newStatus);
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  String? _extractCvUrl(Map<String, dynamic> app) {
    final cv = _asMap(app['cv']);
    final raw =
    (cv?['fileUrl'] ?? cv?['url'] ?? app['cvUrl'])?.toString().trim();

    if (raw == null || raw.isEmpty) return null;
    return widget.resolveFileUrl(raw);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.applications.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hồ sơ ứng viên')),
        body: const Center(child: Text('Không có hồ sơ ứng viên.')),
      );
    }

    final app = _current;
    final worker = _asMap(app['worker']);
    final user = _asMap(worker?['user']);
    final cv = _asMap(app['cv']);

    final name = (worker?['fullName'] ??
        worker?['name'] ??
        user?['email'] ??
        'Ứng viên')
        .toString();
    final cvName = cv?['fileName']?.toString().trim();
    final pdfUrl = _extractCvUrl(app);
    final isStarred = app['isStarred'] == true;
    final status = app['status']?.toString() ?? 'APPLIED';

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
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
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
            ),
            Text(
              'Hồ sơ ${_currentIndex + 1}/${widget.applications.length}'
                  '${cvName != null && cvName.isNotEmpty ? ' • $cvName' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF64748B),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: TextButton.icon(
              onPressed: _handleToggleStar,
              style: TextButton.styleFrom(
                backgroundColor: isStarred
                    ? const Color(0xFFFEF3C7)
                    : const Color(0xFFF8FAFC),
                foregroundColor: isStarred
                    ? const Color(0xFFD97706)
                    : const Color(0xFF475569),
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: isStarred
                        ? const Color(0xFFFCD34D)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
              icon: Icon(
                isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
                size: 20,
                color: isStarred
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF64748B),
              ),
              label: Text(
                isStarred ? 'Đã đánh dấu' : 'Đánh dấu',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      body: pdfUrl == null
          ? _buildFallbackView(
        message: 'Hồ sơ này không có đường dẫn xem trực tiếp.',
        app: app,
      )
          : _loadError != null
          ? _buildFallbackView(message: _loadError!, app: app)
          : SfPdfViewer.network(
        pdfUrl,
        key: ValueKey(pdfUrl),
        onDocumentLoadFailed: (details) {
          if (!mounted) return;
          setState(() {
            _loadError =
            'Không thể hiển thị trực tiếp file CV (${details.error})';
          });
        },
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton.outlined(
                  tooltip: 'CV trước',
                  padding: EdgeInsets.zero,
                  onPressed:
                  _currentIndex > 0 ? () => _goTo(_currentIndex - 1) : null,
                  style: IconButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton.outlined(
                  tooltip: 'CV tiếp theo',
                  padding: EdgeInsets.zero,
                  onPressed: _currentIndex < widget.applications.length - 1
                      ? () => _goTo(_currentIndex + 1)
                      : null,
                  style: IconButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ),
              const SizedBox(width: 12),
              if (widget.onUpdateStatus != null) ...[
                if (status != 'REJECTED' && status != 'ACCEPTED')
                  Expanded(
                    child: Tooltip(
                      message: 'Từ chối',
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: _updatingStatus
                              ? null
                              : () => _handleStatusChange('REJECTED'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: const BorderSide(color: Color(0xFFFECACA)),
                            backgroundColor: const Color(0xFFFEF2F2),
                            padding: EdgeInsets.zero,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          child: const Icon(Icons.close_rounded, size: 22),
                        ),
                      ),
                    ),
                  ),
                if (status != 'REJECTED' && status != 'ACCEPTED')
                  const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: status == 'ACCEPTED'
                        ? 'Đã nhận ứng viên'
                        : 'Nhận ứng viên',
                    child: SizedBox(
                      height: 44,
                      child: FilledButton(
                        onPressed: (status == 'ACCEPTED' || _updatingStatus)
                            ? null
                            : () => _handleStatusChange('ACCEPTED'),
                        style: FilledButton.styleFrom(
                          backgroundColor: status == 'ACCEPTED'
                              ? const Color(0xFF16A34A)
                              : _primary,
                          disabledBackgroundColor: status == 'ACCEPTED'
                              ? const Color(0xFF16A34A)
                              : null,
                          disabledForegroundColor:
                          status == 'ACCEPTED' ? Colors.white : null,
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                        child: _updatingStatus
                            ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                            : Icon(
                          status == 'ACCEPTED'
                              ? Icons.check_circle_rounded
                              : Icons.check_rounded,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackView({
    required String message,
    required Map<String, dynamic> app,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.picture_as_pdf_outlined,
                size: 46,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() => _loadError = null),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Thử lại'),
                  ),
                  if (widget.onOpenExternalFallback != null)
                    FilledButton.icon(
                      onPressed: () => widget.onOpenExternalFallback!(app),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Mở trình xem ngoài'),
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
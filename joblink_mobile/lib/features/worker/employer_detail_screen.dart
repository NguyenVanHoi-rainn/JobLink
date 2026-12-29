import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';
import '../../models/employer_directory.dart';
import '../../services/auth_service.dart';
import '../../services/employer_directory_service.dart';
import '../auth/auth_prompt.dart';
import 'job_detail_screen.dart';

class EmployerDetailScreen extends StatefulWidget {
  const EmployerDetailScreen({
    super.key,
    required this.employerId,
    this.initialSummary,
    this.guestMode = false,
  });

  final String employerId;
  final EmployerSummary? initialSummary;
  final bool guestMode;

  @override
  State<EmployerDetailScreen> createState() => _EmployerDetailScreenState();
}

class _EmployerDetailScreenState extends State<EmployerDetailScreen> {
  static const Color primaryColor = Color(0xFF2563EB);
  static const Color backgroundColor = Color(0xFFF5F7FB);

  final EmployerDirectoryService _service = EmployerDirectoryService();

  EmployerDetail? _detail;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _service.getEmployerDetail(widget.employerId);
      if (!mounted) return;
      setState(() => _detail = result);
    } catch (e) {
      if (!mounted) return;
      setState(
            () => _error = _dioError(e, 'Không thể tải hồ sơ nhà tuyển dụng.'),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openReviewSheet() async {
    if (widget.guestMode || !await AuthService().hasToken()) {
      if (mounted) {
        await AuthPrompt.show(context, action: 'đánh giá nhà tuyển dụng');
      }
      return;
    }

    if (!mounted) return;

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (_) => _EmployerReviewBottomSheet(
        employerId: widget.employerId,
        service: _service,
        errorFormatter: _dioError,
      ),
    );

    if (submitted == true && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Cảm ơn bạn đã gửi đánh giá!'),
          ),
        );
      await _loadDetail();
    }
  }

  String _dioError(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        return msg is List ? msg.join('\n') : msg.toString();
      }
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final summary = _detail?.summary ?? widget.initialSummary;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          summary?.companyName ?? 'Hồ sơ nhà tuyển dụng',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
        ),
      ),
      body: _loading && _detail == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _detail == null
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 42,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _loadDetail,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      )
          : RefreshIndicator(
        onRefresh: _loadDetail,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
          children: [
            if (summary != null) _buildHeaderCard(summary),
            const SizedBox(height: 16),
            if (summary != null) _buildTrustMetricsCard(summary),
            if (summary?.description?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 16),
              _buildAboutCard(summary!),
            ],
            const SizedBox(height: 16),
            _buildOpenJobsSection(),
            const SizedBox(height: 16),
            _buildReviewsSection(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard(EmployerSummary summary) {
    final resolvedLogoUrl = ApiConstants.resolveUrl(
      _detail?.summary.logoUrl ??
          widget.initialSummary?.logoUrl ??
          summary.logoUrl,
    )?.trim();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: resolvedLogoUrl != null && resolvedLogoUrl.isNotEmpty
                    ? Image.network(
                  resolvedLogoUrl,
                  width: 64,
                  height: 64,
                  fit: BoxFit.cover,
                  errorBuilder: (_, error, _) {
                    debugPrint(
                      'Load employer logo failed ($resolvedLogoUrl): $error',
                    );
                    return _defaultLogo();
                  },
                )
                    : _defaultLogo(),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.companyName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      summary.typeLabel,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12.5,
                      ),
                    ),
                    if (summary.isVerified) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF15803D)
                              .withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.verified_rounded,
                              size: 14,
                              color: Color(0xFF15803D),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              summary.verificationLabel ?? 'Đã xác thực uy tín',
                              style: const TextStyle(
                                color: Color(0xFF15803D),
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (summary.address?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 17,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    summary.address!,
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  ),
                ),
              ],
            ),
          ],
          if (summary.industry?.trim().isNotEmpty == true ||
              summary.companySize?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (summary.industry?.trim().isNotEmpty == true)
                  _InfoPill(
                    icon: Icons.category_outlined,
                    text: summary.industry!,
                  ),
                if (summary.companySize?.trim().isNotEmpty == true)
                  _InfoPill(
                    icon: Icons.groups_outlined,
                    text: summary.companySize!,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTrustMetricsCard(EmployerSummary summary) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _MetricTile(
              icon: Icons.star_rounded,
              iconColor: const Color(0xFFF59E0B),
              value: summary.reviewCount > 0
                  ? '${summary.averageRating.toStringAsFixed(1)} / 5'
                  : 'Chưa có',
              label: '${summary.reviewCount} đánh giá',
            ),
          ),
          Container(width: 1, height: 38, color: const Color(0xFFE8EDF4)),
          Expanded(
            child: _MetricTile(
              icon: Icons.bolt_rounded,
              iconColor: primaryColor,
              value: summary.responseRate != null
                  ? '${summary.responseRate!.round()}%'
                  : '--',
              label: 'Tỷ lệ phản hồi',
            ),
          ),
          Container(width: 1, height: 38, color: const Color(0xFFE8EDF4)),
          Expanded(
            child: _MetricTile(
              icon: Icons.work_outline_rounded,
              iconColor: const Color(0xFF16A34A),
              value: '${_detail?.jobs.length ?? summary.activeJobCount}',
              label: 'Đang tuyển',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard(EmployerSummary summary) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Giới thiệu',
            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          Text(
            summary.description!.trim(),
            style: TextStyle(color: Colors.grey.shade700, height: 1.55),
          ),
        ],
      ),
    );
  }

  Widget _buildOpenJobsSection() {
    final jobs = _detail?.jobs ?? const [];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Việc làm đang tuyển (${jobs.length})',
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          if (jobs.isEmpty)
            Text(
              'Hiện nhà tuyển dụng chưa có tin tuyển dụng nào đang mở.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            )
          else
            ...jobs.map((job) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Material(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => JobDetailScreen(
                            job: job,
                            guestMode: widget.guestMode,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(13),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  job.salaryText,
                                  style: const TextStyle(
                                    color: Color(0xFF15803D),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                                if (job.location?.isNotEmpty == true) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    job.location!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.grey.shade600,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: primaryColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildReviewsSection() {
    final reviews = _detail?.reviews ?? const [];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8EDF4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Đánh giá từ ứng viên (${reviews.length})',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: _openReviewSheet,
                icon: const Icon(Icons.rate_review_outlined, size: 17),
                label: const Text('Viết đánh giá'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (reviews.isEmpty)
            Text(
              'Chưa có đánh giá nào. Hãy là người đầu tiên chia sẻ trải nghiệm!',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            )
          else
            ...reviews.map((review) {
              final cleanName = review.workerName.trim();
              final avatarInitial = cleanName.isNotEmpty
                  ? cleanName.characters.first.toUpperCase()
                  : 'U';
              final reviewerAvatarUrl = ApiConstants.resolveUrl(
                review.workerAvatarUrl,
              )?.trim();
              final initialWidget = Text(
                avatarInitial,
                style: const TextStyle(
                  color: primaryColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              );

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: backgroundColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor:
                          primaryColor.withValues(alpha: 0.12),
                          child: reviewerAvatarUrl != null &&
                              reviewerAvatarUrl.isNotEmpty
                              ? ClipOval(
                            child: Image.network(
                              reviewerAvatarUrl,
                              width: 32,
                              height: 32,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => initialWidget,
                            ),
                          )
                              : initialWidget,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                review.workerName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              if (review.timeAgoText.isNotEmpty)
                                Text(
                                  review.timeAgoText,
                                  style: TextStyle(
                                    color: Colors.grey.shade500,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Row(
                          children: List.generate(5, (i) {
                            return Icon(
                              i < review.rating
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              size: 15,
                              color: const Color(0xFFF59E0B),
                            );
                          }),
                        ),
                      ],
                    ),
                    if (review.comment?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 8),
                      Text(
                        review.comment!.trim(),
                        style: TextStyle(
                          color: Colors.grey.shade800,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _defaultLogo() {
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.apartment_rounded, color: primaryColor, size: 32),
    );
  }
}

class _EmployerReviewBottomSheet extends StatefulWidget {
  const _EmployerReviewBottomSheet({
    required this.employerId,
    required this.service,
    required this.errorFormatter,
  });

  final String employerId;
  final EmployerDirectoryService service;
  final String Function(Object error, String fallback) errorFormatter;

  @override
  State<_EmployerReviewBottomSheet> createState() =>
      _EmployerReviewBottomSheetState();
}

class _EmployerReviewBottomSheetState
    extends State<_EmployerReviewBottomSheet> {
  static const Color _primaryColor = Color(0xFF2563EB);

  final TextEditingController _commentController = TextEditingController();
  int _selectedRating = 5;
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() => _submitting = true);

    try {
      await widget.service.submitReview(
        employerId: widget.employerId,
        rating: _selectedRating,
        comment: _commentController.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            content: Text(
              widget.errorFormatter(e, 'Không thể gửi đánh giá lúc này.'),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Đánh giá nhà tuyển dụng',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Chia sẻ trải nghiệm phỏng vấn hoặc làm việc thực tế của bạn để giúp ứng viên khác.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(5, (i) {
                final star = i + 1;
                return IconButton(
                  onPressed: _submitting
                      ? null
                      : () => setState(() => _selectedRating = star),
                  icon: Icon(
                    star <= _selectedRating
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    size: 38,
                    color: const Color(0xFFF59E0B),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentController,
              maxLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                hintText:
                'Ví dụ: Trả lương đúng hẹn, môi trường thân thiện, hướng dẫn nhiệt tình...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Text(
                  'Gửi đánh giá',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade700),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              color: Colors.grey.shade800,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: iconColor),
            const SizedBox(width: 4),
            Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(color: Colors.grey.shade600, fontSize: 11.5),
        ),
      ],
    );
  }
}
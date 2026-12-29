import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../core/constants/api_constants.dart';
import '../../models/employer_directory.dart';
import '../../services/employer_directory_service.dart';
import 'employer_detail_screen.dart';

class EmployerListScreen extends StatefulWidget {
  const EmployerListScreen({super.key, this.guestMode = false});

  final bool guestMode;

  @override
  State<EmployerListScreen> createState() => _EmployerListScreenState();
}

class _EmployerListScreenState extends State<EmployerListScreen> {
  static const Color primaryColor = Color(0xFF2563EB);
  static const Color backgroundColor = Color(0xFFF5F7FB);

  final EmployerDirectoryService _service = EmployerDirectoryService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  int _requestSeq = 0;

  List<EmployerSummary> _employers = [];
  bool _loading = true;
  String? _error;

  String? _employerType; // null | COMPANY | INDIVIDUAL
  bool _verifiedOnly = false;
  double? _minRating;
  String _sort = 'rating';

  @override
  void initState() {
    super.initState();
    _loadEmployers();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadEmployers({bool showLoader = true}) async {
    final requestId = ++_requestSeq;
    if (showLoader && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final result = await _service.getEmployers(
        keyword: _searchController.text,
        employerType: _employerType,
        verifiedOnly: _verifiedOnly,
        minRating: _minRating,
        sort: _sort,
        limit: 50,
      );

      if (!mounted || requestId != _requestSeq) return;
      setState(() {
        _employers = result.items;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || requestId != _requestSeq) return;
      setState(() {
        _error = _friendlyError(e);
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String _) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _loadEmployers(showLoader: false);
    });
  }

  String _friendlyError(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['message'] != null) {
        final msg = data['message'];
        return msg is List ? msg.join('\n') : msg.toString();
      }
    }
    return 'Không thể tải danh sách nhà tuyển dụng.';
  }

  String get _sortLabel {
    switch (_sort) {
      case 'jobs':
        return 'Nhiều việc nhất';
      case 'newest':
        return 'Mới tham gia';
      case 'rating':
      default:
        return 'Uy tín nhất';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Nhà tuyển dụng uy tín',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Sắp xếp',
            initialValue: _sort,
            onSelected: (value) {
              setState(() => _sort = value);
              _loadEmployers();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'rating',
                child: Text('Uy tín & Đánh giá cao'),
              ),
              PopupMenuItem(
                value: 'jobs',
                child: Text('Đang tuyển nhiều'),
              ),
              PopupMenuItem(
                value: 'newest',
                child: Text('Mới tham gia'),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.sort_rounded, size: 18, color: primaryColor),
                  const SizedBox(width: 4),
                  Text(
                    _sortLabel,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Tìm tên công ty, cửa hàng, lĩnh vực...',
                    hintStyle: TextStyle(
                      color: Colors.grey.shade500,
                      fontSize: 13.5,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: primaryColor,
                    ),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                      onPressed: () {
                        _debounce?.cancel();
                        _searchController.clear();
                        setState(() {});
                        _loadEmployers(showLoader: false);
                      },
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                    filled: true,
                    fillColor: backgroundColor,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      FilterChip(
                        label: const Text('Đã xác thực'),
                        avatar: Icon(
                          Icons.verified_rounded,
                          size: 16,
                          color: _verifiedOnly
                              ? primaryColor
                              : Colors.grey.shade600,
                        ),
                        selected: _verifiedOnly,
                        onSelected: (val) {
                          setState(() => _verifiedOnly = val);
                          _loadEmployers();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Doanh nghiệp'),
                        selected: _employerType == 'COMPANY',
                        onSelected: (val) {
                          setState(
                                () => _employerType = val ? 'COMPANY' : null,
                          );
                          _loadEmployers();
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Cá nhân'),
                        selected: _employerType == 'INDIVIDUAL',
                        onSelected: (val) {
                          setState(
                                () => _employerType = val ? 'INDIVIDUAL' : null,
                          );
                          _loadEmployers();
                        },
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('Từ 4.0 ★'),
                        selected: _minRating == 4.0,
                        onSelected: (val) {
                          setState(() => _minRating = val ? 4.0 : null);
                          _loadEmployers();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadEmployers(showLoader: false),
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 60),
                  const Icon(
                    Icons.cloud_off_rounded,
                    size: 42,
                    color: Colors.redAccent,
                  ),
                  const SizedBox(height: 12),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 14),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: _loadEmployers,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Thử lại'),
                    ),
                  ),
                ],
              )
                  : _employers.isEmpty
                  ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 60),
                  Icon(
                    Icons.apartment_rounded,
                    size: 46,
                    color: Colors.grey.shade400,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Chưa tìm thấy nhà tuyển dụng phù hợp',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              )
                  : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                itemCount: _employers.length,
                separatorBuilder: (_, _) =>
                const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final employer = _employers[index];
                  return _EmployerCard(
                    employer: employer,
                    onTap: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => EmployerDetailScreen(
                            employerId: employer.id,
                            initialSummary: employer,
                            guestMode: widget.guestMode,
                          ),
                        ),
                      );
                      if (mounted) {
                        _loadEmployers(showLoader: false);
                      }
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmployerCard extends StatelessWidget {
  const _EmployerCard({required this.employer, required this.onTap});

  final EmployerSummary employer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFFE8EDF4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _LogoBox(url: employer.logoUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                employer.companyName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (employer.isVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                size: 17,
                                color: Color(0xFF2563EB),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          employer.industry?.trim().isNotEmpty == true
                              ? '${employer.typeLabel} • ${employer.industry!.trim()}'
                              : employer.typeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Color(0xFFF59E0B),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              employer.reviewCount > 0
                                  ? employer.averageRating.toStringAsFixed(1)
                                  : 'Mới',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                            Text(
                              employer.reviewCount > 0
                                  ? ' (${employer.reviewCount} đánh giá)'
                                  : ' (Chưa có đánh giá)',
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (employer.address?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.location_on_outlined,
                      size: 15,
                      color: Colors.grey.shade500,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        employer.address!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: Color(0xFFF1F5F9)),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${employer.activeJobCount} việc đang tuyển',
                      style: const TextStyle(
                        color: Color(0xFF2563EB),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (employer.responseRate != null)
                    Text(
                      'Phản hồi ${employer.responseRate!.round()}%',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Color(0xFF2563EB),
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

class _LogoBox extends StatelessWidget {
  const _LogoBox({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = ApiConstants.resolveUrl(url)?.trim();
    if (resolvedUrl != null && resolvedUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          resolvedUrl,
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          errorBuilder: (_, error, _) {
            debugPrint('Load employer logo failed ($resolvedUrl): $error');
            return _fallback();
          },
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: const Color(0xFF2563EB).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Icon(
        Icons.apartment_rounded,
        color: Color(0xFF2563EB),
        size: 26,
      ),
    );
  }
}
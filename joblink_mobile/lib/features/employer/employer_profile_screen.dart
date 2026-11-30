import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../services/employer_profile_service.dart';
import '../../widgets/avatar_crop_dialog.dart';

enum _EmployerProfileSection { account, details, branding }

class EmployerProfileScreen extends StatefulWidget {
  const EmployerProfileScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<EmployerProfileScreen> createState() => _EmployerProfileScreenState();
}

class _EmployerProfileScreenState extends State<EmployerProfileScreen> {
  static const Color _primary = Color(0xFF5B2BBF);

  final EmployerProfileService _service = EmployerProfileService();
  final TextEditingController _phoneOtpController = TextEditingController();

  Map<String, dynamic>? _profile;

  bool _loading = true;
  bool _requestingOtp = false;
  bool _verifyingIdentity = false;
  bool _uploadingAvatar = false;

  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phoneOtpController.dispose();
    super.dispose();
  }

  // =====================================================
  // LOAD
  // =====================================================

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final profile = await _service.getProfile();
      if (!mounted) return;

      setState(() {
        _profile = profile;
      });
    } catch (error) {
      debugPrint('Load employer profile failed: $error');
      if (!mounted) return;

      setState(() {
        _error = 'Không thể tải hồ sơ Employer';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // =====================================================
  // EDIT & TYPE SELECTION
  // =====================================================

  Future<void> _edit(_EmployerProfileSection section) async {
    final profile = _profile;
    if (profile == null) return;

    if (profile['employerType'] == 'COMPANY' &&
        profile['verificationStatus'] == 'PENDING' &&
        section == _EmployerProfileSection.details) {
      _showMessage(
        'Hồ sơ đang chờ Admin xử lý; thông tin pháp lý công ty đang tạm khóa.',
      );
      return;
    }

    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _EmployerProfileEditScreen(profile: profile, section: section),
      ),
    );

    if (changed == true && mounted) {
      await _load();
    }
  }

  Future<void> _chooseEmployerType(String type) async {
    if (_profile == null) return;

    try {
      await _service.updateProfile(employerType: type);
      await _load();
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể cập nhật loại nhà tuyển dụng.',
        error: true,
      );
    }
  }

  Future<void> _confirmSwitchEmployerType(bool isCompany) async {
    final targetType = isCompany ? 'INDIVIDUAL' : 'COMPANY';
    final targetLabel = isCompany
        ? 'Cá nhân / Hộ gia đình'
        : 'Doanh nghiệp / Cửa hàng';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Chuyển loại hình tuyển dụng'),
        content: Text(
          'Bạn muốn chuyển hồ sơ sang "$targetLabel"? Các tin tuyển dụng hiện tại vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Chuyển đổi'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _chooseEmployerType(targetType);
    }
  }

  // =====================================================
  // COMPLETION CHECKS
  // =====================================================

  bool _hasAccountComplete(
      Map<String, dynamic> profile, {
        required bool isCompany,
      }) {
    final name = isCompany
        ? _text(profile['contactName'])
        : (_text(profile['contactName']) ?? _text(profile['companyName']));
    final hasPhone = _text(profile['phone']) != null;

    if (isCompany) {
      return name != null && hasPhone;
    }
    return name != null && hasPhone && _text(profile['address']) != null;
  }

  bool _hasCompanyDetailsComplete(Map<String, dynamic> profile) {
    return _text(profile['companyName']) != null &&
        _text(profile['taxCode']) != null &&
        _text(profile['companySize']) != null &&
        _text(profile['address']) != null;
  }

  bool _hasBrandingContent(Map<String, dynamic> profile) {
    return _text(profile['website']) != null ||
        _text(profile['description']) != null;
  }

  // =====================================================
  // PHONE OTP & IDENTITY VERIFICATION
  // =====================================================

  Future<void> _requestPhoneOtp() async {
    if (_requestingOtp) return;
    setState(() => _requestingOtp = true);
    try {
      await _service.requestPhoneOtp();
      _showMessage('Đã yêu cầu gửi mã OTP.');
    } on DioException catch (error) {
      _showMessage(_dioMessage(error) ?? 'Không thể gửi mã OTP.', error: true);
    } finally {
      if (mounted) setState(() => _requestingOtp = false);
    }
  }

  Future<bool> _verifyPhoneOtp() async {
    final code = _phoneOtpController.text.trim();
    if (code.isEmpty) {
      _showMessage('Vui lòng nhập mã OTP.', error: true);
      return false;
    }

    try {
      await _service.verifyPhoneOtp(code);
      _phoneOtpController.clear();
      await _load();
      if (mounted) _showMessage('Số điện thoại đã được xác minh.');
      return true;
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể xác minh mã OTP.',
        error: true,
      );
      return false;
    }
  }

  Future<void> _openPhoneOtpDialog() async {
    _phoneOtpController.clear();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Xác minh số điện thoại'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Nhập mã OTP được gửi đến số điện thoại của bạn.'),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneOtpController,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: 'Mã OTP',
                  counterText: '',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: _requestingOtp
                  ? null
                  : () async {
                setDialogState(() {});
                await _requestPhoneOtp();
                if (dialogContext.mounted) setDialogState(() {});
              },
              child: Text(_requestingOtp ? 'Đang gửi...' : 'Gửi mã OTP'),
            ),
            FilledButton(
              onPressed: () async {
                if (await _verifyPhoneOtp() && dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
              },
              child: const Text('Xác minh'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleIndividualVerification() async {
    final profile = _profile;
    if (profile == null) return;

    final hasName =
        _text(profile['contactName']) != null ||
            _text(profile['companyName']) != null;
    final hasAddress = _text(profile['address']) != null;
    final hasPhone = _text(profile['phone']) != null;

    if (!hasName || !hasAddress || !hasPhone) {
      _showMessage(
        'Hãy hoàn thiện Họ tên, Số điện thoại và Địa chỉ trước khi xác minh.',
      );
      await _edit(_EmployerProfileSection.account);
      return;
    }

    if (profile['phoneVerifiedAt'] == null) {
      await _openPhoneOtpDialog();
      return;
    }

    if (profile['identityVerifiedAt'] == null) {
      if (_text(profile['identityVerificationSessionId']) != null) {
        await _refreshIdentityVerification();
      } else {
        await _startIdentityVerification();
      }
      return;
    }

    _showMessage('Số điện thoại và danh tính CCCD đã được xác minh.');
  }

  Future<void> _showCompanyVerification() async {
    final profile = _profile;
    if (profile == null) return;

    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _EmployerLegalProfileScreen(initialProfile: profile),
      ),
    );

    if (updated == true && mounted) {
      await _load();
    }
  }

  Future<void> _startIdentityVerification() async {
    if (_verifyingIdentity) return;
    setState(() => _verifyingIdentity = true);
    try {
      final result = await _service.startIdentitySession();
      final rawUrl = result['redirectUrl']?.toString();
      final uri = rawUrl == null ? null : Uri.tryParse(rawUrl);
      if (uri == null || uri.scheme != 'https') {
        throw StateError('Đường dẫn eKYC không hợp lệ.');
      }

      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        throw StateError('Không thể mở trang xác minh eKYC.');
      }
      _showMessage(
        result['message']?.toString() ??
            'Hoàn tất eKYC, sau đó kiểm tra trạng thái.',
      );
      await _load();
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể bắt đầu xác minh eKYC.',
        error: true,
      );
    } catch (error) {
      _showMessage(error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _verifyingIdentity = false);
    }
  }

  Future<void> _refreshIdentityVerification() async {
    if (_verifyingIdentity) return;
    setState(() => _verifyingIdentity = true);
    try {
      final result = await _service.refreshIdentitySession();
      await _load();
      if (mounted) {
        _showMessage(
          result['message']?.toString() ?? 'Đã cập nhật trạng thái eKYC.',
          error: result['verified'] != true && result['status'] == 'REJECTED',
        );
      }
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể kiểm tra trạng thái eKYC.',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _verifyingIdentity = false);
    }
  }

  // =====================================================
  // AVATAR UPLOAD & LOGOUT
  // =====================================================

  Future<void> _pickAndUploadAvatar() async {
    if (_uploadingAvatar) return;

    final file = await FilePicker.pickFile(
      type: FileType.image,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (file == null) return;

    final filePath = file.path;
    if (filePath == null) {
      _showMessage('Không thể đọc file ảnh đã chọn.', error: true);
      return;
    }

    final rawBytes = await File(filePath).readAsBytes();
    if (!mounted) return;

    final croppedPath = await AvatarCropScreen.open(
      context,
      imageBytes: rawBytes,
    );
    if (croppedPath == null || !mounted) return;

    final croppedSize = await File(croppedPath).length();
    if (croppedSize > 5 * 1024 * 1024) {
      _showMessage('Ảnh avatar không được vượt quá 5 MB.', error: true);
      return;
    }

    setState(() => _uploadingAvatar = true);
    try {
      final updated = await _service.uploadAvatar(croppedPath, 'avatar.png');
      if (!mounted) return;
      setState(() {
        _profile = updated;
      });
      _showMessage('Đã cập nhật ảnh đại diện.');
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể cập nhật ảnh đại diện.',
        error: true,
      );
    } catch (_) {
      _showMessage('Không thể cập nhật ảnh đại diện.', error: true);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text('Bạn có chắc chắn muốn đăng xuất khỏi tài khoản?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      widget.onLogout();
    }
  }

  // =====================================================
  // MESSAGES
  // =====================================================

  String? _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is List) return message.join(', ');
      return message?.toString();
    }
    return null;
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? Colors.red.shade700 : null,
          content: Text(message),
        ),
      );
  }

  // =====================================================
  // BUILD
  // =====================================================

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) return _buildError();

    final profile = _profile;
    if (profile == null) {
      return const Center(child: Text('Không tìm thấy hồ sơ Employer'));
    }

    final employerType = _text(profile['employerType']);
    if (employerType == null) return _buildTypeSelection(profile);

    final isCompany = employerType == 'COMPANY';
    final status = _text(profile['verificationStatus']) ?? 'UNVERIFIED';
    final phoneVerified = profile['phoneVerifiedAt'] != null;
    final personalVerified =
        phoneVerified && profile['identityVerifiedAt'] != null;

    final displayName = isCompany
        ? (_text(profile['companyName']) ?? 'Doanh nghiệp / Cửa hàng')
        : (_text(profile['contactName']) ??
        _text(profile['companyName']) ??
        'Nhà tuyển dụng cá nhân');

    final user = profile['user'];
    final email = user is Map ? _text(user['email']) : null;
    final phone = _text(profile['phone']);
    final address = _text(profile['address']);
    final taxCode = _text(profile['taxCode']);

    final accountComplete = _hasAccountComplete(profile, isCompany: isCompany);
    final companyDetailsComplete = _hasCompanyDetailsComplete(profile);
    final brandingHasContent = _hasBrandingContent(profile);

    final verification = isCompany
        ? _verificationStatus(status)
        : (
    personalVerified ? 'Đã xác minh' : 'Cần xác minh',
    personalVerified
        ? const Color(0xFF16A34A)
        : const Color(0xFFF97316),
    personalVerified
        ? Icons.check_circle_rounded
        : Icons.error_outline_rounded,
    );

    final canSwitchType = status != 'VERIFIED' && status != 'PENDING';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          // =================================================
          // HEADER CARD + QUICK SUMMARY
          // =================================================
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Builder(
                          builder: (context) {
                            final avatarUrl = ApiConstants.resolveUrl(
                              _text(profile['avatarUrl']),
                            );
                            return CircleAvatar(
                              radius: 31,
                              backgroundColor: const Color(0xFFF1F2F4),
                              backgroundImage: avatarUrl != null
                                  ? NetworkImage(avatarUrl)
                                  : null,
                              onBackgroundImageError:
                              avatarUrl != null ? (_, _) {} : null,
                              child: avatarUrl == null
                                  ? Icon(
                                isCompany
                                    ? Icons.business_outlined
                                    : Icons.person_outline,
                                color: Colors.grey.shade500,
                                size: 30,
                              )
                                  : null,
                            );
                          },
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: GestureDetector(
                            onTap:
                            _uploadingAvatar ? null : _pickAndUploadAvatar,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: _primary,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: _uploadingAvatar
                                  ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                                  : const Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  displayName,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if ((isCompany && status == 'VERIFIED') ||
                                  (!isCompany && personalVerified)) ...[
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.verified_rounded,
                                  color: Color(0xFF2563EB),
                                  size: 19,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: _primary.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isCompany
                                      ? 'Doanh nghiệp / Cửa hàng'
                                      : 'Cá nhân / Hộ gia đình',
                                  style: const TextStyle(
                                    color: _primary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (canSwitchType) ...[
                                const SizedBox(width: 8),
                                InkWell(
                                  onTap: () =>
                                      _confirmSwitchEmployerType(isCompany),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Đổi loại',
                                      style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 11.5,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (email != null ||
                    phone != null ||
                    address != null ||
                    (isCompany && taxCode != null)) ...[
                  const SizedBox(height: 14),
                  Divider(height: 1, color: Colors.grey.shade200),
                  const SizedBox(height: 12),
                  if (email != null)
                    _summaryInfoRow(Icons.email_outlined, email),
                  if (phone != null)
                    _summaryInfoRow(
                      Icons.phone_outlined,
                      phone,
                      badgeText: phoneVerified ? 'Đã xác minh SĐT' : null,
                    ),
                  if (isCompany && taxCode != null)
                    _summaryInfoRow(
                      Icons.numbers_rounded,
                      'MST: $taxCode',
                    ),
                  if (address != null)
                    _summaryInfoRow(Icons.location_on_outlined, address),
                ],
              ],
            ),
          ),

          // =================================================
          // STATUS NOTICE BANNERS (TAPPABLE)
          // =================================================
          if (isCompany && status == 'PENDING') ...[
            const SizedBox(height: 14),
            _profileNotice(
              icon: Icons.schedule_rounded,
              title: 'Hồ sơ doanh nghiệp đang chờ duyệt',
              message:
              'Thông tin pháp lý đang được Admin kiểm tra. Nhấn để xem chi tiết.',
              color: const Color(0xFFF59E0B),
              onTap: _showCompanyVerification,
            ),
          ] else if (isCompany && status == 'REJECTED') ...[
            const SizedBox(height: 14),
            _profileNotice(
              icon: Icons.error_outline_rounded,
              title: 'Hồ sơ pháp lý cần cập nhật',
              message:
              _text(profile['rejectionReason']) ??
                  'Nhấn để kiểm tra lại thông tin pháp lý và gửi yêu cầu mới.',
              color: const Color(0xFFDC2626),
              onTap: _showCompanyVerification,
            ),
          ] else if (isCompany && status == 'UNVERIFIED') ...[
            const SizedBox(height: 14),
            _profileNotice(
              icon: Icons.verified_user_outlined,
              title: 'Xác minh doanh nghiệp để nhận tích xanh',
              message:
              'Cập nhật mã số thuế và giấy phép kinh doanh để tăng uy tín với ứng viên.',
              color: const Color(0xFF2563EB),
              onTap: _showCompanyVerification,
            ),
          ] else if (!isCompany && !personalVerified) ...[
            const SizedBox(height: 14),
            _profileNotice(
              icon: Icons.verified_user_outlined,
              title: 'Hoàn thiện xác minh cá nhân',
              message:
              'Nhấn để xác minh số điện thoại và CCCD nhằm tăng độ tin cậy.',
              color: const Color(0xFFF59E0B),
              onTap: _handleIndividualVerification,
            ),
          ],

          const SizedBox(height: 20),

          // =================================================
          // MENU SECTIONS (NON-DUPLICATED)
          // =================================================
          if (isCompany)
            _profileMenuGroup([
              _profileMenuRow(
                title: 'Thông tin tài khoản',
                subtitle: 'Email, người liên hệ & số điện thoại',
                icon: Icons.person_outline_rounded,
                statusText: accountComplete ? 'Đã cập nhật' : 'Cần bổ sung',
                statusColor: accountComplete
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFF97316),
                statusIcon: accountComplete
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                onTap: () => _edit(_EmployerProfileSection.account),
              ),
              _profileMenuRow(
                title: 'Thông tin công ty',
                subtitle: 'Tên công ty, MST, quy mô & trụ sở',
                icon: Icons.business_outlined,
                statusText:
                companyDetailsComplete ? 'Đã cập nhật' : 'Cần bổ sung',
                statusColor: companyDetailsComplete
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFF97316),
                statusIcon: companyDetailsComplete
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                onTap: () => _edit(_EmployerProfileSection.details),
              ),
              _profileMenuRow(
                title: 'Hồ sơ pháp lý',
                subtitle: 'Tra cứu MST & giấy đăng ký kinh doanh',
                icon: Icons.description_outlined,
                statusText: verification.$1,
                statusColor: verification.$2,
                statusIcon: verification.$3,
                onTap: _showCompanyVerification,
              ),
              _profileMenuRow(
                title: 'Giới thiệu & Thương hiệu',
                subtitle: 'Website & mô tả doanh nghiệp',
                icon: Icons.campaign_outlined,
                statusText: brandingHasContent ? 'Đã cập nhật' : 'Tùy chọn',
                statusColor: brandingHasContent
                    ? const Color(0xFF16A34A)
                    : const Color(0xFF64748B),
                statusIcon: brandingHasContent
                    ? Icons.check_circle_rounded
                    : Icons.add_circle_outline_rounded,
                onTap: () => _edit(_EmployerProfileSection.branding),
                last: true,
              ),
            ])
          else
            _profileMenuGroup([
              _profileMenuRow(
                title: 'Thông tin cá nhân & liên hệ',
                subtitle: 'Họ tên, SĐT, địa chỉ & giới thiệu',
                icon: Icons.person_outline_rounded,
                statusText: accountComplete ? 'Đã cập nhật' : 'Cần bổ sung',
                statusColor: accountComplete
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFF97316),
                statusIcon: accountComplete
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                onTap: () => _edit(_EmployerProfileSection.account),
              ),
              _profileMenuRow(
                title: 'Xác minh CCCD & số điện thoại',
                subtitle: personalVerified
                    ? 'Tài khoản đã xác thực danh tính'
                    : 'Xác thực OTP & eKYC CCCD',
                icon: Icons.verified_user_outlined,
                statusText: verification.$1,
                statusColor: verification.$2,
                statusIcon: verification.$3,
                onTap: _handleIndividualVerification,
                last: true,
              ),
            ]),

          const SizedBox(height: 20),

          // =================================================
          // LOGOUT BUTTON
          // =================================================
          OutlinedButton.icon(
            onPressed: _confirmLogout,
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
              side: BorderSide(
                color: const Color(0xFFDC2626).withValues(alpha: 0.35),
              ),
              backgroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.logout_rounded, size: 20),
            label: const Text(
              'Đăng xuất',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // UI HELPERS
  // =====================================================

  Widget _summaryInfoRow(IconData icon, String text, {String? badgeText}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey.shade600),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.grey.shade800, fontSize: 13),
            ),
          ),
          if (badgeText != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                badgeText,
                style: const TextStyle(
                  color: Color(0xFF16A34A),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            Text(_error!),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeSelection(Map<String, dynamic> profile) {
    final name =
        _text(profile['contactName']) ??
            _text(profile['companyName']) ??
            'tài khoản của bạn';

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.grey.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.business_center_outlined,
                color: _primary,
                size: 34,
              ),
              const SizedBox(height: 12),
              Text(
                'Chọn loại nhà tuyển dụng',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                'Hồ sơ $name chưa được phân loại. Chọn đúng loại để tiếp tục; dữ liệu và tin tuyển dụng hiện tại sẽ được giữ nguyên.',
                style: TextStyle(color: Colors.grey.shade700),
              ),
              const SizedBox(height: 16),
              _profileAction(
                title: 'Cá nhân / Hộ gia đình',
                subtitle: 'Dành cho cá nhân tuyển dụng',
                icon: Icons.person_outline_rounded,
                status: 'Chọn',
                statusColor: _primary,
                onTap: () => _chooseEmployerType('INDIVIDUAL'),
              ),
              _profileAction(
                title: 'Doanh nghiệp / Cửa hàng',
                subtitle: 'Dành cho công ty, cửa hàng, tổ chức',
                icon: Icons.storefront_outlined,
                status: 'Chọn',
                statusColor: _primary,
                onTap: () => _chooseEmployerType('COMPANY'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileAction({
    required String title,
    required String subtitle,
    required IconData icon,
    required String status,
    required Color statusColor,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: _primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: _primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              status,
              style: TextStyle(
                color: statusColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }

  Widget _profileNotice({
    required IconData icon,
    required String title,
    required String message,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Material(
      color: color.withValues(alpha: 0.09),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: color),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileMenuGroup(List<Widget> rows) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(children: rows),
    );
  }

  Widget _profileMenuRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required String statusText,
    required Color statusColor,
    required IconData statusIcon,
    required VoidCallback onTap,
    bool last = false,
  }) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          leading: Icon(icon, color: Colors.grey.shade600, size: 26),
          title: Text(
            title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: statusText,
                child: Icon(statusIcon, color: statusColor, size: 19),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: Colors.grey.shade500),
            ],
          ),
          onTap: onTap,
        ),
        if (!last) Divider(height: 1, color: Colors.grey.shade200),
      ],
    );
  }

  String? _text(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  (String, Color, IconData) _verificationStatus(String status) {
    switch (status) {
      case 'PENDING':
        return (
        'Đang chờ xác minh',
        const Color(0xFFF59E0B),
        Icons.hourglass_top_rounded,
        );
      case 'VERIFIED':
        return (
        'Đã xác minh',
        const Color(0xFF16A34A),
        Icons.check_circle_rounded,
        );
      case 'REJECTED':
        return (
        'Bị từ chối',
        const Color(0xFFDC2626),
        Icons.cancel_rounded,
        );
      default:
        return (
        'Chưa xác minh',
        const Color(0xFFF97316),
        Icons.error_outline_rounded,
        );
    }
  }
}

// =========================================================
// EDIT PROFILE SCREEN
// =========================================================

class _EmployerProfileEditScreen extends StatefulWidget {
  const _EmployerProfileEditScreen({
    required this.profile,
    required this.section,
  });

  final Map<String, dynamic> profile;
  final _EmployerProfileSection section;

  @override
  State<_EmployerProfileEditScreen> createState() =>
      _EmployerProfileEditScreenState();
}

class _EmployerProfileEditScreenState
    extends State<_EmployerProfileEditScreen> {
  static const Color _primary = Color(0xFF5B2BBF);

  final EmployerProfileService _service = EmployerProfileService();
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _companyNameController;
  late final TextEditingController _contactNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _taxCodeController;
  late final TextEditingController _industryController;
  late final TextEditingController _companySizeController;
  late final TextEditingController _websiteController;

  bool _saving = false;

  bool get _isCompany =>
      widget.profile['employerType']?.toString() == 'COMPANY';

  @override
  void initState() {
    super.initState();

    _companyNameController = TextEditingController(text: _value('companyName'));
    _contactNameController = TextEditingController(
      text: _value('contactName').isNotEmpty
          ? _value('contactName')
          : (!_isCompany ? _value('companyName') : ''),
    );
    _phoneController = TextEditingController(text: _value('phone'));
    _addressController = TextEditingController(text: _value('address'));
    _descriptionController = TextEditingController(text: _value('description'));
    _taxCodeController = TextEditingController(text: _value('taxCode'));
    _industryController = TextEditingController(text: _value('industry'));
    _companySizeController = TextEditingController(text: _value('companySize'));
    _websiteController = TextEditingController(text: _value('website'));
  }

  @override
  void dispose() {
    _companyNameController.dispose();
    _contactNameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _taxCodeController.dispose();
    _industryController.dispose();
    _companySizeController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  String _value(String key) {
    return widget.profile[key]?.toString() ?? '';
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);

    try {
      final isAccount = widget.section == _EmployerProfileSection.account;
      final isDetails = widget.section == _EmployerProfileSection.details;
      final isBranding = widget.section == _EmployerProfileSection.branding;

      if (_isCompany) {
        if (isAccount) {
          await _service.updateProfile(
            contactName: _contactNameController.text.trim(),
            phone: _phoneController.text.trim(),
          );
        } else if (isDetails) {
          await _service.updateProfile(
            companyName: _companyNameController.text.trim(),
            taxCode: _taxCodeController.text.trim(),
            companySize: _companySizeController.text.trim(),
            address: _addressController.text.trim(),
            industry: _industryController.text.trim(),
          );
        } else if (isBranding) {
          await _service.updateProfile(
            website: _websiteController.text.trim(),
            description: _descriptionController.text.trim(),
          );
        }
      } else {
        // Cá nhân / Hộ gia đình: lưu gọn vào đúng các trường cá nhân, không ghi đè companyName
        await _service.updateProfile(
          contactName: _contactNameController.text.trim(),
          phone: _phoneController.text.trim(),
          address: _addressController.text.trim(),
          description: _descriptionController.text.trim(),
        );
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cập nhật hồ sơ thành công')),
      );

      Navigator.pop(context, true);
    } on DioException catch (error) {
      if (!mounted) return;

      final data = error.response?.data;
      String message = 'Không thể cập nhật hồ sơ';
      if (data is Map && data['message'] != null) {
        final raw = data['message'];
        message = raw is List ? raw.join(', ') : raw.toString();
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status =
        widget.profile['verificationStatus']?.toString() ?? 'UNVERIFIED';
    final user = widget.profile['user'];
    final email = user is Map ? user['email']?.toString() ?? '' : '';

    final isAccount = widget.section == _EmployerProfileSection.account;
    final isDetails = widget.section == _EmployerProfileSection.details;
    final isBranding = widget.section == _EmployerProfileSection.branding;

    final title = !_isCompany
        ? 'Thông tin cá nhân & liên hệ'
        : isAccount
        ? 'Thông tin tài khoản'
        : isBranding
        ? 'Giới thiệu & Thương hiệu'
        : 'Thông tin công ty';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(title),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (isAccount) ...[
              TextFormField(
                initialValue: email,
                readOnly: true,
                decoration: const InputDecoration(
                  labelText: 'Email đăng nhập',
                  prefixIcon: Icon(Icons.email_outlined),
                  helperText: 'Email tài khoản không thể thay đổi tại đây.',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 13),
            ],
            if (_isCompany && status == 'VERIFIED' && isDetails) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Thay đổi thông tin pháp lý có thể yêu cầu xác minh lại.',
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (!_isCompany) ...[
              _field(
                controller: _contactNameController,
                label: 'Họ và tên *',
                icon: Icons.person_outline_rounded,
                validator: _required,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _phoneController,
                label: 'Số điện thoại *',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                validator: _phoneValidator,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _addressController,
                label: 'Địa chỉ *',
                icon: Icons.location_on_outlined,
                validator: _required,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _descriptionController,
                label: 'Giới thiệu ngắn',
                hint: 'Mô tả ngắn về bạn hoặc nhu cầu tuyển dụng...',
                icon: Icons.description_outlined,
                minLines: 4,
                maxLines: 7,
              ),
            ] else if (isAccount) ...[
              _field(
                controller: _contactNameController,
                label: 'Họ và tên người liên hệ *',
                icon: Icons.person_outline_rounded,
                validator: _required,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _phoneController,
                label: 'Số điện thoại *',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                validator: _phoneValidator,
              ),
            ] else if (isDetails) ...[
              _field(
                controller: _companyNameController,
                label: 'Tên công ty / cửa hàng *',
                icon: Icons.business_outlined,
                validator: _required,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _taxCodeController,
                label: 'Mã số thuế *',
                hint: 'Ví dụ: 0312345678 hoặc 0312345678-001',
                icon: Icons.numbers_rounded,
                keyboardType: TextInputType.text,
                validator: _taxCodeValidator,
              ),
              const SizedBox(height: 13),
              DropdownButtonFormField<String>(
                initialValue: _companySizeController.text.isEmpty
                    ? null
                    : _companySizeController.text,
                decoration: const InputDecoration(
                  labelText: 'Quy mô nhân sự *',
                  prefixIcon: Icon(Icons.groups_2_outlined),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(),
                ),
                items: [
                  if (_companySizeController.text.isNotEmpty &&
                      !const [
                        '1-10 nhân viên',
                        '11-50 nhân viên',
                        '51-200 nhân viên',
                        'Trên 200 nhân viên',
                      ].contains(_companySizeController.text))
                    DropdownMenuItem(
                      value: _companySizeController.text,
                      child: Text(_companySizeController.text),
                    ),
                  ...const [
                    '1-10 nhân viên',
                    '11-50 nhân viên',
                    '51-200 nhân viên',
                    'Trên 200 nhân viên',
                  ].map(
                        (size) => DropdownMenuItem(value: size, child: Text(size)),
                  ),
                ],
                validator: (value) =>
                value == null ? 'Vui lòng chọn quy mô nhân sự' : null,
                onChanged: (value) {
                  if (value != null) _companySizeController.text = value;
                },
              ),
              const SizedBox(height: 13),
              _field(
                controller: _addressController,
                label: 'Trụ sở công ty *',
                icon: Icons.location_on_outlined,
                validator: _required,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _industryController,
                label: 'Lĩnh vực hoạt động',
                icon: Icons.category_outlined,
              ),
            ] else if (isBranding) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: _primary,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Để đổi logo công ty, hãy nhấn biểu tượng máy ảnh trên ảnh đại diện ở màn hình Hồ sơ.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.grey.shade700,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _field(
                controller: _websiteController,
                label: 'Website công ty',
                icon: Icons.language_rounded,
                keyboardType: TextInputType.url,
                hint: 'https://example.com',
                validator: _websiteValidator,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _descriptionController,
                label: 'Giới thiệu doanh nghiệp',
                icon: Icons.description_outlined,
                minLines: 5,
                maxLines: 8,
              ),
            ],
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 54),
                backgroundColor: _primary,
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
                  : const Icon(Icons.save_outlined),
              label: const Text('Lưu thông tin'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    int minLines = 1,
    int maxLines = 1,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      minLines: minLines,
      maxLines: maxLines,
      validator: validator,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  String? _required(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Không được để trống';
    }
    return null;
  }

  String? _phoneValidator(String? value) {
    final required = _required(value);
    if (required != null) return required;
    if (!RegExp(r'^(?:0\d{9}|\+84\d{9})$').hasMatch(value!.trim())) {
      return 'Số điện thoại Việt Nam không hợp lệ';
    }
    return null;
  }

  String? _taxCodeValidator(String? value) {
    final required = _required(value);
    if (required != null) return required;
    if (!RegExp(r'^\d{10}(?:-\d{3})?$').hasMatch(value!.trim())) {
      return 'Mã số thuế gồm 10 chữ số (hoặc 10 chữ số kèm -XXX)';
    }
    return null;
  }

  String? _websiteValidator(String? value) {
    final url = value?.trim() ?? '';
    if (url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !{'http', 'https'}.contains(uri.scheme) ||
        uri.host.isEmpty) {
      return 'Nhập website hợp lệ, bắt đầu bằng https://';
    }
    return null;
  }
}

// =========================================================
// LEGAL PROFILE SCREEN (STATEFUL & REACTIVE)
// =========================================================

class _EmployerLegalProfileScreen extends StatefulWidget {
  const _EmployerLegalProfileScreen({required this.initialProfile});

  final Map<String, dynamic> initialProfile;

  @override
  State<_EmployerLegalProfileScreen> createState() =>
      _EmployerLegalProfileScreenState();
}

class _EmployerLegalProfileScreenState
    extends State<_EmployerLegalProfileScreen> {
  final EmployerProfileService _service = EmployerProfileService();

  late Map<String, dynamic> _profile;
  bool _changed = false;
  bool _lookingUpTax = false;
  bool _submitting = false;
  bool _downloadingLicense = false;

  @override
  void initState() {
    super.initState();
    _profile = Map<String, dynamic>.from(widget.initialProfile);
  }

  String? _text(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  String get _status => _text(_profile['verificationStatus']) ?? 'UNVERIFIED';
  String? get _rejectionReason => _text(_profile['rejectionReason']);
  String? get _taxCode => _text(_profile['taxCode']);
  bool get _licenseUploaded => _text(_profile['businessLicense']) != null;
  bool get _canSubmit => _status == 'UNVERIFIED' || _status == 'REJECTED';

  Future<void> _reloadProfile() async {
    try {
      final latest = await _service.getProfile();
      if (!mounted) return;
      setState(() {
        _profile = latest;
      });
    } catch (error) {
      debugPrint('Reload legal profile failed: $error');
    }
  }

  Future<void> _editCompanyDetails() async {
    if (_status == 'PENDING') {
      _showMessage(
        'Hồ sơ đang chờ Admin xử lý; thông tin pháp lý công ty đang tạm khóa.',
      );
      return;
    }

    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _EmployerProfileEditScreen(
          profile: _profile,
          section: _EmployerProfileSection.details,
        ),
      ),
    );

    if (updated == true && mounted) {
      _changed = true;
      await _reloadProfile();
    }
  }

  Future<void> _lookupTaxCode() async {
    final code = _taxCode;
    if (_lookingUpTax || code == null) return;

    setState(() => _lookingUpTax = true);
    try {
      final result = await _service.lookupTaxCode(code);
      _changed = true;
      await _reloadProfile();
      if (mounted) {
        _showMessage(
          result['message']?.toString() ?? 'Đã tra cứu mã số thuế.',
          error: result['active'] != true,
        );
      }
    } on DioException catch (error) {
      if (mounted) {
        _showMessage(
          _dioMessage(error) ?? 'Không thể tra cứu mã số thuế.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _lookingUpTax = false);
    }
  }

  Future<void> _downloadBusinessLicense() async {
    if (_downloadingLicense) return;
    setState(() => _downloadingLicense = true);
    try {
      final bytes = await _service.downloadBusinessLicense();
      final storedName = _text(_profile['businessLicense']);
      final storedExtension = storedName?.split('.').last.toLowerCase();
      final extension =
      const {'pdf', 'jpg', 'jpeg', 'png'}.contains(storedExtension)
          ? storedExtension!
          : 'pdf';
      final mimeType = switch (extension) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        _ => 'application/pdf',
      };
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Lưu giấy phép kinh doanh',
        fileName: 'giay-phep-kinh-doanh.$extension',
        bytes: Uint8List.fromList(bytes),
        mimeType: mimeType,
        type: FileType.custom,
        allowedExtensions: [extension],
      );
      if (savedPath != null && mounted) {
        _showMessage('Đã lưu giấy phép kinh doanh.');
      }
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể tải giấy phép kinh doanh.',
        error: true,
      );
    } on MissingPluginException catch (error) {
      _showMessage(
        error.message ?? 'Tính năng lưu tệp không khả dụng trên thiết bị này.',
        error: true,
      );
    } on PlatformException catch (error) {
      _showMessage(
        error.message ?? 'Không thể lưu giấy phép kinh doanh.',
        error: true,
      );
    } on StateError catch (error) {
      _showMessage(error.message, error: true);
    } finally {
      if (mounted) setState(() => _downloadingLicense = false);
    }
  }

  Future<void> _submitVerification() async {
    if (_submitting) return;

    final code = _taxCode;
    if (code == null || code.isEmpty) {
      _showMessage('Hãy cập nhật mã số thuế trước.', error: true);
      return;
    }

    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (file == null) return;

    final filePath = file.path;
    if (filePath == null) {
      _showMessage('Không thể đọc giấy phép đã chọn.', error: true);
      return;
    }

    final fileSize = file.lengthSync() ?? await file.length();
    if (fileSize == null || fileSize > 5 * 1024 * 1024) {
      _showMessage('Giấy phép phải nhỏ hơn hoặc bằng 5 MB.', error: true);
      return;
    }

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Gửi yêu cầu xác minh'),
        content: const Text(
          'Tải lên giấy phép kinh doanh để Admin kiểm tra và cấp tích xanh. Tin đã đăng vẫn hoạt động trong thời gian chờ duyệt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Gửi'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      final updatedProfile = await _service.submitVerification(
        taxCode: code,
        filePath: filePath,
        fileName: file.name,
      );
      if (!mounted) return;

      setState(() {
        _profile = updatedProfile;
        _changed = true;
      });
      _showMessage('Đã gửi yêu cầu xác minh.');
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể gửi yêu cầu xác minh.',
        error: true,
      );
    } catch (_) {
      _showMessage('Không thể gửi yêu cầu xác minh.', error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String? _dioMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final message = data['message'];
      if (message is List) return message.join(', ');
      return message?.toString();
    }
    return null;
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: error ? Colors.red.shade700 : null,
          content: Text(message),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (_status) {
      'PENDING' => (
      'Đang chờ Admin xác minh',
      const Color(0xFFF59E0B),
      Icons.schedule_rounded,
      ),
      'VERIFIED' => (
      'Doanh nghiệp đã xác minh',
      const Color(0xFF16A34A),
      Icons.verified_rounded,
      ),
      'REJECTED' => (
      'Cần cập nhật hồ sơ',
      const Color(0xFFDC2626),
      Icons.error_outline_rounded,
      ),
      _ => ('Chưa xác minh', const Color(0xFFF97316), Icons.shield_outlined),
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_changed);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F7FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          title: const Text('Hồ sơ pháp lý'),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Hoàn tất xác minh doanh nghiệp để tăng độ tin cậy cho tin tuyển dụng.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(icon, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_status == 'REJECTED' &&
                            _rejectionReason != null) ...[
                          const SizedBox(height: 5),
                          Text(_rejectionReason!),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Mã số thuế',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _taxCode ?? 'Chưa cập nhật mã số thuế',
                      style: TextStyle(
                        fontWeight: _taxCode != null
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: _taxCode != null
                            ? Colors.black87
                            : Colors.grey.shade600,
                      ),
                    ),
                  ),
                  if (_taxCode != null && _status != 'PENDING')
                    TextButton(
                      onPressed: _editCompanyDetails,
                      child: const Text('Sửa'),
                    ),
                  TextButton(
                    onPressed: _lookingUpTax
                        ? null
                        : (_taxCode == null
                        ? _editCompanyDetails
                        : _lookupTaxCode),
                    child: _lookingUpTax
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : Text(_taxCode == null ? 'Cập nhật' : 'Tra cứu'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Giấy đăng ký kinh doanh',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Column(
                children: [
                  Text(
                    _licenseUploaded
                        ? 'Đã tải giấy phép lên. Bạn có thể tải xuống hoặc gửi bản cập nhật.'
                        : 'Tải lên giấy phép kinh doanh (PDF, JPG, PNG tối đa 5 MB) để Admin kiểm tra.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey.shade700, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      if (_licenseUploaded)
                        OutlinedButton.icon(
                          onPressed: _downloadingLicense
                              ? null
                              : _downloadBusinessLicense,
                          icon: _downloadingLicense
                              ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                              : const Icon(Icons.download_outlined),
                          label: const Text('Tải hồ sơ đã gửi'),
                        ),
                      if (_canSubmit)
                        FilledButton.icon(
                          onPressed: (_taxCode == null || _submitting)
                              ? null
                              : _submitVerification,
                          icon: _submitting
                              ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                              : const Icon(Icons.upload_file_outlined),
                          label: Text(
                            _licenseUploaded
                                ? 'Gửi lại hồ sơ'
                                : 'Chọn giấy phép',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_taxCode == null && _canSubmit) ...[
              const SizedBox(height: 10),
              Text(
                'Cần cập nhật mã số thuế trước khi tải lên giấy phép.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 22),
            if (_status == 'PENDING')
              const Text(
                'Tin tuyển dụng hiện tại vẫn hoạt động trong thời gian chờ duyệt.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF64748B)),
              ),
          ],
        ),
      ),
    );
  }
}
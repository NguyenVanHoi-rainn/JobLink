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

class _ProvinceOption {
  const _ProvinceOption({
    required this.name,
    this.mergedNote,
    this.aliases = const [],
  });

  final String name;
  final String? mergedNote;
  final List<String> aliases;
}

const List<_ProvinceOption> _vietnamProvincesAfterMerger = [
  _ProvinceOption(
    name: 'TP. Hồ Chí Minh',
    mergedNote: 'Gồm TP.HCM, Bình Dương, Bà Rịa - Vũng Tàu cũ',
    aliases: [
      'Hồ Chí Minh',
      'TP.HCM',
      'TPHCM',
      'Bình Dương',
      'Bà Rịa - Vũng Tàu',
      'Bà Rịa Vũng Tàu',
    ],
  ),
  _ProvinceOption(
    name: 'TP. Hà Nội',
    aliases: ['Hà Nội'],
  ),
  _ProvinceOption(
    name: 'TP. Đà Nẵng',
    mergedNote: 'Gồm Đà Nẵng, Quảng Nam cũ',
    aliases: ['Đà Nẵng', 'Quảng Nam'],
  ),
  _ProvinceOption(
    name: 'TP. Hải Phòng',
    mergedNote: 'Gồm Hải Phòng, Hải Dương cũ',
    aliases: ['Hải Phòng', 'Hải Dương'],
  ),
  _ProvinceOption(
    name: 'TP. Cần Thơ',
    mergedNote: 'Gồm Cần Thơ, Sóc Trăng, Hậu Giang cũ',
    aliases: ['Cần Thơ', 'Sóc Trăng', 'Hậu Giang'],
  ),
  _ProvinceOption(
    name: 'TP. Huế',
    aliases: ['Huế', 'Thừa Thiên Huế'],
  ),
  _ProvinceOption(
    name: 'An Giang',
    mergedNote: 'Gồm An Giang, Kiên Giang cũ',
    aliases: ['Kiên Giang'],
  ),
  _ProvinceOption(
    name: 'Bắc Ninh',
    mergedNote: 'Gồm Bắc Ninh, Bắc Giang cũ',
    aliases: ['Bắc Giang'],
  ),
  _ProvinceOption(
    name: 'Cà Mau',
    mergedNote: 'Gồm Cà Mau, Bạc Liêu cũ',
    aliases: ['Bạc Liêu'],
  ),
  _ProvinceOption(name: 'Cao Bằng'),
  _ProvinceOption(
    name: 'Đắk Lắk',
    mergedNote: 'Gồm Đắk Lắk, Phú Yên cũ',
    aliases: ['Phú Yên'],
  ),
  _ProvinceOption(name: 'Điện Biên'),
  _ProvinceOption(
    name: 'Đồng Nai',
    mergedNote: 'Gồm Đồng Nai, Bình Phước cũ',
    aliases: ['Bình Phước'],
  ),
  _ProvinceOption(
    name: 'Đồng Tháp',
    mergedNote: 'Gồm Đồng Tháp, Tiền Giang cũ',
    aliases: ['Tiền Giang'],
  ),
  _ProvinceOption(
    name: 'Gia Lai',
    mergedNote: 'Gồm Gia Lai, Bình Định cũ',
    aliases: ['Bình Định'],
  ),
  _ProvinceOption(name: 'Hà Tĩnh'),
  _ProvinceOption(
    name: 'Hưng Yên',
    mergedNote: 'Gồm Hưng Yên, Thái Bình cũ',
    aliases: ['Thái Bình'],
  ),
  _ProvinceOption(
    name: 'Khánh Hòa',
    mergedNote: 'Gồm Khánh Hòa, Ninh Thuận cũ',
    aliases: ['Ninh Thuận'],
  ),
  _ProvinceOption(name: 'Lai Châu'),
  _ProvinceOption(
    name: 'Lâm Đồng',
    mergedNote: 'Gồm Lâm Đồng, Đắk Nông, Bình Thuận cũ',
    aliases: ['Đắk Nông', 'Bình Thuận'],
  ),
  _ProvinceOption(name: 'Lạng Sơn'),
  _ProvinceOption(
    name: 'Lào Cai',
    mergedNote: 'Gồm Lào Cai, Yên Bái cũ',
    aliases: ['Yên Bái'],
  ),
  _ProvinceOption(name: 'Nghệ An'),
  _ProvinceOption(
    name: 'Ninh Bình',
    mergedNote: 'Gồm Ninh Bình, Hà Nam, Nam Định cũ',
    aliases: ['Hà Nam', 'Nam Định'],
  ),
  _ProvinceOption(
    name: 'Phú Thọ',
    mergedNote: 'Gồm Phú Thọ, Vĩnh Phúc, Hòa Bình cũ',
    aliases: ['Vĩnh Phúc', 'Hòa Bình'],
  ),
  _ProvinceOption(
    name: 'Quảng Ngãi',
    mergedNote: 'Gồm Quảng Ngãi, Kon Tum cũ',
    aliases: ['Kon Tum'],
  ),
  _ProvinceOption(name: 'Quảng Ninh'),
  _ProvinceOption(
    name: 'Quảng Trị',
    mergedNote: 'Gồm Quảng Trị, Quảng Bình cũ',
    aliases: ['Quảng Bình'],
  ),
  _ProvinceOption(name: 'Sơn La'),
  _ProvinceOption(
    name: 'Tây Ninh',
    mergedNote: 'Gồm Tây Ninh, Long An cũ',
    aliases: ['Long An'],
  ),
  _ProvinceOption(
    name: 'Thái Nguyên',
    mergedNote: 'Gồm Thái Nguyên, Bắc Kạn cũ',
    aliases: ['Bắc Kạn'],
  ),
  _ProvinceOption(name: 'Thanh Hóa'),
  _ProvinceOption(
    name: 'Tuyên Quang',
    mergedNote: 'Gồm Tuyên Quang, Hà Giang cũ',
    aliases: ['Hà Giang'],
  ),
  _ProvinceOption(
    name: 'Vĩnh Long',
    mergedNote: 'Gồm Vĩnh Long, Bến Tre, Trà Vinh cũ',
    aliases: ['Bến Tre', 'Trà Vinh'],
  ),
];

const List<String> _companySizeOptions = [
  '1-10 nhân viên',
  '11-50 nhân viên',
  '51-200 nhân viên',
  '201-500 nhân viên',
  'Trên 500 nhân viên',
];

const List<String> _suggestedIndustries = [
  'Nhà hàng - Quán cà phê (F&B)',
  'Bán lẻ - Cửa hàng',
  'Kho vận - Giao nhận',
  'Sự kiện - Tiếp thị',
  'Giáo dục - Đào tạo',
  'Văn phòng - Hành chính',
  'Công nghệ thông tin',
  'Khách sạn - Du lịch',
  'Xây dựng - Kỹ thuật',
  'Sản xuất - Chế biến',
  'Tài chính - Bảo hiểm - BĐS',
];

class EmployerProfileScreen extends StatefulWidget {
  const EmployerProfileScreen({super.key, required this.onLogout});

  final VoidCallback onLogout;

  @override
  State<EmployerProfileScreen> createState() => _EmployerProfileScreenState();
}

class _EmployerProfileScreenState extends State<EmployerProfileScreen> {
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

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
        'Hồ sơ đang chờ Admin xử lý; thông tin công ty đang tạm khóa.',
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
    final targetLabel =
    isCompany ? 'Cá nhân / Hộ gia đình' : 'Doanh nghiệp / Cửa hàng';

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
            style: FilledButton.styleFrom(backgroundColor: _primary),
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
              style: FilledButton.styleFrom(backgroundColor: _primary),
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

    final hasName = _text(profile['contactName']) != null ||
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
    return ColoredBox(
      color: _background,
      child: SafeArea(
        bottom: false,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) return _buildError();

    final profile = _profile;
    if (profile == null) {
      return const Center(
        child: Text(
          'Không tìm thấy hồ sơ Employer',
          style: TextStyle(color: Color(0xFF64748B)),
        ),
      );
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
        : const Color(0xFFD97706),
    personalVerified
        ? Icons.check_circle_rounded
        : Icons.error_outline_rounded,
    );

    final canSwitchType = status != 'VERIFIED' && status != 'PENDING';

    return RefreshIndicator(
      color: _primary,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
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
                            return Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFE2E8F0),
                                  width: 1.5,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 30,
                                backgroundColor: const Color(0xFFF1F5F9),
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
                                  color: const Color(0xFF64748B),
                                  size: 28,
                                )
                                    : null,
                              ),
                            );
                          },
                        ),
                        Positioned(
                          right: -3,
                          bottom: -3,
                          child: GestureDetector(
                            onTap:
                            _uploadingAvatar ? null : _pickAndUploadAvatar,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: _primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: _uploadingAvatar
                                  ? const Padding(
                                padding: EdgeInsets.all(5),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                                  : const Icon(
                                Icons.camera_alt_rounded,
                                color: Colors.white,
                                size: 13.5,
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
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              if ((isCompany && status == 'VERIFIED') ||
                                  (!isCompany && personalVerified)) ...[
                                const SizedBox(width: 5),
                                const Icon(
                                  Icons.verified_rounded,
                                  color: _primary,
                                  size: 18,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF6FF),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  isCompany
                                      ? 'Doanh nghiệp / Cửa hàng'
                                      : 'Cá nhân / Hộ gia đình',
                                  style: const TextStyle(
                                    color: _primary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (canSwitchType)
                                InkWell(
                                  onTap: () =>
                                      _confirmSwitchEmployerType(isCompany),
                                  borderRadius: BorderRadius.circular(6),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      'Đổi loại',
                                      style: TextStyle(
                                        color: Color(0xFF64748B),
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ),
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
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                  ),
                  if (email != null)
                    _summaryInfoRow(Icons.email_outlined, email),
                  if (phone != null)
                    _summaryInfoRow(
                      Icons.phone_outlined,
                      phone,
                      verified: phoneVerified,
                    ),
                  if (isCompany && taxCode != null)
                    _summaryInfoRow(
                      Icons.numbers_rounded,
                      'MST: $taxCode',
                    ),
                  if (address != null)
                    _summaryInfoRow(
                      Icons.location_on_outlined,
                      address,
                      isLast: true,
                    ),
                ],
              ],
            ),
          ),
          if (isCompany && status == 'PENDING') ...[
            const SizedBox(height: 12),
            _profileNotice(
              icon: Icons.schedule_rounded,
              title: 'Hồ sơ doanh nghiệp đang chờ duyệt',
              message:
              'Thông tin pháp lý đang được Admin kiểm tra. Nhấn để xem chi tiết.',
              color: const Color(0xFFD97706),
              onTap: _showCompanyVerification,
            ),
          ] else if (isCompany && status == 'REJECTED') ...[
            const SizedBox(height: 12),
            _profileNotice(
              icon: Icons.error_outline_rounded,
              title: 'Hồ sơ pháp lý cần cập nhật',
              message: _text(profile['rejectionReason']) ??
                  'Nhấn để kiểm tra lại giấy tờ pháp lý và gửi yêu cầu mới.',
              color: const Color(0xFFDC2626),
              onTap: _showCompanyVerification,
            ),
          ] else if (isCompany && status == 'UNVERIFIED') ...[
            const SizedBox(height: 12),
            _profileNotice(
              icon: Icons.verified_user_outlined,
              title: 'Xác minh doanh nghiệp để nhận tích xanh',
              message:
              'Bổ sung giấy đăng ký kinh doanh hoặc giấy ủy quyền để tăng uy tín với ứng viên.',
              color: _primary,
              onTap: _showCompanyVerification,
            ),
          ] else if (!isCompany && !personalVerified) ...[
            const SizedBox(height: 12),
            _profileNotice(
              icon: Icons.verified_user_outlined,
              title: 'Hoàn thiện xác minh cá nhân',
              message:
              'Nhấn để xác minh số điện thoại và CCCD nhằm tăng độ tin cậy.',
              color: const Color(0xFFD97706),
              onTap: _handleIndividualVerification,
            ),
          ],
          const SizedBox(height: 14),
          if (isCompany)
            _profileMenuGroup([
              _profileMenuRow(
                title: 'Thông tin tài khoản',
                subtitle: 'Email, người liên hệ & số điện thoại',
                icon: Icons.person_outline_rounded,
                statusColor: accountComplete
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFD97706),
                statusIcon: accountComplete
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                onTap: () => _edit(_EmployerProfileSection.account),
              ),
              _profileMenuRow(
                title: 'Thông tin công ty',
                subtitle: 'Tên công ty, MST, quy mô, tỉnh thành & trụ sở',
                icon: Icons.business_outlined,
                statusColor: companyDetailsComplete
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFD97706),
                statusIcon: companyDetailsComplete
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                onTap: () => _edit(_EmployerProfileSection.details),
              ),
              _profileMenuRow(
                title: 'Hồ sơ pháp lý',
                subtitle: 'Giấy ĐKKD & giấy ủy quyền xác thực',
                icon: Icons.description_outlined,
                statusColor: verification.$2,
                statusIcon: verification.$3,
                onTap: _showCompanyVerification,
              ),
              _profileMenuRow(
                title: 'Giới thiệu & Thương hiệu',
                subtitle: 'Website & mô tả doanh nghiệp',
                icon: Icons.campaign_outlined,
                statusColor: brandingHasContent
                    ? const Color(0xFF16A34A)
                    : const Color(0xFF94A3B8),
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
                statusColor: accountComplete
                    ? const Color(0xFF16A34A)
                    : const Color(0xFFD97706),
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
                statusColor: verification.$2,
                statusIcon: verification.$3,
                onTap: _handleIndividualVerification,
                last: true,
              ),
            ]),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: _confirmLogout,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFDC2626),
                side: const BorderSide(color: Color(0xFFFECACA)),
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.logout_rounded, size: 19),
              label: const Text(
                'Đăng xuất',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryInfoRow(
      IconData icon,
      String text, {
        bool verified = false,
        bool isLast = false,
      }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        children: [
          Icon(icon, size: 15.5, color: const Color(0xFF64748B)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF334155),
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (verified) ...[
            const SizedBox(width: 6),
            const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF16A34A),
              size: 16,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildError() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 44,
                color: Colors.redAccent,
              ),
              const SizedBox(height: 12),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTypeSelection(Map<String, dynamic> profile) {
    final name = _text(profile['contactName']) ??
        _text(profile['companyName']) ??
        'tài khoản của bạn';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.business_center_outlined,
                  color: _primary,
                  size: 24,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Chọn loại nhà tuyển dụng',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Hồ sơ $name chưa được phân loại. Chọn đúng loại để tiếp tục; dữ liệu và tin tuyển dụng hiện tại sẽ được giữ nguyên.',
                style: const TextStyle(
                  color: Color(0xFF64748B),
                  fontSize: 13,
                  height: 1.4,
                ),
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
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: _primary, size: 21),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14.5,
            color: Color(0xFF0F172A),
          ),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              status,
              style: TextStyle(
                color: statusColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: statusColor),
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
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: color,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message,
                      style: const TextStyle(
                        color: Color(0xFF475569),
                        fontSize: 12.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.chevron_right_rounded, color: color, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileMenuGroup(List<Widget> rows) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(children: rows),
    );
  }

  Widget _profileMenuRow({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color statusColor,
    required IconData statusIcon,
    required VoidCallback onTap,
    bool last = false,
  }) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 6),
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: const Color(0xFF334155), size: 20),
          ),
          title: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF64748B),
                fontSize: 12,
              ),
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(statusIcon, color: statusColor, size: 19),
              const SizedBox(width: 6),
              const Icon(
                Icons.chevron_right_rounded,
                color: Color(0xFF94A3B8),
                size: 20,
              ),
            ],
          ),
          onTap: onTap,
        ),
        if (!last) const Divider(height: 1, color: Color(0xFFF1F5F9)),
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
        'Chờ duyệt',
        const Color(0xFFD97706),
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
        const Color(0xFFD97706),
        Icons.error_outline_rounded,
        );
    }
  }
}

// =========================================================
// EDIT PROFILE SCREEN (ĐỊA CHỈ SAU SÁP NHẬP - 34 TỈNH/THÀNH)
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
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

  final EmployerProfileService _service = EmployerProfileService();
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _companyNameController;
  late final TextEditingController _contactNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _addressController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _taxCodeController;
  late final TextEditingController _companySizeController;
  late final TextEditingController _websiteController;

  String? _selectedProvince;
  String? _provinceError;
  late List<String> _selectedIndustries;

  bool _saving = false;
  bool _lookingUpTax = false;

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
    _descriptionController = TextEditingController(text: _value('description'));
    _taxCodeController = TextEditingController(text: _value('taxCode'));
    _companySizeController = TextEditingController(text: _value('companySize'));
    _websiteController = TextEditingController(text: _value('website'));

    final rawIndustry = _value('industry');
    _selectedIndustries = rawIndustry.isEmpty
        ? []
        : rawIndustry
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final rawAddress = _value('address');
    final (parsedStreet, parsedProvince) = _splitAddressAndProvince(rawAddress);
    _selectedProvince = parsedProvince;
    _addressController = TextEditingController(text: parsedStreet);
  }

  (String, String?) _splitAddressAndProvince(String rawAddress) {
    final trimmed = rawAddress.trim();
    if (trimmed.isEmpty) return ('', null);

    final lower = trimmed.toLowerCase();

    for (final option in _vietnamProvincesAfterMerger) {
      final pLower = option.name.toLowerCase();
      if (lower == pLower) {
        return ('', option.name);
      }
      if (lower.endsWith(', $pLower')) {
        final street =
        trimmed.substring(0, trimmed.length - option.name.length - 2).trim();
        return (street, option.name);
      }
      if (lower.endsWith(' - $pLower')) {
        final street =
        trimmed.substring(0, trimmed.length - option.name.length - 3).trim();
        return (street, option.name);
      }
    }

    for (final option in _vietnamProvincesAfterMerger) {
      for (final alias in option.aliases) {
        final aLower = alias.toLowerCase();
        if (lower == aLower) {
          return ('', option.name);
        }
        if (lower.endsWith(', $aLower')) {
          final street =
          trimmed.substring(0, trimmed.length - alias.length - 2).trim();
          return (street, option.name);
        }
        if (lower.endsWith(' - $aLower')) {
          final street =
          trimmed.substring(0, trimmed.length - alias.length - 3).trim();
          return (street, option.name);
        }
      }
    }

    return (trimmed, null);
  }

  String _composeFullAddress() {
    final street = _addressController.text.trim();
    final province = _selectedProvince?.trim() ?? '';
    if (province.isEmpty) return street;
    if (street.isEmpty) return province;
    if (street.toLowerCase().endsWith(province.toLowerCase())) {
      return street;
    }
    return '$street, $province';
  }

  @override
  void dispose() {
    _companyNameController.dispose();
    _contactNameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _descriptionController.dispose();
    _taxCodeController.dispose();
    _companySizeController.dispose();
    _websiteController.dispose();
    super.dispose();
  }

  String _value(String key) {
    return widget.profile[key]?.toString() ?? '';
  }

  Future<void> _lookupTaxCodeInline() async {
    final code = _taxCodeController.text.trim();
    if (!RegExp(r'^\d{10}(?:-\d{3})?$').hasMatch(code)) {
      _showSnackBar('Nhập đúng mã số thuế 10 chữ số trước khi tra cứu.');
      return;
    }
    if (_lookingUpTax) return;

    setState(() => _lookingUpTax = true);
    try {
      final result = await _service.lookupTaxCode(code);
      if (!mounted) return;
      final fetchedName = result['companyName']?.toString().trim() ??
          result['name']?.toString().trim();
      final fetchedAddress = result['address']?.toString().trim();

      if (fetchedName != null &&
          fetchedName.isNotEmpty &&
          _companyNameController.text.trim().isEmpty) {
        _companyNameController.text = fetchedName;
      }
      if (fetchedAddress != null &&
          fetchedAddress.isNotEmpty &&
          _addressController.text.trim().isEmpty) {
        final (street, province) = _splitAddressAndProvince(fetchedAddress);
        setState(() {
          _addressController.text = street;
          if (province != null) _selectedProvince = province;
        });
      }

      _showSnackBar(
        result['message']?.toString() ?? 'Đã kiểm tra thông tin mã số thuế.',
      );
    } on DioException catch (error) {
      final data = error.response?.data;
      final msg = data is Map ? data['message']?.toString() : null;
      _showSnackBar(msg ?? 'Không thể tra cứu mã số thuế lúc này.');
    } finally {
      if (mounted) setState(() => _lookingUpTax = false);
    }
  }

  Future<void> _pickProvince() async {
    String query = '';
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final q = query.trim().toLowerCase();
            final filtered = _vietnamProvincesAfterMerger.where((option) {
              if (q.isEmpty) return true;
              if (option.name.toLowerCase().contains(q)) return true;
              return option.aliases.any((a) => a.toLowerCase().contains(q));
            }).toList();

            return SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.8,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Chọn tỉnh thành',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Danh sách 34 tỉnh/thành phố — địa chỉ sau sát nhập',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(sheetContext),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: TextField(
                      autofocus: false,
                      onChanged: (val) => setSheetState(() => query = val),
                      decoration: InputDecoration(
                        hintText: 'Tìm tên tỉnh/thành mới hoặc tỉnh cũ...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFE2E8F0),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                      child: Text(
                        'Không tìm thấy tỉnh thành phù hợp',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    )
                        : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                      const Divider(height: 1, indent: 16),
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final selected = item.name == _selectedProvince;
                        return ListTile(
                          title: Text(
                            item.name,
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: selected
                                  ? _primary
                                  : const Color(0xFF0F172A),
                            ),
                          ),
                          subtitle: item.mergedNote != null
                              ? Text(
                            item.mergedNote!,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                            ),
                          )
                              : null,
                          trailing: selected
                              ? const Icon(
                            Icons.check_rounded,
                            color: _primary,
                          )
                              : null,
                          onTap: () =>
                              Navigator.pop(sheetContext, item.name),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (chosen != null && mounted) {
      setState(() {
        _selectedProvince = chosen;
        _provinceError = null;
      });
    }
  }

  Future<void> _openAddIndustrySheet() async {
    final customController = TextEditingController();
    final tempSelected = List<String>.from(_selectedIndustries);

    final updated = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                16 + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.shade300,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Thêm lĩnh vực hoạt động',
                            style: TextStyle(
                              fontSize: 17,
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
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: customController,
                            decoration: InputDecoration(
                              hintText: 'Nhập lĩnh vực khác...',
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFFE2E8F0),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _primary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            final value = customController.text.trim();
                            if (value.isEmpty) return;
                            if (!tempSelected.any(
                                  (e) => e.toLowerCase() == value.toLowerCase(),
                            )) {
                              setSheetState(() {
                                tempSelected.add(value);
                                customController.clear();
                              });
                            }
                          },
                          child: const Text('Thêm'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Chọn nhanh lĩnh vực phổ biến',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _suggestedIndustries.map((item) {
                        final active = tempSelected.contains(item);
                        return FilterChip(
                          label: Text(item),
                          selected: active,
                          selectedColor: _primary.withValues(alpha: 0.14),
                          checkmarkColor: _primary,
                          labelStyle: TextStyle(
                            color: active ? _primary : const Color(0xFF334155),
                            fontWeight:
                            active ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 12.5,
                          ),
                          onSelected: (selected) {
                            setSheetState(() {
                              if (selected) {
                                tempSelected.add(item);
                              } else {
                                tempSelected.remove(item);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: _primary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () =>
                            Navigator.pop(sheetContext, tempSelected),
                        child: const Text(
                          'Xong',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    customController.dispose();

    if (updated != null && mounted) {
      setState(() {
        _selectedIndustries = updated;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;

    final isAccount = widget.section == _EmployerProfileSection.account;
    final isDetails = widget.section == _EmployerProfileSection.details;
    final isBranding = widget.section == _EmployerProfileSection.branding;

    if (_isCompany && isDetails) {
      setState(() {
        _provinceError = _selectedProvince == null
            ? 'Vui lòng chọn tỉnh thành'
            : null;
      });
    }

    if (!_formKey.currentState!.validate()) return;
    if (_isCompany && isDetails && _selectedProvince == null) return;

    setState(() => _saving = true);

    try {
      if (_isCompany) {
        if (isAccount) {
          await _service.updateProfile(
            contactName: _contactNameController.text.trim(),
            phone: _phoneController.text.trim(),
          );
        } else if (isDetails) {
          final companyPhone = _phoneController.text.trim();
          await _service.updateProfile(
            companyName: _companyNameController.text.trim(),
            taxCode: _taxCodeController.text.trim(),
            companySize: _companySizeController.text.trim(),
            address: _composeFullAddress(),
            phone: companyPhone.isNotEmpty ? companyPhone : null,
            industry: _selectedIndustries.join(', '),
          );
        } else if (isBranding) {
          await _service.updateProfile(
            website: _websiteController.text.trim(),
            description: _descriptionController.text.trim(),
          );
        }
      } else {
        await _service.updateProfile(
          contactName: _contactNameController.text.trim(),
          phone: _phoneController.text.trim(),
          address: _addressController.text.trim(),
          description: _descriptionController.text.trim(),
        );
      }

      if (!mounted) return;

      _showSnackBar('Cập nhật hồ sơ thành công');
      Navigator.pop(context, true);
    } on DioException catch (error) {
      if (!mounted) return;

      final data = error.response?.data;
      String message = 'Không thể cập nhật hồ sơ';
      if (data is Map && data['message'] != null) {
        final raw = data['message'];
        message = raw is List ? raw.join(', ') : raw.toString();
      }
      _showSnackBar(message);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  void _showSnackBar(String message) {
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

  InputDecoration _cleanInputDecoration({
    required String hint,
    Widget? suffixIcon,
    String? helperText,
    String? errorText,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: Color(0xFF94A3B8),
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      helperText: helperText,
      helperStyle: const TextStyle(
        color: Color(0xFF64748B),
        fontSize: 11.5,
      ),
      errorText: errorText,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDC2626)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFDC2626), width: 1.5),
      ),
    );
  }

  Widget _fieldLabel(
      String label, {
        bool required = false,
        String? note,
      }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Flexible(
            child: RichText(
              text: TextSpan(
                text: label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
                children: required
                    ? const [
                  TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: Color(0xFFDC2626),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ]
                    : const [],
              ),
            ),
          ),
          if (note != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                note,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF64748B),
                ),
              ),
            ),
          ],
        ],
      ),
    );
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
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 17.5,
            fontWeight: FontWeight.w800,
            color: Color(0xFF0F172A),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
          children: [
            if (isAccount) ...[
              _fieldLabel('Email đăng nhập'),
              TextFormField(
                initialValue: email,
                readOnly: true,
                decoration: _cleanInputDecoration(
                  hint: 'Email đăng nhập',
                  helperText: 'Email tài khoản không thể thay đổi tại đây.',
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_isCompany && status == 'VERIFIED' && isDetails) ...[
              Container(
                padding: const EdgeInsets.all(13),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFD97706),
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Thay đổi thông tin pháp lý công ty có thể yêu cầu xác minh lại.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF92400E),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!_isCompany) ...[
              _fieldLabel('Họ và tên', required: true),
              TextFormField(
                controller: _contactNameController,
                validator: _required,
                decoration: _cleanInputDecoration(hint: 'Nhập họ và tên'),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Số điện thoại', required: true),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: _phoneValidator,
                decoration: _cleanInputDecoration(hint: 'Nhập số điện thoại'),
              ),
              const SizedBox(height: 16),
              _fieldLabel(
                'Địa chỉ',
                required: true,
                note: 'Địa chỉ sau sát nhập',
              ),
              TextFormField(
                controller: _addressController,
                validator: _required,
                decoration: _cleanInputDecoration(
                  hint: 'Nhập địa chỉ liên hệ',
                  helperText: 'Ghi theo đơn vị hành chính sau sát nhập.',
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Giới thiệu ngắn'),
              TextFormField(
                controller: _descriptionController,
                minLines: 4,
                maxLines: 7,
                decoration: _cleanInputDecoration(
                  hint: 'Mô tả ngắn về bạn hoặc nhu cầu tuyển dụng...',
                ),
              ),
            ] else if (isAccount) ...[
              _fieldLabel('Họ và tên người liên hệ', required: true),
              TextFormField(
                controller: _contactNameController,
                validator: _required,
                decoration: _cleanInputDecoration(
                  hint: 'Nhập họ và tên người phụ trách',
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Số điện thoại', required: true),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: _phoneValidator,
                decoration: _cleanInputDecoration(hint: 'Nhập số điện thoại'),
              ),
            ] else if (isDetails) ...[
              _fieldLabel('Tên công ty', required: true),
              TextFormField(
                controller: _companyNameController,
                validator: _required,
                decoration: _cleanInputDecoration(hint: 'Điền tên công ty'),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Mã số thuế', required: true),
              TextFormField(
                controller: _taxCodeController,
                validator: _taxCodeValidator,
                decoration: _cleanInputDecoration(
                  hint: 'Điền mã số thuế',
                  suffixIcon: TextButton(
                    onPressed: _lookingUpTax ? null : _lookupTaxCodeInline,
                    child: _lookingUpTax
                        ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : const Text(
                      'Tra cứu',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _primary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Quy mô nhân sự', required: true),
              DropdownButtonFormField<String>(
                initialValue: _companySizeController.text.isEmpty
                    ? null
                    : _companySizeController.text,
                icon: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: Color(0xFF64748B),
                ),
                decoration: _cleanInputDecoration(
                  hint: 'Chọn quy mô nhân sự',
                ),
                items: [
                  if (_companySizeController.text.isNotEmpty &&
                      !_companySizeOptions.contains(_companySizeController.text))
                    DropdownMenuItem(
                      value: _companySizeController.text,
                      child: Text(_companySizeController.text),
                    ),
                  ..._companySizeOptions.map(
                        (size) => DropdownMenuItem(value: size, child: Text(size)),
                  ),
                ],
                validator: (value) =>
                value == null ? 'Vui lòng chọn quy mô nhân sự' : null,
                onChanged: (value) {
                  if (value != null) _companySizeController.text = value;
                },
              ),
              const SizedBox(height: 16),
              _fieldLabel(
                'Tỉnh thành',
                required: true,
                note: 'Địa chỉ sau sát nhập',
              ),
              InkWell(
                onTap: _pickProvince,
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: _cleanInputDecoration(
                    hint: 'Chọn tỉnh thành',
                    errorText: _provinceError,
                    suffixIcon: const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  child: Text(
                    _selectedProvince ?? 'Chọn tỉnh thành',
                    style: TextStyle(
                      fontSize: 14,
                      color: _selectedProvince != null
                          ? const Color(0xFF0F172A)
                          : const Color(0xFF94A3B8),
                      fontWeight: _selectedProvince != null
                          ? FontWeight.w500
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel(
                'Trụ sở công ty',
                required: true,
                note: 'Địa chỉ sau sát nhập',
              ),
              TextFormField(
                controller: _addressController,
                validator: _required,
                decoration: _cleanInputDecoration(
                  hint: 'Điền địa chỉ công ty (số nhà, đường, phường/xã...)',
                  helperText:
                  'Ghi theo phường/xã, tỉnh/thành mới sau sát nhập.',
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Số điện thoại công ty'),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                validator: _optionalPhoneValidator,
                decoration: _cleanInputDecoration(
                  hint: 'Điền số điện thoại công ty',
                ),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Lĩnh vực hoạt động'),
              if (_selectedIndustries.isNotEmpty) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _selectedIndustries.map((industry) {
                    return Chip(
                      label: Text(
                        industry,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                      backgroundColor: const Color(0xFFEFF6FF),
                      side: const BorderSide(color: Color(0xFFBFDBFE)),
                      deleteIconColor: _primary,
                      onDeleted: () {
                        setState(() {
                          _selectedIndustries.remove(industry);
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _openAddIndustrySheet,
                  style: TextButton.styleFrom(
                    foregroundColor: _primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text(
                    'Thêm lĩnh vực',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ] else if (isBranding) ...[
              Container(
                padding: const EdgeInsets.all(13),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFBFDBFE)),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      color: _primary,
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Để đổi logo công ty, hãy nhấn biểu tượng máy ảnh trên ảnh đại diện ở màn hình Hồ sơ.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF1E3A8A),
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _fieldLabel('Website công ty'),
              TextFormField(
                controller: _websiteController,
                keyboardType: TextInputType.url,
                validator: _websiteValidator,
                decoration: _cleanInputDecoration(hint: 'https://example.com'),
              ),
              const SizedBox(height: 16),
              _fieldLabel('Giới thiệu doanh nghiệp'),
              TextFormField(
                controller: _descriptionController,
                minLines: 5,
                maxLines: 8,
                decoration: _cleanInputDecoration(
                  hint: 'Mô tả văn hóa, môi trường làm việc tại doanh nghiệp...',
                ),
              ),
            ],
            const SizedBox(height: 26),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Text(
                  'Lưu thông tin',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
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

  String? _optionalPhoneValidator(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return null;
    if (!RegExp(r'^(?:0\d{9}|\+84\d{9})$').hasMatch(trimmed)) {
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
// LEGAL PROFILE SCREEN (GIẤY ĐKKD & GIẤY ỦY QUYỀN)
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
  static const Color _primary = Color(0xFF2563EB);
  static const Color _background = Color(0xFFF6F8FC);

  final EmployerProfileService _service = EmployerProfileService();

  late Map<String, dynamic> _profile;
  int _selectedTabIndex = 0;

  String? _selectedFilePath;
  String? _selectedFileName;

  bool _changed = false;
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

  Future<void> _goToCompanyInfo() async {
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

  Future<void> _pickLegalFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
    );
    if (file == null) return;

    final filePath = file.path;
    if (filePath == null) {
      _showMessage('Không thể đọc tệp đã chọn.', error: true);
      return;
    }

    final fileSize = file.lengthSync() ?? await file.length();
    if (fileSize == null || fileSize > 5 * 1024 * 1024) {
      _showMessage('Tệp tải lên phải nhỏ hơn hoặc bằng 5 MB.', error: true);
      return;
    }

    if (!mounted) return;
    setState(() {
      _selectedFilePath = filePath;
      _selectedFileName = file.name;
    });
  }

  Future<void> _submitVerification() async {
    if (_submitting) return;

    final code = _taxCode;
    if (code == null || code.isEmpty) {
      _showMessage(
        'Vui lòng điền Mã số thuế ở mục Thông tin công ty trước.',
        error: true,
      );
      return;
    }

    final filePath = _selectedFilePath;
    final fileName = _selectedFileName;
    if (filePath == null || fileName == null) {
      _showMessage('Vui lòng chọn hình hoặc file hồ sơ trước.', error: true);
      return;
    }

    setState(() => _submitting = true);
    try {
      final updatedProfile = await _service.submitVerification(
        taxCode: code,
        filePath: filePath,
        fileName: fileName,
      );
      if (!mounted) return;

      setState(() {
        _profile = updatedProfile;
        _selectedFilePath = null;
        _selectedFileName = null;
        _changed = true;
      });
      _showMessage('Đã gửi hồ sơ pháp lý thành công.');
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể gửi hồ sơ pháp lý.',
        error: true,
      );
    } catch (_) {
      _showMessage('Không thể gửi hồ sơ pháp lý.', error: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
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
        dialogTitle: 'Lưu hồ sơ pháp lý',
        fileName: 'ho-so-phap-ly.$extension',
        bytes: Uint8List.fromList(bytes),
        mimeType: mimeType,
        type: FileType.custom,
        allowedExtensions: [extension],
      );
      if (savedPath != null && mounted) {
        _showMessage('Đã lưu hồ sơ pháp lý.');
      }
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể tải hồ sơ đã gửi.',
        error: true,
      );
    } on MissingPluginException catch (error) {
      _showMessage(
        error.message ?? 'Tính năng lưu tệp không khả dụng trên thiết bị này.',
        error: true,
      );
    } on PlatformException catch (error) {
      _showMessage(
        error.message ?? 'Không thể lưu hồ sơ pháp lý.',
        error: true,
      );
    } on StateError catch (error) {
      _showMessage(error.message, error: true);
    } finally {
      if (mounted) setState(() => _downloadingLicense = false);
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
    final isDkkd = _selectedTabIndex == 0;
    final hasReadyFile =
        _selectedFilePath != null && _taxCode != null && _canSubmit;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          Navigator.of(context).pop(_changed);
        }
      },
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: const Color(0xFFE2E8F0)),
          ),
          title: const Text(
            'Hồ sơ pháp lý',
            style: TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (_status != 'UNVERIFIED') ...[
              _buildVerificationStatusBanner(),
              const SizedBox(height: 14),
            ],
            if (_taxCode == null && _canSubmit) ...[
              Container(
                padding: const EdgeInsets.all(13),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBEB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFDE68A)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFD97706),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Bạn cần cập nhật Mã số thuế ở mục Thông tin công ty trước khi gửi hồ sơ pháp lý.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF92400E),
                          height: 1.35,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _goToCompanyInfo,
                      child: const Text(
                        'Điền ngay',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: _primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const Text(
              'Bạn cần bổ sung hồ sơ xác thực để có thể sử dụng đầy đủ các dịch vụ tuyển dụng:',
              style: TextStyle(
                fontSize: 13.5,
                color: Color(0xFF1E293B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 6),
            _bulletLine(
              'Giấy Đăng ký kinh doanh dành cho doanh nghiệp & hộ kinh doanh',
            ),
            _bulletLine(
              'Cá nhân/đội nhóm trong lĩnh vực bảo hiểm, BĐS, tài chính, không thể cung cấp giấy ĐKKD.',
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0).withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _segmentTab(
                      selected: isDkkd,
                      icon: Icons.description_outlined,
                      label: 'Giấy ĐKKD',
                      onTap: () {
                        if (!isDkkd) {
                          setState(() {
                            _selectedTabIndex = 0;
                            _selectedFilePath = null;
                            _selectedFileName = null;
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _segmentTab(
                      selected: !isDkkd,
                      icon: Icons.assignment_ind_outlined,
                      label: 'Giấy uỷ quyền',
                      onTap: () {
                        if (isDkkd) {
                          setState(() {
                            _selectedTabIndex = 1;
                            _selectedFilePath = null;
                            _selectedFileName = null;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (isDkkd) ...[
              const Text(
                'Lưu ý file tải lên:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              _bulletLine(
                'File PDF hoặc File hình màu, toàn bộ tờ giấy, không cắt xén, kể cả phần không có nội dung',
              ),
              _bulletLine(
                'Đủ tất cả các mặt, điểm kết thúc của nội dung giấy chứng nhận ĐKKD sẽ là chữ ký và dấu mộc',
              ),
              _bulletLine(
                'Phải là bản gốc, mới nhất, không phải ảnh chụp màn hình.',
              ),
            ] else ...[
              const Text(
                'Lưu ý giấy uỷ quyền:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              _bulletLine('Đầy đủ nội dung, có màu.'),
              _bulletLine('Có con dấu của doanh nghiệp'),
              _bulletLine('Không phải ảnh chụp màn hình'),
              const SizedBox(height: 12),
              const Text(
                'Lưu ý CCCD:',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              _bulletLine('Hình chụp CCCD rõ nét'),
              _bulletLine('Đầy đủ 02 mặt'),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _sampleDocumentCard(
                    title: 'Mẫu CCCD',
                    isIdCard: true,
                  ),
                  const SizedBox(width: 18),
                  _sampleDocumentCard(
                    title: 'Mẫu uỷ quyền',
                    isIdCard: false,
                  ),
                ],
              ),
            ],
            const SizedBox(height: 18),
            RichText(
              text: TextSpan(
                text: isDkkd ? 'Giấy đăng ký kinh doanh' : 'Giấy uỷ quyền',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
                children: const [
                  TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: Color(0xFFDC2626),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _DashedUploadBox(
              selectedFileName: _selectedFileName,
              canPick: _canSubmit,
              onPick: _pickLegalFile,
              onClearFile: () {
                setState(() {
                  _selectedFilePath = null;
                  _selectedFileName = null;
                });
              },
            ),
            if (_licenseUploaded) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF16A34A),
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Đã có hồ sơ pháp lý lưu trên hệ thống',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF334155),
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _downloadingLicense
                          ? null
                          : _downloadBusinessLicense,
                      icon: _downloadingLicense
                          ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                          : const Icon(Icons.download_outlined, size: 17),
                      label: const Text(
                        'Tải về',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            const Text(
              'Hồ sơ tải lên của bạn sẽ được mã hoá và chỉ sử dụng cho mục đích xác thực, chúng tôi không chia sẻ chúng cho bên thứ 3.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 50,
              child: FilledButton(
                onPressed:
                (!hasReadyFile || _submitting) ? null : _submitVerification,
                style: FilledButton.styleFrom(
                  backgroundColor: _primary,
                  disabledBackgroundColor: const Color(0xFFCBD5E1),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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
                    : Text(
                  'Lưu thông tin',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: hasReadyFile
                        ? Colors.white
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVerificationStatusBanner() {
    final (label, color, icon) = switch (_status) {
      'PENDING' => (
      'Đang chờ Admin xác minh hồ sơ',
      const Color(0xFFD97706),
      Icons.schedule_rounded,
      ),
      'VERIFIED' => (
      'Doanh nghiệp đã được xác minh',
      const Color(0xFF16A34A),
      Icons.verified_rounded,
      ),
      'REJECTED' => (
      'Hồ sơ bị từ chối — vui lòng tải lại',
      const Color(0xFFDC2626),
      Icons.error_outline_rounded,
      ),
      _ => ('Chưa xác minh', const Color(0xFFD97706), Icons.shield_outlined),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 21),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: color,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_status == 'REJECTED' && _rejectionReason != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    _rejectionReason!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF334155),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _segmentTab({
    required bool selected,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.06),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected
                  ? const Color(0xFF0F172A)
                  : const Color(0xFF475569),
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected
                    ? const Color(0xFF0F172A)
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bulletLine(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5, left: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: CircleAvatar(
              radius: 2.2,
              backgroundColor: Color(0xFF334155),
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF334155),
                height: 1.42,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sampleDocumentCard({
    required String title,
    required bool isIdCard,
  }) {
    return Column(
      children: [
        Container(
          width: 112,
          height: 118,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFCBD5E1)),
          ),
          child: isIdCard
              ? Column(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Container(
                height: 40,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 20,
                      height: 26,
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: const Icon(
                        Icons.person,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 4,
                            color: const Color(0xFF0284C7),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            height: 3,
                            width: 42,
                            color: const Color(0xFF7DD3FC),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            height: 3,
                            width: 34,
                            color: const Color(0xFF7DD3FC),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 40,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 14,
                          height: 11,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF59E0B),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Container(
                            height: 3,
                            color: const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 4,
                      color: const Color(0xFF64748B),
                    ),
                  ],
                ),
              ),
            ],
          )
              : Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 46,
                      height: 4,
                      color: const Color(0xFF334155),
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (int i = 0; i < 6; i++) ...[
                    Container(
                      height: 3,
                      width: i == 5 ? 54 : double.infinity,
                      color: const Color(0xFFCBD5E1),
                    ),
                    const SizedBox(height: 5),
                  ],
                ],
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFEF4444),
                      width: 1.8,
                    ),
                    color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                  ),
                  child: const Icon(
                    Icons.verified_outlined,
                    size: 12,
                    color: Color(0xFFEF4444),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }
}

class _DashedUploadBox extends StatelessWidget {
  const _DashedUploadBox({
    required this.selectedFileName,
    required this.canPick,
    required this.onPick,
    required this.onClearFile,
  });

  final String? selectedFileName;
  final bool canPick;
  final VoidCallback onPick;
  final VoidCallback onClearFile;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRRectPainter(
        color: const Color(0xFFCBD5E1),
        radius: 14,
      ),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            if (selectedFileName != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.insert_drive_file_outlined,
                      size: 18,
                      color: Color(0xFF2563EB),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        selectedFileName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1E3A8A),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: onClearFile,
                      child: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
            ],
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: canPick ? onPick : null,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFEFF6FF),
                  foregroundColor: const Color(0xFF2563EB),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.upload_file_rounded, size: 20),
                label: Text(
                  selectedFileName == null ? 'Chọn hình/file' : 'Đổi hình/file',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'Định dạng JPG, JPEG, PNG & PDF\nTổng tối đa 5MB',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    const dashWidth = 6.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = distance + dashWidth;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          paint,
        );
        distance = next + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
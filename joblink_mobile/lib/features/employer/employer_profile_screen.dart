import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/employer_profile_service.dart';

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

  Map<String, dynamic>? _profile;

  bool _loading = true;
  bool _submitting = false;
  bool _lookingUpTax = false;
  bool _requestingOtp = false;
  bool _verifyingIdentity = false;
  bool _downloadingLicense = false;
  final TextEditingController _phoneOtpController = TextEditingController();

  String? _error;

  @override
  void initState() {
    super.initState();

    _load();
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

      if (!mounted) {
        return;
      }

      setState(() {
        _profile = profile;
      });
    } catch (error) {
      debugPrint('Load employer profile failed: $error');

      if (!mounted) {
        return;
      }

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
  // EDIT
  // =====================================================

  Future<void> _edit(_EmployerProfileSection section) async {
    final profile = _profile;

    if (profile == null) {
      return;
    }
    if (profile['employerType'] == 'COMPANY' &&
        profile['verificationStatus'] == 'PENDING' &&
        section != _EmployerProfileSection.branding) {
      _showMessage(
        'Hồ sơ đang chờ Admin xử lý; thông tin pháp lý đang bị khóa.',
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

  int _profileCompletion(Map<String, dynamic> profile, bool isCompany) {
    final requiredValues = isCompany
        ? [
            profile['companyName'],
            profile['contactName'],
            profile['phone'],
            profile['address'],
            profile['taxCode'],
            profile['companySize'],
          ]
        : [
            _text(profile['contactName']) ?? profile['companyName'],
            profile['phone'],
            profile['address'],
          ];
    final completed = requiredValues
        .where((value) => _text(value) != null)
        .length;
    return ((completed / requiredValues.length) * 100).round();
  }

  bool _hasAccountContact(
    Map<String, dynamic> profile, {
    required bool isCompany,
  }) =>
      (isCompany
              ? _text(profile['contactName'])
              : _text(profile['contactName']) ??
                    _text(profile['companyName'])) !=
          null &&
      _text(profile['phone']) != null;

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

  Future<void> _handleIndividualVerification() async {
    final profile = _profile;
    if (profile == null) return;

    if (_text(profile['contactName']) == null &&
        _text(profile['companyName']) == null) {
      _showMessage('Hãy bổ sung họ tên trước khi xác minh CCCD.');
      await _edit(_EmployerProfileSection.account);
      return;
    }

    if (_text(profile['address']) == null) {
      _showMessage('Hãy bổ sung địa chỉ trong Thông tin cá nhân trước.');
      await _edit(_EmployerProfileSection.details);
      return;
    }

    if (_text(profile['phone']) == null) {
      _showMessage('Hãy bổ sung số điện thoại trong Thông tin tài khoản.');
      await _edit(_EmployerProfileSection.account);
      return;
    }

    if (profile['phoneVerifiedAt'] == null) {
      _phoneOtpController.clear();
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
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
              onPressed: _requestingOtp ? null : _requestPhoneOtp,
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
      );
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
    final status = _text(_profile?['verificationStatus']) ?? 'UNVERIFIED';
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _EmployerLegalProfileScreen(
          status: status,
          rejectionReason: _text(_profile?['rejectionReason']),
          taxCode: _text(_profile?['taxCode']),
          licenseUploaded: _text(_profile?['businessLicense']) != null,
          onLookupTaxCode: _lookupTaxCode,
          onSubmit: _submitVerification,
          onDownload: _downloadBusinessLicense,
          onEditCompanyDetails: () => _edit(_EmployerProfileSection.details),
        ),
      ),
    );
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

  Future<void> _downloadBusinessLicense() async {
    if (_downloadingLicense) return;
    setState(() => _downloadingLicense = true);
    try {
      final bytes = await _service.downloadBusinessLicense();
      final storedName = _text(_profile?['businessLicense']);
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
  // SUBMIT VERIFY
  // =====================================================

  Future<void> _lookupTaxCode() async {
    if (_lookingUpTax) return;
    final taxCode = _text(_profile?['taxCode']);
    if (taxCode == null || taxCode.isEmpty) {
      _showMessage(
        'Hãy nhập mã số thuế trong phần chỉnh sửa hồ sơ.',
        error: true,
      );
      return;
    }

    setState(() => _lookingUpTax = true);
    try {
      final result = await _service.lookupTaxCode(taxCode);
      await _load();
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

  Future<void> _submitVerification() async {
    if (_submitting) {
      return;
    }

    final taxCode = _text(_profile?['taxCode']);
    if (taxCode == null || taxCode.isEmpty) {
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

      builder: (context) => AlertDialog(
        title: const Text('Gửi yêu cầu xác minh'),

        content: const Text(
          'Tải lên giấy phép kinh doanh để Admin kiểm tra và cấp tích xanh. Tin đã đăng vẫn hoạt động trong thời gian chờ duyệt.',
        ),

        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),

          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Gửi'),
          ),
        ],
      ),
    );

    if (confirmed != true) {
      return;
    }
    if (!mounted) return;

    setState(() {
      _submitting = true;
    });

    try {
      final profile = await _service.submitVerification(
        taxCode: taxCode,
        filePath: filePath,
        fileName: file.name,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _profile = profile;
      });

      _showMessage('Đã gửi yêu cầu xác minh');
    } on DioException catch (error) {
      _showMessage(
        _dioMessage(error) ?? 'Không thể gửi yêu cầu xác minh',
        error: true,
      );
    } catch (error) {
      _showMessage('Không thể gửi yêu cầu xác minh', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  // =====================================================
  // ERROR
  // =====================================================

  String? _dioMessage(DioException error) {
    final data = error.response?.data;

    if (data is Map) {
      final message = data['message'];

      if (message is List) {
        return message.join(', ');
      }

      return message?.toString();
    }

    return null;
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) {
      return;
    }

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
    final personalVerified =
        profile['phoneVerifiedAt'] != null &&
        profile['identityVerifiedAt'] != null;
    final displayName = isCompany
        ? _text(profile['companyName']) ?? 'Doanh nghiệp / Cửa hàng'
        : _text(profile['contactName']) ??
              _text(profile['companyName']) ??
              'Nhà tuyển dụng cá nhân';
    final accountComplete = _hasAccountContact(profile, isCompany: isCompany);
    final detailsComplete = _profileCompletion(profile, isCompany) == 100;
    final verification = isCompany
        ? _verificationStatus(status)
        : (
            personalVerified ? 'Đã xác thực' : 'Cần xác minh',
            personalVerified
                ? const Color(0xFF16A34A)
                : const Color(0xFFF97316),
            personalVerified ? Icons.verified_rounded : Icons.error_rounded,
          );

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 30),
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: const Color(0xFFF1F2F4),
                  backgroundImage: _text(profile['logoUrl']) == null
                      ? null
                      : NetworkImage(_text(profile['logoUrl'])!),
                  child: _text(profile['logoUrl']) == null
                      ? Icon(
                          isCompany
                              ? Icons.business_outlined
                              : Icons.person_outline,
                          color: Colors.grey.shade500,
                          size: 30,
                        )
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isCompany
                            ? 'Doanh nghiệp / Cửa hàng'
                            : 'Cá nhân / Hộ gia đình',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (isCompany && status == 'PENDING') ...[
            const SizedBox(height: 16),
            _profileNotice(
              icon: Icons.schedule_rounded,
              title: 'Tài khoản của bạn đang chờ duyệt',
              message:
                  'Thông tin đăng ký công ty đang được kiểm tra. Bạn vẫn có thể sử dụng các chức năng khác trong thời gian chờ.',
              color: const Color(0xFFF59E0B),
            ),
          ] else if (isCompany && status == 'REJECTED') ...[
            const SizedBox(height: 16),
            _profileNotice(
              icon: Icons.error_outline_rounded,
              title: 'Hồ sơ cần được cập nhật',
              message:
                  _text(profile['rejectionReason']) ??
                  'Vui lòng kiểm tra lại thông tin pháp lý và gửi yêu cầu xác minh mới.',
              color: const Color(0xFFDC2626),
            ),
          ] else if (!isCompany && !personalVerified) ...[
            const SizedBox(height: 16),
            _profileNotice(
              icon: Icons.info_outline_rounded,
              title: 'Hoàn thiện xác minh cá nhân',
              message:
                  'Xác minh số điện thoại và CCCD để tăng độ tin cậy cho hồ sơ tuyển dụng.',
              color: const Color(0xFFF59E0B),
            ),
          ],
          const SizedBox(height: 24),
          _profileMenuGroup([
            _profileMenuRow(
              title: 'Thông tin tài khoản',
              icon: Icons.person_outline_rounded,
              status: accountComplete ? 'Đã cập nhật' : 'Cần bổ sung',
              statusColor: accountComplete
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFF97316),
              onTap: () => _edit(_EmployerProfileSection.account),
            ),
            _profileMenuRow(
              title: isCompany ? 'Thông tin công ty' : 'Thông tin cá nhân',
              icon: isCompany ? Icons.business_outlined : Icons.badge_outlined,
              status: detailsComplete ? 'Đã cập nhật' : 'Cần bổ sung',
              statusColor: detailsComplete
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFF97316),
              onTap: () => _edit(_EmployerProfileSection.details),
            ),
            if (!isCompany)
              _profileMenuRow(
                title: 'Xác minh CCCD & số điện thoại',
                icon: Icons.verified_user_outlined,
                status: personalVerified ? 'Đã xác minh' : 'Cần xác minh',
                statusColor: verification.$2,
                onTap: _handleIndividualVerification,
              ),
            _profileMenuRow(
              title: isCompany ? 'Quảng bá thương hiệu' : 'Quảng bá hồ sơ',
              icon: Icons.campaign_outlined,
              status: 'Tùy chọn',
              statusColor: const Color(0xFFF97316),
              onTap: () => _edit(_EmployerProfileSection.branding),
              last: !isCompany,
            ),
            if (isCompany)
              _profileMenuRow(
                title: 'Hồ sơ pháp lý',
                icon: Icons.description_outlined,
                status: verification.$1,
                statusColor: verification.$2,
                onTap: _showCompanyVerification,
                last: true,
              ),
          ]),
        ],
      ),
    );
  }

  // =====================================================
  // ERROR VIEW
  // =====================================================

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

  // =====================================================
  // UI HELPERS
  // =====================================================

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
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(16),
      ),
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
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 5),
                Text(
                  message,
                  style: TextStyle(color: Colors.grey.shade700, height: 1.35),
                ),
              ],
            ),
          ),
        ],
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
            color: Colors.black.withValues(alpha: 0.06),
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
    required IconData icon,
    required String status,
    required Color statusColor,
    required VoidCallback onTap,
    bool last = false,
  }) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 5),
          leading: Icon(icon, color: Colors.grey.shade500, size: 27),
          title: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: status,
                child: Icon(
                  status == 'Đã xác minh' || status == 'Đã cập nhật'
                      ? Icons.check_circle
                      : Icons.error,
                  color: statusColor,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.chevron_right, color: Colors.grey.shade500),
            ],
          ),
          onTap: onTap,
        ),
        if (!last) Divider(height: 1, color: Colors.grey.shade200),
      ],
    );
  }

  String? _text(dynamic value) {
    if (value == null) {
      return null;
    }

    final text = value.toString().trim();

    if (text.isEmpty) {
      return null;
    }

    return text;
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
        return ('Đã xác minh', const Color(0xFF16A34A), Icons.verified_rounded);

      case 'REJECTED':
        return ('Bị từ chối', const Color(0xFFDC2626), Icons.cancel_outlined);

      default:
        return (
          'Chưa xác minh',
          const Color(0xFF64748B),
          Icons.verified_user_outlined,
        );
    }
  }

  @override
  void dispose() {
    _phoneOtpController.dispose();
    super.dispose();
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

  late final TextEditingController _logoUrlController;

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
          : _value('companyName'),
    );

    _phoneController = TextEditingController(text: _value('phone'));

    _addressController = TextEditingController(text: _value('address'));

    _descriptionController = TextEditingController(text: _value('description'));

    _taxCodeController = TextEditingController(text: _value('taxCode'));

    _industryController = TextEditingController(text: _value('industry'));

    _companySizeController = TextEditingController(text: _value('companySize'));

    _websiteController = TextEditingController(text: _value('website'));

    _logoUrlController = TextEditingController(text: _value('logoUrl'));
  }

  String _value(String key) {
    return widget.profile[key]?.toString() ?? '';
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final isAccount = widget.section == _EmployerProfileSection.account;
      final isDetails = widget.section == _EmployerProfileSection.details;
      final isBranding = widget.section == _EmployerProfileSection.branding;
      await _service.updateProfile(
        companyName: isAccount
            ? (_isCompany ? null : _contactNameController.text)
            : isDetails && _isCompany
            ? _companyNameController.text
            : null,
        contactName: isAccount || (isDetails && _isCompany)
            ? _contactNameController.text
            : null,
        phone: isAccount || (isDetails && _isCompany)
            ? _phoneController.text
            : null,
        address: isDetails ? _addressController.text : null,
        description: (isDetails && !_isCompany) || isBranding
            ? _descriptionController.text
            : null,
        taxCode: isDetails && _isCompany ? _taxCodeController.text : null,
        industry: isDetails && _isCompany ? _industryController.text : null,
        companySize: isDetails && _isCompany
            ? _companySizeController.text
            : null,
        website: isBranding ? _websiteController.text : null,
        logoUrl: isBranding ? _logoUrlController.text : null,
      );

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cập nhật hồ sơ thành công')),
      );

      Navigator.pop(context, true);
    } on DioException catch (error) {
      if (!mounted) {
        return;
      }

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
        setState(() {
          _saving = false;
        });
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
    final title = isAccount
        ? 'Thông tin tài khoản'
        : isBranding
        ? (_isCompany ? 'Quảng bá thương hiệu' : 'Quảng bá hồ sơ')
        : (_isCompany ? 'Thông tin công ty' : 'Thông tin cá nhân');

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
            if (status == 'VERIFIED' && !isAccount && !isBranding) ...[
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
            if (isAccount) ...[
              _field(
                controller: _contactNameController,
                label: _isCompany ? 'Họ và tên người liên hệ *' : 'Họ và tên *',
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
            ] else if (isDetails && _isCompany) ...[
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
                icon: Icons.numbers_rounded,
                validator: _required,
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
            ] else if (isDetails) ...[
              _field(
                controller: _addressController,
                label: 'Địa chỉ *',
                icon: Icons.location_on_outlined,
                validator: _required,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _descriptionController,
                label: 'Giới thiệu',
                icon: Icons.description_outlined,
                minLines: 4,
                maxLines: 7,
              ),
            ] else if (isBranding) ...[
              Text(
                _isCompany ? 'Logo công ty' : 'Ảnh đại diện hồ sơ',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              if (_logoUrlController.text.isNotEmpty)
                Center(
                  child: CircleAvatar(
                    radius: 42,
                    backgroundImage: NetworkImage(_logoUrlController.text),
                  ),
                ),
              _field(
                controller: _logoUrlController,
                label: 'Đường dẫn logo / ảnh',
                icon: Icons.image_outlined,
                keyboardType: TextInputType.url,
                validator: _websiteValidator,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _websiteController,
                label: _isCompany ? 'Website công ty' : 'Website',
                icon: Icons.language_rounded,
                keyboardType: TextInputType.url,
                hint: 'https://example.com',
                validator: _websiteValidator,
              ),
              const SizedBox(height: 13),
              _field(
                controller: _descriptionController,
                label: _isCompany
                    ? 'Giới thiệu doanh nghiệp'
                    : 'Giới thiệu hồ sơ',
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
}

class _EmployerLegalProfileScreen extends StatelessWidget {
  const _EmployerLegalProfileScreen({
    required this.status,
    required this.rejectionReason,
    required this.taxCode,
    required this.licenseUploaded,
    required this.onLookupTaxCode,
    required this.onSubmit,
    required this.onDownload,
    required this.onEditCompanyDetails,
  });

  final String status;
  final String? rejectionReason;
  final String? taxCode;
  final bool licenseUploaded;
  final Future<void> Function() onLookupTaxCode;
  final Future<void> Function() onSubmit;
  final Future<void> Function() onDownload;
  final Future<void> Function() onEditCompanyDetails;

  bool get _canSubmit => status == 'UNVERIFIED' || status == 'REJECTED';

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (status) {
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

    return Scaffold(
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
                      if (status == 'REJECTED' && rejectionReason != null) ...[
                        const SizedBox(height: 5),
                        Text(rejectionReason!),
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
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: Row(
              children: [
                Expanded(child: Text(taxCode ?? 'Chưa cập nhật mã số thuế')),
                TextButton(
                  onPressed: () async {
                    if (taxCode == null) {
                      await onEditCompanyDetails();
                    } else {
                      Navigator.pop(context);
                      await onLookupTaxCode();
                    }
                  },
                  child: Text(taxCode == null ? 'Cập nhật' : 'Tra cứu'),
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
                  licenseUploaded
                      ? 'Đã tải giấy phép lên. Bạn có thể tải xuống hoặc gửi bản cập nhật.'
                      : 'Tải lên giấy phép kinh doanh để Admin kiểm tra hồ sơ công ty.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade700, height: 1.4),
                ),
                const SizedBox(height: 12),
                if (licenseUploaded)
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      await onDownload();
                    },
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('Tải hồ sơ đã gửi'),
                  ),
                if (_canSubmit)
                  FilledButton.icon(
                    onPressed: taxCode == null
                        ? null
                        : () async {
                            Navigator.pop(context);
                            await onSubmit();
                          },
                    icon: const Icon(Icons.upload_file_outlined),
                    label: Text(
                      licenseUploaded ? 'Gửi lại hồ sơ' : 'Chọn giấy phép',
                    ),
                  ),
              ],
            ),
          ),
          if (taxCode == null && _canSubmit) ...[
            const SizedBox(height: 10),
            Text(
              'Cần có mã số thuế trước khi gửi giấy phép.',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 22),
          if (status == 'PENDING')
            const Text(
              'Tin tuyển dụng hiện tại vẫn hoạt động trong thời gian chờ duyệt.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF64748B)),
            ),
        ],
      ),
    );
  }
}

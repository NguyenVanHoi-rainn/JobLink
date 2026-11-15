import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/employer_service_commerce_service.dart';

class EmployerServiceCommerceScreen extends StatefulWidget {
  const EmployerServiceCommerceScreen({super.key});

  @override
  State<EmployerServiceCommerceScreen> createState() =>
      _EmployerServiceCommerceScreenState();
}

class _EmployerServiceCommerceScreenState
    extends State<EmployerServiceCommerceScreen>
    with SingleTickerProviderStateMixin {
  static const Color _primary = Color(0xFF315BD6);
  final EmployerServiceCommerceService _service =
      EmployerServiceCommerceService();

  late final TabController _tabController;
  List<Map<String, dynamic>> _packages = [];
  List<Map<String, dynamic>> _orders = [];
  List<Map<String, dynamic>> _transactions = [];
  List<Map<String, dynamic>> _entitlements = [];
  final Map<String, String> _idempotencyKeys = {};
  final Map<String, String> _paymentIdempotencyKeys = {};
  bool _loading = true;
  String? _error;
  String? _creatingPackageId;
  String? _startingCheckoutOrderId;
  bool _checkoutAvailable = false;
  String _checkoutMessage =
      'Thanh toán trực tuyến chưa được cấu hình; đơn hàng chưa tạo giao dịch hoặc quyền lợi.';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        _service.getPackages(),
        _service.getOrders(),
        _service.getTransactions(),
        _service.getEntitlements(),
      ]);
      final packagesResponse = results[0] as Map<String, dynamic>;
      final checkout = packagesResponse['checkout'];

      if (!mounted) return;
      setState(() {
        _packages = _asList(packagesResponse['items']);
        _orders = _asList(results[1]);
        _transactions = _asList(results[2]);
        _entitlements = _asList(results[3]);
        if (checkout is Map) {
          final status = Map<String, dynamic>.from(checkout);
          _checkoutAvailable = status['available'] == true;
          _checkoutMessage = status['message']?.toString() ?? _checkoutMessage;
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _errorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _createOrder(Map<String, dynamic> servicePackage) async {
    final packageId = servicePackage['id']?.toString();
    if (packageId == null || packageId.isEmpty || _creatingPackageId != null) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tạo đơn chờ thanh toán?'),
        content: const Text(
          'Hiện JobLink chưa tích hợp nhà cung cấp thanh toán. Thao tác này chỉ tạo đơn ở trạng thái chờ, không trừ tiền và không cấp quyền lợi. Bạn có thể hủy đơn trước khi thanh toán được cấu hình.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Để sau'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Tạo đơn chờ'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final idempotencyKey = _idempotencyKeys.putIfAbsent(
      packageId,
      EmployerServiceCommerceService.createIdempotencyKey,
    );
    setState(() {
      _creatingPackageId = packageId;
      _error = null;
    });

    try {
      await _service.createOrder(
        packageId: packageId,
        idempotencyKey: idempotencyKey,
      );
      _idempotencyKeys.remove(packageId);
      _showMessage(
        'Đã tạo đơn chờ. Chưa có giao dịch thanh toán và quyền lợi chưa được cấp.',
      );
      await _load();
    } catch (error) {
      setState(() {
        _error = _errorMessage(error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _creatingPackageId = null;
        });
      }
    }
  }

  Future<void> _cancelOrder(Map<String, dynamic> order) async {
    final orderId = order['id']?.toString();
    if (orderId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hủy đơn hàng?'),
        content: const Text(
          'Đơn chờ thanh toán sẽ được đánh dấu đã hủy. Thao tác này không hoàn tiền vì chưa có giao dịch.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Giữ đơn'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.cancelOrder(
        orderId: orderId,
        reason: 'Employer hủy đơn trước khi tích hợp thanh toán',
      );
      await _load();
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _errorMessage(error);
        });
      }
    }
  }

  Future<void> _startCheckout(Map<String, dynamic> order) async {
    final orderId = order['id']?.toString();
    if (orderId == null ||
        orderId.isEmpty ||
        !_checkoutAvailable ||
        _startingCheckoutOrderId != null) {
      return;
    }

    final idempotencyKey = _paymentIdempotencyKeys.putIfAbsent(
      orderId,
      EmployerServiceCommerceService.createPaymentIdempotencyKey,
    );
    setState(() {
      _startingCheckoutOrderId = orderId;
      _error = null;
    });

    try {
      final result = await _service.startCheckout(
        orderId: orderId,
        idempotencyKey: idempotencyKey,
      );
      final checkoutUrl = Uri.tryParse(result['checkoutUrl']?.toString() ?? '');
      if (checkoutUrl == null || checkoutUrl.scheme != 'https') {
        throw const FormatException('Đường dẫn thanh toán không hợp lệ');
      }

      final opened = await launchUrl(
        checkoutUrl,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw const FormatException('Không thể mở trang thanh toán');
      }

      _showMessage(
        'Đang chờ hệ thống xác minh giao dịch. Quyền lợi chỉ được cấp sau khi xác minh thành công.',
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = _errorMessage(error);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _startingCheckoutOrderId = null;
        });
      }
    }
  }

  String _errorMessage(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final message = data['message'];
        if (message is List) return message.join(', ');
        if (message != null) return message.toString();
      }
      return 'Không thể kết nối dịch vụ JobLink. Vui lòng thử lại.';
    }
    return 'Không thể tải dịch vụ: $error';
  }

  List<Map<String, dynamic>> _asList(dynamic value) {
    if (value is List) {
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }
    return [];
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _formatVnd(dynamic value) =>
      '${_asInt(value).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (match) => '.')} ₫';

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return '—';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String _orderStatus(String? status) {
    return switch (status) {
      'PENDING_PAYMENT' => 'Chờ thanh toán',
      'PAID' => 'Đã thanh toán',
      'CANCELLED' => 'Đã hủy',
      'EXPIRED' => 'Hết hạn',
      'REFUNDED' => 'Đã hoàn tiền',
      'PAYMENT_REVIEW_REQUIRED' => 'Cần đối soát',
      _ => status ?? 'Không rõ',
    };
  }

  String _paymentStatus(String? status) {
    return switch (status) {
      'PENDING' => 'Đang chờ',
      'VERIFIED' => 'Đã xác minh',
      'FAILED' => 'Thất bại',
      'CANCELLED' => 'Đã hủy',
      'REFUNDED' => 'Đã hoàn tiền',
      _ => status ?? 'Không rõ',
    };
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        title: const Text('Dịch vụ JobLink'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: _primary,
          tabs: const [
            Tab(text: 'Gói dịch vụ'),
            Tab(text: 'Đơn hàng'),
            Tab(text: 'Giao dịch'),
            Tab(text: 'Quyền lợi'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              leading: const Icon(Icons.error_outline, color: Colors.red),
              actions: [
                TextButton(onPressed: _load, child: const Text('Thử lại')),
              ],
            ),
          if (!_checkoutAvailable)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E8),
                border: Border.all(color: const Color(0xFFEED99E)),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFF9A690D)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _checkoutMessage,
                      style: const TextStyle(
                        color: Color(0xFF76500B),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (_loading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildPackages(),
                  _buildOrders(),
                  _buildTransactions(),
                  _buildEntitlements(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPackages() {
    if (_packages.isEmpty) {
      return _empty(
        Icons.workspace_premium_outlined,
        'Chưa có gói dịch vụ',
        'Các gói được cấu hình và hiển thị từ hệ thống.',
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _packages.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final servicePackage = _packages[index];
          final benefits = _asList(servicePackage['benefits']);
          final packageId = servicePackage['id']?.toString();
          final kind = switch (servicePackage['kind']?.toString()) {
            'SUBSCRIPTION' => 'Thuê bao',
            'CREDIT_TOP_UP' => 'JobLink Credits',
            _ => 'Dịch vụ',
          };

          return Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: Colors.grey.shade200),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: _primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.workspace_premium_outlined,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              servicePackage['name']?.toString() ??
                                  'Gói dịch vụ',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              kind,
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (servicePackage['description'] != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      servicePackage['description'].toString(),
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        height: 1.45,
                      ),
                    ),
                  ],
                  if (benefits.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    ...benefits.map(
                      (benefit) => Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
                              size: 18,
                              color: Color(0xFF17834A),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${benefit['label'] ?? benefit['key']}: ${_asInt(benefit['quantity'])} ${benefit['unit'] ?? ''}${benefit['durationDays'] == null ? '' : ' / ${benefit['durationDays']} ngày'}',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const Divider(height: 25),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _formatVnd(servicePackage['priceVnd']),
                          style: const TextStyle(
                            color: _primary,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed:
                            packageId == null || _creatingPackageId != null
                            ? null
                            : () => _createOrder(servicePackage),
                        icon: _creatingPackageId == packageId
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.receipt_long_outlined),
                        label: const Text('Tạo đơn chờ'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOrders() {
    if (_orders.isEmpty) {
      return _empty(
        Icons.receipt_long_outlined,
        'Chưa có đơn hàng',
        'Đơn hàng sẽ được lưu tại đây; chưa có giao dịch hay quyền lợi khi thanh toán chưa được tích hợp.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _orders.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final order = _orders[index];
          final status = order['status']?.toString();
          return _historyCard(
            icon: Icons.receipt_long_outlined,
            title: order['packageName']?.toString() ?? 'Đơn dịch vụ',
            subtitle: '${_date(order['createdAt'])} · ${_orderStatus(status)}',
            trailing: _formatVnd(order['amountVnd']),
            child: status == 'PENDING_PAYMENT'
                ? Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      spacing: 6,
                      children: [
                        if (_checkoutAvailable)
                          TextButton.icon(
                            onPressed: _startingCheckoutOrderId == order['id']
                                ? null
                                : () => _startCheckout(order),
                            icon: _startingCheckoutOrderId == order['id']
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.open_in_new),
                            label: const Text('Thanh toán'),
                          ),
                        TextButton.icon(
                          onPressed: () => _cancelOrder(order),
                          icon: const Icon(Icons.cancel_outlined),
                          label: const Text('Hủy đơn chờ'),
                        ),
                      ],
                    ),
                  )
                : null,
          );
        },
      ),
    );
  }

  Widget _buildTransactions() {
    if (_transactions.isEmpty) {
      return _empty(
        Icons.account_balance_wallet_outlined,
        'Chưa có giao dịch',
        'Giao dịch chỉ xuất hiện sau khi nhà cung cấp được tích hợp và xác minh thanh toán.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _transactions.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final transaction = _transactions[index];
          final order = transaction['order'];
          final orderMap = order is Map
              ? Map<String, dynamic>.from(order)
              : <String, dynamic>{};
          return _historyCard(
            icon: Icons.account_balance_wallet_outlined,
            title: orderMap['packageName']?.toString() ?? 'Thanh toán JobLink',
            subtitle:
                '${_date(transaction['createdAt'])} · ${_paymentStatus(transaction['status']?.toString())}',
            trailing: _formatVnd(transaction['amountVnd']),
          );
        },
      ),
    );
  }

  Widget _buildEntitlements() {
    if (_entitlements.isEmpty) {
      return _empty(
        Icons.verified_user_outlined,
        'Chưa có quyền lợi',
        'Quyền lợi chỉ được cấp từ giao dịch đã xác minh.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _entitlements.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = _entitlements[index];
          final remaining = _asInt(item['remainingQuantity']);
          final total = _asInt(item['grantedQuantity']);
          final expired = item['expiresAt'] != null
              ? ' · Hết hạn ${_date(item['expiresAt'])}'
              : '';
          return _historyCard(
            icon: Icons.verified_user_outlined,
            title:
                item['label']?.toString() ??
                item['key']?.toString() ??
                'Quyền lợi',
            subtitle: '$remaining / $total ${item['unit'] ?? ''}$expired',
            trailing: item['status']?.toString() ?? '',
          );
        },
      ),
    );
  }

  Widget _historyCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String trailing,
    Widget? child,
  }) {
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, color: _primary),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  trailing,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            ?child,
          ],
        ),
      ),
    );
  }

  Widget _empty(IconData icon, String title, String subtitle) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(28),
      children: [
        const SizedBox(height: 48),
        Icon(icon, size: 48, color: Colors.grey.shade400),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade600, height: 1.4),
        ),
      ],
    );
  }
}

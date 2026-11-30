import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({
    super.key,
    required this.imageBytes,
  });

  final Uint8List imageBytes;

  static Future<String?> open(
      BuildContext context, {
        required Uint8List imageBytes,
      }) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => AvatarCropScreen(imageBytes: imageBytes),
      ),
    );
  }

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformController =
  TransformationController();

  ui.Image? _decodedImage;
  double _cropSize = 280;
  double _fittedWidth = 280;
  double _fittedHeight = 280;
  double _currentScale = 1.0;
  bool _initialized = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _transformController.addListener(_onTransformChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final screenWidth = MediaQuery.sizeOf(context).width;
      _cropSize = (screenWidth - 48).clamp(240.0, 340.0);
      _initImage();
    }
  }

  Future<void> _initImage() async {
    final image = await decodeImageFromList(widget.imageBytes);
    if (!mounted) {
      image.dispose();
      return;
    }

    final scaleX = _cropSize / image.width;
    final scaleY = _cropSize / image.height;
    final baseScale = scaleX > scaleY ? scaleX : scaleY;

    final fittedW = image.width * baseScale;
    final fittedH = image.height * baseScale;
    final dx = (_cropSize - fittedW) / 2;
    final dy = (_cropSize - fittedH) / 2;

    _transformController.value = Matrix4.translationValues(dx, dy, 0.0);

    setState(() {
      _decodedImage = image;
      _fittedWidth = fittedW;
      _fittedHeight = fittedH;
      _currentScale = 1.0;
    });
  }

  void _onTransformChanged() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - _currentScale).abs() > 0.01 && mounted) {
      setState(() {
        _currentScale = scale.clamp(0.8, 4.5);
      });
    }
  }

  void _setScaleAroundCenter(double newScale) {
    final oldScale = _transformController.value.getMaxScaleOnAxis();
    if (oldScale == 0) return;

    final factor = newScale / oldScale;
    final center = _cropSize / 2;
    final m1 = Matrix4.translationValues(center, center, 0.0);
    final m2 = Matrix4.diagonal3Values(factor, factor, 1.0);
    final m3 = Matrix4.translationValues(-center, -center, 0.0);

    _transformController.value = m1 * m2 * m3 * _transformController.value;
  }

  void _resetPosition() {
    final dx = (_cropSize - _fittedWidth) / 2;
    final dy = (_cropSize - _fittedHeight) / 2;
    _transformController.value = Matrix4.translationValues(dx, dy, 0.0);
  }

  Future<void> _confirmCrop() async {
    if (_exporting || _decodedImage == null) return;
    setState(() => _exporting = true);

    try {
      final boundary =
      _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;

      final ui.Image cropped = await boundary.toImage(pixelRatio: 2.0);
      final ByteData? byteData = await cropped.toByteData(
        format: ui.ImageByteFormat.png,
      );
      cropped.dispose();

      if (byteData == null) return;

      final pngBytes = byteData.buffer.asUint8List();
      final tempFile = File(
        '${Directory.systemTemp.path}/avatar_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await tempFile.writeAsBytes(pngBytes, flush: true);

      if (!mounted) return;
      Navigator.of(context).pop(tempFile.path);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không thể xử lý ảnh đã chọn.')),
      );
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  @override
  void dispose() {
    _transformController.removeListener(_onTransformChanged);
    _transformController.dispose();
    _decodedImage?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text(
          'Căn chỉnh ảnh đại diện',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(
            onPressed: (_decodedImage == null || _exporting)
                ? null
                : _confirmCrop,
            child: _exporting
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
                : const Text(
              'Xong',
              style: TextStyle(
                color: Color(0xFF60A5FA),
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _decodedImage == null
          ? const Center(
        child: CircularProgressIndicator(color: Colors.white),
      )
          : SafeArea(
        child: Column(
          children: [
            const Spacer(),
            Center(
              child: SizedBox(
                width: _cropSize,
                height: _cropSize,
                child: Stack(
                  children: [
                    RepaintBoundary(
                      key: _cropKey,
                      child: Container(
                        width: _cropSize,
                        height: _cropSize,
                        decoration: const BoxDecoration(color: Colors.black),
                        clipBehavior: Clip.hardEdge,
                        child: InteractiveViewer(
                          transformationController: _transformController,
                          constrained: false,
                          boundaryMargin: EdgeInsets.all(_cropSize * 0.6),
                          minScale: 0.8,
                          maxScale: 4.5,
                          child: SizedBox(
                            width: _fittedWidth,
                            height: _fittedHeight,
                            child: RawImage(
                              image: _decodedImage!,
                              fit: BoxFit.fill,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size(_cropSize, _cropSize),
                        painter: _CircleMaskPainter(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  Text(
                    'Kéo hoặc dùng 2 ngón tay để phóng to vừa khung tròn',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.grey.shade400,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.zoom_out_rounded,
                        color: Colors.white70,
                        size: 20,
                      ),
                      Expanded(
                        child: Slider(
                          value: _currentScale,
                          min: 0.8,
                          max: 4.5,
                          activeColor: const Color(0xFF3B82F6),
                          inactiveColor: Colors.white24,
                          onChanged: _setScaleAroundCenter,
                        ),
                      ),
                      const Icon(
                        Icons.zoom_in_rounded,
                        color: Colors.white70,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: _resetPosition,
                        child: const Text(
                          'Đặt lại',
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _CircleMaskPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final circlePath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));

    final overlayPath = Path.combine(
      PathOperation.difference,
      fullRect,
      circlePath,
    );

    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.65),
    );

    canvas.drawCircle(
      center,
      radius - 1,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
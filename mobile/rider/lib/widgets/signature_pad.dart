import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class SignaturePad extends StatefulWidget {
  const SignaturePad({super.key, this.height = 180});

  final double height;

  @override
  State<SignaturePad> createState() => SignaturePadState();
}

class SignaturePadState extends State<SignaturePad> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _active;

  bool get hasInk => _strokes.any((stroke) => stroke.length > 1);

  Size get _padSize {
    final box = context.findRenderObject();
    if (box is RenderBox &&
        box.hasSize &&
        box.size.width > 2 &&
        box.size.height > 2) {
      return box.size;
    }
    return const Size(900, 360);
  }

  void clear() {
    setState(() {
      _strokes.clear();
      _active = null;
    });
  }

  Future<String?> toBase64() async {
    if (!hasInk) {
      return null;
    }

    final source = _padSize;
    const width = 900.0;
    final height = width * source.height / source.width;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, width, height),
      Paint()..color = const Color(0xFFFFFFFF),
    );

    final paint = Paint()
      ..color = AppTheme.ink
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final scaleX = width / source.width;
    final scaleY = height / source.height;

    for (final stroke in _strokes) {
      if (stroke.length < 2) {
        continue;
      }
      final path = Path()
        ..moveTo(stroke.first.dx * scaleX, stroke.first.dy * scaleY);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx * scaleX, point.dy * scaleY);
      }
      canvas.drawPath(path, paint);
    }

    final image =
        await recorder.endRecording().toImage(width.toInt(), height.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) {
      return null;
    }

    return 'data:image/png;base64,${base64Encode(bytes.buffer.asUint8List())}';
  }

  void _begin(Offset point) {
    setState(() => _active = [point]);
  }

  void _extend(Offset point) {
    final stroke = _active;
    if (stroke == null) {
      return;
    }
    setState(() => stroke.add(point));
  }

  void _finish() {
    final stroke = _active;
    if (stroke != null && stroke.length > 1) {
      _strokes.add(List<Offset>.of(stroke));
    }
    setState(() => _active = null);
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFFAFAFA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 1.5),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) => _begin(event.localPosition),
          onPointerMove: (event) => _extend(event.localPosition),
          onPointerUp: (_) => _finish(),
          onPointerCancel: (_) => _finish(),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragUpdate: (_) {},
            onHorizontalDragUpdate: (_) {},
            child: CustomPaint(
              painter: _SignaturePainter(_strokes, _active, hasInk),
              child: SizedBox(height: widget.height, width: double.infinity),
            ),
          ),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes, this.active, this.hasInk);

  final List<List<Offset>> strokes;
  final List<Offset>? active;
  final bool hasInk;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final paint = Paint()
      ..color = AppTheme.ink
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in [...strokes, if (active != null) active!]) {
      if (stroke.length < 2) {
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }

    if (!hasInk && active == null) {
      final hint = TextPainter(
        text: const TextSpan(
          text: 'Sign here',
          style: TextStyle(
              color: Color(0xFF94A3B8),
              fontSize: 16,
              fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      hint.paint(
          canvas,
          Offset(
              (size.width - hint.width) / 2, (size.height - hint.height) / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}

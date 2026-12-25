import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'employee_feedback.dart';
import 'employee_glass.dart';
import 'premium_design.dart';

const employeeProfilePhotoLimit = 5 * 1024 * 1024;
const employeeProfilePhotoInputLimit = 32 * 1024 * 1024;

/// Source-square crop geometry. Normalized center stays clamped inside the
/// image at every zoom (including extreme portrait/landscape sources).
class ProfileCropSelection {
  const ProfileCropSelection({
    this.center = const Offset(.5, .5),
    this.zoom = 1,
  });
  final Offset center;
  final double zoom;
  Rect rect(Size source) {
    final side = math.min(source.width, source.height) / zoom.clamp(1.0, 4.0);
    final x = (center.dx * source.width).clamp(
      side / 2,
      source.width - side / 2,
    );
    final y = (center.dy * source.height).clamp(
      side / 2,
      source.height - side / 2,
    );
    return Rect.fromCenter(center: Offset(x, y), width: side, height: side);
  }

  ProfileCropSelection adjust(
    Size image, {
    double? newZoom,
    Offset shift = Offset.zero,
  }) {
    final actual = rect(image).center;
    final next = ProfileCropSelection(
      center: Offset(
        (actual.dx + shift.dx) / image.width,
        (actual.dy + shift.dy) / image.height,
      ),
      zoom: (newZoom ?? zoom).clamp(1.0, 4.0),
    );
    final clamped = next.rect(image).center;
    return ProfileCropSelection(
      center: Offset(clamped.dx / image.width, clamped.dy / image.height),
      zoom: next.zoom,
    );
  }
}

/// Read a bounded supported raster. Decode at reduced resolution before crop
/// rendering, never decode an unbounded giant photo into full-size RGBA.
Future<ui.Image> decodeEmployeeProfilePhoto(Uint8List bytes) async {
  if (bytes.isEmpty || bytes.length > employeeProfilePhotoInputLimit) {
    throw const FormatException(
      'Choose an image no larger than 32 MB to resize.',
    );
  }
  final png =
      bytes.length >= 8 &&
      bytes[0] == 137 &&
      bytes[1] == 80 &&
      bytes[2] == 78 &&
      bytes[3] == 71 &&
      bytes[4] == 13 &&
      bytes[5] == 10 &&
      bytes[6] == 26 &&
      bytes[7] == 10;
  final jpg =
      bytes.length >= 3 &&
      bytes[0] == 255 &&
      bytes[1] == 216 &&
      bytes[2] == 255;
  final webp =
      bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
  if (!png && !jpg && !webp)
    throw const FormatException('Choose a valid JPG, PNG or WebP image.');
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width <= 0 ||
        descriptor.height <= 0 ||
        descriptor.width > 16000 ||
        descriptor.height > 16000 ||
        descriptor.width * descriptor.height > 100000000) {
      throw const FormatException(
        'This image is too large to crop safely. Choose a smaller photo.',
      );
    }
    final scale = math.min(
      1.0,
      2048 / math.max(descriptor.width, descriptor.height),
    );
    codec = await descriptor.instantiateCodec(
      targetWidth: math.max(1, (descriptor.width * scale).round()),
      targetHeight: math.max(1, (descriptor.height * scale).round()),
    );
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

/// Encode a square crop as PNG; no EXIF or original private metadata is
/// retained. Oversized results are progressively reduced to the 5 MiB limit.
Future<Uint8List> encodeEmployeeProfileCrop(
  ui.Image image,
  ProfileCropSelection selection,
) async {
  final source = selection.rect(
    Size(image.width.toDouble(), image.height.toDouble()),
  );
  var side = math.max(1, math.min(1600, source.width.floor()));
  while (true) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      source,
      Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final picture = recorder.endRecording();
    ui.Image? rendered;
    try {
      rendered = await picture.toImage(side, side);
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      final bytes = data?.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (bytes != null &&
          bytes.isNotEmpty &&
          bytes.length <= employeeProfilePhotoLimit) {
        return bytes;
      }
    } finally {
      rendered?.dispose();
      picture.dispose();
    }
    if (side <= 128)
      throw const FormatException('Could not compress the photo to 5 MB.');
    side = math.max(128, (side * .75).floor());
  }
}

class EmployeePhotoCropScreen extends StatefulWidget {
  const EmployeePhotoCropScreen({super.key, required this.image});
  final ui.Image image;
  @override
  State<EmployeePhotoCropScreen> createState() =>
      _EmployeePhotoCropScreenState();
}

class _EmployeePhotoCropScreenState extends State<EmployeePhotoCropScreen> {
  ProfileCropSelection selection = const ProfileCropSelection();
  bool saving = false;
  double _gestureZoom = 1;
  Offset _lastFocal = Offset.zero;
  Size get imageSize =>
      Size(widget.image.width.toDouble(), widget.image.height.toDouble());

  Future<void> confirm() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final bytes = await encodeEmployeeProfileCrop(widget.image, selection);
      if (mounted) Navigator.pop(context, bytes);
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        await EmployeeFeedback.failure(
          context,
          'Could not prepare the photo. Please choose another image.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Crop profile photo')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Drag to position or pinch to zoom. Only the square preview will be uploaded.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: EmployeeGlass.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final side = constraints.maxWidth;
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: GestureDetector(
                        key: const ValueKey('profile-crop-preview'),
                        onScaleStart: saving
                            ? null
                            : (d) {
                                _gestureZoom = selection.zoom;
                                _lastFocal = d.localFocalPoint;
                              },
                        onScaleUpdate: saving
                            ? null
                            : (d) {
                                final sourceSide = selection
                                    .rect(imageSize)
                                    .width;
                                final delta = d.localFocalPoint - _lastFocal;
                                _lastFocal = d.localFocalPoint;
                                setState(
                                  () => selection = selection.adjust(
                                    imageSize,
                                    newZoom: _gestureZoom * d.scale,
                                    shift: -delta * (sourceSide / side),
                                  ),
                                );
                              },
                        child: CustomPaint(
                          painter: _ProfileCropPainter(widget.image, selection),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(Icons.zoom_out),
              Expanded(
                child: Slider(
                  value: selection.zoom,
                  min: 1,
                  max: 4,
                  label: 'Zoom',
                  onChanged: saving
                      ? null
                      : (z) => setState(
                          () => selection = selection.adjust(
                            imageSize,
                            newZoom: z,
                          ),
                        ),
                ),
              ),
              const Icon(Icons.zoom_in),
            ],
          ),
          TextButton.icon(
            onPressed: saving
                ? null
                : () =>
                      setState(() => selection = const ProfileCropSelection()),
            icon: const Icon(Icons.restart_alt),
            label: const Text('Reset position and zoom'),
          ),
          const SizedBox(height: 16),
          BmPrimaryButton(
            label: saving ? 'Preparing photo…' : 'Confirm crop',
            onPressed: saving ? null : confirm,
            icon: Icons.check,
          ),
          OutlinedButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel crop'),
          ),
          const Text(
            'Photo is automatically resized to 5 MB or less.',
            textAlign: TextAlign.center,
            style: TextStyle(color: EmployeeGlass.muted),
          ),
        ],
      ),
    ),
  );
}

class _ProfileCropPainter extends CustomPainter {
  const _ProfileCropPainter(this.image, this.selection);
  final ui.Image image;
  final ProfileCropSelection selection;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = EmployeeGlass.ink);
    canvas.drawImageRect(
      image,
      selection.rect(Size(image.width.toDouble(), image.height.toDouble())),
      r,
      Paint()..filterQuality = FilterQuality.high,
    );
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: .55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (final fraction in [1 / 3, 2 / 3]) {
      canvas.drawLine(
        Offset(size.width * fraction, 0),
        Offset(size.width * fraction, size.height),
        grid,
      );
      canvas.drawLine(
        Offset(0, size.height * fraction),
        Offset(size.width, size.height * fraction),
        grid,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(r.deflate(2), const Radius.circular(20)),
      grid..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_ProfileCropPainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.selection != selection;
}

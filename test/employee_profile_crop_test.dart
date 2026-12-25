import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bluemarketing_employee/employee_profile_crop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> fixtureImage() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, 320, 160),
    Paint()..color = Colors.blue,
  );
  canvas.drawRect(
    const Rect.fromLTWH(160, 0, 160, 160),
    Paint()..color = Colors.red,
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(320, 160);
  } finally {
    picture.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('portrait and landscape crop remains square and within bounds across pan/zoom', () {
    for (final size in [
      const Size(100, 500),
      const Size(500, 100),
      const Size(200, 200),
    ]) {
      var selection = const ProfileCropSelection();
      expect(selection.rect(size).width, size.shortestSide);
      for (final shift in [
        const Offset(-999, -999),
        const Offset(999, 999),
        const Offset(-999, 999),
      ]) {
        selection = selection.adjust(size, newZoom: 4, shift: shift);
        final rect = selection.rect(size);
        expect(rect.width, rect.height);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.top, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(size.width));
        expect(rect.bottom, lessThanOrEqualTo(size.height));
      }
      expect(selection.adjust(size, newZoom: 0).zoom, 1);
    }
  });

  test(
    'invalid raster rejected; actual crop is valid square PNG bounded to 5 MB',
    () async {
      await expectLater(
        decodeEmployeeProfilePhoto(Uint8List.fromList([0, 1, 2])),
        throwsFormatException,
      );
      final original = await fixtureImage();
      try {
        final raw = (await original.toByteData(format: ui.ImageByteFormat.png))!
            .buffer
            .asUint8List();
        final decoded = await decodeEmployeeProfilePhoto(raw);
        try {
          final bytes = await encodeEmployeeProfileCrop(
            decoded,
            const ProfileCropSelection(center: Offset(.75, .5), zoom: 2),
          );
          expect(bytes.length, lessThanOrEqualTo(employeeProfilePhotoLimit));
          final crop = await decodeEmployeeProfilePhoto(bytes);
          try {
            expect(crop.width, 80);
            expect(crop.height, 80);
            final rgba = (await crop.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!.buffer.asUint8List();
            expect(rgba.take(4), [244, 67, 54, 255]); // red material fixture
          } finally {
            crop.dispose();
          }
        } finally {
          decoded.dispose();
        }
      } finally {
        original.dispose();
      }
    },
  );

  testWidgets(
    'crop screen zoom and reposition; cancel keeps original uncommitted',
    (tester) async {
      final image = await tester.runAsync(fixtureImage);
      expect(image, isNotNull);
      Uint8List? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.push<Uint8List>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => EmployeePhotoCropScreen(image: image!),
                    ),
                  );
                },
                child: const Text('Open crop'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open crop'));
      await tester.pumpAndSettle();
      expect(find.text('Crop profile photo'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      await tester.drag(find.byType(Slider), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, greaterThan(1));
      await tester.drag(
        find.byKey(const ValueKey('profile-crop-preview')),
        const Offset(-40, 20),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Cancel crop'), 180);
      await tester.tap(find.text('Cancel crop'));
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.pumpWidget(const SizedBox());
      image!.dispose();
    },
  );
}

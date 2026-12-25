import 'dart:convert';
import 'dart:typed_data';

import 'package:bluemarketing_employee/employee_launcher_branding.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const host = 'https://staging.example.test';
const endpoint = '$host/api/v1/mobile/app-branding';
final blob = Uint8List.fromList([1, 2, 3, 4]);
final hash = sha256.convert(blob).toString();
String channelFor(String slot) =>
    'smart_developer_erp_priority_${slot}_${hash.substring(0, 12)}';

Map<String, dynamic> descriptor(String slot) => {
  'url': '$endpoint/assets/$slot/$hash',
  'version': hash,
  'sha256': hash,
  if (slot != 'logo' && slot != 'error') 'channel_id': channelFor(slot),
};

http.Response config(Map<String, dynamic> data) => http.Response(
  jsonEncode({'status': true, 'data': data}),
  200,
  headers: {'content-type': 'application/json'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('asset descriptor allows exactly same-origin immutable slot/hash and channel', () {
    final uri = Uri.parse(endpoint);
    expect(
      EmployeeBrandAsset.parse('high', descriptor('high'), uri)?.channelId,
      channelFor('high'),
    );
    for (final bad in [
      {
        ...descriptor('high'),
        'url':
            'https://elsewhere.test/api/v1/mobile/app-branding/assets/high/$hash',
      },
      {...descriptor('high'), 'url': '$endpoint/assets/high/$hash?redirect=x'},
      {...descriptor('high'), 'url': '$endpoint/assets/medium/$hash'},
      {...descriptor('high'), 'channel_id': 'arbitrary_channel'},
      {...descriptor('high'), 'sha256': 'a' * 64},
      {...descriptor('high'), 'version': 'abc'},
    ]) {
      expect(EmployeeBrandAsset.parse('high', bad, uri), isNull);
    }
  });

  test('media is hash checked, cached once, registered only after installation, resets on explicit null', () async {
    final installed = <String>[], reset = <String>[], assets = <String>[];
    final reported = <Map<String, String>>[];
    messenger.setMockMethodCallHandler(
      employeeLauncherChannel,
      (_) async => true,
    );
    messenger.setMockMethodCallHandler(employeeMediaChannel, (call) async {
      final args = Map<String, dynamic>.from(call.arguments);
      expect(args['origin'], host);
      if (call.method == 'loadBrandingCache') return {};
      if (call.method == 'resetBrandingAsset') {
        reset.add(args['slot']);
        return true;
      }
      expect(call.method, 'installBrandingAsset');
      final slot = args['slot'] as String;
      installed.add(slot);
      expect(args['version'], hash);
      expect(args['bytes'], blob);
      if (slot == 'medium') return null; // native playback/registration failed
      return {
        'version': hash,
        if (slot == 'high' || slot == 'normal') ...{
          'channel_id': channelFor(slot),
          'uri': 'content://example.sde-branding/tones/$hash',
        },
      };
    });
    var round = 0;
    final service = EmployeeLauncherBranding(
      host,
      supported: true,
      client: MockClient((r) async {
        expect(r.headers['Authorization'], isNull);
        expect(r.followRedirects, false);
        if (r.url.toString() == endpoint) {
          round++;
          return config({
            'launcher_icon': 'default',
            if (round != 3) 'logo': round == 4 ? null : descriptor('logo'),
            if (round != 3)
              'sounds': {
                'high': round == 4 ? null : descriptor('high'),
                'medium': descriptor('medium'),
                'normal': descriptor('normal'),
                'error': descriptor('error'),
              },
          });
        }
        final slot = r.url.pathSegments[r.url.pathSegments.length - 2];
        assets.add(slot);
        return http.Response.bytes(
          slot == 'normal' ? [9, 9] : blob,
          200,
          headers: {'content-type': slot == 'logo' ? 'image/png' : 'audio/ogg'},
        );
      }),
      onTones: (channels, urls) {
        reported.add(channels);
        expect(urls.keys, channels.keys);
      },
    );
    try {
      await service.refresh();
      expect(service.logo, blob);
      expect(installed, ['logo', 'high', 'medium', 'error']);
      expect(reported.last, {'high': channelFor('high')});
      await service.refresh();
      expect(assets.where((s) => s == 'logo').length, 1);
      expect(assets.where((s) => s == 'high').length, 1);
      expect(assets.where((s) => s == 'medium').length, 2);
      await service.refresh(); // old backend does not reset
      expect(service.logo, blob);
      await service.refresh();
      expect(service.logo, isNull);
      expect(reported.last, isEmpty);
      expect(reset, ['logo', 'high']);
    } finally {
      service.close();
      messenger.setMockMethodCallHandler(employeeMediaChannel, null);
      messenger.setMockMethodCallHandler(employeeLauncherChannel, null);
    }
  });

  test(
    'offline startup uses verified native cache without a bearer request',
    () async {
      final reported = <Map<String, String>>[];
      messenger.setMockMethodCallHandler(
        employeeMediaChannel,
        (call) async => {
          'logo': blob,
          'logo_version': hash,
          'high': {
            'version': hash,
            'channel_id': channelFor('high'),
            'uri': 'content://example.sde-branding/tones/$hash',
          },
          'normal': {
            'version': hash,
            'channel_id': 'unsupported',
            'uri': 'file:///private/foo',
          },
        },
      );
      final service = EmployeeLauncherBranding(
        host,
        supported: true,
        client: MockClient((_) async => throw http.ClientException('Offline')),
        onTones: (channels, _) => reported.add(channels),
      );
      try {
        await service.refresh();
        expect(service.logo, blob);
        expect(reported.last, {'high': channelFor('high')});
      } finally {
        service.close();
        messenger.setMockMethodCallHandler(employeeMediaChannel, null);
      }
    },
  );
}

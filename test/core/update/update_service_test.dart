import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/core/update/update_controller.dart';
import 'package:shelf/core/update/update_service.dart';

import 'fake_update_platform.dart';

void main() {
  late Directory dir;
  late FakeUpdatePlatform platform;
  late DateTime now;
  var requests = 0;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('shelf-update');
    platform = FakeUpdatePlatform(dir);
    now = DateTime(2026, 12, 15, 9);
    requests = 0;
  });

  tearDown(() => dir.deleteSync(recursive: true));

  UpdateService service(Future<http.Response> Function(http.Request) handler) =>
      UpdateService(
        client: MockClient((request) {
          requests++;
          return handler(request);
        }),
        platform: platform,
        now: () => now,
      );

  UpdateService serving(int versionCode) => service(
    (_) async => http.Response(manifestJson(versionCode: versionCode), 200),
  );

  group('check', () {
    test('offers a release with a higher version code', () async {
      final found = await serving(2).check(force: true);
      expect(found?.versionName, '1.0.1');
      expect(found?.versionCode, 2);
    });

    test('offers nothing for the same or an older version code', () async {
      platform.versionCode = 2;
      expect(await serving(2).check(force: true), isNull);
      expect(await serving(1).check(force: true), isNull);
    });

    test('rejects a malformed manifest', () async {
      final updates = service((_) async => http.Response('<html>', 200));
      expect(updates.check(force: true), throwsA(isA<UpdateException>()));
    });

    test('rejects a download link that is not https', () async {
      final updates = service(
        (_) async => http.Response(
          manifestJson(versionCode: 2, apkUrl: 'http://example.com/a.apk'),
          200,
        ),
      );
      expect(updates.check(force: true), throwsA(isA<UpdateException>()));
    });

    test('reports a server error and a dead network', () async {
      final broken = service((_) async => http.Response('', 500));
      expect(broken.check(force: true), throwsA(isA<UpdateException>()));
      final offline = service((_) async => throw const SocketException('off'));
      expect(offline.check(force: true), throwsA(isA<UpdateException>()));
    });

    test('treats a repo with no release yet as up to date', () async {
      final empty = service((_) async => http.Response('Not Found', 404));
      expect(await empty.check(force: true), isNull);
    });

    test('looks for releases on the shelf repository', () async {
      Uri? asked;
      final updates = service((request) async {
        asked = request.url;
        return http.Response(manifestJson(versionCode: 2), 200);
      });
      await updates.check(force: true);
      expect(
        asked.toString(),
        'https://github.com/bharathselvas/shelf'
        '/releases/latest/download/latest.json',
      );
    });

    test('asks the network only once a day', () async {
      final updates = serving(1);
      await updates.check();
      now = now.add(const Duration(hours: 23));
      await updates.check();
      expect(requests, 1);
      now = now.add(const Duration(hours: 2));
      await updates.check();
      expect(requests, 2);
    });

    test('a failed check is retried on the next launch', () async {
      final updates = service((_) async => http.Response('', 500));
      await expectLater(updates.check(), throwsA(isA<UpdateException>()));
      await expectLater(updates.check(), throwsA(isA<UpdateException>()));
      expect(requests, 2);
    });

    test('remembers a found update without asking again', () async {
      await serving(2).check();
      final again = await serving(2).check();
      expect(again?.versionCode, 2);
      expect(requests, 1);
    });

    test('forgets a remembered update once it is installed', () async {
      await serving(2).check();
      platform.versionCode = 2;
      expect(await serving(2).check(), isNull);
    });
  });

  group('download', () {
    final manifest = UpdateManifest.parse(manifestJson(versionCode: 2));

    test('saves a verified APK and reports progress', () async {
      final progress = <double>[];
      final updates = service((_) async => http.Response('apk-bytes', 200));
      final file = await updates.download(manifest, onProgress: progress.add);
      expect(file.readAsStringSync(), 'apk-bytes');
      expect(progress.last, 1.0);
    });

    test('deletes a file whose checksum does not match', () async {
      platform.digest = 'f' * 64;
      final updates = service((_) async => http.Response('tampered', 200));
      await expectLater(
        updates.download(manifest),
        throwsA(isA<UpdateException>()),
      );
      expect(dir.listSync().where((e) => e.path.endsWith('.apk')), isEmpty);
    });

    test('reuses a verified APK instead of fetching it twice', () async {
      final updates = service((_) async => http.Response('apk-bytes', 200));
      await updates.download(manifest);
      await updates.download(manifest);
      expect(requests, 1);
    });
  });

  group('controller', () {
    UpdateController controller(int versionCode) => UpdateController(
      service(
        (request) async => request.url.path.endsWith('.json')
            ? http.Response(manifestJson(versionCode: versionCode), 200)
            : http.Response('apk-bytes', 200),
      ),
      platform,
    );

    test('becomes available, then installs', () async {
      final updates = controller(2);
      await updates.checkOnLaunch();
      expect(updates.phase, UpdatePhase.available);
      expect(updates.versionName, '1.0.0');
      await updates.update();
      expect(platform.installed, endsWith('.apk'));
    });

    test('asks for permission before installing', () async {
      platform.allowed = false;
      final updates = controller(2);
      await updates.checkNow();
      await updates.update();
      expect(updates.phase, UpdatePhase.needsPermission);
      expect(platform.installed, isNull);
      await updates.update();
      expect(platform.openedSettings, 1);
      platform.allowed = true;
      await updates.update();
      expect(platform.installed, endsWith('.apk'));
    });

    test('says up to date only after a manual check', () async {
      final updates = controller(1);
      await updates.checkOnLaunch();
      expect(updates.phase, UpdatePhase.idle);
      await updates.checkNow();
      expect(updates.phase, UpdatePhase.upToDate);
    });

    test(
      'keeps a failed launch check quiet but reports a manual one',
      () async {
        final updates = UpdateController(
          service((_) async => http.Response('', 500)),
          platform,
        );
        await updates.checkOnLaunch();
        expect(updates.phase, UpdatePhase.idle);
        await updates.checkNow();
        expect(updates.phase, UpdatePhase.failed);
        expect(updates.message, isNotNull);
      },
    );

    test('a failed download keeps the update on offer', () async {
      platform.digest = 'f' * 64;
      final updates = controller(2);
      await updates.checkNow();
      await updates.update();
      expect(updates.phase, UpdatePhase.failed);
      expect(updates.manifest, isNotNull);
      platform.digest = fakeDigest;
      await updates.update();
      expect(platform.installed, endsWith('.apk'));
    });
  });

  test('manifest requires a sha-256', () {
    final json = jsonDecode(manifestJson(versionCode: 2)) as Map;
    json['sha256'] = 'abc';
    expect(
      () => UpdateManifest.parse(jsonEncode(json)),
      throwsA(isA<UpdateException>()),
    );
  });
}
